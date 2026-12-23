-- What the tours of scouts (t.tour, field.trail) are planned by: where the factory lies that a base knows, and how long a
-- tour may be. Pure arithmetic over the book.
local defences=require('compat.defences')
local bases=require('field.bases')
local plane=require('field.plane')
local tours={}

local dist2=plane.dist2
-- What lies within 96 tiles of a thing the base knows belongs to one factory with it. Its place is
-- looked for among the 8 first things of the book: a draft asks for it every 60 ticks.
local together,seeds=96,8
-- The way out of a tour in tiles: with the same way back and the waits between the legs it takes the time of a trail.
local longest=320

-- The factory the base knows best, where most of what it knows of the last 36,000 ticks lies together, buildings and
-- standing turrets: its middle, and how far from there the last of them stands or fires. Nil for a base
-- that knows nothing.
function tours.factory(book,tick)
  local things={}
  for _,card in ipairs(book.cards) do
    if not card.shelled and tick-card.seen<=bases.memory_ticks then things[#things+1]={position=card.position,reach=0} end
  end
  for _,d in ipairs(defences.planned(book)) do
    if bases.standing(d) and tick-d.seen<=bases.memory_ticks then things[#things+1]=d end
  end
  local around
  for i=1,math.min(seeds,#things) do
    local near={}
    for _,thing in ipairs(things) do
      if dist2(thing.position,things[i].position)<=together^2 then near[#near+1]=thing end
    end
    if not around or #near>#around then around=near end
  end
  if not around then return end
  local x,y=0,0
  for _,thing in ipairs(around) do x,y=x+thing.position.x,y+thing.position.y end
  local middle,radius={x=x/#around,y=y/#around},0
  for _,thing in ipairs(around) do radius=math.max(radius,math.sqrt(dist2(thing.position,middle))+thing.reach) end
  return middle,radius
end

-- A scout at the place can see the places one after the other and get home in time.
function tours.fits(here,places)
  local length,from=0,here
  for _,p in ipairs(places) do length,from=length+math.sqrt(dist2(from,p)),p end
  return length<=longest
end

return tours
