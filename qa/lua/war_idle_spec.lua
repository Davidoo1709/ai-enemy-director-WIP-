-- Who stands still under a loaded turret on the war map (qa/scenarios/war-map/idle.lua), without an engine.
package.path='qa/scenarios/war-map/?.lua;'..package.path
defines={inventory={turret_ammo=1}}
local idle=require('idle')

local function gun(x,rounds)
  return {type='ammo-turret',position={x=x,y=0},prototype={attack_parameters={range=18}},
    get_inventory=function() return {is_empty=function() return rounds==0 end} end}
end
local units={}
local function unit(id,x,y) units[#units+1]={unit_number=id,position={x=x,y=y}} return units[#units] end
local turrets={gun(0,10),gun(4,10),gun(100,0)}
local surface={find_entities_filtered=function(q)
  if q.force=='player' then return turrets end
  local found={}
  for _,u in ipairs(units) do
    if (u.position.x-q.position.x)^2+(u.position.y-q.position.y)^2<=q.radius^2 then found[#found+1]=u end
  end
  return found
end}

local state,tick=idle.new(),0
local function seconds(n)
  for _=1,n do
    tick=tick+60
    idle.sample(state,surface,tick)
  end
  return state.seconds
end

local one=unit(1,10,0)
assert(seconds(1)==0,'a unit just seen stands still')
assert(seconds(3)==3,'two turrets count a unit twice, or not at all')
one.position={x=12,y=0}
assert(seconds(1)==3,'a unit that walks stands still')
idle.fights(state,one,tick+60)
assert(seconds(3)==3,'a unit that fights is idle')
assert(seconds(1)==4,'three seconds after its last blow a unit does not fight')
one.position={x=100,y=5}
assert(seconds(3)==4,'an empty turret counts')
units={}

-- Nine are no pack, ten are one. It counts once, also when it loses and gains some, and after more than five seconds.
for i=1,9 do unit(i,i,3) end
seconds(9)
assert(state.packs==0,'nine units are a pack')
unit(10,5,5)
seconds(6)
assert(state.packs==0,'the tenth stands for five seconds only')
seconds(1)
assert(state.packs==1 and state.longest==15,'ten units that stand are no pack: '..state.packs..' '..state.longest)
table.remove(units,1)
unit(11,5,7)
seconds(9)
assert(state.packs==1,'one pack counts twice')
-- A second one far from it.
for i=21,30 do unit(i,i-34,-12) end
seconds(7)
assert(state.packs==2,'two packs count as one')
local result=idle.result(state)
assert(result.packs==2 and result.seconds==state.seconds and not result.seen,'the record keeps the units')
print('PASS units that stand still under a loaded turret are counted, and packs of ten once')
