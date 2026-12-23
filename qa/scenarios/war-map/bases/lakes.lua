-- A base on a tongue of land with water in the north, west and south. The way in
-- from the east is walled, with flamethrowers on a line of oil behind the wall. A
-- bridge of land crosses the western lake to a few guns and a piece of wall, and
-- the boilers stand outside the wall at the northern shore with their coal mine:
-- who takes them darkens the factory.
local blocks=require('kit.blocks')
local lines=require('kit.lines')
local grid=require('kit.grid')
local new_land=require('kit.land')
local gear=require('kit.gear').chemical

-- The plant at the shore: water from the north, coal for itself and for the furnaces.
local function plant(s,land)
  blocks.steam(s.at(70,-24),gear,4,'west')
  blocks.pump(s.at(70,-22,2),0,0)
  blocks.mine(s.at(96,-10,2),gear,land,'coal',2,2500)
  s.put('fast-splitter',81,-12,{direction='west'})
  lines.belt(s,gear.belt,{{80,-12},{78,-12},{78,-16},{100,-16},{100,-21},{98,-21}})
  s.put('radar',88,-4)
end

local function factory(s,land)
  -- The coal comes under the wall and parts to both columns.
  lines.belt(s,gear.belt,{{80,-11},{-15,-11}})
  s.put('fast-splitter',-16,-11,{direction='west'})
  lines.belt(s,gear.belt,{{-17,-11},{-18,-11},{-18,-27}})
  lines.belt(s,gear.belt,{{-17,-10},{-18,-10},{-18,25}})
  blocks.mine(s.at(-44,-28),gear,land,'iron-ore',3,2500)
  lines.belt(s,gear.belt,{{-23,-28},{-21,-28},{-21,-31},{-18,-31},{-18,-29}})
  blocks.smelter(s.at(-16,-28),gear,5)
  blocks.mine(s.at(-44,26),gear,land,'copper-ore',3,2500)
  lines.belt(s,gear.belt,{{-23,26},{-21,26},{-21,29},{-18,29},{-18,27}})
  blocks.smelter(s.at(-16,26),gear,5)
  lines.belt(s,gear.belt,{{-4,-28},{-2,-28},{-2,-1}})
  lines.belt(s,gear.belt,{{-4,26},{-2,26},{-2,1}})
  lines.belt(s,gear.belt,{{-2,0},{40,0}})
  blocks.depot(s.at(41,0),gear,1)
  blocks.science(s.at(4,0),gear)
  blocks.row(s.at(4,1,2,true),gear,{{recipe='firearm-magazine',feed=true,out='chest'},{recipe='iron-gear-wheel',feed=true,out='chest'},
    {recipe='copper-cable',feed=true,pass='>'},{recipe='electronic-circuit',feed=true,out='chest'},{recipe='pipe',feed=true,out='chest'}})
  for i,p in ipairs{{-34,-8},{26,24}} do
    s.put('roboport',p[1],p[2])
    s.put('storage-chest',p[1]+4,p[2]+i,{role='stock'})
  end
  s.put('radar',-34,6)
end

-- Two wells and a tank feed the flamethrowers of the eastern wall.
local function oil(s,land)
  blocks.well(s,land,10,20)
  lines.pipe(s,{{13,19},{16,19}})
  blocks.well(s,land,17,20)
  lines.pipe(s,{{20,19},{22,19}})
  s.put('storage-tank',22,20,{direction='north'})
  lines.pipe(s,{{23,19},{45,19},{45,11}})
  blocks.flames(s.at(48,-9,1),3,9)
end

local function draw(s)
  local land=new_land()
  -- The bridge crosses the western lake here.
  local bridge=s.random(-20,20)
  land.lake(s,{{-112,-96},{88,-96},{88,-42},{-50,-42},{-50,bridge-6},{-112,bridge-6}},3)
  land.lake(s,{{-112,bridge+6},{-50,bridge+6},{-50,42},{58,42},{58,96},{-112,96}},3)
  local gate=s.random(18,28)
  lines.wall(s,{{51,-46},{51,46}},{rows=2,gates={{50,gate,51,gate+3}}})
  local open=s.random(2)==1
  lines.wall(s,{{-49,bridge+10},{-49,bridge-10}},{gaps=open and {{-49,bridge,-49,bridge+2}} or nil,gates={{-49,bridge,-49,bridge+2}}})
  oil(s,land)
  factory(s,land)
  plant(s,land)
  for _,p in ipairs{{'gun-turret',46,-34},{'gun-turret',46,-26},{'gun-turret',46,-18},{'gun-turret',46,-4},{'gun-turret',46,5},{'gun-turret',46,15},
      {'gun-turret',46,24},{'gun-turret',46,34},{'laser-turret',42,-22},{'laser-turret',42,-6},{'laser-turret',42,8},{'laser-turret',42,28},
      {'gun-turret',-45,bridge-5},{'gun-turret',-45,bridge+6},{'gun-turret',-20,-36},{'gun-turret',22,36},
      {'gun-turret',101,-30},{'gun-turret',102,-8},{'gun-turret',90,2},{'gun-turret',74,-5}} do
    lines.near(s,p[1],p[2]+s.random(-1,1),p[3]+s.random(-1,1))
  end
  grid(s,gear.pole)
  return {places={
      {name='main',x=0,y=0,outline={{-50,-42},{52,-42},{52,42},{-50,42}},kinds={north='water',east='double',south='water',west='bridge'}},
      {name='power',x=86,y=-18,outline={{-18,-18},{18,-18},{18,22},{-18,22}},line=4,kinds={north='water',east='guarded',south='guarded',west='guarded'}}},
    nests={
      {x=196,y=s.random(-50,10),spawners=5,worms=4,worm='medium-worm-turret'},
      {x=s.random(110,150),y=140,spawners=5,worms=4,worm='medium-worm-turret'},
      {x=-164,y=s.random(-30,30),spawners=5,worms=4,worm='medium-worm-turret'},
      {x=s.random(40,120),y=-160,spawners=4,worms=3,worm='medium-worm-turret'}},
    water=land.water,ore=land.ore,cliffs=land.cliffs,trees=land.trees}
end

return {
  evolution=.6,
  research={packs={'automation-science-pack','logistic-science-pack','military-science-pack'},
    known={'laser','laser-turret','construction-robotics'},next={'automated-rail-transportation','fluid-wagon','cliff-explosives'}},
  smoke={amount=130,chunks=9},
  nature={water=.5},
  player=require('kit.hands').chemical,
  draw=draw
}
