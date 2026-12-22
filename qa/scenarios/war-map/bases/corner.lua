-- A corner like the one of an operator's own base: a double wall whose outer
-- line ends in the open while the inner one goes on, three uneven gun turrets
-- behind it, drills right at the wall, and the way into the factory past them.
-- The rest of the ring is one row of wall with few guns, a gate and, on every
-- other map, an open road.
local blocks=require('kit.blocks')
local lines=require('kit.lines')
local grid=require('kit.grid')
local new_land=require('kit.land')

local gear={belt='transport-belt',inserter='inserter',quick='fast-inserter',long='long-handed-inserter',
  pole='medium-electric-pole',reach=3.5,furnace='stone-furnace',machine='assembling-machine-1',chest='iron-chest'}

-- The inner line, from its north-western corner clockwise.
local RING={{-48,-56},{23,-56},{23,-32},{50,-32},{50,4},{35,4},{35,44},{-48,44}}

local function walls(s)
  -- The second line was begun in the north and is not finished: it ends beside
  -- the inner one, sooner or later.
  local from,to=s.random(-20,12),s.random(-14,-2)
  lines.wall(s,{{from,-58},{25,-58},{25,-34},{52,-34},{52,to}})
  local gate=s.random(-20,20)
  local road=s.random(-30,10)
  lines.wall(s,RING,{closed=true,gates={{-48,gate,-48,gate+3}},gaps=s.random(2)==2 and {{road,44,road+4,44}} or nil})
  return gate
end

local function guns(s,gate)
  -- The three of the corner.
  s.put('gun-turret',44,-30)
  s.put('gun-turret',47,-10)
  s.put('gun-turret',44,0)
  for _,p in ipairs{{18,-52},{19,-40},{2,-52},{-10,-52},{-24,-52},{-44,-50},{-44,-36},{-44,-24},{-44,gate-4},{-44,gate+6},
      {-44,30},{-44,40},{-22,40},{-8,40},{8,40},{20,40},{31,40},{31,24},{31,8}} do
    lines.near(s,'gun-turret',p[1]+s.random(-1,1),p[2]+s.random(-1,1))
  end
end

local function mines(s,land)
  -- Iron: drills along the rim of the patch, their belt in the corner.
  land.patch(s,'iron-ore',{x=33,y=-15,rx=16,ry=15},3000)
  for _,i in ipairs{29,32,36,40} do s.put('electric-mining-drill',i,-29,{direction='south'}) end
  for _,j in ipairs{-27,-24,-20,-17} do s.put('electric-mining-drill',45,j,{direction='west'}) end
  lines.belt(s,gear.belt,{{44,-15},{44,-26},{20,-26},{20,-21}})
  blocks.mine(s.at(32,13,2),gear,land,'copper-ore',2,3000)
  lines.belt(s,gear.belt,{{17,12},{11,12},{11,17}})
  blocks.mine(s.at(-19,34),gear,land,'coal',2,3000)
  blocks.mine(s.at(-42,-43),gear,land,'iron-ore',2,3000)
end

-- The steel of the north: a mine of its own, a column for the iron and one for the steel.
local function steel(s)
  s.put('splitter',12,-6,{direction='north'})
  lines.belt(s,gear.belt,{{12,-7},{12,-9},{2,-9},{2,-30},{-1,-30}})
  s.put('splitter',-2,-31,{direction='west'})
  lines.belt(s,gear.belt,{{-3,-30},{-24,-30},{-24,-37}})
  lines.belt(s,gear.belt,{{-3,-31},{-4,-31},{-4,-37}})
  lines.belt(s,gear.belt,{{-28,-43},{-24,-43},{-24,-39}})
  lines.belt(s,gear.belt,{{-24,-38},{-23,-38}})
  blocks.smelter(s.at(-22,-38),gear,6)
  lines.belt(s,gear.belt,{{-8,-38},{-7,-38},{-7,-41},{-4,-41},{-4,-39}})
  lines.belt(s,gear.belt,{{-4,-38},{-3,-38}})
  blocks.smelter(s.at(-2,-38),gear,6)
  blocks.depot(s.at(12,-38),gear,1)
