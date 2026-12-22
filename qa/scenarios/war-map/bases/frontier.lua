-- A middling base whose defence is half built: a wall in the west and north that
-- ends in the open, a piece of wall in the east that ends at both its ends, none
-- at all in the south, guns where the player happened to need them, and an iron
-- mine of its own beyond the line with a long belt home.
local blocks=require('kit.blocks')
local lines=require('kit.lines')
local grid=require('kit.grid')
local new_land=require('kit.land')
local gear=require('kit.gear').green

local function walls(s)
  lines.wall(s,{{-34+s.random(-8,20),38},{-52,38},{-52,-38},{6+s.random(-14,6),-38}})
  lines.wall(s,{{51,-20+s.random(-6,6)},{51,10+s.random(-4,12)}},{rows=2})
end

-- Those of the line, and two at the mine. One or two are missing: they fell and
-- were never put up again.
local GUNS={{-47,-30},{-47,-8},{-47,-4},{-47,20},{-34,-33},{-14,-33},{-2,-33},{8,-36},{45,-26},{46,-12},{46,-9},{46,4},
  {46,16},{40,32},{24,33},{20,34},{0,34},{-14,33},{-30,33},{-44,33}}

local function guns(s)
  local missing={[s.random(#GUNS)]=true,[s.random(#GUNS)]=true}
  for i,p in ipairs(GUNS) do
    if not missing[i] then lines.near(s,'gun-turret',p[1]+s.random(-2,2),p[2]+s.random(-1,1)) end
  end
  lines.near(s,'gun-turret',84,-14)
  lines.near(s,'gun-turret',104,-2)
end

local function draw(s)
  local land=new_land()
  land.lake(s,{x=14,y=-24,rx=8,ry=7},1)
  walls(s)
  -- Iron from beyond the line, the belt under the wall.
  blocks.mine(s.at(100,-4,2),gear,land,'iron-ore',3,2500)
  lines.belt(s,gear.belt,{{78,-5},{28,-5}},'south')
  blocks.smelter(s.at(27,-3,2),gear,8)
  blocks.mine(s.at(-10,26),gear,land,'copper-ore',2,2500)
  lines.belt(s,gear.belt,{{4,26},{5,26},{5,18},{7,18}})
  blocks.smelter(s.at(8,17,3),gear,6)
  -- Coal: to the copper, the iron and the boilers.
  blocks.mine(s.at(46,24,2),gear,land,'coal',2,2500)
  lines.belt(s,gear.belt,{{31,23},{28,23}})
  s.put('splitter',27,22,{direction='west'})
  lines.belt(s,gear.belt,{{26,23},{16,23},{16,18},{9,18}})
  lines.belt(s,gear.belt,{{26,22},{25,22},{25,8},{28,8},{28,5}})
  s.put('splitter',28,4,{direction='north'})
  lines.belt(s,gear.belt,{{28,3},{28,-3}})
  lines.belt(s,gear.belt,{{29,3},{29,-16},{46,-16},{46,-21},{45,-21}})
  blocks.steam(s.at(24,-24),gear,3,'west')
  blocks.pump(s.at(24,-23,1),0,0)
  -- Two belts side by side: iron in the north, copper in the south, a row on each side.
  lines.belt(s,gear.belt,{{8,-4},{-42,-4},{-42,-10}})
  lines.belt(s,gear.belt,{{8,2},{8,-3},{-42,-3},{-42,3}})
  blocks.depot(s.at(-42,-10,3),gear,2)
  blocks.depot(s.at(-41,4,1),gear,2)
  blocks.row(s.at(-38,-3,2,true),gear,{{recipe='iron-gear-wheel',feed=true,pass='>'},{recipe='automation-science-pack',far=true,pass='>'},
    {lab=3,pass='<'},{recipe='logistic-science-pack',pass='<'},{recipe='transport-belt',feed=true,pass='<'},
    {recipe='iron-gear-wheel',feed=true,pass='>'},{recipe='inserter',feed=true,pass='<',out='belt'},
    {recipe='electronic-circuit',feed=true,pass='<'},{recipe='copper-cable',far=true}},{7,4})
  blocks.row(s.at(-30,-3),gear,{{recipe='firearm-magazine',far=true,out='chest'},{recipe='copper-cable',feed=true,pass='>'},
    {recipe='electronic-circuit',far=true,out='chest'},{recipe='iron-gear-wheel',far=true,out='chest'},{recipe='pipe',far=true,out='chest'}})
  s.put('radar',-22,14)
  grid(s,gear.pole)
  guns(s)
  return {places={{name='main',x=0,y=0,outline={{-52,-38},{52,-38},{52,38},{-52,38}},line=8,
      kinds={north='half',east='piece',south='open',west='single'}},
    {name='iron',x=89,y=-4,outline={{-12,-6},{12,-6},{12,6},{-12,6}},line=0,kinds={north='open',east='open',south='open',west='open'}}},
    nests={
      {x=190,y=s.random(-60,60),spawners=4,worms=4,worm='medium-worm-turret'},
      {x=s.random(20,80),y=-164,spawners=4,worms=3,worm='medium-worm-turret'},
      {x=s.random(-60,20),y=170,spawners=4,worms=4,worm='small-worm-turret'},
      {x=-176,y=s.random(-90,-20),spawners=3,worms=3,worm='small-worm-turret'}},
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
