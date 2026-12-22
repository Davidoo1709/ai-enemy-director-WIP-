-- The ground of a place: a square of `half` tiles from its middle to its wall,
-- or an outline of corners, all relative to the middle of the place.
local turn=require('kit.turn')
local area={}

-- How deep a spot lies in the place, negative outside.
function area.depth(place,x,y)
  if place.half then return place.half-math.max(math.abs(x),math.abs(y)) end
  local inside,near=false,math.huge
  local corners=place.outline
  local a=corners[#corners]
  for _,b in ipairs(corners) do
    local dx,dy=b[1]-a[1],b[2]-a[2]
    if (a[2]>y)~=(b[2]>y) and x<a[1]+(y-a[2])*dx/dy then inside=not inside end
    local along=math.max(0,math.min(1,((x-a[1])*dx+(y-a[2])*dy)/(dx*dx+dy*dy)))
    near=math.min(near,math.sqrt((x-a[1]-along*dx)^2+(y-a[2]-along*dy)^2))
    a=b
  end
  return inside and near or -near
end

-- From the middle to the farthest wall on each axis.
function area.reach(place)
  if place.half then return place.half,place.half end
  local rx,ry=0,0
  for _,corner in ipairs(place.outline) do rx,ry=math.max(rx,math.abs(corner[1])),math.max(ry,math.abs(corner[2])) end
  return rx,ry
end

function area.side(place,x,y)
  local rx,ry=area.reach(place)
  if math.abs(x)/rx>math.abs(y)/ry then return x>0 and 'east' or 'west' end
  return y>0 and 'south' or 'north'
end

-- The spot `deep` tiles behind the line, next to one on that side.
function area.behind(place,side,x,y,deep)
  if place.half then
    local out,depth=turn.OUT[side],place.half-deep
    local along=math.max(-depth,math.min(depth,x*-out[2]+y*out[1]))
    return out[1]*depth-out[2]*along,out[2]*depth+out[1]*along
  end
  local best,bx,by
  local corners=place.outline
  local a=corners[#corners]
  for _,b in ipairs(corners) do
    local dx,dy=b[1]-a[1],b[2]-a[2]
    local length=math.sqrt(dx*dx+dy*dy)
    local along=math.max(math.min(deep,length/2),math.min(length-math.min(deep,length/2),((x-a[1])*dx+(y-a[2])*dy)/length))
    for _,way in ipairs{-deep,deep} do
      local px,py=a[1]+(along*dx-way*dy)/length,a[2]+(along*dy+way*dx)/length
      local far=(px-x)^2+(py-y)^2
      if area.depth(place,px,py)>=deep-.5 and (not best or far<best) then best,bx,by=far,px,py end
    end
    a=b
  end
  return bx or x,by or y
end

return area
