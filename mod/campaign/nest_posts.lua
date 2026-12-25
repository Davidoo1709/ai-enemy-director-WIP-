-- Where an animal that waits at its nest stands: a post of its own, among the inhabitants.
--
-- * The posts of a nest are looked for around it in the order of the seeds of a sunflower, the nearest
--   first, so that no ring forms: from 7 tiles off, and up to 28 where many stand on little ground.
-- * A post is free when nobody of the same base has one within 4 tiles: the nests of a base stand side by side. A
--   circle of 6 tiles then holds about 8 animals, where a clutch that stayed as it hatched had 19 and more.
-- * It is on ground that joins the nest, and out of the reach of every turret its base knows.
local walker=require('field.walker')
local turret_cover=require('field.turret_cover')
local nest_posts={apart=4,near=7,far=28}

local APART,NEAR,FAR=nest_posts.apart,nest_posts.near,nest_posts.far
-- The n-th seed lies GROWTH times the root of n from the centre, turned by the golden angle from the one before.
local GROWTH,TURN=2,math.pi*(3-math.sqrt(5))
-- A tree or a rock on the post moves it so far at most.
local SEARCH=2

-- Ground the unit can walk on joins the position to the nest's edge, checked tile by tile along the straight
-- line: a unit across water (on a lake island, say) could never walk home.
function nest_posts.joined(surface,name,c,inner,pos)
  local dx,dy=pos.x-c.x,pos.y-c.y
  local d=math.sqrt(dx*dx+dy*dy)
  for step=inner,d,1 do
    if walker.barred(surface.get_tile(math.floor(c.x+dx*step/d),math.floor(c.y+dy*step/d)),name) then return false end
  end
  return not walker.barred(surface.get_tile(math.floor(pos.x),math.floor(pos.y)),name)
end

local function free(taken,p)
  for _,q in ipairs(taken) do
    if (q.x-p.x)^2+(q.y-p.y)^2<APART^2 then return false end
  end
  return true
end

-- The first free post of the nest for a unit of the name, or nil, and the seed after it. taken holds the posts of the
-- others of its base, turrets those the base knows as standing. from is the seed at which the search begins: who looks
-- for the posts of many units in one tick goes on where the one before ended.
function nest_posts.find(nest,name,taken,turrets,from)
  local surface,c,inner=nest.surface,nest.position,nest.prototype.radius
  local last=math.floor((FAR/GROWTH)^2)
  for n=from or math.ceil((NEAR/GROWTH)^2),last do
    local r,angle=GROWTH*math.sqrt(n),n*TURN
    local spot={x=c.x+r*math.cos(angle),y=c.y+r*math.sin(angle)}
    if free(taken,spot) then
      local p=surface.find_non_colliding_position(name,spot,SEARCH,.5)
      if p and free(taken,p) and not turret_cover.in_reach(turrets,p) and nest_posts.joined(surface,name,c,inner,p) then
        return {x=p.x,y=p.y},n+1
      end
    end
  end
  return nil,last+1
end

return nest_posts
