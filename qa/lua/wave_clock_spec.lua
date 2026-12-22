-- The clock of a wave's order: an order given in the middle of another one has its own
-- time, the time of a walk has no step, and a walk to a staging point that never ends is
-- no arrival there.
package.path='mod/?.lua;'..package.path
local f=dofile('qa/lua/front_fixture.lua')()
settings={global={},startup={}}
data={extend=function(_,rows) for _,row in ipairs(rows) do settings.global[row.name]={value=row.default_value} end end}
dofile('mod/settings.lua')
settings.global['fed-difficulty'].value='nightmare'
storage.enemy_director={enabled=true,recruitment='free-units',surface_scope='nauvis',initialized_tick=0}
storage.fed_host_options={}
defines.behavior_result={fail=1,success=2,deleted=3}
defines.group_state={gathering=0,moving=1,attacking_distraction=2,attacking_target=3,finished=4}
defines.compound_command={return_last=2}
table_size=function(t) local n=0 for _ in pairs(t) do n=n+1 end return n end
script.register_on_object_destroyed=function(object) return object.unique_id end
f.enemy.get_evolution_factor=function() return 0 end
f.map.peaceful_mode=false
f.map.get_pollution=function() return 0 end
prototypes.mod_data={['fed-roles']={data={units={['small-biter']={role='biter',tier=1,slots=1,price=1,evolution=0}}}}}
storage.fed_link.roles.operation='off'

local waves=require('campaign.waves')
local wave_registry=require('campaign.wave_registry')
local wave_steps=require('campaign.wave_steps')
local decisions=require('campaign.wave_decisions')
local orders=require('campaign.wave_orders')
local bases=require('field.bases')
local s=require('field.engagements').state()
local home=f.entity('unit-spawner','biter-spawner',0,0,f.enemy)
s.nests[1],s.index[home.unit_number]={id=home.unit_number,nest=home},1
bases.migrate(s)
local base=bases.of(s,home)
-- Two waves meet, whatever would call them on.
decisions.at_staging=function(_,wave) orders.hold(wave,{}) return {staged=true,hold=true} end
decisions.hold=function() return true end

-- A small biter walks 0.1 tiles a tick in its group.
local PACE=.1
local function at(x) return {x=x,y=0} end
local function walk(x) return {type='go_to',destination=at(x),radius=8,distraction='by_damage'} end
local function wave_at(x,units)
  local g=f.map.create_unit_group{position=at(x),force=f.enemy}
  g.state=defines.group_state.moving
  for _=1,units do
    local u=f.entity('unit','small-biter',x,0,f.enemy)
    u.commandable,u.ai_settings={},{join_attacks=true}
    g.add_member(u)
  end
  return wave_registry.register(g,base.id,0)
end
local function orders_to(wave,x,tick)
  game.tick=tick
  wave.steps,wave.step={walk(x)},1
  wave_steps.advance(wave,tick)
end
-- Polls until the condition holds. The tick of the last poll.
local function poll(from,to,over)
  for tick=from,to,15 do
    game.tick=tick
    waves.poll(tick,{difficulty='nightmare'})
    if over() then return tick end
  end
end
local function equal(got,want,what)
  assert(got==want,what..': '..tostring(got)..' instead of '..tostring(want))
end

-- An order given 2,400 ticks after the last completion, as a breach call does, has 3,600
-- ticks of its own. A wave that gets none counts from its order as before.
for _,case in ipairs{{order=0,stale=3600},{order=2400,stale=6000},{order=3585,stale=7185}} do
  storage.fed_waves=nil
  local wave=wave_at(0,3)
  wave.phase='breach'
  orders_to(wave,60,0)
  if case.order>0 then
    assert(not poll(15,case.order,function() return wave.stale>0 end),'the first order went stale')
    orders_to(wave,100,case.order)
  end
  equal(poll(case.order+15,9000,function() return wave.stale>0 end),case.stale,'the tick at which an order of tick '..case.order..' is stale')
end
print('PASS an order given in mid-walk has its own clock')

