-- A wave whose walk takes far longer than the straight way (round a lake, through a wood)
-- still gets to its target, and its base goes on attacking: the whole cycle of one base that
-- knows one sector, with groups that come nearer at a share of their planned pace.
package.path='mod/?.lua;'..package.path
local f=dofile('qa/lua/front_fixture.lua')()
settings={global={},startup={['fed-role-units']={value='off'}}}
data={extend=function(_,rows) for _,row in ipairs(rows) do settings.global[row.name]={value=row.default_value} end end}
dofile('mod/settings.lua')
storage.enemy_director={enabled=true,recruitment='free-units',surface_scope='nauvis',initialized_tick=0}
storage.fed_host_options={}
defines.behavior_result={fail=1,success=2,deleted=3}
defines.group_state={gathering=0,moving=1,attacking_distraction=2,attacking_target=3,finished=4}
defines.compound_command={return_last=2}
table_size=function(t) local n=0 for _ in pairs(t) do n=n+1 end return n end
script.register_on_object_destroyed=function(object) return object.unique_id end
f.enemy.name,f.player.name,f.enemy.index='enemy','player',2
f.enemy.get_evolution_factor=function() return .3 end
f.map.peaceful_mode=false
f.map.get_pollution=function() return 0 end
prototypes.mod_data={['fed-turret-priors']=f.priors,['fed-roles']={data={units={['small-biter']={role='biter',tier=1,slots=1,price=1,evolution=0},
  ['fed-scout-biter-1']={role='scout',tier=1,chassis='biter',slots=1,price=1,evolution=0}}}}}
prototypes.entity['small-biter'].speed=.2
prototypes.entity['fed-scout-biter-1']={collision_mask={layers={player=true}}}
package.loaded['campaign.brood_technology']={allowed=function() return {} end,kept=function() return {} end}
storage.fed_link.roles.operation='off'
storage.fed_compatibility=require('compat.rules').describe({})
f.map.create_entity=function(q)
  local u=f.entity('unit',q.name,q.position.x,q.position.y,q.force)
  u.ai_settings={join_attacks=true,allow_try_return_to_spawner=true}
  u.commandable={set_command=function(c) u.commandable.command=c end}
  return u
end

local waves=require('campaign.waves')
local registry=require('campaign.wave_registry')
local cycle=require('campaign.wave_cycle')
local brood=require('campaign.brood')
local budget=require('campaign.wave_budget')
local map_rules=require('campaign.map_rules')
local ordered=require('field.ordered')
local bases=require('field.bases')
local s=require('field.engagements').state()
local home=f.entity('unit-spawner','biter-spawner',0,0,f.enemy)
home.prototype.result_units={{unit='small-biter',spawn_points={{evolution_factor=0,weight=1}}}}
home.prototype.spawn_cooldown={min=360,max=150}
s.nests[1],s.index[home.unit_number]={id=home.unit_number,nest=home},1
bases.migrate(s)
local base=bases.of(s,home)
budget.scout_nursery=function() return home end

local function complete(g,tick)
  g.command=nil
  waves.on_command_completed{unit_number=g.unique_id,result=defines.behavior_result.success,tick=tick}
end
-- The group goes on for 15 ticks: small biters come 0.1 tiles nearer a tick at the full pace,
-- and a walk ends 8 tiles before its destination. True when it ended an attack on an area.
local function go_on(g,pace,tick)
  local c=g.command
  if c.type==defines.command.compound then c=c.commands[#c.commands] end
  if not c.destination then
    if c.type==defines.command.stop and tick-g.since>=c.ticks_to_wait then complete(g,tick) end
    return false
  end
  local dx,dy=c.destination.x-g.position.x,c.destination.y-g.position.y
  local d,step=math.sqrt(dx*dx+dy*dy),1.5*pace(g)
  if d<=8+step then
    complete(g,tick)
    return c.type==defines.command.attack_area
  end
  g.position={x=g.position.x+dx*step/d,y=g.position.y+dy*step/d}
  for _,u in ipairs(g.members) do u.position=g.position end
  return false
end
-- The number of waves that struck the building at x in 90,000 ticks.
local function strikes(difficulty,x,pace)
  storage.fed_waves,storage.fed_cycle,storage.fed_brood=nil,nil,nil
  settings.global['fed-difficulty'].value=difficulty
  map_rules.accept_change('fed-difficulty')
  storage.fed_director=budget.new(0,budget.rules(map_rules.get()))
  storage.fed_director.grace_until,storage.fed_director.maturity=0,100
  local card={id=60,name='lab',kind='lab',position={x=x,y=0},seen=0,purpose_rank=1}
  base.book.cards,base.book.unreachable={card},nil
  local struck={}
  for tick=15,90000,15 do
    game.tick,card.seen=tick,tick
    storage.fed_director.credits,storage.fed_director.income_tick=200,tick
    local rules=budget.rules(map_rules.get())
    rules.model_missions=true
    if tick%60==0 then
      brood.update(tick,rules,home)
      cycle.update(s,tick,budget.wave_rules(storage.fed_director,rules,tick))
      waves.decide(tick,rules)
    end
    local records=registry.state().records
    for _,id in ipairs(ordered.keys(records)) do
      local g=records[id].group
      if g.valid and g.command then
        if g.given~=g.command then g.given,g.since=g.command,tick end
        if go_on(g,pace,tick) then struck[id]=true end
      end
    end
    waves.poll(tick,rules)
  end
  return table_size(struck)
end

-- One leg to the staging point, and two. At 0.8, the pace of whole trips, as at 0.55.
for _,case in ipairs{{'nightmare',290},{'nightmare',580},{'hard',290},{'hard',580}} do
  local difficulty,x=table.unpack(case)
  for _,share in ipairs{.8,.55} do
    local n=strikes(difficulty,x,function() return share end)
    assert(n>=3,difficulty..', '..x..' tiles, pace '..share..': '..n..' waves struck in 90,000 ticks')
  end
end
print('PASS a base goes on attacking over a long detour')

-- Where the way ends for good halfway, no wave strikes, and none walks for ever.
do
  local n=strikes('nightmare',290,function(g) return g.position.x<120 and 1 or 0 end)
  assert(n==0,'a wave struck past the end of the way')
  local oldest=0
  for _,wave in pairs(registry.state().records) do oldest=math.max(oldest,game.tick-wave.adopted) end
  assert(oldest<18000,'a wave that got nowhere is '..oldest..' ticks old')
  assert(base.book.unreachable,'the base did not hear that the way ends')
end
print('PASS a walk that gets nowhere ends, and its base hears of it')
