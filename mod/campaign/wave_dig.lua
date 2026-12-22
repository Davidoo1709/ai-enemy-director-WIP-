-- How a wave gets through a closed line.
--
-- * It never stands before a wall. The engine looks for the way to a target behind walls for
--   every unit, and until it is found the units neither move nor strike back (field/dig). So a
--   wave that was sent and whose front neither moved nor hit anything for 60 ticks looks for the
--   way in itself and tears down the walls on it, one after another and all of it at the same
--   one. Then its order goes on.
-- * It breaks in at one place. In an attack on an area every unit tears at another wall, and a
--   group that does takes no new order (wave_groups.pull_out). So a wave whose front hits a wall
--   in such an attack leaves it: it goes in the same way, and attacks what stands at its goal
--   one by one (wave_orders.instead). A front that waits for its support group waits no more.
-- * The way in is part of its plan: no breach calls the wave away from it (breach.suppresses),
--   while the first wall that falls calls the others.
--
-- wave.stands={x, y, tick} is where the front last was a tile away from the place before and
-- when, wave.struck the tick its front last hit something, wave.torn the tick it last hit a wall on
-- an order that is no attack on one thing, and wave.dug the tick it last looked for a way in. One
-- wave looks in a slot: storage.fed_waves.dug is the tick.
local dig=require('field.dig')
local orders=require('campaign.wave_orders')
local roster=require('campaign.wave_roster')
local wave_log=require('campaign.wave_log')
local wave_registry=require('campaign.wave_registry')
local wave_steps=require('campaign.wave_steps')
local wave_groups=require('campaign.wave_groups')
local wave_dig={stand_ticks=60,again_ticks=300,near=28}

local STAND,AGAIN,NEAR=wave_dig.stand_ticks,wave_dig.again_ticks,wave_dig.near
local SENT=wave_registry.sent_phases

-- The front neither moved nor hit anything for 60 ticks of its order.
local function stands(wave,tick)
  local p,last=wave.group.position,wave.stands
  if not last or (p.x-last.x)^2+(p.y-last.y)^2>=1 then
    last={x=p.x,y=p.y,tick=tick}
    wave.stands=last
  end
  return tick-math.max(last.tick,wave.ordered or tick,wave.struck or 0)>=STAND
end

-- The member of the front that stands nearest its centre: the centre itself may lie in a
-- wall or behind it.
local function middle(wave)
  local p,best,nearest=wave.group.position
  for _,unit in ipairs(roster.among(wave,{wave.group})) do
    local d=(unit.position.x-p.x)^2+(unit.position.y-p.y)^2
    if not best or d<nearest then best,nearest=unit,d end
  end
  return best
end

-- The goal, or the place 28 tiles on the way there: the search is a small one.
local function ahead(from,goal)
  local d=math.sqrt((goal.x-from.x)^2+(goal.y-from.y)^2)
  if d<=NEAR then return goal end
  return {x=from.x+(goal.x-from.x)*NEAR/d,y=from.y+(goal.y-from.y)*NEAR/d}
end

-- Every slot of a wave: one that stands before a wall, or tears at a line, goes in. True when
-- it got new orders.
function wave_dig.watch(wave,tick)
  local step=wave.steps[wave.step]
  local still=stands(wave,tick)
  if not (SENT[wave.phase] and step and not step.dig) or wave.waiting or wave.release_due then return false end
  local torn=wave.torn and wave.torn>=(wave.ordered or 0)
  -- A front that waits does not wait at a wall.
  if step.type=='stop' then
    if torn then wave_groups.pull_out(wave,function() wave_steps.next_step(wave,tick) end) end
    return torn or false
  end
  local s=wave_registry.state()
  if not (torn or still) or wave.dug and tick-wave.dug<AGAIN or s.dug==tick then return false end
  wave.dug,s.dug=tick,tick
  -- An attack of an older save does not say where.
  local unit,goal=middle(wave),orders.goal(step)
  local walls=unit and goal and dig.walls(unit.surface,unit.position,ahead(unit.position,goal))
  if not walls or not (walls[1] or torn) then return false end
  local steps,rest=orders.through(walls),orders.instead(storage.fed_combat,wave,step)
  table.remove(wave.steps,wave.step)
  for _,after in ipairs(rest) do steps[#steps+1]=after end
  for i,new in ipairs(steps) do table.insert(wave.steps,wave.step+i-1,new) end
  if walls[1] then wave_log.event(wave,'dig',walls[1].position,#walls,tick) end
  wave_groups.pull_out(wave,function() wave_steps.advance(wave,tick) end)
  return true
end

return wave_dig
