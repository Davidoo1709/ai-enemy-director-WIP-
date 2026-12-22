-- The way of a wave through the turrets it must kill (update 0.34): it takes them from where it
-- turns on them, the one it has killed first, then on from there; the walks between them count
-- as time under fire; and of two ways it takes the one that costs it less.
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
prototypes.mod_data={}

local function damage(amount,kind)
  return {{type='direct',action_delivery={{type='instant',target_effects={{type='damage',damage={amount=amount,type=kind}}}}}}}
end
prototypes.item={['firearm-magazine']={ammo_category={name='bullet'},
  get_ammo_type=function() return {action=damage(5,'physical'),range_modifier=1} end}}
prototypes.get_item_filtered=function() return prototypes.item end
for name,health in pairs{['gun-turret']=400,['tough-turret']=4000} do
  prototypes.entity[name]={name=name,type='ammo-turret',get_max_health=function() return health end,
    attack_parameters={cooldown=6,damage_modifier=1,ammo_categories={'bullet'},range=18,min_range=0,turn_range=1}}
end
-- A turret whose fire nobody knows: a beam without a prior.
prototypes.entity['odd-turret']={name='odd-turret',type='electric-turret',get_max_health=function() return 400 end,
  attack_parameters={cooldown=60,damage_modifier=1,range=18,ammo_type={action={{type='direct',action_delivery={{type='beam',beam='x'}}}}}}}

require('campaign.waves')
local order=require('campaign.target_order')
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

local function near(a,b) return math.abs(a-b)<1e-6 end
local function gun(id,x,y,name) return {id=id,name=name or 'gun-turret',type='ammo-turret',position={x=x,y=y},reach=18,seen=0} end
local function panel(id,x,y)
  return {id=id,name='solar-panel',kind='solar-panel',position={x=x,y=y},seen=0,purpose_rank=5,guns=1}
end
-- Medium biters: a group walks 0.12 tiles a tick.
local PACE=.12
local function wave_at(x,y,count,goal,speed)
  local members,tracked={},{}
  for i=1,count do
    local u=f.entity('unit','medium-biter',x,y,f.enemy)
    u.health,u.prototype.speed=75,speed or 2*PACE
    u.prototype.attack_parameters={cooldown=35,damage_modifier=1,range=1,ammo_type={action=damage(15,'physical')}}
    u.prototype.resistances={physical={decrease=4,percent=.1}}
    members[i],tracked[u.unit_number]=u,true
  end
  return {id=900,base=base.id,group={valid=true,members=members,position={x=x,y=y},surface=f.map},members=tracked,slots=count,
    staging={x=x,y=y},target={kind='sector',card=goal,goal=goal and {x=goal.position.x,y=goal.position.y}}}
