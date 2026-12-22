-- A factory that lives from four mines far away, each as strong as the player
-- had time for: iron in the east behind a ring with lasers, copper in the north
-- with a train and half a wall, coal in the west with two lone guns, stone in the
-- south with none. Between them long belts, a track and lines of poles, with a
-- guard post here and there.
local blocks=require('kit.blocks')
local lines=require('kit.lines')
local rail=require('kit.rail')
local grid=require('kit.grid')
local new_land=require('kit.land')
local gear=require('kit.gear').chemical

local function guns(s,list)
  for _,p in ipairs(list) do lines.near(s,p[1],p[2]+s.random(-1,1),p[3]+s.random(-1,1)) end
end

-- Two guns behind a hook of wall on one side of a line.
local function post(s,i,j,quarters)
  local p=s.at(i,j,quarters)
  lines.wall(p,{{-4,3},{-4,-3},{4,-3},{4,3}})
  p.put('gun-turret',-2,-1)
  p.put('gun-turret',1,-1)
end

local function iron(s,land)
  lines.wall(s,{{112,-28},{147,-28},{147,-2},{112,-2}},{closed=true})
  blocks.mine(s.at(139,-14,2),gear,land,'iron-ore',3,2500)
  s.put('roboport',114,-9)
  s.put('storage-chest',118,-9,{role='stock'})
  s.put('radar',122,-7)
  guns(s,{{'gun-turret',115,-25},{'gun-turret',129,-25},{'gun-turret',142,-24},{'gun-turret',142,-6},{'gun-turret',129,-6},{'gun-turret',142,-15},
    {'laser-turret',136,-24},{'laser-turret',136,-7}})
end

local function copper(s,land)
  blocks.mine(s.at(18,-150,2),gear,land,'copper-ore',3,2500)
  -- Past the wagons; what they do not take waits on the belt.
  lines.belt(s,gear.belt,{{-4,-151},{-7,-151},{-7,-139}})
  for j=-151,-139 do
    if j%7~=0 then s.put(gear.quick,-8,j,{direction='east'}) end
  end
  lines.wall(s,{{-18,-140},{-18,-166},{s.random(4,14),-166}})
  guns(s,{{'gun-turret',-15,-160},{'gun-turret',2,-162},{'gun-turret',22,-158},{'gun-turret',14,-142}})
end

local function main_place(s,land,trains)
  rail.shuttle(s,trains,-9,-160,-4,{'Copper','Factory'})
  -- The track goes through a gate.
  lines.wall(s,{{-47,-43},{45,-43},{45,38},{-47,38}},{closed=true,gates={{-10,-43,-9,-43},{20,38,23,38}}})
  -- Out of the wagons, down to the copper.
  for j=-25,-13 do
    if j%7~=0 then s.put(gear.quick,-8,j,{direction='west'}) end
  end
  lines.belt(s,gear.belt,{{-7,-25},{-7,-12},{-5,-12},{-5,3},{-7,3},{-7,5}})
  blocks.smelter(s.at(-8,7,2),gear,5)
  lines.belt(s,gear.belt,{{117,-15},{32,-15}},'south')
  blocks.smelter(s.at(31,-13,2),gear,5)
  -- Coal: to the boilers, the copper and the iron.
  lines.belt(s,gear.belt,{{-127,14},{-40,14}})
  s.put('fast-splitter',-39,13,{direction='east'})
  lines.belt(s,gear.belt,{{-38,13},{-38,-9},{-41,-9},{-41,-13},{-39,-13}})
  lines.belt(s,gear.belt,{{-38,14},{-15,14}})
  s.put('fast-splitter',-14,14,{direction='east'})
  lines.belt(s,gear.belt,{{-13,14},{-7,14},{-7,7}})
  lines.belt(s,gear.belt,{{-13,15},{-2,15},{-2,-4},{32,-4},{32,-13}})
  blocks.steam(s.at(-38,-16),gear,3)
  blocks.pump(s.at(-38,-14,2),0,0)
  -- Plates and what is made of them.
  lines.belt(s,gear.belt,{{18,-14},{2,-14},{2,17}})
  lines.belt(s,gear.belt,{{-21,6},{-23,6},{-23,22},{2,22},{2,19}})
  lines.belt(s,gear.belt,{{2,18},{40,18}})
  blocks.depot(s.at(41,18),gear,1)
  blocks.science(s.at(4,18),gear)
  blocks.row(s.at(4,19,2,true),gear,{{recipe='firearm-magazine',feed=true,out='chest'},{recipe='iron-gear-wheel',feed=true,out='chest'},
    {recipe='copper-cable',feed=true,pass='>'},{recipe='electronic-circuit',feed=true,out='chest'}})
  lines.belt(s,gear.belt,{{-16,118},{-16,33}})
  blocks.depot(s.at(-16,33,3),gear,1)
  s.put('roboport',22,0)
  s.put('storage-chest',26,1,{role='stock'})
  s.put('roboport',-34,24)
  s.put('storage-chest',-30,25,{role='stock'})
  s.put('radar',34,4)
