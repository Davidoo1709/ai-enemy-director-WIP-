-- The plan of a war: one of the bases (bases/NAME.lua), drawn from one random
-- generator, so the map seed alone decides it, with the way it lies: turned by
-- quarters and mirrored. Positions are relative to the middle of the base.
local area=require('area')
local site=require('kit.site')
local turn=require('kit.turn')
local plan={}

-- The seed of the plan's generator. The engine gives close seeds the same numbers,
-- and all below 342 the same, so neighbouring map seeds are spread far apart.
function plan.seed(map_seed) return map_seed*2654435761%4294967296 end

local function turned_place(t,place)
  local outline
  if place.outline then
    -- The corners are relative to the middle, which moves by itself.
    local round=turn.new(0,0,t.quarters,t.flip)
    outline={}
    for i,corner in ipairs(place.outline) do outline[i]={turn.point(round,corner[1],corner[2])} end
  end
  local kinds={}
  for side,kind in pairs(place.kinds) do kinds[turn.side(t,side)]=kind end
  local x,y=turn.point(t,place.x,place.y)
  return {name=place.name,x=x,y=y,half=place.half,outline=outline,line=place.line,kinds=kinds}
end

-- What lies farther than this from every place belongs to a line between them,
-- and the player walks it by himself (player.walk_line).
local BESIDE=8
local function between(places,row)
  for _,place in ipairs(places) do
    if area.depth(place,row.x-place.x,row.y-place.y)>-BESIDE then return false end
  end
  return true
end

-- places, buildings, trains and nests, and of the ground water, ore, cliffs and trees.
function plan.draw(base,random)
  local t=base.turns==false and turn.NONE or turn.new(0,0,random(0,3),random(2)==2)
  local s=site(random,t)
  local drawn=base.draw(s,random)
  local places,nests={},{}
  for i,place in ipairs(drawn.places) do places[i]=turned_place(t,place) end
  for i,nest in ipairs(drawn.nests) do
    nests[i]=nest
    -- How its ring of spawners lies.
    nest.turn=nest.turn or random(0,359)
    nest.x,nest.y=turn.point(t,nest.x,nest.y)
  end
  if base.turns~=false then
    for _,row in ipairs(s.rows) do row.line=between(places,row) or nil end
  end
  return {places=places,buildings=s.rows,trains=drawn.trains or {},nests=nests,quarters=t.quarters,flip=t.flip,
    water=drawn.water or {},ore=drawn.ore or {},cliffs=drawn.cliffs or {},trees=drawn.trees or {}}
end

return plan
