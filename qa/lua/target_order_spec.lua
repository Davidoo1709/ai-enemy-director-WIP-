-- Target order estimates (spec 5.2.14 points 2-4): the suppression set of a
-- corridor, the pay-off estimate of suppressing it, and the candidate
-- corridors ordered by what they cost, at most once per 120 ticks per wave.
package.path='mod/?.lua;'..package.path
local f=dofile('qa/lua/front_fixture.lua')()
settings={global={}}
data={extend=function(_,rows) for _,row in ipairs(rows) do settings.global[row.name]={value=row.default_value} end end}
dofile('mod/settings.lua')
storage.enemy_director={enabled=true,recruitment='free-units',surface_scope='nauvis',initialized_tick=0}
defines.behavior_result={fail=1,success=2,deleted=3}
defines.group_state={gathering=0,moving=1,finished=4}
defines.compound_command={return_last=2}
f.enemy.name,f.player.name='enemy','player'
f.map.peaceful_mode=false
f.enemy.get_evolution_factor=function() return 0 end
table_size=function(t) local n=0 for _ in pairs(t) do n=n+1 end return n end
script.register_on_object_destroyed=function(object) return object.unique_id end
-- The data stage's prior of the laser turret (turret_priors): 10 laser
-- per beam shot times its damage modifier 2, every 40 ticks.
prototypes.mod_data={['fed-turret-priors']=f.priors,
  ['fed-roles']={data={units={['medium-biter']={role='melee',slots=3}}}}}
-- The player force's research bonuses for turrets and ammunition.
local bonuses={turret={},ammo={},speed={}}
f.player.get_turret_attack_modifier=function(name) return bonuses.turret[name] or 0 end
f.player.get_ammo_damage_modifier=function(category) return bonuses.ammo[category] or 0 end
f.player.get_gun_speed_modifier=function(category) return bonuses.speed[category] or 0 end

-- A TriggerItem array that deals the damage on impact, as the runtime
-- reports a prototype's actions.
local function damage(amount,kind)
  return {{type='direct',action_delivery={{type='instant',target_effects={{type='damage',damage={amount=amount,type=kind}}}}}}}
end
-- The priors of a turret of the base game and of two of a mod: one whose walk missed part of the
-- damage, and one that sends a robot out.
f.priors.data.turrets={['laser-turret']={hits={{amount=20,type='laser'}},cooldown=40,category='laser'},
  ['plain-turret']={hits={{amount=30,type='laser'}},cooldown=60},
  ['partial-turret']={hits={{amount=20,type='laser'}},cooldown=40,uncertain=true}}
f.priors.data.kinds['robot-turret']='unread'
local gun_turret={name='gun-turret',type='ammo-turret',
  attack_parameters={cooldown=6,damage_modifier=1,ammo_categories={'bullet'},range=18,min_range=0,turn_range=1},
  get_max_health=function() return 480 end}
prototypes.entity['gun-turret']=gun_turret
-- A modded turret: no resistances, its own ammunition.
prototypes.entity['plain-turret']={name='plain-turret',type='electric-turret',
  attack_parameters={cooldown=60,damage_modifier=1,ammo_type={action=damage(30,'laser')},range=18,min_range=0,turn_range=1},
  get_max_health=function() return 480 end}
prototypes.entity['robot-turret']={name='robot-turret',type='ammo-turret',
  attack_parameters={cooldown=40,damage_modifier=1,range=18},get_max_health=function() return 480 end}
-- The vanilla laser turret: its beam's damage is in the data-stage prior.
prototypes.entity['laser-turret']={name='laser-turret',type='electric-turret',
  attack_parameters={cooldown=40,damage_modifier=2,range=24,
    ammo_type={action={{type='direct',action_delivery={{type='beam',beam='laser-beam'}}}}}},
  get_max_health=function() return 480 end}
-- A modded turret whose data-stage prior misses part of its damage.
prototypes.entity['partial-turret']={name='partial-turret',type='electric-turret',
  attack_parameters={cooldown=40,damage_modifier=1,range=18},get_max_health=function() return 480 end}

local visible={}
f.placed=function() return visible end

require('campaign.waves')
local order=require('campaign.target_order')
local exposure=require('field.walk_exposure')
local orders=require('campaign.wave_orders')
local engagements=require('field.engagements')
local bases=require('field.bases')
local s=engagements.state()

local home=f.entity('unit-spawner','biter-spawner',0,0,f.enemy)
s.nests[1]={id=home.unit_number,nest=home}
s.index[home.unit_number]=1
bases.migrate(s)
local base=bases.of(s,home)
local book=base.book

local function gun(id,x,y,reach) return {id=id,name='gun-turret',type='ammo-turret',position={x=x,y=y},reach=reach or 18,seen=0} end
local function panel(id,x,y) return {id=id,name='solar-panel',kind='solar-panel',position={x=x,y=y},seen=0,purpose_rank=5} end
-- The vanilla small biter bites for 7 physical every 35 ticks; the small
-- spitter's stream deals its damage modifier, 12 acid, every 100 ticks.
local ATTACKS={['small-biter']={cooldown=35,damage_modifier=1,ammo_type={action=damage(7,'physical')}},
  ['small-spitter']={cooldown=100,damage_modifier=12,
    ammo_type={action={{type='direct',action_delivery={{type='stream',stream='acid-stream-spitter-small'}}}}}}}
local function units(count,name,x,y)
  local list={}
  for i=1,count do
    local u=f.entity('unit',name or 'small-biter',x or -200,y or 0,f.enemy)
    u.prototype.speed=.25
    u.prototype.attack_parameters=ATTACKS[u.name]
    list[i]=u
  end
  return list
