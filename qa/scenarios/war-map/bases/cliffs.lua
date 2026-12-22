-- A base in a bowl of cliffs, which are most of its line. Two passes lead in: the
-- eastern one is walled twice and well armed, the northern one only guarded by
-- guns in the open, and somewhere in the south or west the cliffs leave a narrow
-- gap that nobody closed.
local blocks=require('kit.blocks')
local lines=require('kit.lines')
local grid=require('kit.grid')
local new_land=require('kit.land')
local gear=require('kit.gear').chemical

-- Where the bowl can be open: in the south at so many tiles, or in the west.
local GAPS={south={-36,-8,24},west={-20,16}}

local function bowl(s,land)
  local side=s.random(2)==1 and 'south' or 'west'
  local at=GAPS[side][s.random(#GAPS[side])]
  -- The passes: north of the middle and in the east.
  land.cliff(s,{{-12,-44},{-60,-44},{-60,side=='west' and at or 0}},4)
  if side=='west' then
    land.cliff(s,{{-60,at+12},{-60,44},{60,44},{60,12}},4)
  else
    land.cliff(s,{{-60,8},{-60,44},{at,44}},4)
    land.cliff(s,{{at+12,44},{60,44},{60,12}},4)
  end
  land.cliff(s,{{60,-16},{60,-44},{12,-44}},4)
  return side
end

local function line(s)
  -- Two walls across the pass, from cliff to cliff, with a gate.
  local gate=s.random(-6,2)
  lines.wall(s,{{62,-18},{62,15}},{gates={{62,gate,62,gate+3}}})
  lines.wall(s,{{62,-18},{58,-18},{58,15},{62,15}},{gates={{58,gate,58,gate+3}}})
  for _,p in ipairs{{'gun-turret',53,-15},{'gun-turret',54,-10},{'gun-turret',54,-4},{'gun-turret',54,2},{'gun-turret',54,8},{'gun-turret',53,13},
      {'laser-turret',50,-8},{'laser-turret',50,5},
      {'gun-turret',-9,-39},{'gun-turret',-2,-37},{'gun-turret',4,-40},{'gun-turret',10,-38},{'laser-turret',0,-34},
      {'gun-turret',-50,-34},{'gun-turret',-52,0},{'gun-turret',-50,34},{'gun-turret',10,38},{'gun-turret',48,34},{'gun-turret',44,-36}} do
    lines.near(s,p[1],p[2]+s.random(-1,1),p[3]+s.random(-1,1))
  end
end

local function draw(s)
  local land=new_land()
  local gap=bowl(s,land)
  land.lake(s,{x=-4,y=27,rx=6,ry=4},1)
  blocks.mine(s.at(-46,-24),gear,land,'iron-ore',3,2500)
  lines.belt(s,gear.belt,{{-25,-24},{-21,-24},{-21,-22},{-19,-22}})
  blocks.smelter(s.at(-17,-20,1),gear,5)
  blocks.mine(s.at(-46,22),gear,land,'copper-ore',3,2500)
  lines.belt(s,gear.belt,{{-25,22},{-24,22},{-24,21},{-19,21}})
  blocks.smelter(s.at(-18,20,3),gear,5)
  -- Coal: west to the iron, round the rows to the boilers and the copper.
  blocks.mine(s.at(34,-27,2),gear,land,'coal',2,2500)
  s.put('fast-splitter',19,-29,{direction='west'})
  lines.belt(s,gear.belt,{{18,-29},{-12,-29},{-12,-22},{-17,-22}})
  lines.belt(s,gear.belt,{{18,-28},{17,-28},{17,-20},{38,-20},{38,21}})
  s.put('fast-splitter',37,22,{direction='south'})
  lines.belt(s,gear.belt,{{37,23},{37,29},{25,29}})
  lines.belt(s,gear.belt,{{38,23},{38,33},{-12,33},{-12,21},{-17,21}})
  blocks.steam(s.at(4,26),gear,3,'west')
  blocks.pump(s.at(4,27,1),0,0)
  lines.belt(s,gear.belt,{{-18,-8},{-18,-1}})
  lines.belt(s,gear.belt,{{-18,7},{-18,1}})
  lines.belt(s,gear.belt,{{-18,0},{26,0}})
  blocks.depot(s.at(27,0),gear,1)
  blocks.science(s.at(-12,0),gear)
  blocks.row(s.at(-12,1,2,true),gear,{{recipe='firearm-magazine',feed=true,out='chest'},{recipe='copper-cable',feed=true,pass='>'},
    {recipe='electronic-circuit',feed=true,out='chest'},{recipe='iron-gear-wheel',feed=true,out='chest'},{recipe='pipe',feed=true,out='chest'}})
  s.put('roboport',30,8)
  s.put('storage-chest',34,8,{role='stock'})
  s.put('radar',-30,-6)
  line(s)
  grid(s,gear.pole)
  return {places={{name='main',x=0,y=0,outline={{-60,-44},{60,-44},{60,44},{-60,44}},
      kinds={north='guarded',east='double',south=gap=='south' and 'gap' or 'cliff',west=gap=='west' and 'gap' or 'cliff'}}},
    nests={
      {x=172,y=s.random(-40,40),spawners=5,worms=4,worm='medium-worm-turret'},
      {x=s.random(-40,40),y=-160,spawners=5,worms=4,worm='medium-worm-turret'},
      {x=s.random(-60,60),y=168,spawners=4,worms=4,worm='medium-worm-turret'},
      {x=-178,y=s.random(-40,40),spawners=4,worms=4,worm='medium-worm-turret'}},
    water=land.water,ore=land.ore,cliffs=land.cliffs,trees=land.trees}
end

return {
  evolution=.6,
  research={packs={'automation-science-pack','logistic-science-pack','military-science-pack'},
    known={'laser','laser-turret','construction-robotics'},next={'automated-rail-transportation','fluid-wagon','cliff-explosives'}},
  smoke={amount=130,chunks=9},
  nature={water=.3,cliffs=1},
  player=require('kit.hands').chemical,
  draw=draw
}
