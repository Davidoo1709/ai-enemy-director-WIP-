-- How a wave gets through a closed line.
--
-- * It never stands before one. The engine looks for the way to a target behind a line for
--   every unit, and until it is found the units neither move nor strike back (field/dig). So a
--   wave that was sent, or walks home, and whose front neither moved nor hit anything for 60
--   ticks looks for the way in itself and tears down what is in it, one thing after another and all of
--   it at the same one. Then its order goes on.
-- * It never stands under fire. Hits draw the units off their walk to a turret behind a line, and
--   they stand before that though the way of their order is open. So a wave that was sent goes
--   at the turret that has it in its reach, and then on (wave_orders.against). One on its walk to a
--   staging point that stands in such a reach, or before a line, leaves for its target from there
--   (wave_dispatch.strike), and so does one on a trail march in a reach, for what it has found.
-- * It breaks in at one place. In an attack on an area every unit tears at another thing, and a
--   group that does takes no new order (wave_groups.pull_out). So a wave whose front hits a wall, or a
--   building that is not what it came for, in such an attack leaves it: it goes in the same way, and attacks
--   what stands at its goal one by one (wave_orders.instead). A front that waits for its support
--   group waits no more. So does one that razes a building and hits only others instead (wave_watch).
-- * It tries twice. Where it makes no headway for 1,200 ticks (wave_watch), or its front stands and hits
--   nothing for 200, it looks for a way in that keeps 8 tiles from there. When that
--   fails as well, or there is none, it is barred: it attacks the area of its target,
--   where the engine finds what it can, and what it gives up then counts toward its way home. The clocks of
--   its fight run on over the whole way in. Once it has razed something behind the line it may try again.
-- * The way in is part of its plan: no breach calls the wave away from it, while the
--   first wall that falls calls the others.
--
-- wave.stands={x, y, tick} is where the front last was a tile away from the place before and
-- when, wave.struck the tick its front last hit something, wave.shot the same for its spitters and
-- artillery, which shoot over the line while the others stand, wave.torn the tick it last hit a wall on
-- an order that is no attack on one thing, or beside what it attacks, and wave.dug the tick it
-- last looked for a way in. One search runs in a slot, whatever the number of waves:
-- storage.fed_waves.dug is its tick. wave.met is true for the slot after its order changed where it stood.
-- wave.breakin={shut={place}, failed=the ways that failed, open=how often the way was open and it stood
-- under fire all the same, barred=true}.
local dig=require('field.dig')
local contacts=require('field.contact_map')
local deadlines=require('field.deadlines')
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
local wave_dig={stand_ticks=60,again_ticks=300,unhit_ticks=200,near=28,ways=2,apart=8}

local STAND,AGAIN,UNHIT=wave_dig.stand_ticks,wave_dig.again_ticks,wave_dig.unhit_ticks
local NEAR,WAYS,APART=wave_dig.near,wave_dig.ways,wave_dig.apart
local SENT=wave_registry.sent_phases
-- The phases in which a wave is on a way.
local WALKS={staging=true,dispatched=true,breach=true,home=true}

-- The tick the front hit something last. What its spitters hit counts where nobody else is left.
local function last_hit(wave)
  return math.max(wave.struck or 0,orders.all_ranged(wave.group) and wave.shot or 0)
end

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
  return tick-math.max(last.tick,wave.ordered or 0)>=STAND and tick-last_hit(wave)>=STAND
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

-- The seen turret nearest the unit that has it in its reach and that the wave has not given up, or nil.
local function shooter(wave,unit)
  local best,nearest
  for _,t in ipairs(order.seen(storage.fed_combat,wave)) do
    local d=(t.position.x-unit.position.x)^2+(t.position.y-unit.position.y)^2
    if d<turret_cover.reach2(t) and not orders.passed_over(wave,t) and (not best or d<nearest or d==nearest and t.id<best.id) then best,nearest=t,d end
  end
  return best
end

-- What tears down the way in from the unit toward the place (field/dig), a building at the price of the
-- walk the front could make meanwhile. What stands near a way that failed is out.
local function way_in(wave,unit,goal,wide)
  local felling,pace=order.felling(roster.units(wave)),deadlines.pace(wave.group.members)
  local function price(proto)
    local ticks=felling(proto)
    return ticks and ticks*pace
  end
  return dig.way(unit.surface,unit.position,ahead(unit.position,goal),{layers=unit.prototype.collision_mask.layers,
    forces=contacts.hostile_forces(unit),price=price,wide=wide,shut=wave.breakin and wave.breakin.shut,apart=APART})
end

local function record(wave)
  wave.breakin=wave.breakin or {shut={},failed=0,open=0}
  return wave.breakin
end

-- The steps take the place of the current one, and the wave gets the first of them out of its fight.
local function go_on(wave,steps,tick)
  table.remove(wave.steps,wave.step)
  for i,step in ipairs(steps) do table.insert(wave.steps,wave.step+i-1,step) end
  wave_groups.pull_out(wave,function() wave_steps.advance(wave,tick) end)
