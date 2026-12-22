-- The wave layer files its sent waves in the support report's log (update 0.33, topic G): the
-- target and why, the approach, the staging point, the way and how the wave ended.
package.path='mod/?.lua;'..package.path
local f=dofile('qa/lua/front_fixture.lua')()
settings={global={}}
data={extend=function(_,rows) for _,row in ipairs(rows) do settings.global[row.name]={value=row.default_value} end end}
dofile('mod/settings.lua')
storage.enemy_director={enabled=true,recruitment='free-units',surface_scope='nauvis',initialized_tick=0}
helpers.recv_udp,helpers.send_udp=function() end,function() end
storage.fed_host_options={}
defines.behavior_result={fail=1,success=2,deleted=3}
defines.group_state={gathering=0,moving=1,attacking_distraction=2,attacking_target=3,finished=4}
defines.compound_command={return_last=2}
f.enemy.name,f.player.name='enemy','player'
f.enemy.get_evolution_factor=function() return 0 end
f.map.peaceful_mode=false
f.map.get_pollution=function() return 0 end
table_size=function(t) local n=0 for _ in pairs(t) do n=n+1 end return n end
script.register_on_object_destroyed=function(object) return object.unique_id end
prototypes.mod_data={}

local function damage(amount,kind)
  return {{type='direct',action_delivery={{type='instant',target_effects={{type='damage',damage={amount=amount,type=kind}}}}}}}
end
prototypes.item={['firearm-magazine']={ammo_category={name='bullet'},
  get_ammo_type=function() return {action=damage(5,'physical'),range_modifier=1} end}}
prototypes.get_item_filtered=function() return prototypes.item end
local function turret_prototype(name,health)
  prototypes.entity[name]={name=name,type='ammo-turret',get_max_health=function() return health end,
    attack_parameters={cooldown=6,damage_modifier=1,ammo_categories={'bullet'},range=18,min_range=0,turn_range=1}}
end
turret_prototype('gun-turret',480)
turret_prototype('light-turret',240)
local live={}
f.placed=function() return live end

local waves=require('campaign.waves')
local wave_registry=require('campaign.wave_registry')
local wave_steps=require('campaign.wave_steps')
local log=require('campaign.wave_log')
local engagements=require('field.engagements')
local bases=require('field.bases')
local contacts=require('field.contact_map')
local s=engagements.state()

local home=f.entity('unit-spawner','biter-spawner',0,0,f.enemy)
s.nests[1]={id=home.unit_number,nest=home}
s.index[home.unit_number]=1
bases.migrate(s)
local base=bases.of(s,home)

local function equal(v,w,label) assert(v==w,(label or '')..': expected '..tostring(w)..' got '..tostring(v)) end

