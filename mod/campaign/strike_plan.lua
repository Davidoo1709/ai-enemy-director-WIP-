-- What the waves of one strike share where many bases strike one place together (wave_cycle, a large factory): the
-- target, the way there and the plan of the attack. The first wave that needs one of them works it out, with what its base
-- and itself know, and the others go by it. So a strike of twenty waves costs one choice of a target, one search for a
-- way and one plan, and it goes in at one point of the line.
--
-- * They wait for each other side by side: each has its own place beside the staging point (strike_plan.place), so that
--   no group finds the ground taken by the one before it. From there all of them go over the staging point.
-- * What a wave learns on its way changes its own plan as ever (wave_march.replan), but none of them leaves the way
--   for another one.
--
-- storage.fed_strikes={[id]={ends=the tick from which nobody waits, target=, staging=, places=how many stand there,
-- option=the plan (target_order.options)}}. A wave names its strike in wave.blow.shared.
local turret_cover=require('field.turret_cover')
local strike_plan={}

-- The places beside the staging point: so many tiles apart, so many in a row.
local APART,ROW=20,5
-- A plan is kept so long after the strike should be over: the last of its waves may still be on their way.
local KEPT=7200

function strike_plan.open(id,target,ends,tick)
  local list=storage.fed_strikes or {}
  storage.fed_strikes=list
  for old,row in pairs(list) do
    if tick>row.ends+KEPT then list[old]=nil end
  end
  list[id]={ends=ends,target=target}
end

-- The plan of the wave's strike, or nil.
function strike_plan.of(wave)
  return wave.blow and wave.blow.shared and storage.fed_strikes and storage.fed_strikes[wave.blow.id]
end

-- The next free place beside the staging point: a row across the walk to the goal, from its middle outward, and
-- more rows behind it. seen are the turrets that nobody waits under. The staging point itself where a place is none.
function strike_plan.place(plan,goal,name,seen)
  local n=plan.places or 0
  plan.places=n+1
  local p=plan.staging
  local dx,dy=p.x-goal.x,p.y-goal.y
  local length=math.sqrt(dx*dx+dy*dy)
  if n==0 or length==0 then return p end
  local side,back=math.ceil(n%ROW/2)*(n%ROW%2==0 and -1 or 1)*APART,math.floor(n/ROW)*APART
  dx,dy=dx/length,dy/length
  local surface=game.surfaces.nauvis
  local q=surface.find_non_colliding_position(name,{x=p.x+dx*back-dy*side,y=p.y+dy*back+dx*side},APART/2,1)
  if not q or not surface.is_chunk_generated{x=math.floor(q.x/32),y=math.floor(q.y/32)} or turret_cover.in_reach(seen,q) then return p end
  return {x=q.x,y=q.y}
end

return strike_plan
