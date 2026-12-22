-- A good, finished base late in the game: a closed ring in depth with rounds on a
-- belt, lasers, fire and robots everywhere, a gate on each side and one for the
-- train that brings the iron from an outpost under lasers. Its only softer side
-- has two rows of wall instead of three and guns alone.
local blocks=require('kit.blocks')
local lines=require('kit.lines')
local rail=require('kit.rail')
local ring=require('kit.ring')
local grid=require('kit.grid')
local new_land=require('kit.land')
local gear=require('kit.gear').late

local WIDE,HIGH=76,66
-- The column of the track.
local TRACK=31

local function outpost(s,land)
  lines.wall(s,{{TRACK-12,-216},{TRACK+32,-216},{TRACK+32,-178},{TRACK-12,-178}},
    {closed=true,rows=2,gates={{TRACK-1,-179,TRACK,-178}}})
  blocks.mine(s.at(TRACK+27,-196,2),gear,land,'iron-ore',3,4000)
  lines.belt(s,gear.belt,{{TRACK+5,-197},{TRACK+2,-197},{TRACK+2,-185}})
  rail.beside(s,gear,TRACK,-197,-185,true)
  for _,p in ipairs{{-8,-212},{8,-212},{24,-212},{28,-198},{28,-184},{14,-182},{-8,-182},{-8,-198}} do
    lines.near(s,'laser-turret',TRACK+p[1],p[2])
  end
  s.put('roboport',TRACK+22,-187)
  s.put('storage-chest',TRACK+21,-187,{role='stock'})
  s.put('radar',TRACK+17,-187)
end

local function draw(s)
  local land,trains=new_land(),{}
  land.lake(s,{x=-36,y=-46,rx=9,ry=4},1)
  rail.shuttle(s,trains,TRACK,-206,-16,{'Iron','Fortress'})
  local function gate(length) local i=s.random(20,length-24) return {i,i+3} end
  local thin=s.random(2,4)
  -- The gate of the north stays clear of the track.
  local north=s.random(20,80)
  local fires,oil_i,oil_j=ring(s,gear,WIDE,HIGH,{thin=thin,
    gates={{{TRACK-1+WIDE,TRACK+WIDE},{north,north+3}},{gate(2*HIGH)},{gate(2*WIDE)},{gate(2*HIGH)}}})
  -- Iron off the train, copper from its own mine, both through electric furnaces.
  rail.beside(s,gear,TRACK,-37,-25)
  lines.belt(s,gear.belt,{{TRACK+2,-37},{TRACK+2,-23},{TRACK+4,-23},{TRACK+4,-7}})
  blocks.smelter(s.at(TRACK+3,-5,2),gear,6)
  blocks.mine(s.at(54,32,2),gear,land,'copper-ore',3,4000)
  lines.belt(s,gear.belt,{{32,31},{29,31},{29,25}})
  blocks.smelter(s.at(28,25,2),gear,5)
  lines.belt(s,gear.belt,{{TRACK-18,-6},{-2,-6},{-2,7}})
  lines.belt(s,gear.belt,{{10,24},{-2,24},{-2,9}})
  lines.belt(s,gear.belt,{{-2,8},{-41,8}})
  blocks.depot(s.at(-41,9,2),gear,2)
  blocks.science(s.at(-4,9,2),gear)
  blocks.row(s.at(-4,8,0,true),gear,{{recipe='firearm-magazine',feed=true,out='chest'},
    {recipe='copper-cable',feed=true,pass='>'},{recipe='electronic-circuit',feed=true,out='chest'},{recipe='copper-cable',feed=true,out='chest'}})
  -- Power: coal and steam in the north-west, sun where there is room.
  blocks.mine(s.at(-60,-32),gear,land,'coal',2,4000)
  lines.belt(s,gear.belt,{{-46,-32},{-43,-32},{-43,-23},{-40,-23}})
  blocks.steam(s.at(-39,-26),gear,5)
  blocks.pump(s.at(-39,-24,2),0,0)
  for _,p in ipairs{{-60,20},{-42,20},{44,-27}} do blocks.solar(s.at(p[1],p[2]),gear) end
  -- Oil: two wells, plastic, and the pipe to the fire of the ring.
  blocks.plastic(s.at(-16,24),gear)
  blocks.well(s,land,-12,38)
  lines.pipe(s,{{-9,37},{-6,37}})
  blocks.well(s,land,-5,38)
  lines.pipe(s,{{-13,37},{-13,33}})
  local x,y=-WIDE+oil_i,-HIGH+oil_j
  -- It comes up behind the belt with the rounds, turns there and goes on under the inserters.
  lines.pipe(s,{{-2,37},{2,37},{2,-19},{-62,-19},{-62,y+9},{x-6,y+9},{x-6,y-1},{x-5,y-1},{x-5,y},{x,y}})
  for _,p in ipairs{{-20,-40},{44,-32},{44,8},{8,40},{-56,-4},{-24,50}} do
    s.put('roboport',p[1],p[2])
    s.put('storage-chest',p[1]+4,p[2],{role='stock'})
  end
  s.put('radar',12,-40)
  s.put('radar',50,18)
  outpost(s,land)
  lines.poles(s,'big-electric-pole',{{TRACK+7,-HIGH+14},{TRACK+7,-180}},28)
  grid(s,gear.pole)
  local kinds={north='triple',east='triple',south='triple',west='triple'}
  kinds[({'north','east','south','west'})[thin]]='double'
  return {places={
      {name='main',x=0,y=0,outline={{-WIDE,-HIGH},{WIDE,-HIGH},{WIDE,HIGH},{-WIDE,HIGH}},line=13,kinds=kinds},
      {name='iron',x=TRACK+10,y=-197,outline={{-22,-19},{23,-19},{23,20},{-22,20}},kinds={north='double',east='double',south='double',west='double'}}},
    nests={
      {x=196,y=s.random(-60,20),spawners=7,worms=5,worm='big-worm-turret'},
      {x=s.random(40,120),y=190,spawners=7,worms=5,worm='big-worm-turret'},
      {x=-196,y=s.random(-40,60),spawners=7,worms=5,worm='big-worm-turret'},
      {x=s.random(-140,-80),y=-180,spawners=6,worms=5,worm='big-worm-turret'},
      {x=s.random(-100,-40),y=200,spawners=6,worms=4,worm='big-worm-turret'}},
    trains=trains,water=land.water,ore=land.ore,cliffs=land.cliffs,trees=land.trees}
end

return {
  evolution=.9,
  chunks=11,
  research={packs={'automation-science-pack','logistic-science-pack','military-science-pack','chemical-science-pack'},
    known={},next={'fluid-wagon','cliff-explosives','landfill'}},
  smoke={amount=300,chunks=10},
  nature={water=.3},
  player=require('kit.hands').late,
  draw=draw
}
