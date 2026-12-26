-- What a wave on its way does about what it meets there: the turrets it learns of, and those that shoot at it.
--
-- * Re-plan (5.2.14 point 6): a wave on an attack plan that saw a new turret works out its way again, and one
--   on its walk to a staging point its walk.
-- * The march. A wave that was sent is deaf on its walks (wave_orders.walk_distraction), so the Director answers for it,
--   with one decision for the whole wave. Under the fire of a turret:
--   - it learns of a turret that neither it nor its base knew from the member that is hit, and asks for
--     another way at once, still at most once per 120 ticks. Where there is none it walks on;
--   - until a tenth of the slots it left with is lost within 900 ticks it walks on: its plan knew the others. The
--     count starts anew once nobody has hit it for 200 ticks, but a quarter lost on one march is as good as a
--     tenth: else it could die gun by gun;
--   - after that as well while it gets on and its walk leads out of the fire, or ends, within 24 tiles: a
--     turret fells a tenth in seconds, about as long as a wave takes to leave its reach. Its spitters, which walk
--     behind it, must get out as well where they were hit, and nobody gets out of the fire of a turret that hits
--     them from beyond all they know;
--   - else it breaks in where it stands: the turrets that have it under fire, then what it came for,
--     through the hole of its plan if it has one (wave_orders.break_in). Once: after that it is an attack like any
--     other, and its walks fight back.
--   One that stands under fire breaks in at once (wave_dig), and so nobody stands deaf before a turret.
-- * Somebody who follows it. A player on foot or in a vehicle holds no place that a way could keep out of. Once such
--   fire has cost the wave a tenth it turns on him: its walks fight back until nobody hit it for 200 ticks, or a turret did.
--   Then it is deaf again. What both cost counts on meanwhile, and once a turret hits it with a tenth lost it breaks in:
--   beside his guns a player would else turn it to and fro until it is dead.
-- * Artillery that covers all the country decides nothing: the wave walks on.
--
-- wave.march_loss={tick, slots, left} is what the wave had as the count began, and left what it had as its march
-- did, wave.broke the tick it broke in, support.stands={x, y, tick} where its support group was when it last came on,
-- wave.answers=true while it turns on somebody. The steps of an older save fight back as they were given.
local turret_cover=require('field.turret_cover')
local orders=require('campaign.wave_orders')
local notes=require('campaign.wave_notes')
local order=require('campaign.target_order')
local roster=require('campaign.wave_roster')
local chain=require('campaign.wave_chain')
local wave_log=require('campaign.wave_log')
local wave_registry=require('campaign.wave_registry')
local wave_steps=require('campaign.wave_steps')
local wave_dispatch=require('campaign.wave_dispatch')
local wave_groups=require('campaign.wave_groups')
local work=require('campaign.work_phases')
local wave_march={out=24,loss_ticks=900,stand_ticks=60}

local OUT,LOSS_TICKS,STAND=wave_march.out,wave_march.loss_ticks,wave_march.stand_ticks
local LULL,RESTAGES,REPLAN_TICKS=wave_steps.lull_ticks,wave_dispatch.restages,order.replan_ticks

-- A wave on its walk to a staging point saw that a line its base knows goes on across that
-- walk (orders.met): it stages again (restage). A called clutch, which goes where its wave
-- goes, and a wave that moves no more for its target walk on to the same point round what
-- they know.
local function walk_anew(wave,tick)
  if not orders.met(storage.fed_combat,wave) then return end
  if not wave.clutch and (wave.restaged or 0)<RESTAGES and wave_dispatch.restage(wave,tick) then return end
  wave.steps,wave.step=orders.walk(wave,wave.staging,'by_damage'),1
  wave_steps.advance(wave,tick)
end

