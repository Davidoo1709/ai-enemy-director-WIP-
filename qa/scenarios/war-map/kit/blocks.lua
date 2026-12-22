-- The blocks a factory is made of. Each is drawn from its own first tile, with
-- its belt running east; the base turns it by the frame it gives (s.at). gear
-- names what the player of this base has: belt, inserter, quick (the inserter
-- where much passes), long, pole, reach (tiles a pole
-- supplies to each side), furnace, machine and chest.
local lines=require('kit.lines')
local blocks={}

local WIDTH={['stone-furnace']=2,['steel-furnace']=2,['electric-furnace']=3}

-- Electric drills in pairs on both sides of a belt, a pole in the middle of each pair.
-- The belt leaves at tile 7*pairs.
function blocks.mine(s,gear,land,ore,pairs,amount)
  land.patch(s,ore,{x=3.5*pairs,y=.5,rx=4.6*pairs+4,ry=9},amount)
  for k=0,pairs-1 do
    for _,i in ipairs{7*k,7*k+4} do
      s.put('electric-mining-drill',i,-3,{direction='south'})
      s.put('electric-mining-drill',i,1,{direction='north'})
    end
    s.put(gear.pole,7*k+3,-1)
  end
  lines.belt(s,gear.belt,{{0,0},{7*pairs-1,0}})
end

-- A furnace column: the belt brings ore on one lane and coal on the other, the
-- plates leave on two belts that join behind the last furnace. Electric furnaces
-- need no coal. n furnaces stand on each side; the plates leave at n*width+2, 0.
function blocks.smelter(s,gear,n)
  local w=WIDTH[gear.furnace]
  local last=n*w
  lines.belt(s,gear.belt,{{0,0},{last-1,0}})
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
      s.put(gear.boiler_inserter or gear.inserter,i+1,2,{direction='south'})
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

-- Solar panels and accumulators around a substation, 18 by 18 tiles.
function blocks.solar(s)
  s.put('substation',8,8)
  for a=0,5 do
    for b=0,5 do
      if a<2 or a>3 or b<2 or b>3 then s.put('solar-panel',3*a,3*b) end
    end
  end
  for a=0,2 do
    for b=0,2 do
      if a~=1 or b~=1 then s.put('accumulator',6+2*a,6+2*b) end
    end
  end
end

return blocks
