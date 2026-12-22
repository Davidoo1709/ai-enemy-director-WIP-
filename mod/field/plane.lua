-- Points and directions on the map: distances, headings in degrees (0 is east, 90 south) and
-- the point a way leads to. Pure arithmetic.
local plane={}

-- Rounding room for a walk that runs exactly at the margin of a turret.
plane.slack=1e-6

function plane.point(p) return {x=p.x,y=p.y} end
function plane.dist2(a,b) return (a.x-b.x)^2+(a.y-b.y)^2 end
function plane.dot(a,b) return a.x*b.x+a.y*b.y end
function plane.gap(a,b) return math.abs((a-b+180)%360-180) end
function plane.bearing(a,b) return math.deg(math.atan2(b.y-a.y,b.x-a.x))%360 end

function plane.toward(from,heading,length)
  local r=math.rad(heading)
  return {x=from.x+length*math.cos(r),y=from.y+length*math.sin(r)}
end

return plane