-- A new order does not put off the 18,000 ticks without a completion.
do
  storage.fed_waves=nil
  local wave=wave_at(0,3)
  wave.phase='breach'
  orders_to(wave,60,0)
  local over
  for tick=15,20000,15 do
    game.tick=tick
    if tick%1200==0 then orders_to(wave,60+tick/1200,tick) end
    waves.poll(tick,{difficulty='nightmare'})
    if wave.stale_tick then over=tick break end
  end
  equal(over,18000,'the end of a wave that gets one order after another')
end
print('PASS the ceiling without a completion stands')

-- The time of a walk grows with its length: no way gets less than 40 % and 600 ticks more
-- than it needs at the group's pace, and none less than 3,600.
for _,row in ipairs{{100,3600},{214,3600},{220,3680},{295,4730},{300,4800},{301,4814}} do
  storage.fed_waves=nil
  local wave=wave_at(0,3)
  orders_to(wave,row[1],0)
  equal(wave.patience,row[2],'the time of a walk of '..row[1]..' tiles')
end
print('PASS the time of a walk has no step')

-- One wave holds at the staging point, another walks there from 295 tiles away.
local function meeting()
  storage.fed_waves=nil
  base.book.unreachable=nil
  local target={kind='sector',sector='9,0',goal=at(300),card={id=60,name='lab',kind='lab',position=at(300),seen=0,purpose_rank=1}}
  base.book.cards={target.card}
  local holds,comes=wave_at(295,3),wave_at(0,2)
  for _,wave in ipairs{holds,comes} do
    wave.target,wave.staging,wave.hold_from,wave.hold_deadline=target,at(295),0,90000
  end
  holds.phase,holds.aim='holding',target
  holds.steps,holds.step={{type='stop',ticks=600,distraction='by_damage'}},1
  wave_steps.advance(holds,0)
  comes.phase,comes.arrival='staging','staging'
  orders_to(comes,295,0)
  return holds,comes
end

-- At the pace that was measured over whole trips (0.12 of 0.15) the walk takes 3,688 ticks.
-- The wave is on its way until then.
do
  local holds,comes=meeting()
  local gone=poll(15,3675,function()
    comes.group.position=at(PACE*.8*game.tick)
    holds.completed=game.tick
    return comes.phase~='staging'
  end)
  equal(gone,nil,'the tick at which a wave that walks was taken from its way')
end
print('PASS a wave at the pace of a whole trip reaches its staging point in time')

-- One that is stuck on its way ends its walk like one whose order failed: it joins nobody
-- from afar, its sector is out of reach, and it walks home.
do
  local holds,comes=meeting()
  comes.group.position=at(40)
  local gone=poll(15,6000,function()
    holds.completed=game.tick
    return comes.phase~='staging'
  end)
  equal(gone,4740,'the end of a walk that gets nowhere')
  equal(comes.phase,'home','the wave that got nowhere')
  equal(holds.slots,3,'the slots of the wave that holds 255 tiles away')
  assert(comes.notes.unreachable and comes.notes.unreachable['9,0'],'the sector of a walk that got nowhere is not out of reach')
end
print('PASS a walk that runs out of time is no arrival')

-- One that stands within 16 tiles of the point has arrived, also when its group finished
-- without a word: the two waves are one.
for _,finished in ipairs{false,true} do
  local holds,comes=meeting()
  comes.group.position=at(280)
  if finished then comes.group.state,comes.group.command=defines.group_state.finished,nil end
  poll(15,4740,function()
    holds.completed=game.tick
    return comes.phase~='staging'
  end)
  equal(comes.phase,'merged','the wave that stands at the point')
  equal(holds.slots,5,'the slots of the two waves')
  assert(not (comes.notes and comes.notes.unreachable),'the sector of a wave that arrived is out of reach')
end
print('PASS a wave that stands at its staging point has arrived')

-- One that was moved to another staging point decides where it stands, as after a failed order.
do
  local _,comes=meeting()
  comes.group.position,comes.restaged=at(40),1
  poll(15,4740,function() return comes.phase~='staging' end)
  equal(comes.phase,'holding','the wave that was moved and got nowhere')
  equal(comes.staging.x,40,'where it takes its decision')
end
print('PASS a wave that does not reach the point it was moved to decides where it stands')
