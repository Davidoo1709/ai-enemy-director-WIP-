-- A base in the middle of a dense wood. The trees stand up to its wall, so a gun
-- sees less ground than it reaches and whoever comes is hidden for long. One side
-- is cleared, a gate leads to a glade, and somewhere behind trees the ring has a
-- gap that nobody closed.
local blocks=require('kit.blocks')
local lines=require('kit.lines')
local grid=require('kit.grid')
local new_land=require('kit.land')
local gear=require('kit.gear').green

local RING={{-42,-40},{10,-40},{10,-24},{42,-24},{42,40},{-42,40}}
local OUTLINE={{-42,-40},{11,-40},{11,-24},{43,-24},{43,41},{-42,41}}

-- The cleared strips before the four sides, and the spots where the gap can be.
local STRIPS={{{-42,-52},{10,-52},{10,-40},{-42,-40}},{{43,-24},{55,-24},{55,40},{43,40}},
  {{-42,41},{42,41},{42,53},{-42,53}},{{-54,-40},{-42,-40},{-42,40},{-54,40}}}
local GAPS={{{-20,-40,-18,-40},{0,-40,2,-40}},{{42,-4,42,-2},{42,22,42,24}},
  {{-28,40,-26,40},{12,40,14,40}},{{-42,-14,-42,-12},{-42,12,-42,14}}}

local function guns(s)
  for _,p in ipairs{{-38,-36},{-24,-36},{-8,-36},{5,-36},{6,-24},{20,-20},{32,-20},{37,-18},{38,-8},{38,6},{38,18},{38,34},
      {24,36},{8,36},{-6,36},{-22,36},{-38,35},{-38,20},{-38,4},{-38,-10},{-38,-22}} do
    lines.near(s,'gun-turret',p[1]+s.random(-1,1),p[2]+s.random(-1,1))
  end
end

local function draw(s)
  local land=new_land()
  land.lake(s,{x=6,y=27,rx=6,ry=5},1)
  local bare=s.random(4)
  -- The gap is on another side than the cleared one.
  local hidden=(bare+s.random(0,2))%4+1
  lines.wall(s,RING,{closed=true,gaps={GAPS[hidden][s.random(2)]},gates={{-32,-40,-29,-40}}})
  -- Iron in the north-west, coal in the north-east, copper in the south-west.
  blocks.mine(s.at(-36,-30),gear,land,'iron-ore',3,2500)
  lines.belt(s,gear.belt,{{-15,-30},{-13,-30},{-13,-28},{-11,-28}})
  blocks.smelter(s.at(-9,-26,1),gear,7)
  blocks.mine(s.at(-36,26),gear,land,'copper-ore',2,2500)
  lines.belt(s,gear.belt,{{-22,26},{-20,26},{-20,25},{-15,25}})
  blocks.smelter(s.at(-14,24,3),gear,6)
  blocks.mine(s.at(26,-11,2),gear,land,'coal',2,2500)
  lines.belt(s,gear.belt,{{11,-12},{10,-12}})
  s.put('splitter',9,-12,{direction='west'})
  lines.belt(s,gear.belt,{{8,-12},{7,-12},{7,-28},{-9,-28}})
  -- The coal of the boilers and the copper goes round the rows of assemblers.
  lines.belt(s,gear.belt,{{8,-11},{8,-7},{36,-7},{36,19}})
  s.put('splitter',35,20,{direction='south'})
  lines.belt(s,gear.belt,{{35,21},{35,29},{30,29}})
  lines.belt(s,gear.belt,{{36,21},{36,33},{-12,33},{-12,25},{-13,25}})
  blocks.steam(s.at(16,26),gear,2,'west')
  blocks.pump(s.at(16,27,1),0,0)
  lines.belt(s,gear.belt,{{-10,-10},{-10,1}})
  lines.belt(s,gear.belt,{{-14,9},{-14,5},{-10,5},{-10,3}})
  lines.belt(s,gear.belt,{{-10,2},{32,2}})
  blocks.depot(s.at(33,2),gear,1)
  blocks.science(s.at(-8,2),gear)
  blocks.row(s.at(-8,3,2,true),gear,{{recipe='firearm-magazine',feed=true,out='chest'},{recipe='copper-cable',feed=true,out='chest'},
    {recipe='copper-cable',feed=true,pass='>'},{recipe='electronic-circuit',feed=true,out='chest'}})
  s.put('radar',-30,8)
  grid(s,gear.pole)
  guns(s)
  -- The wood: open inside the ring, on the cleared side, before the gate and in a few glades.
  land.glade(s,OUTLINE,1)
  land.glade(s,STRIPS[bare],2)
  land.glade(s,{x=-30,y=-52,rx=9,ry=14},3)
  for i=0,4 do
    local angle=math.rad(72*i+s.random(-25,25))
    local far=s.random(66,92)
    land.glade(s,{x=math.floor(math.cos(angle)*far),y=math.floor(math.sin(angle)*far),rx=s.random(8,16),ry=s.random(8,16)},4)
  end
  local close={x=s.random(2)==1 and 104 or -104,y=s.random(-40,40),spawners=3,worms=2,worm='medium-worm-turret'}
  land.glade(s,{x=close.x,y=close.y,rx=34,ry=30},4)
  land.wood(s,{x=0,y=0,rx=100,ry=94},.32,10)
  return {places={{name='main',x=0,y=0,outline=OUTLINE,kinds={north='gate',east='single',south='single',west='single'}}},
    nests={close,
      {x=s.random(-60,60),y=-160,spawners=4,worms=4,worm='medium-worm-turret'},
      {x=s.random(-70,70),y=162,spawners=4,worms=4,worm='medium-worm-turret'},
      {x=close.x>0 and -166 or 166,y=s.random(-40,40),spawners=4,worms=4,worm='medium-worm-turret'}},
    water=land.water,ore=land.ore,cliffs=land.cliffs,trees=land.trees}
end

return {
  evolution=.5,
  research={packs={'automation-science-pack','logistic-science-pack'},known={},
    next={'automated-rail-transportation','fluid-wagon','cliff-explosives'}},
  -- The trees take most of what the factory gives off, so the hours before weigh more.
  smoke={amount=300,chunks=8},
  nature={water=.3},
  player={magazine='piercing-rounds-magazine',rounds=20,refill=1800,reaction=5400,added=2,most=8},
  draw=draw
}
