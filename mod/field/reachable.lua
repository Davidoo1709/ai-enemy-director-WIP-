-- Which of several places a group gets to from where it stands without tearing anything down: one search for all of them.
--
-- A wave that found no way in at one target went for the next by worth, and stood before the same line again. The way in
-- (field/dig) is a search for one target near by; this one floods the ground once, in cells of 2 by 2 tiles, over
-- the box that holds the group and all the places. A cell is open when no building of the forces that the units
-- collide with, no cliff and no ground they cannot walk on lies in it. So a hole of 3 tiles is open, as for a group, and one of a
-- single tile is not. A way that leads out of the box is not found: who asks may prefer what is reached, but must not
-- take the rest for out of reach.
--
-- The work has an end: a box has at most 72 by 72 cells, the places lie within 64 tiles of the group, and with more than
-- 1,500 buildings, or 4,000 tiles that the units cannot walk on, in it nothing is said.
local reachable={buildings=1500,tiles=4000}

local BUILDINGS,TILES,CELL,EDGE=reachable.buildings,reachable.tiles,2,8
-- A group gets at a building from a cell that lies within so many tiles of it.
local BESIDE=2

-- For each of the places {position=, size=the tiles of its longer side} whether the group at the point reaches it; nil for a
-- box too full to look at, or a group without open ground beside it. about={layers=the collision layers of the units, forces=those they fight}.
function reachable.reached(surface,from,places,about)
  local x1,y1,x2,y2=from.x,from.y,from.x,from.y
  for _,place in ipairs(places) do
    local p=place.position
    x1,y1,x2,y2=math.min(x1,p.x),math.min(y1,p.y),math.max(x2,p.x),math.max(y2,p.y)
  end
  local left,top=math.floor((x1-EDGE)/CELL),math.floor((y1-EDGE)/CELL)
  local w,h=math.ceil((x2+EDGE)/CELL)-left,math.ceil((y2+EDGE)/CELL)-top
  local area={{left*CELL,top*CELL},{(left+w)*CELL,(top+h)*CELL}}
  local standing={area=area,force=about.forces,collision_mask=about.layers}
  local water={area=area,collision_mask=about.layers}
  if surface.count_entities_filtered(standing)>BUILDINGS or surface.count_tiles_filtered(water)>TILES then return end
  -- The cells that the box from the one corner to the other lies in, cut to the area.
  local function cells(ax,ay,bx,by)
    return math.max(0,math.floor(ax/CELL)-left),math.max(0,math.floor(ay/CELL)-top),
      math.min(w-1,math.ceil(bx/CELL)-1-left),math.min(h-1,math.ceil(by/CELL)-1-top)
  end
  local closed={}
  local function close(ax,ay,bx,by)
    local a,b,c,d=cells(ax,ay,bx,by)
    for y=b,d do
      for x=a,c do closed[y*w+x]=true end
    end
  end
  for _,e in ipairs(surface.find_entities_filtered(standing)) do
    if e.prototype.is_building then
      local p,half,tall=e.position,e.tile_width/2,e.tile_height/2
      close(p.x-half,p.y-tall,p.x+half,p.y+tall)
    end
  end
  for _,e in ipairs(surface.find_entities_filtered{area=area,type='cliff'}) do
    local b=e.bounding_box
    close(b.left_top.x,b.left_top.y,b.right_bottom.x,b.right_bottom.y)
  end
  for _,t in ipairs(surface.find_tiles_filtered(water)) do
    local p=t.position
    close(p.x,p.y,p.x+1,p.y+1)
  end
  local list,reached={},{}
  local function reach(x,y)
    local k=y*w+x
    if x>=0 and y>=0 and x<w and y<h and not (closed[k] or reached[k]) then
      reached[k]=true
      list[#list+1]=k
    end
  end
  -- Pressed to a wall it stands in a closed cell: then it starts from the one on its own side of the wall.
  local sx,sy=from.x/CELL-left,from.y/CELL-top
  local x,y=math.floor(sx),math.floor(sy)
  reach(x,y)
  if not list[1] then
    local dx,dy=sx-x-.5,sy-y-.5
    local across,along={x+(dx<0 and -1 or 1),y},{x,y+(dy<0 and -1 or 1)}
    if math.abs(dx)<math.abs(dy) then across,along=along,across end
    reach(across[1],across[2])
    if not list[1] then reach(along[1],along[2]) end
  end
  if not list[1] then return end
  local i=1
  while list[i] do
    local k=list[i]
    local x,y=k%w,math.floor(k/w)
    reach(x+1,y)
    reach(x-1,y)
    reach(x,y+1)
    reach(x,y-1)
    i=i+1
  end
  local answer={}
  for n,place in ipairs(places) do
    local p,half=place.position,place.size/2+BESIDE
    local a,b,c,d=cells(p.x-half,p.y-half,p.x+half,p.y+half)
    answer[n]=false
    for y=b,d do
      for x=a,c do answer[n]=answer[n] or reached[y*w+x]==true end
    end
  end
  return answer
end

return reachable