end

-- The wave found no way in: no attack on one thing, before which it would stand, but the area of
-- its target; a walk is left out.
local function barred(wave,tick)
  local step=wave.steps[wave.step]
  record(wave).barred=true
  if step.type=='go_to' and wave.steps[wave.step+1] then return go_on(wave,{},tick) end
  go_on(wave,{orders.around(step)},tick)
end

-- The way in failed at its current step: what is left of it goes, and the wave looks for another
-- in the next slot, or is barred. With done it is, and the caller gives it its next order.
function wave_dig.fail(wave,tick,done)
  local step=wave.steps[wave.step]
  local b=record(wave)
  b.failed,b.shut[#b.shut+1]=b.failed+1,{x=step.position.x,y=step.position.y}
  wave_log.event(wave,'gave_up',wave.group.position,nil,tick)
  repeat
    table.remove(wave.steps,wave.step)
    step=wave.steps[wave.step]
  until not (step and step.dig)
  b.barred=done or b.failed>=WAYS or nil
  if done then return end
  if b.barred and step and SENT[wave.phase] then return barred(wave,tick) end
  -- The next way gets its own 1,200 ticks, but not its own 3,600 at walls.
  if wave.siege then wave.siege.from=tick end
  if not b.barred then wave.dug,wave.met=nil,true end
  wave_groups.pull_out(wave,function() wave_steps.advance(wave,tick) end)
end

-- What the wave does in the place of its step: the way in, then what it came for;
-- where the way is open and it stands in the reach of a turret, the attack on that, to which it
-- looks for the way in the next slot, and its step again. False where it is barred, nil where the step stands.
local function instead(wave,step,unit,torn,tick)
  local goal=orders.goal(step)
  -- An attack of an older save does not say where.
  if not goal then return end
  local rest=orders.instead(storage.fed_combat,wave,step)
  local way=way_in(wave,unit,goal,not (rest[1] and rest[1].type=='attack'))
  if way and (way[1] or torn) then
    local steps=orders.through(way,rest[1] or step)
    for _,after in ipairs(rest) do steps[#steps+1]=after end
    return steps,way
  end
  local turret=shooter(wave,unit)
  if not turret then return end
  local steps=turret.id~=step.target_id and orders.against(wave,turret) or {}
  if steps[1] then
    steps[2],wave.met,wave.dug=step,true,nil
    return steps,{}
  end
  -- It stands before that turret already: the engine may still find the way, but not for ever.
  local b=record(wave)
  b.open=b.open+1
  if not way or b.open>=WAYS then return false end
  wave.dug=tick-AGAIN+UNHIT
end

-- A wave on its walk to its staging point stands before a line, or one on a trail march in the reach
-- of a turret: it leaves for its target from there, the march for what it has found. True when it does.
-- One that tears at a line beside an open way gets its walk again.
local function sets_out(wave,unit,torn,tick)
  if not shooter(wave,unit) then
    if wave.march then return false end
    local way=way_in(wave,unit,orders.goal(wave.steps[wave.step]),true)
    if not (way and way[1]) then
      if torn and way then wave_groups.pull_out(wave,function() wave_steps.advance(wave,tick) end) end
      return true
    end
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

-- Every slot of a wave: one that stands before a line, or tears at it, goes in.
function wave_dig.watch(wave,tick)
  local step=wave.steps[wave.step]
  local still=stands(wave,tick)
  if not (WALKS[wave.phase] and step) or wave.waiting or wave.release_due then return end
  if step.dig then
    if still and tick-math.max(wave.ordered,last_hit(wave))>=UNHIT then wave_dig.fail(wave,tick) end
    return
  end
  local torn=wave.torn and wave.torn>=(wave.ordered or 0)
  -- A front that waits does not wait at a line.
  if step.type=='stop' then
    if torn then wave_groups.pull_out(wave,function() wave_steps.next_step(wave,tick) end) end
    return
  end
  if wave.breakin and wave.breakin.barred then
    if still and SENT[wave.phase] and not wave.march and not orders.by_area(step) and orders.goal(step) then barred(wave,tick) end
    return
  end
  local s=wave_registry.state()
  if not (torn or still) or wave.dug and tick-wave.dug<AGAIN or s.dug==tick then return end
  wave.dug,s.dug=tick,tick
  local unit=middle(wave)
  if not unit then return end
  if (wave.phase=='staging' or wave.march) and sets_out(wave,unit,torn,tick) then return end
  local steps,way=instead(wave,step,unit,torn,tick)
  if steps==false then return SENT[wave.phase] and barred(wave,tick) end
  if not steps then return end
  if way[1] then wave_log.event(wave,'dig',way[1].position,#way,tick) end
  go_on(wave,steps,tick)
end

return wave_dig