end

local function draw(s)
  local land,trains=new_land(),{}
  land.lake(s,{x=-37,y=-34,rx=8,ry=5},1)
  main_place(s,land,trains)
  iron(s,land)
  copper(s,land)
  blocks.mine(s.at(-141,14),gear,land,'coal',2,2500)
  guns(s,{{'gun-turret',-146,4},{'gun-turret',-132,24}})
  blocks.mine(s.at(-16,126,3),gear,land,'stone',1,2500)
  -- Posts on the ways, somewhere on each.
  post(s,s.random(66,90),-21,0)
  post(s,-15,s.random(-110,-80),3)
  post(s,s.random(-100,-76),20,2)
  for _,way in ipairs{{{46,-11},{111,-11}},{{-5,-45},{-5,-137}},{{-48,10},{-126,10}},{{-20,39},{-20,117}}} do
    lines.poles(s,'big-electric-pole',way,28)
  end
  guns(s,{{'gun-turret',-42,-39},{'gun-turret',-24,-39},{'gun-turret',-14,-39},{'gun-turret',4,-39},{'gun-turret',22,-39},{'gun-turret',40,-38},
    {'gun-turret',40,-22},{'gun-turret',40,-8},{'gun-turret',40,8},{'gun-turret',40,33},{'gun-turret',14,34},{'gun-turret',-4,34},{'gun-turret',-26,34},
    {'gun-turret',-43,33},{'gun-turret',-43,20},{'gun-turret',-43,2},{'gun-turret',-44,-20},
    {'laser-turret',14,-36},{'laser-turret',37,-28},{'laser-turret',37,26},{'laser-turret',-40,28}})
  grid(s,gear.pole)
  return {places={
      {name='main',x=0,y=0,outline={{-47,-43},{46,-43},{46,39},{-47,39}},kinds={north='rail',east='single',south='gate',west='single'}},
      {name='iron',x=130,y=-15,outline={{-18,-13},{18,-13},{18,14},{-18,14}},kinds={north='ring',east='ring',south='ring',west='ring'}},
      {name='copper',x=3,y=-150,outline={{-21,-16},{21,-16},{21,14},{-21,14}},line=4,kinds={north='half',east='open',south='open',west='single'}},
      {name='coal',x=-134,y=14,outline={{-9,-5},{9,-5},{9,6},{-9,6}},line=0,kinds={north='open',east='open',south='open',west='open'}},
      {name='stone',x=-16,y=122,outline={{-5,-5},{6,-5},{6,5},{-5,5}},line=0,kinds={north='open',east='open',south='open',west='open'}}},
    nests={
      {x=s.random(110,150),y=-130,spawners=4,worms=4,worm='medium-worm-turret'},
      {x=s.random(110,150),y=120,spawners=5,worms=4,worm='medium-worm-turret'},
      {x=-130,y=s.random(100,150),spawners=5,worms=4,worm='medium-worm-turret'},
      {x=-130,y=s.random(-140,-100),spawners=5,worms=4,worm='medium-worm-turret'},
      {x=s.random(-30,30),y=-230,spawners=4,worms=4,worm='medium-worm-turret'}},
    trains=trains,water=land.water,ore=land.ore,cliffs=land.cliffs,trees=land.trees}
end

return {
  evolution=.7,
  research={packs={'automation-science-pack','logistic-science-pack','military-science-pack'},
    known={'laser','laser-turret','construction-robotics'},next={'fluid-wagon','cliff-explosives','landfill'}},
  smoke={amount=130,chunks=10},
  nature={water=.3},
  player=require('kit.hands').chemical,
  draw=draw
}
