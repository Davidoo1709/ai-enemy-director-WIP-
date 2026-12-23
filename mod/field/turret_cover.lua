-- What turrets cover: points and walks inside the reach of a list of turrets, plain or with a
-- margin around it. A turret here is a row with its position and its reach.
local plane=require('field.plane')
local exposure=require('field.walk_exposure')
local turret_cover={}

local slack=plane.slack
-- A trip keeps its caution margin of reach + 8 tiles from every seen turret,
-- reach + 16 when every heading has a recent loss; "reach + 8" in the modules of the
-- trail means the trip's margin. A weak point stays clear of reach + 8 tiles in any case, and
-- from the first line it meets on so does every trip: from reach + 16 it would not see one of
-- lasers.
turret_cover.margin,turret_cover.wide_margin,turret_cover.weak_margin=8,16,8
-- Turrets within 6 tiles of each other are one cluster: paired turrets and second rows.
turret_cover.cluster=6
local weak_margin=turret_cover.weak_margin

-- A turret's reach plus the given margin. The trip cuts the reach of one that
-- stands inside the margin of the nest below zero (trail.begin): it then
-- covers nothing.
function turret_cover.radius(turret,extra) return math.max(0,turret.reach+extra) end

-- A seen turret covers a point within its reach plus the given margin (turret_cover.radius). A
-- base asks this for many cards and turrets at once, so the distance is worked out in place.
function turret_cover.covers(turrets,p,extra)
  for _,turret in ipairs(turrets) do
    local at,reach=turret.position,turret.reach+extra
    local dx,dy=at.x-p.x,at.y-p.y
    if reach>0 and dx*dx+dy*dy<reach*reach-slack then return true end
  end
  return false
end

-- A weak point is covered once a seen turret's reach comes within 8 tiles.
function turret_cover.covered(defenses,p) return turret_cover.covers(defenses,p,weak_margin) end
-- A point lies within a seen turret's reach.
function turret_cover.in_reach(turrets,p) return turret_cover.covers(turrets,p,0) end
-- The squared distance below which a point lies within the one turret's reach.
function turret_cover.reach2(turret) return turret_cover.radius(turret,0)^2-slack end
-- The seen turrets whose reach comes within the margin of a straight walk along the path,
-- in their order; with a limit nil once there are more than so many. A wave that looks
-- around asks this for every turret and target, so the distance is worked out in place.
function turret_cover.near_walk(turrets,path,margin,limit)
  local legs,list={},{}
  for i=1,#path-1 do
    local a,b=path[i],path[i+1]
    local dx,dy=b.x-a.x,b.y-a.y
    local square=dx*dx+dy*dy
    -- A leg without a length is the start of the next.
    if square>0 or i==#path-1 then legs[#legs+1]={x=a.x,y=a.y,dx=dx,dy=dy,square=square} end
  end
  for _,turret in ipairs(turrets) do
    local p=turret.position
    local x,y,reach=p.x,p.y,(turret.reach+margin)^2
    for _,leg in ipairs(legs) do
      local ox,oy,dx,dy,square=x-leg.x,y-leg.y,leg.dx,leg.dy,leg.square
      local f=ox*dx+oy*dy
      if f>=square then ox,oy=ox-dx,oy-dy
      elseif f>0 then ox,oy=ox-dx*f/square,oy-dy*f/square end
      if ox*ox+oy*oy<reach then
        list[#list+1]=turret
        if limit and #list>limit then return end
        break
      end
    end
  end
  return list
end
-- The seen turrets whose reach a straight walk along the path enters.
function turret_cover.exposure(turrets,path)
  local count=0
  for _,turret in ipairs(turrets) do
    for i=1,#path-1 do
      if exposure.dist2(turret.position,path[i],path[i+1])<turret.reach^2-slack then
        count=count+1
        break
      end
    end
  end
  return count
end

-- The straight way from a to b keeps reach + 8 tiles from every seen turret.
function turret_cover.open_way(turrets,a,b)
  for _,turret in ipairs(turrets) do
    if exposure.dist2(turret.position,a,b)<turret_cover.radius(turret,weak_margin)^2-slack then return false end
  end
  return true
end

return turret_cover
