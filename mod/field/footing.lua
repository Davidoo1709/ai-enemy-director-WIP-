-- Where a scout can stand: ground, water and what it sees from its place, and the free place
-- beside a point that something stands on. All of it is read on the unit's surface in chunks
-- that are generated.
local plane=require('field.plane')
local units=require('campaign.brood_units')
local walker=require('field.walker')
local footing={}

local dist2,dot,slack=plane.dist2,plane.dot,plane.slack
-- What stands on a point the scout walks to is passed by at most 4 tiles beside it.
local beside_reach=4

function footing.ground(unit,p)
  local surface=unit.surface
  return surface.is_chunk_generated{x=math.floor(p.x/32),y=math.floor(p.y/32)}
    and not surface.entity_prototype_collides(unit.name,p,false)
end

-- Water the unit cannot stand in. What stands in water that it wades through is no water.
function footing.water(unit,p)
  return unit.surface.is_chunk_generated{x=math.floor(p.x/32),y=math.floor(p.y/32)} and not footing.ground(unit,p)
    and walker.barred(unit.surface.get_tile(math.floor(p.x),math.floor(p.y)),unit.name)
end

-- A point the scout sees from where it stands, and one it can stand on as well.
function footing.in_sight(unit,p) return dist2(unit.position,p)<=units.sight(unit)^2+slack end
function footing.standing(unit,p) return footing.in_sight(unit,p) and footing.ground(unit,p) end

-- Where the scout walks to for a point: the point itself, or where a tree, a rock, a cliff
-- or a building stands on it the nearest free place beside it that passes the test, if
-- given. Nil out of the scout's sight, and in water, which has a shore to follow.
local beside={}
for y=-beside_reach,beside_reach do
  for x=-beside_reach,beside_reach do
    if x*x+y*y<=beside_reach^2 and (x~=0 or y~=0) then beside[#beside+1]={x=x,y=y} end
  end
end
table.sort(beside,function(a,b)
  local da,db=dot(a,a),dot(b,b)
  if da~=db then return da<db end
  return a.y<b.y or a.y==b.y and a.x<b.x
end)
function footing.at(unit,p,test)
  if not footing.in_sight(unit,p) then return end
  if footing.ground(unit,p) then return (not test or test(p)) and p or nil end
  if footing.water(unit,p) then return end
  for _,off in ipairs(beside) do
    local q={x=p.x+off.x,y=p.y+off.y}
    if footing.standing(unit,q) and (not test or test(q)) then return q end
  end
end

return footing
