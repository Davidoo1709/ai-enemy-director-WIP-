-- The first hours: a few burner drills that began it, small electric mines, stone
-- furnaces, two boilers and the first science. Everything lies open. There is no
-- wall, only some lone guns beside what the player cares about.
local blocks=require('kit.blocks')
local lines=require('kit.lines')
local grid=require('kit.grid')
local new_land=require('kit.land')
local gear=require('kit.gear').red

-- Seven or eight of these places have a gun.
local GUNS={{-40,-8},{-32,-22},{-34,20},{-10,20},{12,-26},{36,-4},{22,20},{-12,-24},{34,10}}

local function draw(s)
  local land=new_land()
  land.lake(s,{x=-2,y=-14,rx=4,ry=5},1)
  blocks.mine(s.at(-30,-14),gear,land,'iron-ore',1,1500)
  lines.belt(s,gear.belt,{{-23,-14},{-22,-14},{-22,-17},{-20,-17},{-20,-15}})
  blocks.smelter(s.at(-18,-14),gear,3)
  blocks.mine(s.at(-30,14),gear,land,'copper-ore',1,1500)
  lines.belt(s,gear.belt,{{-23,14},{-22,14},{-22,17},{-20,17},{-20,15}})
  blocks.smelter(s.at(-18,14),gear,3)
  -- Coal: north to the iron and the boilers, south to the copper.
  blocks.mine(s.at(-38,0),gear,land,'coal',1,1500)
  s.put('splitter',-31,0,{direction='east'})
  lines.belt(s,gear.belt,{{-30,0},{-20,0},{-20,-5}})
  s.put('splitter',-20,-6,{direction='north'})
  lines.belt(s,gear.belt,{{-20,-7},{-20,-13}})
  lines.belt(s,gear.belt,{{-19,-7},{-19,-8},{2,-8},{2,-11},{3,-11}})
  lines.belt(s,gear.belt,{{-30,1},{-20,1},{-20,13}})
  blocks.steam(s.at(4,-14),gear,1)
  blocks.pump(s.at(4,-13,1),0,0)
  lines.belt(s,gear.belt,{{-10,-14},{-8,-14},{-8,-1}})
  lines.belt(s,gear.belt,{{-10,14},{-8,14},{-8,1}})
  lines.belt(s,gear.belt,{{-8,0},{32,0}})
  blocks.depot(s.at(33,0),gear,1)
  blocks.science(s.at(-4,0),gear,2)
  blocks.row(s.at(2,1,2,true),gear,{{recipe='firearm-magazine',feed=true,out='chest'}})
  -- What he began with still runs.
  blocks.first(s.at(4,12),land,'stone',3)
  blocks.first(s.at(-34,-30),land,'iron-ore',2)
  grid(s,gear.pole)
  local missing=s.random(#GUNS)
  for i,p in ipairs(GUNS) do
    if i~=missing then lines.near(s,'gun-turret',p[1]+s.random(-2,2),p[2]+s.random(-2,2)) end
  end
  return {places={{name='main',x=0,y=0,outline={{-42,-32},{38,-32},{38,24},{-42,24}},line=4,
      kinds={north='open',east='open',south='open',west='open'}}},
    nests={
      {x=132,y=s.random(-40,40),spawners=2,worms=1,worm='small-worm-turret'},
      {x=s.random(-40,40),y=-140,spawners=2,worms=2,worm='small-worm-turret'},
      {x=-150,y=s.random(20,80),spawners=2,worms=2,worm='small-worm-turret'},
      {x=s.random(-20,80),y=136,spawners=2,worms=1,worm='small-worm-turret'}},
    water=land.water,ore=land.ore,cliffs=land.cliffs,trees=land.trees}
end

return {
  evolution=.2,
  research={packs={'automation-science-pack'},known={},next={'engine','railway','automated-rail-transportation'}},
  smoke={amount=50,chunks=7},
  nature={water=.5},
  player=require('kit.hands').red,
  draw=draw
}