end
local function wave_of(members,target)
  local tracked={}
  for _,u in ipairs(members) do tracked[u.unit_number]=true end
  return {base=base.id,group={valid=true,members=members,position={x=members[1].position.x,y=members[1].position.y}},
    members=tracked,target=target,slots=#members}
end
local function ids(list)
  local out={}
  for i,t in ipairs(list) do out[i]=t.id end
  return table.concat(out,',')
end
local function near(a,b) return math.abs(a-b)<1e-9 end
local function reset(cards,defenses)
  book.cards,book.defenses,book.repair,book.fire,book.breaches,book.weak_points=cards or {},defenses or {},nil,nil,nil,nil
  gun_turret.resistances=nil
  visible={}
end

-- Point 2: a wall line of six turrets; the corridor through its weaker
-- section is covered by two of them, and only those two are the
-- suppression set.
do
  local line={}
  for i,y in ipairs{-50,-30,-10,10,30,50} do line[i]=gun(10+i,0,y) end
  local corridor={path={{x=-100,y=0},{x=-60,y=0},{x=60,y=0}}}
  assert(ids(order.suppression_set(line,corridor))=='13,14','the suppression set is not the two turrets covering the corridor')
  -- A turret that covers only the edge of the objective area (radius 8).
  local edge=gun(17,60,30,23)
  assert(ids(order.suppression_set({edge},corridor))=='17','a turret covering the objective area is not in the set')
  local outside={path={{x=-100,y=200},{x=-60,y=200},{x=60,y=200}}}
  assert(#order.suppression_set(line,outside)==0,'an uncovered corridor has a suppression set')
end
print('PASS the suppression set is the turrets covering the corridor, never the line')

-- M8 interface: the length of a walk inside seen reach, overlaps once.
do
  local path={{x=-50,y=0},{x=50,y=0}}
  assert(near(exposure.length({gun(1,0,0,10)},path),20),'the walk through one reach is not 20 tiles')
  assert(near(exposure.length({gun(1,0,0,10),gun(2,10,0,10)},path),30),'overlapping reaches counted twice')
  assert(exposure.length({gun(1,0,40,10)},path)==0,'a reach the walk never enters counted')
  local bent={{x=0,y=0},{x=0,y=0},{x=20,y=0},{x=20,y=40}}
  assert(near(exposure.entry(gun(1,20,30,10),bent),40),'the reach does not begin 40 tiles along the bent walk')
  assert(exposure.entry(gun(1,0,0,10),bent)==0,'a walk that starts in a reach enters it later')
  assert(exposure.entry(gun(1,60,0,10),bent)==nil,'a walk enters a reach it never comes to')
end
print('PASS the walk inside seen reach is measured once per tile')

-- Point 4: wave damage per second after the turret's resistances,
-- (damage - decrease) x (1 - percent); time to kill = health / (DPS -
-- repair), the repair rate from the base's repair evidence; repair at or
-- above the DPS means an infinite time to kill and a low band.
do
  reset()
  local t=gun(950,0,0,7.5)
  gun_turret.resistances={physical={decrease=3,percent=0.125}}
  local corridor={path={{x=-100,y=0},{x=-50,y=0},{x=0,y=0}}}
  local wave=wave_of(units(8))
  local e=order.estimate(s,wave,corridor,{t},0)
  -- 8 small biters: (7 - 3) x 0.875 per bite every 35 ticks = 48 per second.
  assert(e.ttk[950]==600,'the time to kill ignores the resistances: '..tostring(e.ttk[950]))
  book.repair={gun={rate=18,tick=0}}
  e=order.estimate(s,wave,corridor,{t},0)
  assert(e.ttk[950]==960,'the time to kill ignores the repair rate: '..tostring(e.ttk[950]))
  book.repair={gun={rate=48,tick=0}}
  e=order.estimate(s,wave,corridor,{t},0)
  assert(e.ttk[950]==nil and e.killable==false and e.time_under_fire==nil and e.damage_taken==nil
    and e.band=='low' and e.win==0 and e.destroyed_value==0,'repair at the DPS did not leave the turret unkillable')
  -- The rate the wave's own notes filed counts before its base has it; of
  -- two rates for a class the higher one does.
  book.repair=nil
  wave.notes={defenses={},repair={gun={rate=18,tick=0}}}
  assert(order.estimate(s,wave,corridor,{t},0).ttk[950]==960,'the time to kill ignores the wave\'s own repair rate')
  book.repair={gun={rate=8,tick=5}}
  assert(order.estimate(s,wave,corridor,{t},0).ttk[950]==960,'a lower rate of the book replaced the wave\'s own')
  book.repair={gun={rate=28,tick=0}}
  assert(order.estimate(s,wave,corridor,{t},0).ttk[950]==1440,'a lower rate of the wave replaced the book\'s')
  -- A rate nobody observed for 36,000 ticks has expired (ruling T37-5).
  assert(order.estimate(s,wave,corridor,{t},36000).ttk[950]==1440,'a rate expired too early')
  assert(order.estimate(s,wave,corridor,{t},36001).ttk[950]==600,'an old repair rate still counts')
  wave.notes.repair.gun.tick=1
  assert(order.estimate(s,wave,corridor,{t},36001).ttk[950]==960,'an old rate of the book hid the newer one of the wave')
  local laser=gun(951,-30,0,7.5)
  laser.name,laser.type='laser-turret','electric-turret'
  local class=require('compat.weapons').profile(prototypes.entity['laser-turret'],laser.name,laser.type).class
  wave.notes={defenses={t,laser},repair={[class]={rate=1e4,tick=0}}}
  assert(order.weakest(s,wave,36000).id==950 and order.weakest(s,wave,36001).id==951,'the weakest turret ignores the age of a repair rate')
  wave.notes=nil
  -- The health as seen while a member sees the turret, else the prototype's.
  book.repair=nil
  visible[950]={unit_number=950,name='gun-turret',valid=true,health=240,position={x=0,y=0}}
  e=order.estimate(s,wave,corridor,{t},0)
  assert(e.ttk[950]==600,'a turret no member sees took its health as seen')
  local close=wave_of(units(8,'small-biter',-20,0))
  e=order.estimate(s,close,corridor,{t},0)
  -- A decrease above the bite leaves no damage, never a negative one: 10
  -- spitters alone kill the turret in 480 / 72 s, the 8 biters add nothing.
  gun_turret.resistances={physical={decrease=10,percent=0}}
  local mixed=units(8)
  for _,u in ipairs(units(10,'small-spitter')) do mixed[#mixed+1]=u end
  assert(order.estimate(s,wave_of(mixed),corridor,{t},0).ttk[950]==400,'a bite below the decrease took damage away')
  gun_turret.resistances={physical={decrease=3,percent=0.125}}
  assert(e.ttk[950]==300,'a turret a member sees did not take its health as seen: '..tostring(e.ttk[950]))
  -- The maximum is the one of the quality the turret was seen with; a
  -- quality whose mod is gone counts as normal.
  local normal=gun_turret.get_max_health
  prototypes.quality={normal={name='normal'},legendary={name='legendary'}}
  gun_turret.get_max_health=function(quality) return quality and quality.name=='legendary' and 1200 or 480 end
  local far=wave_of(units(8))
  t.quality='legendary'
  assert(order.estimate(s,far,corridor,{t},0).ttk[950]==1500,'a legendary turret took the health of normal quality')
  visible={}
  assert(order.estimate(s,wave_of(units(8,'small-biter',-20,0)),corridor,{t},0).ttk[950]==1500,
    'a turret no longer at its spot has no health')
  t.quality='normal'
  assert(order.estimate(s,far,corridor,{t},0).ttk[950]==600)
  t.quality='gone'
  assert(order.estimate(s,far,corridor,{t},0).ttk[950]==600,'a removed quality did not count as normal')
  gun_turret.get_max_health=normal
end
print('PASS the time to kill weighs resistances, repair and the seen health')

-- A peripheral strike goes at a card near a lure only when the wave beats no
-- other candidate.
do
  local t=gun(955,-100,0,7.5)
  local guarded,decoy=panel(2,-100,0),panel(3,-200,200)
  guarded.guns,decoy.guns=1,0
  reset({panel(1,0,0),guarded,decoy},{t})
  book.lures={{position={x=-200,y=190},seen=0}}
  local wave=wave_of(units(60),{kind='sector',card=book.cards[1],goal={x=0,y=0}})
  local strike=order.peripheral(s,wave,0)
  assert(strike.target.card.id==2,'the wave struck a lured card')
  book.fire={gun={rate=1e6,tick=0}}
  strike=order.peripheral(s,wave,0)
  assert(strike.target.card.id==3,'the wave with nothing else left struck no lured card')
  book.lures=nil
end
print('PASS a peripheral strike takes a lured card only when it beats no other')

-- Win bands: 10 small biters (100 health, 1 slot each) walk 7.5 tiles in
-- reach (60 ticks at pace 0.125) and kill the turret in 240 ticks, under
-- fire for 5 seconds. The prior is the first bullet magazine by name: 5
-- per shot every 6 ticks, 50 per second, 250 damage, 2 dead, win 0.8. The
-- base's observed rate for the class replaces it.
do
  local t=gun(960,0,0,7.5)
  reset({panel(1,0,0),panel(2,100,100)},{t})
  local corridor={path={{x=-100,y=0},{x=-50,y=0},{x=0,y=0}}}
  local wave=wave_of(units(10),{kind='sector',card=book.cards[1],goal={x=0,y=0}})
  local e=order.estimate(s,wave,corridor,{t},0)
  assert(e.ttk[960]==240 and e.time_under_fire==300,'the time under fire is not the walk in reach plus the time to kill')
  assert(e.damage_taken==250 and near(e.win,.8) and e.band=='high','the prior is not the first magazine of the category')
  assert(e.focus[1]==960 and e.destroyed_value==10,'the objective in the area is not the destroyed value')
  for _,row in ipairs{{80,.6,'high'},{100,.5,'medium'},{140,.3,'medium'},{160,.2,'low'}} do
    book.fire={gun={rate=row[1],tick=0}}
    e=order.estimate(s,wave,corridor,{t},0)
    assert(near(e.win,row[2]) and e.band==row[3],'observed rate '..row[1]..' gave win '..e.win..' '..e.band)
  end
  assert(e.destroyed_value==0,'a low band expects to raze something')
  -- An old fire rate gives way to the prior.
  e=order.estimate(s,wave,corridor,{t},36000)
  assert(near(e.win,.2),'a fire rate expired too early')
  e=order.estimate(s,wave,corridor,{t},36001)
  assert(near(e.win,.8),'an old fire rate still counts')
  -- Members that resist the turrets' damage type hold out longer: halved
  -- physical damage doubles their effective health, 400 damage kills 2.
  book.fire={gun={rate=80,tick=0}}
  for _,u in ipairs(wave.group.members) do u.prototype.resistances={physical={decrease=0,percent=0.5}} end
  e=order.estimate(s,wave,corridor,{t},0)
  assert(near(e.win,.8),'resisting members did not raise their effective health: '..e.win)
  -- The weakest absorb first: two members of 300 health outlast 400 damage
  -- that kills four of 100.
  for i,u in ipairs(wave.group.members) do
    u.prototype.resistances=nil
    u.health=i<=2 and 300 or 100
  end
  e=order.estimate(s,wave,corridor,{t},0)
  assert(near(e.win,.6),'the strongest members absorbed the damage first: '..e.win)
  for _,u in ipairs(wave.group.members) do u.health=100 end
  -- Of those that last as long the lower unit number falls first: here 1 and 3 of 5 slots.
  local list=units(1)
  list[2],list[3]=units(1,'medium-biter')[1],units(1)[1]
  wave=wave_of(list)
  book.fire={gun={rate=0,tick=0}}
  book.fire.gun.rate=250/(order.estimate(s,wave,corridor,{t},0).time_under_fire/60)
  local win=order.estimate(s,wave,corridor,{t},0).win
  assert(near(win,1/5),'the higher unit number falls first: '..win)
end
print('PASS win bands at 0.6 and 0.3, the prior replaced by the observed rate')

-- A turret does not fire on a wave that stands at its foot, in its dead zone (0.40): the rocket turret of
-- Krastorio 2 (2.1.5) none within 35 tiles. It fires on the way in, and while the wave tears down what
-- stands outside that zone.
do
  local t=gun(961,0,0,80)
  t.dead=35
  reset(nil,{t})
  local corridor={path={{x=-150,y=0},{x=-120,y=0},{x=0,y=0}}}
  local wave=wave_of(units(10))
  -- 45 of the 80 tiles at pace 0.125: 360 ticks at 50 a second, and none of the 240 it takes to kill it.
  local e=order.estimate(s,wave,corridor,{t},0)
  assert(e.ttk[961]==240 and near(e.damage_taken,300) and e.time_under_fire==600,'the turret fires at its own foot: '..e.damage_taken)
  -- A gun 20 tiles beside it falls in its shelter; one 50 tiles before it does not.
  local beside,before=gun(962,0,20,1),gun(963,-50,0,1)
  local alone=order.estimate(s,wave,corridor,{t,beside},0).damage_taken
  local out=order.estimate(s,wave,corridor,{t,before},0).damage_taken
  assert(alone<out and near(alone,300),'the turret fires into its dead zone: '..alone..', and not before it: '..out)
  assert(near(order.estimate(s,wave,corridor,{t,gun(964,60,0,1)},0).damage_taken,300),'a fallen turret fires on')
  -- Not in the set, it fires until the set is dead, but not on those that stand in its shelter.
  assert(near(order.estimate(s,wave,corridor,{beside},0).damage_taken,300),'a turret outside the set fires into its dead zone')
  assert(order.suppression_set({t},{path={{x=0,y=0},{x=-20,y=0},{x=0,y=0}}})[1]==nil,'a corridor inside its dead zone is covered')
end
print('PASS a wave at the foot of a turret with a dead zone is not under its fire')

-- Focus order: from the staging point the turret with the least walk and time to kill
-- together, then on from there (more in focus_way_spec).
do
  local corridor={path={{x=-100,y=0},{x=-50,y=0},{x=0,y=0}}}
  local set={gun(971,0,0,7.5),gun(972,-30,0,7.5),gun(973,5,0,7.5),gun(974,-5,0,7.5)}
  reset(nil,set)
  visible[972]={unit_number=972,name='gun-turret',valid=true,health=240,position={x=-30,y=0}}
  local wave=wave_of(units(10,'small-biter',-40,0))
  local e=order.estimate(s,wave,corridor,set,0)
  assert(table.concat(e.focus,',')=='972,974,971,973','the focus order is wrong: '..table.concat(e.focus,','))
  -- Each fires while the walk is in its reach (60, 120, 20, 100 ticks) and
  -- until it dies in focus order (600, 120, 920, 360): 2,300 ticks at 50
  -- per second. The last stands 5 tiles past the goal: 10 tiles more, 80 ticks. A
  -- turret covering the corridor outside the set fires until the set is dead.
  assert(near(e.damage_taken,2300*50/60),'a set turret fired after its death: '..e.damage_taken)
  e=order.estimate(s,wave,corridor,{set[1],set[2],set[3]},0)
  assert(near(e.damage_taken,2140*50/60),'a covering turret outside the set stopped firing: '..e.damage_taken)
end
print('PASS the focus order follows the way of the wave')

-- Unknown attacker (Review Focus 4): a unit the role table does not know
-- deals its prototype's attack damage per cooldown; one without an attack
-- deals nothing; a turret prototype without resistances resists nothing.
do
  reset()
  local t={id=980,name='plain-turret',type='electric-turret',position={x=0,y=0},reach=7.5,seen=0}
  local corridor={path={{x=-100,y=0},{x=-50,y=0},{x=0,y=0}}}
  local members=units(1,'armoured-biter')
  members[1].prototype.attack_parameters={cooldown=30,damage_modifier=2,ammo_type={action=damage(10,'physical')}}
  local idle=units(1,'odd-biter')
  members[2]=idle[1]
  local e=order.estimate(s,wave_of(members),corridor,{t},0)
  -- 10 x 2 per hit every 30 ticks = 40 per second against 480 health.
  assert(e.ttk[980]==720,'the unknown attacker did not count its prototype damage: '..tostring(e.ttk[980]))
  -- A spitter's stream: its damage modifier as acid, 12 every 100 ticks,
  -- 7.2 per second; ten of them kill the turret in 480 / 72 s.
  e=order.estimate(s,wave_of(units(10,'small-spitter')),corridor,{t},0)
  assert(e.ttk[980]==400,'a spitter did not deal its damage modifier: '..tostring(e.ttk[980]))
  -- A sighting of a turret whose mod was removed: no prototype, no error.
  local gone={id=981,name='removed-turret',type='ammo-turret',position={x=0,y=0},reach=7.5,seen=0}
  reset(nil,{gone})
  e=order.estimate(s,wave_of(units(10)),corridor,{gone},0)
  assert(e.ttk[981]==0 and e.damage_taken==0 and e.band=='high','a sighting without a prototype counted')
end
print('PASS an unknown attacker counts its prototype damage and a turret without resistances resists nothing')

-- Point 2 corridors: direct, left, right, around and the filed weak points leading
-- to the target, each with its suppression set and estimate, sorted by
-- suppression cost (ties to direct, left, right, around, then the weak points);
-- worked out at most once per 120 ticks per wave and target.
do
  local objective={id=1,name='assembling-machine-1',kind='assembling-machine',position={x=200,y=0},seen=0,purpose_rank=3}
  local a,b=gun(991,190,0),gun(992,150,0)
  reset({objective},{a,b})
  -- A breach far from the walk leads nowhere near the target.
  book.breaches={{position={x=130,y=20},tick=0,type='wall'},{position={x=100,y=200},tick=0,type='wall'}}
  local target={kind='sector',card=objective,goal={x=200,y=0}}
  local wave=wave_of(units(10,'small-biter',50,0),target)
  local list=order.corridors(s,wave,100)
  local kinds={}
  for i,c in ipairs(list) do
    kinds[#kinds+1]=c.kind
    assert(c.cost==c.estimate.time_under_fire,'the cost is not the time under fire')
    if i>1 then assert(list[i-1].estimate.damage_taken<=c.estimate.damage_taken,'the corridors are not sorted by what they cost') end
  end
  -- Nobody saw that the way round them is open: the breach keeps its rank before it.
  assert(table.concat(kinds,',')=='left,right,weak,direct','the corridors are '..table.concat(kinds,','))
  local direct,weak=list[4],list[3]
  assert(ids(list[1].set)=='991' and ids(list[2].set)=='991','the set of a way beside the line is not the one turret covering it')
  assert(#direct.set==2,'the direct set is not the two turrets covering it')
  assert(weak.weak_point.position.x==130 and weak.weak_point.radius==10
    and weak.staging.x<=130-12*math.cos(math.atan2(20,130)) and weak.staging==weak.path[2] and weak.path[3].x==130,
    'the weak point corridor does not pass the breach from a place before it')
  -- The plan stands while the seen turrets stay the same; a newly seen
  -- turret re-plans, at most once per 120 ticks; another target at once.
  assert(order.corridors(s,wave,500)==list,'the corridors were worked out again with the same seen turrets')
  book.defenses[#book.defenses+1]=gun(993,-300,-300)
  local again=order.corridors(s,wave,510)
  assert(again~=list and #again==4,'a newly seen turret did not re-plan')
  book.defenses[#book.defenses+1]=gun(994,-300,300)
  assert(order.corridors(s,wave,629)==again,'a second new turret re-planned within 120 ticks')
  local third=order.corridors(s,wave,630)
  assert(third~=again,'a second new turret did not re-plan after 120 ticks')
  wave.target={kind='sector',card=objective,goal={x=200,y=0}}
  assert(order.corridors(s,wave,631)~=third,'a new target kept the old corridors')
  -- A breach the wave saw closed is no way in, before its base knows.
  local function weak(tick)
    for _,c in ipairs(order.corridors(s,wave,tick)) do if c.kind=='weak' then return true end end
  end
  assert(weak(640),'no corridor through the breach')
  wave.notes={closed={['130,20']=635}}
  order.renew(s,wave)
  assert(not weak(641),'a corridor leads through a breach that the wave saw closed')
  book.breaches[1].tick,wave.planned=640,nil
  assert(weak(642),'a breach made anew is closed as before')
  wave.target={kind='trail'}
  assert(#order.corridors(s,wave,643)==0,'a target without a goal has corridors')
end
print('PASS the corridors are the approaches and weak points sorted by suppression cost, re-planned on a new turret at most once per 120 ticks')

-- Fix round 1, I1: an unkillable turret leaves no infinite number in the
-- plan: the corridors through it say killable=false, carry no cost and
-- come after the killable ones; nothing non-finite reaches storage, with
-- repair at or above the DPS or no DPS at all.
local function finite(value,path,seen)
  seen=seen or {}
  if type(value)=='number' then
    assert(value==value and value~=math.huge and value~=-math.huge,'a non-finite number at '..path)
  elseif type(value)=='table' and not seen[value] then
    seen[value]=true
    for k,v in pairs(value) do finite(v,path..'.'..tostring(k),seen) end
  end
end
do
  local objective={id=1,name='assembling-machine-1',kind='assembling-machine',position={x=200,y=0},seen=0,purpose_rank=3}
  local a,b=gun(991,190,0),{id=992,name='plain-turret',type='electric-turret',position={x=150,y=0},reach=18,seen=0}
  reset({objective},{a,b})
  -- The laser-like turret on the direct way out-repairs the wave.
  book.repair={['plain-turret']={rate=1000,tick=0}}
  local wave=wave_of(units(10,'small-biter',50,0),{kind='sector',card=objective,goal={x=200,y=0}})
  local list=order.corridors(s,wave,100)
  local kinds={}
  for i,c in ipairs(list) do kinds[i]=c.kind..(c.estimate.killable and '' or '!') end
  assert(table.concat(kinds,',')=='around,left,right,direct!','the unkillable corridor is not last: '..table.concat(kinds,','))
  assert(list[4].cost==nil and list[4].estimate.ttk[992]==nil,'an unkillable corridor has a cost')
  finite(wave.planned,'planned')
  -- No DPS at all: members without an attack.
  book.repair=nil
  local idle=wave_of(units(10,'odd-biter',50,0),{kind='sector',card=objective,goal={x=200,y=0}})
  list=order.corridors(s,idle,100)
  assert(#list==4 and not list[1].estimate.killable,'a wave without damage can kill a turret')
  finite(idle.planned,'planned')
end
print('PASS an unkillable turret leaves no infinite number in the plan')

-- Fix round 1, I2 and M7: every filed weak point within 24 tiles of the walk
-- that no seen turret covers is a corridor, the card's own first, then the
-- scout-filed gaps, then the breaches; one per section, at most 4.
do
  local objective={id=1,name='assembling-machine-1',kind='assembling-machine',position={x=200,y=0},seen=0,purpose_rank=3,
    weak_point={position={x=130,y=20}}}
  local a,b=gun(991,190,0),gun(992,150,0)
  reset({objective},{a,b})
  book.weak_points={{id='130,20',position={x=130,y=20},span=30,seen=0},
    {id='110,-15',position={x=110,y=-15},span=30,seen=0},
    {id='100,-200',position={x=100,y=-200},span=30,seen=0},
    {id='150,22',position={x=150,y=22},span=30,seen=0}}
  book.breaches={{position={x=130,y=20},tick=0,type='wall'},{position={x=60,y=10},tick=0,type='wall'},
    {position={x=70,y=10},tick=0,type='wall'},{position={x=80,y=10},tick=0,type='wall'}}
  local wave=wave_of(units(10,'small-biter',50,0),{kind='sector',card=objective,goal={x=200,y=0}})
  local sections={}
  for _,c in ipairs(order.corridors(s,wave,100)) do
    if c.kind=='weak' then
      assert(not sections[c.section],'two corridors through section '..c.section)
      sections[c.section]=true
    end
  end
  local found={}
  for key in pairs(sections) do found[#found+1]=key end
  table.sort(found)
  assert(table.concat(found,';')=='110,-15;130,20;60,10;70,10','the weak corridors are '..table.concat(found,';'))
end
print('PASS every uncovered filed weak point near the walk is a corridor, one per section, at most four')

-- A turret whose damage nobody can read (a robot it sends out, or a prior that misses part of the
-- damage) counts as two gun turrets while no rate was observed, and leaves the chance at
-- medium at best (0.40; before, it left none).
do
  local corridor={path={{x=-100,y=0},{x=-50,y=0},{x=0,y=0}}}
  for _,name in ipairs{'robot-turret','partial-turret'} do
    local t={id=995,name=name,type=prototypes.entity[name].type,position={x=0,y=0},reach=7.5,seen=0}
    reset(nil,{t})
    local wave=wave_of(units(10))
    local e=order.estimate(s,wave,corridor,{t},0)
    assert(e.prior_known==false and e.damage_taken==500 and near(e.win,.5) and e.band=='medium',name..' does not count as two gun turrets')
    e=order.estimate(s,wave_of(units(40)),corridor,{t},0)
    assert(e.win>=.3 and e.win<.6 and e.band=='medium',name..' with an unknown prior gave a high chance: '..e.win)
    book.fire={[name]={rate=50,tick=0}}
    e=order.estimate(s,wave,corridor,{t},0)
    assert(e.prior_known==true and near(e.win,.8),name..' with an observed rate was not estimated: '..e.win)
  end
end
print('PASS a damage nobody can read counts as two gun turrets and never gives a high chance')

-- Fix round 1, M2: coverage has trail's boundary: a target just inside the
-- reach by less than its slack is not covered.
do
  local at=math.sqrt(18*18-5e-7)
  local still={path={{x=at,y=0},{x=at,y=0},{x=at+60,y=0}}}
  assert(#order.suppression_set({gun(1,0,0,18)},still)==0,'a walk from the reach edge counted as covered')
  -- A walk without a length is the place itself, a leg without one none of its own.
  local turret_cover=require('field.turret_cover')
  local p,q={x=0,y=0},{x=100,y=0}
  for x,reached in pairs{[17]=true,[19]=false} do
    assert((#turret_cover.near_walk({gun(1,-x,0,18)},{p,p},0)==1)==reached and (#turret_cover.near_walk({gun(1,-x,0,18)},{p,p,q},0)==1)==reached,
      'a gun '..x..' tiles from where the walk stands')
  end
end
print('PASS coverage keeps the boundary of turret_cover.in_reach')

-- Ruling T19-priors: a laser turret's damage comes from the data-stage
-- prior table, known, times the strongest hostile force's turret and ammo
-- damage bonus. 10 small biters walk 7.5 tiles in its reach (60 ticks) and
-- kill it in 240 ticks: 5 s under its 20 laser every 40 ticks, 150
-- damage, 1 dead, win 0.9; with +50 % laser ammo damage and +1/3 turret
-- attack the bonus is 2, 300 damage, 3 dead, win 0.7.
do
  local corridor={path={{x=-100,y=0},{x=-50,y=0},{x=0,y=0}}}
  local t={id=996,name='laser-turret',type='electric-turret',position={x=0,y=0},reach=7.5,seen=0}
  reset(nil,{t})
  local wave=wave_of(units(10))
  local e=order.estimate(s,wave,corridor,{t},0)
  assert(e.prior_known==true and e.damage_taken==150 and near(e.win,.9),
    'the laser turret did not take its data-stage prior: '..tostring(e.damage_taken)..' '..tostring(e.win))
  bonuses.ammo.laser,bonuses.turret['laser-turret']=0.5,1/3
  -- A second hostile force without research: the strongest bonus counts.
  game.forces.rival={get_turret_attack_modifier=function() return 0 end,get_ammo_damage_modifier=function() return 0 end,
    get_gun_speed_modifier=function() return 0 end}
  e=order.estimate(s,wave,corridor,{t},0)
  assert(near(e.damage_taken,300) and near(e.win,.7),'the hostile bonus did not scale the prior: '..e.damage_taken)
  game.forces.rival=nil
  bonuses.ammo.laser,bonuses.turret['laser-turret']=nil,nil
end
print('PASS a laser turret takes its data-stage prior times the hostile damage bonus')

-- The engine scales an ammo turret's magazine the same way. A gun turret
-- deals 5 every 6 ticks: 250 damage in those 5 s, 2 of 10 dead; with +50 %
-- bullet damage and +25 % turret attack 468.75, 4 dead.
do
  local corridor={path={{x=-100,y=0},{x=-50,y=0},{x=0,y=0}}}
  local t=gun(996,0,0,7.5)
  reset(nil,{t})
  local wave=wave_of(units(10))
  local e=order.estimate(s,wave,corridor,{t},0)
  assert(e.damage_taken==250 and near(e.win,.8),'the gun turret deals '..e.damage_taken..' without research')
  bonuses.ammo.bullet,bonuses.turret['gun-turret']=0.5,0.25
  e=order.estimate(s,wave,corridor,{t},0)
  assert(e.prior_known and near(e.damage_taken,468.75) and near(e.win,.6),
    'the hostile bonus did not scale the magazine: '..e.damage_taken..' '..e.win)
  bonuses.ammo.bullet,bonuses.turret['gun-turret']=nil,nil
  -- Research on shooting speed shortens the pause (0.40): twice the shots, each as weak as before, so
  -- that a hide which takes 4 off a hit takes 4 off each.
  bonuses.speed.bullet=1
  e=order.estimate(s,wave,corridor,{t},0)
  assert(near(e.damage_taken,500),'the shooting speed does not count: '..e.damage_taken)
  local fire=require('campaign.turret_fire')
  local shot=fire.of(book,'gun-turret',gun_turret,0)
  assert(shot.per_second==100 and #shot.hits==1 and shot.hits[1].amount==5,'the speed makes the hits harder')
  -- A rate that was observed holds it already.
  book.fire={gun={rate=60,tick=0}}
  assert(fire.of(book,'gun-turret',gun_turret,0).per_second==60)
  book.fire,bonuses.speed.bullet=nil,nil
  -- Of two forces the one that gets the most out of both, not the best of each.
  bonuses.ammo.bullet=.5
  game.forces.rival={recipes=f.player.recipes,get_turret_attack_modifier=function() return 0 end,get_ammo_damage_modifier=function() return 0 end,
    get_gun_speed_modifier=function() return 1 end}
  shot=fire.of(book,'gun-turret',gun_turret,0)
  assert(shot.per_second==100 and shot.hits[1].amount==5,'the bonuses of two forces are mixed: '..shot.per_second)
  game.forces.rival,bonuses.ammo.bullet=nil,nil
end
print('PASS a gun turret takes its magazine times the hostile damage bonus and shooting speed')

-- T19 re-review N1: a turret with an unknown prior that never fires on the
-- corridor (its reach is far from the walk and the samples) leaves the
-- estimate known.
do
  local corridor={path={{x=-100,y=0},{x=-50,y=0},{x=0,y=0}}}
  local t=gun(997,0,0,7.5)
  local far={id=998,name='robot-turret',type='electric-turret',position={x=0,y=100},reach=7.5,seen=0}
  reset(nil,{t,far})
  local e=order.estimate(s,wave_of(units(10)),corridor,{t},0)
  assert(e.prior_known==true and near(e.win,.8),'an unknown turret that never fires capped the win chance')
end
print('PASS an unknown turret off the corridor leaves the estimate known')

-- T19 re-review: a member that cannot move (speed 0) leaves no infinite or
-- undefined number: a wave that cannot walk the corridor in reach cannot
-- win it; with no walk in reach the walk takes no time.
do
  local corridor={path={{x=-100,y=0},{x=-50,y=0},{x=0,y=0}}}
  local t=gun(999,0,0,7.5)
  reset(nil,{t})
  local members=units(10)
  members[1].prototype.speed=0
  local wave=wave_of(members)
  local e=order.estimate(s,wave,corridor,{t},0)
  finite(e,'estimate')
  assert(e.killable==false and e.win==0 and e.band=='low','a wave that cannot move won a corridor in reach')
  local outside={path={{x=-100,y=0},{x=-50,y=0},{x=-30,y=0}}}
  e=order.estimate(s,wave,outside,{},0)
  finite(e,'estimate')
  assert(e.killable and e.time_under_fire==0,'a walk outside every reach took time')
end
print('PASS a member that cannot move leaves no infinite number in the estimate')

-- A walk that stays in the back of a turret with an arc: within its circle, but no time under fire and no
-- damage, and every number is one.
do
  local corridor={path={{x=-100,y=5},{x=-50,y=5},{x=0,y=5}}}
  local t=gun(996,12,5,60)
  t.arc=require('compat.weapons').edges({turn_range=1/3},4)
  reset(nil,{t})
  local wave=wave_of(units(10))
  local set=order.suppression_set({t},corridor)
  local e=order.estimate(s,wave,corridor,set,0)
  finite(e,'estimate')
  assert(#set==0 and e.time_under_fire==0 and e.damage_taken==0 and e.win==1 and e.prior_known,'behind a turret the wave is under fire')
  t.arc=nil
  e=order.estimate(s,wave,corridor,order.suppression_set({t},corridor),0)
  finite(e,'estimate')
  assert(e.time_under_fire>0 and e.damage_taken>0,'its whole circle holds no fire')
end
print('PASS behind a turret an estimate is zeros, not undefined numbers')

-- Point 6, witness rule: the turrets a wave counts are its base book's,
-- less those its own notes saw destroyed, plus those only its notes hold;
-- a turret the book knows, even destroyed, never comes back from the
-- notes.
do
  local a,b,c=gun(1001,0,0),gun(1002,10,0),gun(1003,20,0)
  b.destroyed=5
  reset(nil,{a,b,c})
  local wave=wave_of(units(1))
  wave.notes={defenses={{id=1003,name='gun-turret',type='ammo-turret',position={x=20,y=0},reach=18,seen=0,destroyed=9},
    {id=1002,name='gun-turret',type='ammo-turret',position={x=10,y=0},reach=18,seen=20},
    gun(1004,30,0)}}
  assert(ids(order.seen(s,wave))=='1001,1004','the wave counts '..ids(order.seen(s,wave)))
  -- A turret whose spot a scout saw empty does not stand, unless the wave saw
  -- it standing after that.
  a.unconfirmed=30
  table.insert(wave.notes.defenses,gun(1001,0,0))
  wave.notes.defenses[4].seen=30
  assert(ids(order.seen(s,wave))=='1004','a turret a scout found gone stands: '..ids(order.seen(s,wave)))
  wave.notes.defenses[4].seen=31
  assert(ids(order.seen(s,wave))=='1004,1001','a turret the wave saw after a scout missed it does not stand')
  a.destroyed=32
  assert(ids(order.seen(s,wave))=='1004','a turret the base knows destroyed came back from the notes')
  -- Of a turret both know the newer sighting counts: it may tell of an arc the older one does not hold.
  local older,newer=gun(1005,40,0),gun(1005,40,0)
  reset(nil,{older})
  wave=wave_of(units(1))
  wave.notes={defenses={newer}}
  for _,row in ipairs{{5,6,newer},{6,5,older},{5,5,older}} do
    older.seen,newer.seen=row[1],row[2]
    local seen=order.seen(s,wave)
    assert(#seen==1 and seen[1]==row[3],'of a sighting from '..row[1]..' and the wave\'s own from '..row[2]..' the older counts')
  end
end
-- A gun that the newer sighting saw silent within 1,800 ticks fires at nobody, for the wave and for the choice of
-- its base alike; the plan changes when its time is over.
do
  local a,b=gun(1008,150,0),gun(1009,150,0)
  reset({panel(1,150,0)},{a})
  local targets=require('campaign.wave_targets')
  local wave=wave_of(units(1),{kind='sector',card=book.cards[1],goal={x=150,y=0}})
  local function equal_ids(want,what) assert(ids(order.seen(s,wave))==want,what..': '..ids(order.seen(s,wave))) end
  equal_ids('1008','a gun that fires')
  a.seen,a.silent=100,100
  game.tick=1900
  equal_ids('','a silent gun')
  assert(#targets.seen(s,base.id)==0 and targets.candidates(s,base.id,1900)[1].score==0,'a silent gun counts in the choice')
  assert(order.corridors(s,wave,1900)[1].estimate.damage_taken==0,'a silent gun does damage')
  game.tick=1901
  equal_ids('1008','a gun seen silent 1,801 ticks ago')
  assert(targets.candidates(s,base.id,1901)[1].score==1)
  assert(order.corridors(s,wave,2021)[1].estimate.damage_taken>0,'the plan does not count the gun again')
  -- What the wave saw last counts, either way.
  game.tick=200
  b.id,b.seen=1008,150
  wave.notes={defenses={b}}
  equal_ids('1008','a gun the wave saw fire since')
  a.silent,b.seen,b.silent=nil,160,160
  equal_ids('','a gun the wave saw silent since')
  a.seen=170
  equal_ids('1008','a gun the base saw loaded since')
  game.tick=0
end
print('PASS a gun seen silent lately is no danger to a wave')

-- Each with the reach the base or the wave felt its kind to have; a new one plans the ways anew.
do
  local a,b=gun(1006,0,0),gun(1007,40,0)
  reset({panel(1,0,0)},{a})
  local wave=wave_of(units(1),{kind='sector',card=book.cards[1],goal={x=0,y=0}})
  wave.notes={defenses={b}}
  book.reaches={['gun-turret']={factor=1.25,tick=0}}
  local seen=order.seen(s,wave)
  assert(seen[1].reach==22.5 and seen[2].reach==22.5 and a.reach==18 and b.reach==18,'the reach the base felt does not count')
  assert(require('campaign.wave_targets').seen(s,base.id)[1].reach==22.5)
  order.corridors(s,wave,100)
  local first=wave.planned
  -- Proven anew, it is no news.
  wave.notes.reaches={['gun-turret']={factor=1.25,tick=90}}
  order.corridors(s,wave,300)
  assert(wave.planned==first,'the same reach proven again changed the plan')
  wave.notes.reaches={['gun-turret']={factor=1.5,tick=0}}
  assert(order.seen(s,wave)[1].reach==27,'the reach the wave felt does not count')
  local old=wave.planned
  order.corridors(s,wave,300)
  assert(wave.planned~=old,'a longer reach changed no plan')
  book.reaches=nil
end
print('PASS a wave counts the book\'s turrets with what its own notes saw')

-- Guns in pairs every 16 tiles on x = 300, from one place to another but for a gap.
local function wall(from,to,gap)
  local list={}
  for y=from,to,16 do
    if not (gap and math.abs(y-gap)<48) then
      list[#list+1]=gun(5000+#list,300,y)
      list[#list+1]=gun(5000+#list,302,y)
    end
  end
  return list
end
local function ways(cards,defenses,goal,count)
  reset(cards,defenses)
  return function(weak)
    book.weak_points=weak
    local wave=wave_of(units(count or 40,'small-biter',-10,0),{kind='sector',card=cards[1],goal=goal})
    local by,kinds={},{}
    for i,c in ipairs(order.corridors(s,wave,100)) do by[c.kind],kinds[i]=c,c.kind end
    local options,chosen=order.options(s,wave,100,true)
    return by,table.concat(kinds,','),chosen,wave
  end
end

-- H2: the base knows a gap 200 tiles beside the straight way, and the card lies deep behind
-- it, clear of every turret. The wave stages before the gap and goes through it: the hole
-- its base filed goes before a way round that is under fire no less.
do
  local goal={x=400,y=-150}
  local card=panel(9,goal.x,goal.y)
  card.weak_point={id='300,-200',position={x=300,y=-200},seen=0}
  local plans=ways({card},wall(-408,200,-200),goal)
  local by,kinds,chosen=plans({{id='300,-200',position={x=300,y=-200},span=44,seen=0}})
  assert(by.weak and by.weak.path[2].x<=291 and by.weak.staging==by.weak.path[2] and by.weak.exposure==0 and #by.weak.set==0,
    'the way through the gap does not start before it: '..by.weak.path[2].x..' '..by.weak.exposure)
  assert(kinds:find('^weak') and not by.around and chosen.kind=='breach' and chosen.corridor==by.weak,'the gap is not taken: '..kinds..' '..chosen.kind)
  assert(by.direct.staging.x<272 and #by.direct.set>=2,'the direct way stages behind the line')
  -- Without the sighting of the gap the way round finds the open ground by itself.
  card.weak_point=nil
  by,kinds,chosen=plans()
  assert(not by.weak and by.around and by.around.exposure==0 and chosen.corridor==by.around,'the open ground is not found: '..kinds)
end
print('PASS a filed gap beside the way is gone through from a place before it')

-- 0.40: the laser artillery of Krastorio 2 (2.1.5) reaches 224 tiles, over the wave, its base and every
-- way. Nobody can keep out of that: the plan is the one without it, and no wave goes for it
-- first. The estimate counts its fire.
do
  local LASER='kr-laser-artillery-turret'
  prototypes.entity[LASER]={name=LASER,type='electric-turret',get_max_health=function() return 1000 end,
    attack_parameters={cooldown=120,damage_modifier=1,range=224,min_range=32,turn_range=1}}
  f.priors.data.turrets[LASER]={hits={{amount=1000,type='laser'},{amount=250,type='kr-explosion'}},cooldown=120,category='laser'}
  local goal={x=400,y=-150}
  local card=panel(9,goal.x,goal.y)
  card.weak_point={id='300,-200',position={x=300,y=-200},seen=0}
  local gaps={{id='300,-200',position={x=300,y=-200},span=44,seen=0}}
  local function planned(extra)
    local line=wall(-408,200,-200)
    line[#line+1]=extra
    local by,kinds,_,wave=ways({card},line,goal)(gaps)
    return by.weak,kinds,wave
  end
  local plain,kinds=planned()
  local laser={id=6000,name=LASER,type='electric-turret',position={x=200,y=0},reach=224,seen=0}
  local under,same,wave=planned(laser)
  assert(same==kinds,'the ways are '..same..' under fire everywhere, not '..kinds)
  assert(under.staging.x==plain.staging.x and under.staging.y==plain.staging.y and #under.set==#plain.set,'the wave stages elsewhere, or goes for the artillery first')
  assert(under.estimate.damage_taken>plain.estimate.damage_taken and under.estimate.time_under_fire>plain.estimate.time_under_fire
    and under.estimate.win<plain.estimate.win,'the estimate does not count its fire')
  assert(#require('campaign.wave_cards').turrets(s,wave)==#order.seen(s,wave)+1,'the wave forgot the artillery')
  -- Where it covers all targets, one that nothing else guards is still open.
  laser.position.x=100
  reset({panel(1,0,0),panel(2,-100,60)},{laser,gun(1,0,0)})
  local strike=order.peripheral(s,wave_of(units(20),{kind='sector',card=book.cards[1],goal={x=0,y=0}}),0)
  assert(strike.target.card.id==2 and #strike.corridor.set==0)
  -- With both chances low under its fire, the guarded one that comes first would do as well.
  local open=order.further(s,wave_of(units(20)),{{target={kind='further',card=book.cards[1],goal={x=0,y=0}}},
    {target={kind='further',card=book.cards[2],goal={x=-100,y=60}}}},0)
  assert(open.target.card.id==2,'no target is open under the artillery')
  -- Nor is there a way round a line, or a line that the base knows in part, because of it.
  book.defenses=wall(-408,200)
  local far=wave_of(units(20,'small-biter',-10,0),{kind='sector',card=card,goal={x=400,y=0}})
  local function round() return require('field.deadlines').length(order.way_round(s,far,0,2000).path) end
  local length=round()
  book.defenses[#book.defenses+1]=laser
  assert(round()==length,'the way round goes round the artillery as well')
  local orders=require('campaign.wave_orders')
  far.step,far.steps,far.notes=1,{{destination={x=-10,y=-150}}},{defenses={gun(7000,-10,-100)}}
  book.defenses={laser}
  assert(not orders.met(s,far),'a turret in the reach of the artillery belongs to its line')
  book.defenses[2]=gun(7001,-10,-130)
  assert(orders.met(s,far))
end
print('PASS a wave plans past a gun that nobody can keep out of, and counts its fire')

-- A weak point under fire does not hold back a way round that is not, where a scout saw that
-- way open: it filed the end of the line it leads round. Without that, with the end of
-- another line or one that looks the other way the weak point keeps its rank: a closed wall
-- without turrets may stand there, and the base holds no walls. So it is for the place the
-- wave stages at.
do
  local goal={x=400,y=0}
  local card=panel(9,goal.x,goal.y)
  card.weak_point={id='300,0',position={x=300,y=0},seen=0}
  local plans=ways({card},wall(-200,72),goal)
  local function filed(x,y,heading)
    book.line_ends=x and {{id=x..','..y,position={x=x,y=y},heading=heading,open=34,seen=0}}
    local by,kinds,chosen,wave=plans({{id='300,0',position={x=300,y=0},span=8,seen=0}})
    assert(by.weak and by.weak.exposure>0,kinds)
    local stages=orders.approach(s,wave,100).staging.y>72
    book.line_ends=nil
    return by.around~=nil,chosen.corridor.kind,chosen.corridor,stages
  end
  local open,kind,corridor,round=filed(302,72,90)
  assert(open and round and kind=='around' and corridor.exposure==0,'the wave goes into the line beside its open end: '..kind)
  for _,case in ipairs{{},{302,-200,270},{302,72,270},{302,72,180},{302,-60,90}} do
    open,kind,corridor,round=filed(case[1],case[2],case[3])
    assert(not open and not round and kind~='around','the wave leaves the hole it knows for a way nobody saw: '..kind)
  end
end
print('PASS a way round goes before a weak point under fire only where a scout saw it open')

-- A wave that stands at its goal as it plans, behind the line it walked through unknowing,
-- strikes: no approach leads it out again, nor does a gap behind it. One that stands there
-- under fire has a safer way neither. Before the line, or where an approach is safer, it
-- takes that.
do
  local goal={x=400,y=0}
  local card=panel(9,goal.x,goal.y)
  local function from(x,y,defenses,weak)
    reset({card},defenses)
    book.weak_points=weak
    local wave=wave_of(units(20,'small-biter',x,y),{kind='sector',card=card,goal=goal})
    local list=order.corridors(s,wave,100)
    local _,chosen=order.options(s,wave,100,true)
    return list,chosen,wave
  end
  for _,defenses in ipairs{wall(-200,72),wall(-600,600)} do
    local list,chosen=from(390,5,defenses)
    assert(#list==1 and list[1].kind=='direct' and list[1].staging.x==390 and #list[1].set==0 and chosen.kind=='direct',
      'the wave at its goal leaves it again: '..list[1].kind)
  end
  card.weak_point={id='300,-200',position={x=300,y=-200},seen=0}
  local gap={{id='300,-200',position={x=300,y=-200},span=44,seen=0}}
  local list=from(390,5,wall(-408,200,-200),gap)
  assert(#list==1 and list[1].kind=='direct','the wave at its goal leaves it for the gap behind it')
  assert(from(200,0,wall(-408,200,-200),gap)[1].kind=='weak','the wave before the line does not take the gap')
  card.weak_point=nil
  local guarded=wall(-200,72)
  guarded[#guarded+1]=gun(77,400,5)
  list=from(390,5,guarded)
  assert(#list==1 and #list[1].set==1 and list[1].set[1].id==77,'the wave at its goal goes out for another way in')
  list=from(200,0,wall(-200,72))
  assert(list[1].kind=='around','the wave before the line has no way round')
  -- Nearer to the goal than any staging point, but with guns before it.
  list=from(278,0,wall(-200,72))
  assert(list[1].kind=='around','the wave close before the line walks into it')
end
print('PASS a wave that stands at its goal does not walk out again')

-- Of two ways under as little fire the group takes the one on which no member comes into a
-- reach, and the direct one when they are alike.
do
  local goal={x=200,y=0}
  local by,kinds,chosen=ways({panel(1,200,0)},{gun(1,100,22)},goal)()
  assert(by.direct.cost==0 and by.around and by.around.cost==0 and chosen.corridor==by.around,'the group walks past the reach: '..kinds)
  by,kinds,chosen=ways({panel(1,200,0)},{gun(1,100,60)},goal)()
  assert(kinds=='direct' and chosen.corridor==by.direct,'a free straight way has others beside it: '..kinds)
end
print('PASS a group keeps its edge out of reach where it can')

-- The goal in front of the line, under its guns: no way round helps, and none is kept that
-- is as exposed.
do
  local by,kinds=ways({panel(1,300,0)},{gun(1,300,0)},{x=300,y=0})()
  assert(kinds=='direct' and #by.direct.set==1,'the ways are '..kinds)
end
print('PASS a way round no less exposed than the direct one is none')

-- A plan reads what the wave knows once, also where it weighs a strike at another target.
do
  reset({panel(1,150,0),panel(2,-100,200)},{gun(1,150,0),gun(2,150,5),gun(3,150,-5),gun(4,150,10)})
  local wave=wave_of(units(2),{kind='sector',card=book.cards[1],goal={x=150,y=0}})
  local views,view=0,order.view
  order.view=function(...) views=views+1 return view(...) end
  local _,chosen=order.options(s,wave,0)
  assert(chosen.kind=='peripheral' and views==1,'the plan of a wave reads what it knows '..views..' times, its default '..chosen.kind)
  order.view=view
end
print('PASS the options of a plan share one reading')
