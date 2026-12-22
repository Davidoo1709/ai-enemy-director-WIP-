-- The blocks a factory is made of. Each is drawn from its own first tile, with
-- its belt running east; the base turns it by the frame it gives (s.at). gear
-- names what the player of this base has (kit/gear.lua).
local lines=require('kit.lines')
local blocks={}

local WIDTH={['stone-furnace']=2,['steel-furnace']=2,['electric-furnace']=3}

-- Electric drills in pairs on both sides of a belt, a pole in the middle of each pair.
-- The belt leaves at tile 7*pairs.
function blocks.mine(s,gear,land,ore,pairs,amount)
  land.field(s,ore,pairs,amount)
  for k=0,pairs-1 do
    for _,i in ipairs{7*k,7*k+4} do
      s.put('electric-mining-drill',i,-3,{direction='south'})
      s.put('electric-mining-drill',i,1,{direction='north'})
    end
    s.put(gear.pole,7*k+3,-1)
  end
  lines.belt(s,gear.belt,{{0,0},{7*pairs-1,0}})
end

-- What a player builds first: burner drills that drop their ore straight into a
-- furnace, and an inserter and a chest behind it. He brings the coal by hand.
function blocks.first(s,land,ore,n)
  land.patch(s,ore,{x=1.5*n,y=1,rx=1.5*n+3,ry=4},900)
  for k=0,n-1 do
    s.put('burner-mining-drill',3*k,0,{direction='south',role='fuel'})
    s.put('stone-furnace',3*k,2,{role='fuel'})
    s.put('burner-inserter',3*k,4,{direction='north',role='fuel'})
    s.put('wooden-chest',3*k,5,{role='goods'})
  end
end

-- A furnace column of n furnaces on each side. Its belt begins at -2, where the
-- ore comes in from the north and the coal from the south, so that each has a
-- lane; electric furnaces need no coal. The plates leave on two belts that join
-- behind the last furnace, at n*width+1, 0.
function blocks.smelter(s,gear,n)
  local w=WIDTH[gear.furnace]
  local last=n*w
  lines.belt(s,gear.belt,{{-2,0},{last-1,0}})
  for _,side in ipairs{-1,1} do
    local function row(d) return side<0 and -d or d end
    for k=0,n-1 do
      s.put(gear.inserter,k*w,row(1),{direction=side<0 and 'south' or 'north'})
      s.put(gear.furnace,k*w,side<0 and -1-w or 2)
      s.put(gear.inserter,k*w,row(w+2),{direction=side<0 and 'south' or 'north'})
    end
    -- Beside the inserters, as close as the poles have to stand to supply all of them.
    for i=w-1,last-1,w*math.max(1,math.floor(2*gear.reach/w)) do
      s.put(gear.pole,i,row(1))
      s.put(gear.pole,i,row(w+2))
    end
    lines.belt(s,gear.belt,{{0,row(w+3)},{last+1,row(w+3)},{last+1,row(1)}})
  end
  s.put(gear.belt,last+1,0,{direction='east'})
end

-- Boilers in pairs, two steam engines on each, with coal from a belt that runs
-- along them. The water comes in at -1, 1.
function blocks.steam(s,gear,pairs,flow)
  for k=0,pairs-1 do
    for n=0,1 do
      local i=7*k+3*n
      s.put('boiler',i,0,{direction='north'})
      s.put('steam-engine',i,-5,{direction='north'})
      s.put('steam-engine',i,-10,{direction='north'})
      s.put(gear.boiler,i+1,2,{direction='south'})
    end
    if k<pairs-1 then s.put('pipe',7*k+6,1) end
    s.put(gear.pole,7*k+3,2)
    s.put(gear.pole,7*k+6,-4)
  end
  local a,b={0,3},{7*pairs-1,3}
  if flow=='west' then a,b=b,a end
  lines.belt(s,gear.belt,{a,b})
end

-- A pump at the shore south of the tile and the pipe from there: the first water
-- south of i,j is found, whatever its shore looks like.
function blocks.pump(s,i,j)
  local n=j
  while s.standing(i,n+1)~='water' do
    n=n+1
    assert(n<j+40,'no water south of '..i..','..j)
  end
  s.put('offshore-pump',i,n,{direction='south'})
  if n>j then lines.pipe(s,{{i,n-1},{i,j}}) end
end

-- A pumpjack on its well, with a piece of pipe above it: the oil comes out at
-- one end of that piece or the other, as the base lies.
function blocks.well(s,land,i,j)
  land.well(s,i,j,300000)
  s.put('pumpjack',i,j,{direction='north'})
  lines.pipe(s,{{i,j-1},{i+2,j-1}})
end