-- Re-plan (5.2.14 point 6): a wave on an attack plan whose members saw a new
-- turret works out its corridor again, at most once per 120 ticks; the
-- focus steps replace its plan from the first plan step not yet done. A
-- running step is replaced by a new order only when the first focus step is
-- another one: an attack on the same turret runs on, its repair watch
-- included, and a leg to the same place does as well. One on its walk to a staging point
-- looks at that walk again as often.
function wave_march.replan(wave,tick)
  if not wave.replan or (wave.replanned and tick-wave.replanned<REPLAN_TICKS) or not work.claim(tick) then return end
  wave.replan,wave.replanned=nil,tick
  if wave.phase=='staging' then return walk_anew(wave,tick) end
  local first
  for i=wave.step,#wave.steps do
    if wave.steps[i].plan then
      first=i
      break
    end
  end
  local steps=first and orders.replan(storage.fed_combat,wave,wave.steps[first],tick)
  if not steps then return end
  -- On its march under fire a wave leaves its walk for an attack by the decision about that fire alone (wave_march.watch):
  -- a turret that one hit made known, and that no way leads round, is passed until it has cost a tenth.
  local gun=wave.fire and wave.fire.gun
  if first==wave.step and orders.strikes(steps[1]) and gun and tick-gun<=LULL and orders.marches(wave) then return end
  local old,new=wave.steps[first],steps[1]
  local from,to=old.to or old.destination,new.to or new.destination
  local elsewhere=old.type=='go_to' and new.type=='go_to' and (from.x~=to.x or from.y~=to.y)
  for i=#wave.steps,first,-1 do wave.steps[i]=nil end
  for _,step in ipairs(steps) do wave.steps[#wave.steps+1]=step end
  wave_log.event(wave,'replan',wave.group.position,#steps,tick)
  if first==wave.step and (old.type~=new.type or old.target_id~=new.target_id or elsewhere) then wave_steps.advance(wave,tick) end
end

-- The turrets the wave knows that fire at one of its members, the nearest to its group first, then by id.
local function under_fire_of(wave)
  local p,list,off=wave.group.position,{},{}
  local places=roster.units(wave)
  for i,unit in ipairs(places) do places[i]=unit.position end
  for _,t in ipairs(order.seen(storage.fed_combat,wave)) do
    for _,place in ipairs(places) do
      if turret_cover.fires_at(t,place) then
        list[#list+1],off[t.id]=t,(t.position.x-p.x)^2+(t.position.y-p.y)^2
        break
      end
    end
  end
  table.sort(list,function(a,b)
    if off[a.id]~=off[b.id] then return off[a.id]<off[b.id] end
    return a.id<b.id
  end)
  return list
end

-- The wave leaves its way and breaks in where it stands, its support group with it. Before a turret behind a wall
-- it would only stand, so it looks for the way in at once (wave_dig).
function wave_march.break_in(wave,tick)
  local turrets=under_fire_of(wave)
  wave.broke,wave.answers,wave.met,wave.dug=tick,nil,tick,nil
  wave_log.event(wave,'breaks_in',wave.group.position,#turrets,tick)
  wave.steps,wave.step=orders.break_in(storage.fed_combat,wave,turrets,tick),1
  -- Where its plan leads through no hole any more, the one its base sent it through is not what it dies at.
  if not (wave.breach or wave.corridor and wave.corridor.weak_point) then wave.way=nil end
  wave_groups.pull_out(wave,function() wave_steps.advance(wave,tick) end)
  if wave.support then chain.turn(wave_registry.state(),wave,tick) end
end

-- The wave turns on who follows it, or is deaf again, and gets its walk anew.
local function answer(wave,tick,answers)
  wave.answers=answers
  orders.retune(wave)
  if not orders.walks(wave) then return end
  if answers then wave_log.event(wave,'answers',wave.group.position,nil,tick) end
  wave_groups.pull_out(wave,function() wave_steps.advance(wave,tick) end)
  if wave.support then chain.follow(wave_registry.state(),wave,tick) end
end

-- Where the support group under fire was when it last came a tile on. The front is watched by wave_dig.
local function note_support(support,tick)
  local p,last=support.group.position,support.stands
  if not last or (p.x-last.x)^2+(p.y-last.y)^2>=1 then support.stands={x=p.x,y=p.y,tick=tick} end
end

-- The wave was hit for the second time within 200 ticks where no turret that it knows fires at any of it: something
-- that it does not see reaches farther than it thinks. Once may be the last shot of a turret it has just left.
local function hit_from_nowhere(wave)
  local fire=wave.fire
  local last=fire.nowhere
  if fire.gun==last or under_fire_of(wave)[1] then return false end
  fire.nowhere=fire.gun
  return last~=nil and fire.gun-last<=LULL
end

-- The wave came on in the last 60 ticks and is nearly out of the fire, its front and, where that was hit, its
-- support group.
local function gets_out(s,wave,tick,support)
  local function out(stands,group) return stands~=nil and tick-stands.tick<STAND and orders.leaves(s,wave,OUT,group) end
  return out(wave.stands) and (not support or out(support.stands,support))
end

-- Every slot of a wave: what it does about the fire on its march.
function wave_march.watch(wave,tick)
  local fire=wave.fire or {}
  local shot=fire.gun~=nil and tick-fire.gun<=LULL
  local followed=fire.foe~=nil and tick-fire.foe<=LULL
  if not wave_registry.sent_phases[wave.phase] then
    wave.answers,wave.march_loss=nil,nil
    return
  end
  if not (wave.answers or orders.marches(wave)) then
    wave.march_loss=nil
    return
  end
  local from=wave.march_loss
  if not from or tick-from.tick>=LOSS_TICKS or not (shot or followed) then
    wave.march_loss={tick=tick,slots=wave.slots,left=from and from.left or wave.slots}
  end
  if wave.answers then
    if followed and not shot and orders.walks(wave) then return end
    if orders.walks(wave) and orders.worn(wave) then
      if work.claim(tick) then wave_march.break_in(wave,tick) end
      return
    end
    return answer(wave,tick)
  end
  if not shot then
    if followed and orders.worn(wave) then answer(wave,tick,true) end
    return
  end
  local support=wave.support and wave.support.group.valid and fire.support and tick-fire.support<=LULL and wave.support or nil
  if support then note_support(support,tick) end
  local s=storage.fed_combat
  if fire.unknown and #notes.observe(s,wave,tick)>0 and wave.plan then wave.replan=true end
  if wave.replan then
    wave_march.replan(wave,tick)
    if not orders.marches(wave) then return end
  end
  if orders.worn(wave) and (not gets_out(s,wave,tick,support) or hit_from_nowhere(wave)) and work.claim(tick) then wave_march.break_in(wave,tick) end
end

return wave_march