end
local function first(list,n) return table.concat(list,',',1,math.min(n or #list,#list)) end

-- A closed line at x=150 with guns 12 tiles apart, and two guns inside beside the target,
-- which cover more than those of the line: the line is opened first.
do
  local guns,goal={},panel(1,200,0)
  for i=0,40 do guns[#guns+1]=gun(100+i,150,-240+12*i) end
  guns[#guns+1],guns[#guns+2]=gun(50,185,4),gun(51,195,-10)
  book.cards,book.defenses={goal,panel(2,195,5),panel(3,186,0)},guns
  local wave=wave_at(60,0,40,goal)
  local options,chosen=order.options(s,wave,0,true)
  assert(options[1].kind=='suppress' and options[1].corridor.kind=='direct','the case needs the attack straight on the line')
  assert(first(options[1].estimate.focus)=='120,119,121,50,51','the wave runs past the front row: '..first(options[1].estimate.focus))
  local steps,list=orders.take(wave,options[1]),{}
  for _,step in ipairs(steps) do list[#list+1]=step.target_id end
  assert(first(list)=='120,119,121,50,51','the steps do not follow the focus: '..first(list))
  assert(chosen,'no plan')
end
print('PASS a wave opens the front row before it goes at the guns behind it')

local straight={path={{x=0,y=0},{x=110,y=0},{x=200,y=0}}}
local function estimate(set,corridor,count,speed)
  book.cards,book.defenses={},set
  return order.estimate(s,wave_at(110,0,count or 40,nil,speed),corridor or straight,set,0)
end
-- Walk and time to kill together, on from each turret; a tough one that is nearer waits while
-- a weak one a little farther falls sooner, and goes before one far away.
do
  local e=estimate{gun(1,150,0,'tough-turret'),gun(2,150,8),gun(3,150,-140)}
  assert(first(e.focus)=='2,1,3','the order is '..first(e.focus))
  -- Two alike: the lower unit number, in whatever order the book holds them.
  assert(first(estimate{gun(2,150,8),gun(1,150,-8)}.focus)=='1,2' and first(estimate{gun(1,150,-8),gun(2,150,8)}.focus)=='1,2',
    'a tie does not go to the lower unit number')
  -- What it cannot kill comes last, though it stands nearest.
  book.repair={['ammo-emplacement']={rate=1e6,tick=0}}
  e=estimate{gun(1,130,0,'tough-turret'),gun(2,150,8),gun(3,150,-8)}
  book.repair=nil
  assert(not e.killable and first(e.focus)=='2,3,1','a turret that repair keeps up is not the last: '..first(e.focus))
  -- A group that cannot move wins against no turret.
  e=estimate({gun(1,150,0)},nil,40,0)
  assert(not e.killable and e.win==0 and first(e.focus)=='1','a group that cannot move walks to a turret')
  -- Nor one that covers the place of the target alone.
  assert(not estimate({gun(1,200,24)},nil,40,0).killable,'a group that cannot move walks to a turret beside the target')
end
print('PASS the focus goes on from turret to turret by walk and time to kill, those it cannot kill last')

-- The walks between the turrets count, as far as they lead off the way to the goal.
do
  local beside=estimate{gun(1,150,0),gun(2,150,0)}
  local along=estimate{gun(1,150,0),gun(2,160,0)}
  local apart=estimate{gun(1,150,-10),gun(2,150,10)}
  local kill=beside.ttk[1]+beside.ttk[2]
  assert(near(beside.time_under_fire,kill+36/PACE),'two at one place: '..beside.time_under_fire)
  assert(near(along.time_under_fire,kill+46/PACE),'a turret on the way costs a walk of its own: '..along.time_under_fire)
  local off=math.sqrt(40^2+10^2)+20+math.sqrt(50^2+10^2)-90
  local inside=2*math.sqrt(18^2-10^2)
  assert(near(apart.time_under_fire,kill+(inside+off)/PACE),'the walk from one to the other does not count: '..apart.time_under_fire)
  assert(apart.win<=beside.win and apart.damage_taken>beside.damage_taken,'the walk between them costs nothing')
end
print('PASS the walks between the turrets of a set count as time under fire')

-- On a way round the wave turns on the set at the last corner before it is fired on, and once
-- its staging point lies behind it, where it stands.
do
  local round={kind='around',staging={x=100,y=-100},
    path={{x=0,y=0},{x=100,y=-100},{x=300,y=-100},{x=300,y=0},{x=200,y=0}}}
  local set={gun(1,250,-12),gun(2,215,12)}
  assert(order.last_corner(round.path,set)==4,'the corner is '..order.last_corner(round.path,set))
  assert(first(estimate(set,round).focus)=='1,2')
  assert(order.last_corner(round.path,{})==4 and order.last_corner(straight.path,set)==2)
  local corridor={kind='direct',staging={x=110,y=0},path=straight.path}
  book.cards,book.defenses={},{gun(1,150,0),gun(2,190,0)}
  local wave=wave_at(200,0,40,panel(1,200,0))
  assert(first(order.refresh(s,wave,corridor,0).estimate.focus)=='1,2')
  local fresh=order.refresh(s,wave,corridor,0,nil,{x=200,y=0})
  assert(first(fresh.estimate.focus)=='2,1','the wave goes back to where it began')
  assert(order.refresh(s,wave,fresh,0).from==nil,'an old place stays')
end
-- The re-plan of a wave on its attack.
do
  local goal=panel(1,200,0)
  book.cards,book.defenses={goal},{gun(1,150,0),gun(2,190,0)}
  local wave=wave_at(110,0,40,goal)
  local plan=order.refresh(s,wave,{kind='direct',staging={x=110,y=0},path=straight.path,near={}},0)
  local steps=orders.take(wave,{kind='suppress',corridor=plan})
  assert(steps[2].target_id==1)
  wave.staging={x=60,y=0}
  local function again(position,step,joined)
    wave.steps,wave.step={step,steps[3],steps[4]},1
    wave.group.position=position
    book.defenses={gun(1,150,0),gun(2,190,0),joined}
    wave.corridor=plan
    local list={}
    for _,row in ipairs(orders.replan(s,wave,step,0)) do list[#list+1]=row.target_id end
    return first(list)
  end
  -- Every turret stands, and no way leads round them.
  local route=require('field.route')
  local gone,find=orders.gone,route.find
  orders.gone,route.find=function() return false end,function() end
  local list=again({x=186,y=0},steps[2],gun(3,196,8))
  assert(list=='2,3,1','the wave turns back to the front: '..list)
  -- One still on its way to the staging point starts from there.
  list=again({x=60,y=-60},steps[1],gun(3,150,-16))
  assert(list=='1,3,2','a wave that has not staged yet: '..list)
  orders.gone,route.find=gone,find
end
-- At the end of a march it goes at the first of those its members saw.
do
  book.defenses={}
  local wave=wave_at(200,0,40)
  wave.notes={defenses={gun(1,150,0),gun(2,190,0)}}
  assert(order.weakest(s,wave,0).id==2,'the march ends at a turret farther away')
end
print('PASS the focus starts where the wave turns on the set')

-- Of two ways the cheaper one goes first: six guns on a short stretch take less time than one
-- gun on a longer one, but more of the wave.
do
  local function row(win,damage,time,known,lost,killable)
    return {near={},cost=time,estimate={killable=killable~=false,win=win,damage_taken=damage,time_under_fire=time,
      prior_known=known~=false,trapped=lost or 0}}
  end
  local function before(a,b)
    assert(order.ahead(a,b)==true and order.ahead(b,a)==false,'the dearer way goes first')
  end
  before(row(1,276,900),row(1,1053,500))
  before(row(.9,1053,900),row(.8,276,500))
  before(row(0,900,900),row(0,10,10,true,40))
  before(row(0,900,900),row(0,10,10,false))
  before(row(0,20,10,false),row(0,10,20,false))
  before(row(0,900,900),row(0,nil,nil,true,0,false))
  assert(order.ahead(row(1,5,5),row(1,5,5))==nil)
  -- A plan kept in a save of 0.33 has no count of the slots lost in traps.
  local old=row(1,5,5)
  old.estimate.trapped=nil
  assert(order.ahead(old,row(1,5,5))==nil,'a plan of an old save cannot be compared')
  -- An unknown turret beside the way leaves the chance at 0.
  local e=estimate{gun(1,150,0,'odd-turret')}
  assert(not e.prior_known and e.win==0 and e.trapped==0)
end
print('PASS a wave takes the way that costs it less, not the one with less time under fire')