local next_group=900
local function vanilla(x,y,count)
  next_group=next_group+1
  local g=f.group{unique_id=next_group,valid=true,is_unit_group=true,is_script_driven=false,force=f.enemy,surface=f.map,
    position={x=x,y=y},command={type=defines.command.attack_area},state=defines.group_state.moving,members={},log={}}
  g.set_command=function(c) assert(g.valid,'a command for an invalid group') g.command=c g.log[#g.log+1]=c end
  g.destroy=function()
    for _,u in ipairs(g.members) do u.commandable.parent_group=nil end
    g.valid,g.members=false,{}
  end
  g.add_member=function(u)
    local old=u.commandable.parent_group
    if old then
      for i,e in ipairs(old.members) do if e==u then table.remove(old.members,i) break end end
    end
    u.commandable.parent_group=g
    g.members[#g.members+1]=u
  end
  for i=1,count do
    local u=f.entity('unit','small-biter',x,y,f.enemy)
    u.health,u.commandable=300,{parent_group=g}
    u.prototype.speed=.25
    u.prototype.attack_parameters={cooldown=30,range=1,damage_modifier=1,ammo_type={action=damage(60,'physical')}}
    g.members[i]=u
  end
  return g
end
local function move(g,p)
  g.position={x=p.x,y=p.y}
  for _,u in ipairs(g.members) do u.position={x=p.x,y=p.y} end
end
local function arrive(g,tick)
  move(g,g.command.destination)
  g.command=nil
  game.tick=tick
  waves.on_command_completed{unit_number=g.unique_id,result=defines.behavior_result.success,tick=tick}
end
local function card(id,x,y,rank,name)
  return {id=id,name=name or 'assembling-machine-1',kind='assembling-machine',position={x=x,y=y},seen=0,purpose_rank=rank}
end
local function turret(id,name,x,y)
  live[id]={unit_number=id,name=name,type='ammo-turret',valid=true,position={x=x,y=y},
    health=prototypes.entity[name].get_max_health(),prototype=prototypes.entity[name]}
  return {id=id,name=name,type='ammo-turret',position={x=x,y=y},reach=18,seen=0}
end
local link=storage.fed_link
local function reset()
  wave_steps.dissolve_all('disabled')
  f.awaited()
  storage.fed_wave_log,storage.fed_trail_log,storage.fed_cycle=nil,nil,nil
  storage.fed_questions,storage.fed_breaches,storage.fed_decision_counts=nil,nil,nil
  link.pending,link.closed,link.median_ms={},nil,nil
  link.roles={operation='off',tactic='ready'}
  settings.global['fed-difficulty'].value='medium'
  live={}
end
-- An outpost: a light turret and two guns cover the objective at 200,0; a second card, north
-- behind as many turrets, is the base's other candidate, worth less.
local function outpost()
  base.book.cards={card(50,200,0,3),card(60,0,-200,1)}
  base.book.defenses={turret(30,'light-turret',190,-12),turret(20,'gun-turret',215,8),turret(10,'gun-turret',188,10)}
  for i=1,3 do table.insert(base.book.defenses,turret(90+i,'gun-turret',-20+10*i,-190)) end
  base.book.deaths,base.book.breaches={},nil
  -- A filed gap at 220,60 leads to the objective.
  base.book.cards[1].weak_point={id='220,60',position={x=220,y=60},seen=0}
  base.book.weak_points={{id='220,60',position={x=220,y=60},span=30,seen=0}}
end

-- A wave that goes on its default plan is logged as it leaves its staging point.
reset()
outpost()
local g=vanilla(5,0,12)
local wave=f.sets_out(waves,g,0)
equal(#log.rows().waves,0,'a wave that has not left is logged')
-- The report shows what the wave weighed: nothing is worked out for it.
local targets=require('campaign.wave_targets')
local candidates,calls=targets.candidates,0
targets.candidates=function(...)
  calls=calls+1
  return candidates(...)
end
arrive(g,300)
equal(calls,0,'candidates worked out as the wave leaves on its default')
equal(wave.weighed,nil,'the logged wave keeps its candidates')
assert(wave.phase=='dispatched' and wave.plan=='suppress','the wave did not go on its default: '..wave.phase..' '..tostring(wave.plan))
local rows=log.rows().waves
equal(#rows,1,'rows')
local row=rows[1]
equal(row.id,wave.id,'id')
equal(row.base,wave.base,'base')
equal(row.tick,300,'tick')
equal(row.slots,12,'slots')
equal(row.units['small-biter'],12,'units')
equal(row.target.kind,'sector','target kind')
equal(row.target.sector,contacts.sector{x=200,y=0},'the target is the outpost')
equal(row.target.goal.x,200,'goal')
equal(row.target.card_kind,'assembling-machine','card kind')
equal(row.target.purpose_rank,3,'purpose rank')
assert(#row.candidates==2,'the base held two candidates, the log has '..#row.candidates)
local chosen
for _,c in ipairs(row.candidates) do if c.chosen then chosen=c end end
equal(chosen and chosen.sector,row.target.sector,'the candidate the wave took is marked')
assert(#row.corridors>=1,'no corridor was weighed')
equal(row.plan.option,'suppress','plan option')
equal(row.plan.corridor,wave.corridor.kind,'plan corridor')
equal(row.plan.staging.x,math.floor(wave.staging.x+.5),'the staging point')
equal(row.plan.staging.y,math.floor(wave.staging.y+.5),'the staging point')
assert(#row.plan.way>=2,'no way in the plan')
equal(row.plan.way[#row.plan.way].x,200,'the way ends at the goal')
equal(row.plan.set['light-turret'],1,'the suppression set')
equal(row.plan.set['gun-turret'],2,'the suppression set')
equal(row.outcome,nil,'the wave has not ended')
-- It ends as the cycle says: here at the end of its way.
wave_steps.dissolve(wave,'home_unreachable')
row=log.rows().waves[1]
equal(row.outcome.what,'done','outcome')
equal(row.outcome.tick,game.tick,'outcome tick')
equal(row.outcome.slots_left,12,'slots left')
print('PASS a wave is logged as it leaves, with its target, candidates, corridors and plan, and again as it ends')

-- A target without a staging point gives way to the next of the same list.
reset()
base.book.cards,base.book.defenses,base.book.weak_points={card(70,0,-300,5),card(71,200,0,3)},{},nil
local collides,find=f.map.entity_prototype_collides,f.map.find_non_colliding_position
f.map.entity_prototype_collides=function(_,p) return p.y<-150 end
f.map.find_non_colliding_position=function(_,p) if p.y>=-150 then return {x=p.x,y=p.y} end end
calls=0
g=vanilla(5,0,12)
wave=f.sets_out(waves,g,600)
equal(wave.target.card.id,71,'the target with a staging point')
equal(calls,1,'candidates worked out for one choice of a target')
f.map.entity_prototype_collides,f.map.find_non_colliding_position=collides,find
-- Its card left the book: the log shows what it chose from then.
base.book.cards={card(72,0,200,3)}
arrive(g,900)
equal(wave.target.card.id,72,'the wave did not turn')
arrive(g,1200)
row=log.rows().waves[1]
equal(#row.candidates,1,'the candidates of a wave that turned')
equal(row.candidates[1].chosen,true,'the candidate a turned wave took is marked')
targets.candidates=candidates
print('PASS a choice of a target works out the candidates once, and the log shows the last choice')

-- A wave dissolved under one slot ends as destroyed.
reset()
outpost()
g=vanilla(5,0,12)
wave=f.sets_out(waves,g,1000)
arrive(g,1300)
wave_steps.dissolve(wave,'small')
equal(log.rows().waves[1].outcome.what,'destroyed','a wave dissolved under one slot')
print('PASS a destroyed wave is logged as destroyed')

-- A wave too large for one group is logged whole, with the corridors it weighed, and its
-- second half has no row of its own.
reset()
outpost()
g=vanilla(5,0,160)
wave=f.sets_out(waves,g,3000)
arrive(g,3300)
equal(table_size(wave_registry.state().records),2,'the wave did not split')
rows=log.rows().waves
equal(#rows,1,'the halves of a wave have two rows')
equal(rows[1].id,wave.id,'the row is the wave the Director sent')
equal(rows[1].slots,160,'the row counts the wave before it split')
equal(rows[1].units['small-biter'],160,'the row counts the units before the wave split')
assert(rows[1].corridors and rows[1].plan and rows[1].plan.corridor,'the split cleared what the row says of the plan')
print('PASS a split wave is logged whole, once')

-- A wave with no target in its base's book marches the pollution trail (a thin haze gives it
-- something to follow): its row has the trail for a target and no candidates.
reset()
base.book.cards,base.book.defenses,base.book.weak_points={},{},nil
f.map.get_pollution=function() return 1 end
g=vanilla(5,0,12)
wave=f.sets_out(waves,g,4000)
f.map.get_pollution=function() return 0 end
assert(wave.march,'the wave did not march: '..tostring(wave.phase))
rows=log.rows().waves
equal(#rows,1,'a march was not logged')
equal(rows[1].target.kind,'trail','the target of a march')
equal(rows[1].candidates,nil,'a wave without targets has candidates')
print('PASS a wave that marches a trail is logged when its first leg goes')

-- A wave whose base is gone attacks its target where it stands: a row with no plan.
reset()
outpost()
g=vanilla(5,0,12)
wave=f.sets_out(waves,g,5000)
local gone=s.bases[wave.base]
s.bases[wave.base]=nil
arrive(g,5300)
s.bases[wave.base]=gone
assert(wave.phase=='dispatched' and not wave.corridor,'the wave without a base did not attack: '..wave.phase)
rows=log.rows().waves
equal(#rows,1,'an attack was not logged')
equal(rows[1].target.kind,'sector','the target of an attack')
equal(rows[1].plan,nil,'an attack has a plan')
print('PASS a wave that attacks without a base is logged')

-- A wave that was never sent leaves no row, whatever happens to it.
reset()
outpost()
g=vanilla(5,0,12)
wave=f.sets_out(waves,g,2000)
wave_steps.dissolve(wave,'disabled')
equal(#log.rows().waves,0,'a wave that never left was logged')
print('PASS a wave that never left is not logged')
