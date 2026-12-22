-- A base in a bowl of cliffs, which are most of its line. Two passes lead in: the
-- eastern one is walled twice and well armed, the northern one only guarded by
-- guns in the open, and somewhere in the south or west the cliffs leave a narrow
-- gap that nobody closed.
local districts=require('kit.districts')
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
  if side=='west' then
    land.cliff(s,{{-12,-44},{-60,-44},{-60,at}},4)
    land.cliff(s,{{-60,at+12},{-60,44},{60,44},{60,12}},4)
  else
    land.cliff(s,{{-12,-44},{-60,-44},{-60,44},{at,44}},4)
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
  districts.works(s,gear,land)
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