end

local function draw(s)
  local land=new_land()
  land.lake(s,{x=-40,y=36,rx=6,ry=5},1)
  local gate=walls(s)
  mines(s,land)
  -- Coal: to the boilers, the copper and the iron.
  s.put('splitter',-5,34,{direction='east'})
  lines.belt(s,gear.belt,{{-4,34},{13,34},{13,29}})
  lines.belt(s,gear.belt,{{-4,35},{-4,39},{-21,39},{-21,30}})
  s.put('splitter',12,28,{direction='north'})
  lines.belt(s,gear.belt,{{12,27},{12,25},{11,25},{11,19}})
  lines.belt(s,gear.belt,{{13,27},{13,-5}})
  lines.belt(s,gear.belt,{{13,-7},{13,-10},{20,-10},{20,-19}})
  steel(s)
  lines.belt(s,gear.belt,{{20,-20},{19,-20}})
  blocks.smelter(s.at(19,-19,2),gear,6)
  lines.belt(s,gear.belt,{{11,18},{10,18}})
  blocks.smelter(s.at(10,19,2),gear,6)
  blocks.steam(s.at(-40,26),gear,3,'west')
  blocks.pump(s,-41,27)
  -- Plates: iron from the north and copper from the south, a lane for each.
  lines.belt(s,gear.belt,{{4,-20},{-2,-20},{-2,-1}})
  lines.belt(s,gear.belt,{{-5,18},{-7,18},{-7,10},{-2,10},{-2,1}})
  lines.belt(s,gear.belt,{{-2,0},{-40,0}})
  blocks.row(s.at(-3,1,2),gear,{{recipe='copper-cable',feed=true,pass='>'},{recipe='electronic-circuit',feed=true,pass='>'},
    {recipe='inserter',feed=true,pass='<',out='belt'},{recipe='iron-gear-wheel',feed=true,pass='>'},
    {recipe='transport-belt',feed=true,pass='>'},{recipe='logistic-science-pack',pass='>'},{lab=3,pass='<'},
    {recipe='automation-science-pack',feed=true,pass='<'},{recipe='iron-gear-wheel',feed=true}},{3,6})
  blocks.row(s.at(-30,0),gear,{{recipe='copper-cable',feed=true,out='chest'},{recipe='firearm-magazine',feed=true,out='chest'},
    {recipe='copper-cable',feed=true,pass='>'},{recipe='electronic-circuit',feed=true,out='chest'}})
  blocks.depot(s.at(-40,1,2),gear,2)
  s.put('radar',-14,-26)
  grid(s,gear.pole)
  guns(s,gate)
  return {places={{name='main',x=0,y=0,outline={{-48,-56},{24,-56},{24,-32},{51,-32},{51,5},{36,5},{36,45},{-48,45}},
      kinds={north='double',east='double',south='single',west='gate'}}},
    nests={
      {x=128,y=-92,turn=s.random(0,359),spawners=3,worms=3,worm='small-worm-turret'},
      {x=164+s.random(0,16),y=20+s.random(-20,20),turn=s.random(0,359),spawners=4,worms=4,worm='medium-worm-turret'},
      {x=s.random(-40,40),y=-172,turn=s.random(0,359),spawners=4,worms=4,worm='medium-worm-turret'},
      {x=-156,y=s.random(20,100),turn=s.random(0,359),spawners=3,worms=3,worm='small-worm-turret'}},
    water=land.water,ore=land.ore,cliffs=land.cliffs,trees=land.trees}
end

return {
  evolution=.45,
  research={packs={'automation-science-pack','logistic-science-pack'},known={},
    next={'automated-rail-transportation','fluid-wagon','cliff-explosives'}},
  smoke={amount=80,chunks=8},
  nature={water=.5},
  player={magazine='piercing-rounds-magazine',rounds=20,refill=1800,reaction=5400,added=2,most=8},
  draw=draw
}
