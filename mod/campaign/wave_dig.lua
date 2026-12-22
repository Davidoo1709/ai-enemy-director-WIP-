-- How a wave gets through a closed line.
--
-- * It never stands before a wall. The engine looks for the way to a target behind walls for
--   every unit, and until it is found the units neither move nor strike back (field/dig). So a
--   wave that was sent, or walks home, and whose front neither moved nor hit anything for 60
--   ticks looks for the way in itself and tears down the walls on it, one after another and all of
--   it at the same one. Then its order goes on.
-- * It never stands under fire. Hits draw the units off their walk to a turret behind walls, and
--   they stand before those though the way of their order is open. So a wave that was sent goes
--   at the turret that has it in its reach, and then on (wave_orders.against). One on its walk to a
--   staging point that stands in such a reach, or before a wall, leaves for its target from there
--   (wave_dispatch.strike), and so does one on a trail march in a reach, for what it has found.
-- * It breaks in at one place. In an attack on an area every unit tears at another wall, and a
--   group that does takes no new order (wave_groups.pull_out). So a wave whose front hits a wall
--   in such an attack leaves it: it goes in the same way, and attacks what stands at its goal
--   one by one (wave_orders.instead). A front that waits for its support group waits no more. So
--   does one that razes a building and hits only walls instead (wave_watch).
-- * The way in is part of its plan: no breach calls the wave away from it (breach.suppresses),
--   while the first wall that falls calls the others.
--
-- wave.stands={x, y, tick} is where the front last was a tile away from the place before and
-- when, wave.struck the tick its front last hit something, wave.shot the same for its spitters and
-- artillery, which shoot over the wall while the others stand, wave.torn the tick it last hit a wall on
-- an order that is no attack on one thing, or beside what it razes, and wave.dug the tick it
-- last looked for a way in. One wave looks in a slot: storage.fed_waves.dug is the tick.
-- wave.met is true for the slot after it met a line.
local dig=require('field.dig')
local turret_cover=require('field.turret_cover')
local orders=require('campaign.wave_orders')
local order=require('campaign.target_order')
local roster=require('campaign.wave_roster')
local wave_log=require('campaign.wave_log')
local wave_registry=require('campaign.wave_registry')
local wave_steps=require('campaign.wave_steps')
local wave_dispatch=require('campaign.wave_dispatch')
local wave_completion=require('campaign.wave_completion')
local wave_groups=require('campaign.wave_groups')
local wave_dig={stand_ticks=60,again_ticks=300,near=28}

local STAND,AGAIN,NEAR=wave_dig.stand_ticks,wave_dig.again_ticks,wave_dig.near
-- The phases in which a wave is on a way.
local WALKS={staging=true,dispatched=true,breach=true,home=true}

-- The front neither moved nor hit anything for 60 ticks of its order.
local function stands(wave,tick)
  local p,last=wave.group.position,wave.stands
  if not last or (p.x-last.x)^2+(p.y-last.y)^2>=1 then
    last={x=p.x,y=p.y,tick=tick}
    wave.stands=last
  end
  -- It stood here before it got the order it has now (sets_out).
  if wave.met then
    wave.met=nil
    return true
  end
  if tick-math.max(last.tick,wave.ordered or tick,wave.struck or 0)<STAND then return false end
  -- What the spitters hit counts where nobody else is left.
  return tick-(wave.shot or 0)>=STAND or not orders.all_ranged(wave.group)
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

-- The seen turret nearest the unit that has it in its reach, or nil.
local function shooter(wave,unit)
  local best,nearest
  for _,t in ipairs(order.seen(storage.fed_combat,wave)) do
    local d=(t.position.x-unit.position.x)^2+(t.position.y-unit.position.y)^2
    if d<turret_cover.reach2(t) and (not best or d<nearest or d==nearest and t.id<best.id) then best,nearest=t,d end
  end
  return best
end

-- What the wave does in the place of its step: the attacks on the walls of its way, then what it came for;
-- where the way is open and it stands in the reach of a turret, the way to that turret, the attack on
-- it, and its step again. Nil where the step stands. Second the walls.
local function instead(wave,step,unit,torn)
  local s,goal=storage.fed_combat,orders.goal(step)
  -- An attack of an older save does not say where.
  local rest=goal and orders.instead(s,wave,step)
  local walls=goal and dig.walls(unit.surface,unit.position,ahead(unit.position,goal),not (rest[1] and rest[1].type=='attack'))
  if not (walls and (walls[1] or torn)) then
    local turret=shooter(wave,unit)
    rest=turret and turret.id~=step.target_id and orders.against(wave,turret) or {}
    if not rest[1] then return end
    walls=dig.walls(unit.surface,unit.position,ahead(unit.position,turret.position)) or {}
    rest[#rest+1]=step
  end
  local steps=orders.through(walls)
  for _,after in ipairs(rest) do steps[#steps+1]=after end
  return steps,walls
end

-- A wave on its walk to its staging point stands before a line, or one on a trail march in the reach
-- of a turret: it leaves for its target from there, the march for what it has found. True when it does.
local function sets_out(wave,unit,tick)
  local fired=shooter(wave,unit)~=nil
  if not fired then
    if wave.march then return false end
    local walls=dig.walls(unit.surface,unit.position,ahead(unit.position,orders.goal(wave.steps[wave.step])),true)
    if not (walls and walls[1]) then return false end
  end
  -- The way in is the next thing it looks for, in the next slot.
  wave.dug=nil
  wave_log.event(wave,'met',wave.group.position,nil,tick)
  wave_groups.pull_out(wave,function()
    if wave.march then return wave_completion.end_march(wave,tick) end
    wave_dispatch.strike(wave,tick,wave_dispatch.rules_now(tick))
  end)
  wave.met=true
  return true
end

-- Every slot of a wave: one that stands before a wall, or tears at a line, goes in.
function wave_dig.watch(wave,tick)
  local step=wave.steps[wave.step]
  local still=stands(wave,tick)
  if not (WALKS[wave.phase] and step and not step.dig) or wave.waiting or wave.release_due then return end
  local torn=wave.torn and wave.torn>=(wave.ordered or 0)
  -- A front that waits does not wait at a wall.
  if step.type=='stop' then
    if torn then wave_groups.pull_out(wave,function() wave_steps.next_step(wave,tick) end) end
    return
  end
  local s=wave_registry.state()
  if not (torn or still) or wave.dug and tick-wave.dug<AGAIN or s.dug==tick then return end
  wave.dug,s.dug=tick,tick
  local unit=middle(wave)
  if not unit then return end
  if (wave.phase=='staging' or wave.march) and sets_out(wave,unit,tick) then return end
  local steps,walls=instead(wave,step,unit,torn)
  if not steps then return end
  table.remove(wave.steps,wave.step)
  for i,new in ipairs(steps) do table.insert(wave.steps,wave.step+i-1,new) end
  if walls[1] then wave_log.event(wave,'dig',walls[1].position,#walls,tick) end
  wave_groups.pull_out(wave,function() wave_steps.advance(wave,tick) end)
end

return wave_dig
