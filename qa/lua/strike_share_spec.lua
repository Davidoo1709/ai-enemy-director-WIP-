-- The waves of a strike with a large factory (campaign.strike_plan) go by one target, one staging point and one plan: the
-- first wave works each of them out, however many come after it. Any other wave works out its own.
package.path='mod/?.lua;'..package.path
local f=dofile('qa/lua/front_fixture.lua')()
f.map.is_chunk_generated=function() return true end
f.map.find_non_colliding_position=function(_,p) return {x=p.x,y=p.y} end
table_size=function(t) local n=0 for _ in pairs(t) do n=n+1 end return n end
local strike_plan=require('campaign.strike_plan')
local targets=require('campaign.wave_targets')
local order=require('campaign.target_order')
local orders=require('campaign.wave_orders')
local staging=require('campaign.wave_staging')
local meeting=require('campaign.wave_meeting')
local steps=require('campaign.wave_steps')
local dispatch=require('campaign.wave_dispatch')
local bases=require('field.bases')
storage.fed_combat={bases={},nests={},index={}}
local counts={weigh=0,approach=0,options=0,peripheral=0}
local own={kind='sector',card={id=9},sector='own',goal={x=500,y=0}}
targets.weigh=function() counts.weigh=counts.weigh+1 return {own} end
orders.approach=function() counts.approach=counts.approach+1 return {x=100,y=0} end
orders.walk=function(_,to) return {{type='go_to',destination=to}} end
order.seen=function() return {} end
staging.apart=function(_,c) return c end
meeting.fellow=function() end
steps.advance=function() end
bases.get=function() return {book={}} end
require('campaign.wave_cards').known=function() return {} end
require('campaign.wave_roster').largest=function() return 'small-biter' end
require('field.breach').open_near=function() end
require('field.traps').entered=function() return {} end

local shared={kind='sector',card={id=7},sector='shared',goal={x=0,y=0}}
strike_plan.open(3,shared,5000,0)
local function wave(id,blow)
  return {id=id,base=id,blow=blow,members={},slots=10,group={position={x=300,y=id},valid=true,members={}}}
end
local function start(w)
  dispatch.start(w,100,{difficulty='nightmare'})
  return w.staging and w.staging.x..','..w.staging.y
end
local list,places={},{}
for i=1,4 do
  list[i]=wave(i,{id=3,shared=true,ends=5000})
  places[i]=start(list[i])
  assert(list[i].target==shared,'wave '..i..' has a target of its own')
end
assert(counts.weigh==0 and counts.approach==1,'four waves weighed their targets '..counts.weigh..' times and looked for a way '..counts.approach..' times')
assert(table.concat(places,' ')=='100,0 100,20 100,-20 100,40','they wait at '..table.concat(places,' '))
-- One that has to leave its place for another looks for it itself.
local moved=wave(5,{id=3,shared=true,ends=5000})
moved.target=shared
start(moved)
assert(counts.approach==1)
local lone=wave(6)
assert(start(lone)=='100,0' and lone.target==own and counts.weigh==1 and counts.approach==2,'a wave without a strike shares something')
print('PASS a strike has one target and one way')

-- One that would lose looks for another target beside its way, but not one of a strike.
do
  order.bind{coming=function() return false end,slots_of=function() return 1 end}
  local corridors,peripheral=order.corridors,order.peripheral
  order.corridors=function() return {{kind='direct',set={},estimate={band='low',win=0,time_under_fire=0,destroyed_value=0}}},{} end
  order.peripheral=function() counts.peripheral=counts.peripheral+1 end
  order.options({},list[1],100)
  assert(counts.peripheral==0,'a wave of a strike looked for a target of its own')
  order.options({},lone,100)
  assert(counts.peripheral==1)
  order.corridors,order.peripheral=corridors,peripheral
end
print('PASS a wave of a strike stays with it')

-- The plan. One that waits to merge is no plan for the others, and one for another target is not theirs.
do
  local corridor={path={{x=300,y=0},{x=100,y=0},{x=0,y=0}},staging={x=100,y=0},set={}}
  local kind='merge'
  order.options=function() counts.options=counts.options+1 return {},{kind=kind,corridor=corridor,steps={}} end
  orders.plan_default({},list[1],200)
  kind='suppress'
  for i=1,4 do
    assert(orders.plan_default({},list[i],200))
    assert(list[i].plan=='suppress' and list[i].corridor==corridor,'wave '..i..' has the plan '..tostring(list[i].plan))
  end
  assert(counts.options==2,'the strike was planned '..counts.options..' times')
  list[4].target=own
  orders.plan_default({},list[4],200)
  orders.plan_default({},lone,200)
  assert(counts.options==4,'a wave took the plan for another target')
end
print('PASS a strike has one plan')
