-- The way into a closed line: which walls a group tears down to get from where it stands to
-- a place behind them.
--
-- The engine finds that way too, but it asks for a path for every unit, and before it goes
-- through a wall it looks at all the ground around the factory. Until then the units stand
-- before the wall, 300 to 600 ticks on a small map and longer on a large one, under the fire
-- of the turrets behind it. An attack on an area starts at once, but there every unit tears at
-- another wall and no way in comes of it.
--
-- So the search here is a small one: the tiles of a box of at most 64 by 64 around the two
-- places, from tile to tile across their sides. A wall or gate of the player costs as much as
-- a walk of 40 tiles, which is about what a group needs to tear it down. So the way goes round
-- the end of a wall near by, and through a line where it is thinnest. Water and cliffs
-- are closed. Costs are whole numbers and equal ones are taken in the order of the tiles, so
-- every peer finds the same way.
local contacts=require('field.contact_map')
local dig={side=64,wall=40}

local SIDE,WALL=dig.side,dig.wall
local WALLS={'wall','gate'}

-- The tiles of the box around the two places, as {x, y} of its first one; nil when they lie
-- too far apart for it.
local function box_of(from,to)
  if math.abs(from.x-to.x)>=SIDE or math.abs(from.y-to.y)>=SIDE then return end
  return math.floor((from.x+to.x-SIDE)/2),math.floor((from.y+to.y-SIDE)/2)
end

-- The walls that a group at the one place tears down on its cheapest way to the other, as
-- entities in the order it comes to them; none where the way is open. Nil when there is no
-- way within the box.
function dig.walls(surface,from,to)
  local left,top=box_of(from,to)
  if not left then return end
  -- The number of the tile at the place, in rows of SIDE tiles; nil outside the box.
  local function tile(x,y)
    x,y=math.floor(x)-left,math.floor(y)-top
    if x>=0 and y>=0 and x<SIDE and y<SIDE then return y*SIDE+x end
  end
  local area={{left,top},{left+SIDE,top+SIDE}}
  local walls,closed={},{}
  for _,e in ipairs(surface.find_entities_filtered{area=area,type=WALLS}) do
    local k=contacts.player_defense(e) and tile(e.position.x,e.position.y)
    if k then walls[k]=e end
  end
  if not next(walls) then return {} end
  for _,t in ipairs(surface.find_tiles_filtered{area=area,collision_mask='water_tile'}) do
    closed[tile(t.position.x,t.position.y)]=true
  end
  for _,e in ipairs(surface.find_entities_filtered{area=area,type='cliff'}) do
    local b=e.bounding_box
    for x=math.floor(b.left_top.x),math.ceil(b.right_bottom.x)-1 do
      for y=math.floor(b.left_top.y),math.ceil(b.right_bottom.y)-1 do
        local k=tile(x,y)
        if k then closed[k]=true end
      end
    end
  end
  local start,goal=tile(from.x,from.y),tile(to.x,to.y)
  local gx,gy=goal%SIDE,math.floor(goal/SIDE)
  local function rest(k) return math.abs(k%SIDE-gx)+math.abs(math.floor(k/SIDE)-gy) end
  -- The tiles wait in lists by what the way through them costs at least; the newest of a list
  -- comes first.
  local cost,reached,done={[start]=0},{},{}
  local at,waiting=rest(start),1
  local lists={[at]={start}}
  while waiting>0 and not done[goal] do
    local list=lists[at]
    while list and list[1] and not done[goal] do
      local k=table.remove(list)
      waiting=waiting-1
      if not done[k] then
        done[k]=true
        local column=k%SIDE
        for _,n in ipairs{column<SIDE-1 and k+1 or false,column>0 and k-1 or false,k+SIDE,k-SIDE} do
          if n and n>=0 and n<SIDE*SIDE and not done[n] and not closed[n] then
            local c=cost[k]+1+(walls[n] and WALL or 0)
            if not cost[n] or c<cost[n] then
              cost[n],reached[n]=c,k
              local f=c+rest(n)
              lists[f]=lists[f] or {}
              table.insert(lists[f],n)
              waiting=waiting+1
            end
          end
        end
      end
    end
    lists[at]=nil
    at=at+1
  end
  if not done[goal] then return end
  local way,k={},goal
  while k do
    if walls[k] then table.insert(way,1,walls[k]) end
    k=reached[k]
  end
  return way
end

return dig