-- A refinery and the chemical plant that makes plastic of its gas, with coal
-- from a chest. The crude oil comes in at 3, 9.
function blocks.plastic(s,gear)
  s.put('oil-refinery',0,4,{direction='north',recipe='basic-oil-processing'})
  lines.pipe(s,{{4,3},{7,3}})
  s.put('chemical-plant',5,0,{direction='south',recipe='plastic-bar'})
  s.put(gear.chest,3,1,{role='feed',item='coal'})
  s.put(gear.inserter,4,1,{direction='west'})
  s.put(gear.inserter,8,1,{direction='west'})
  s.put(gear.chest,9,1,{role='goods'})
end

-- Flamethrower turrets that look north, `step` tiles from one to the next, with
-- the pipe through all of them: their oil comes in at -1, 2 or leaves at the other end.
function blocks.flames(s,n,step)
  for k=0,n-1 do
    s.put('flamethrower-turret',k*step,0,{direction='north'})
    if k<n-1 then lines.pipe(s,{{k*step+2,2},{(k+1)*step-1,2}}) end
  end
end

-- Machines in a row south of a belt. list: {recipe=, or lab=n (so many labs one
-- behind the other, which hand on the science); feed=true (an
-- inserter from the belt), far=true (a long one from the belt behind it), pass='>'
-- (gives its product to the next machine) or '<' (takes the product of the next),
-- out='chest' or 'belt'}. lift={from,to}: the belt behind the row that carries the
-- products of one machine to another, both counted from 1.
function blocks.row(s,gear,list,lift)
  for k,m in ipairs(list) do
    local i=4*(k-1)
    s.put(m.lab and 'lab' or m.machine or gear.machine,i,2,{recipe=m.recipe,direction='north'})
    for behind=1,(m.lab or 1)-1 do
      s.put(gear.inserter,i+1,1+4*behind,{direction='north'})
      s.put('lab',i,2+4*behind)
    end
    if m.feed then s.put(gear.inserter,i+1,1,{direction='north'}) end
    if m.far then s.put(gear.long,i,1,{direction='north'}) end
    if m.pass then s.put(gear.inserter,i+3,3,{direction=m.pass=='>' and 'west' or 'east'}) end
    if m.out then s.put(gear.inserter,i+1,5,{direction='north'}) end
    if m.out=='chest' then s.put(gear.chest,i+1,6,{role='goods'}) end
    if k==#list or gear.reach<3.5 or k%2==1 then
      s.put(gear.pole,i+3,1)
      s.put(gear.pole,i+3,5)
    end
  end
  if lift then
    lines.belt(s,gear.belt,{{4*lift[1]-3,6},{4*lift[2]-3,6}})
    s.put(gear.inserter,4*lift[2]-3,5,{direction='south'})
  end
end

-- Red and green science from a belt with iron on one lane and copper on the
-- other: 36 tiles of machines that hand on what they make, and the labs among them, three as a rule.
function blocks.science(s,gear,labs)
  blocks.row(s,gear,{{recipe='copper-cable',feed=true,pass='>'},{recipe='electronic-circuit',feed=true,pass='>'},
    {recipe='inserter',feed=true,pass='<',out='belt'},{recipe='iron-gear-wheel',feed=true,pass='>'},
    {recipe='transport-belt',feed=true,pass='>'},{recipe='logistic-science-pack',pass='>'},{lab=labs or 3,pass='<'},
    {recipe='automation-science-pack',feed=true,pass='<'},{recipe='iron-gear-wheel',feed=true}},{3,6})
end

-- The end of a belt: inserters on both sides fill chests, which the player empties.
function blocks.depot(s,gear,n)
  lines.belt(s,gear.belt,{{0,0},{n-1,0}})
  for i=0,n-1 do
    s.put(gear.quick,i,-1,{direction='south'})
    s.put(gear.chest,i,-2,{role='goods'})
    s.put(gear.quick,i,1,{direction='north'})
    s.put(gear.chest,i,2,{role='goods'})
  end
  s.put(gear.pole,n,-1)
  s.put(gear.pole,n,1)
end

-- Solar panels and accumulators around a substation, 18 by 18 tiles. On each side
-- a pole stands where a panel would, for the wire out.
function blocks.solar(s,gear)
  s.put('substation',8,8)
  for _,p in ipairs{{8,1},{16,8},{9,16},{1,9}} do s.put(gear.pole,p[1],p[2]) end
  for a=0,5 do
    for b=0,5 do
      local middle=a>=2 and a<=3 and b>=2 and b<=3
      local wire=a==2 and b==0 or a==5 and b==2 or a==3 and b==5 or a==0 and b==3
      if not middle and not wire then s.put('solar-panel',3*a,3*b) end
    end
  end
  for a=0,2 do
    for b=0,2 do
      if a~=1 or b~=1 then s.put('accumulator',6+2*a,6+2*b) end
    end
  end
end

return blocks
