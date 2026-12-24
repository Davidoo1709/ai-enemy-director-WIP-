-- The pollution-trail march (spec 5.2.3, step 4): a wave with no witnessed
-- target walks toward rising pollution exactly as a trail scout does. Its
-- observing member (wave_notes) probes: legs as long as the probe distance,
-- 32 tiles or the member's own sight when that is shorter, so pollution is
-- read only inside its vision; five probes at most 90 degrees from the mean
-- heading; every leg keeps reach + 8 from every turret the wave's members have
-- seen, and from those its base knows: a base can know a line and no building behind
-- it, as after a scout that saw nothing but the turrets. It heads for a gap its base has
-- filed near its heading. The first player building a member sees becomes the wave's target.
-- Where a leg would end in water the march follows the shore, as the scout
-- does, for at most four detour legs (trail_legs.plan_leg). The march ends when the
-- trail stops gaining, when no leg leads on past water, ungenerated chunks or a
-- defended line, after twelve legs, at the mission deadline, or where the wave
-- stands in the reach of a turret (wave_dig). Then the wave
-- attacks the weakest turret its members saw that still stands (ruling N-1):
-- behind a line of turrets lies the factory. Without one it goes at the nearest gun known that cannot fire
-- (wave_cards.silenced), then at the weakest place of the line its base knows
-- (wave_targets.weakest), and turns home only when nobody knows a turret. It
-- files no note of the water that ended its march, as a scout's report does:
-- its members note the water they see (wave_notes).
--
-- wave.march = {trail=t, deadline=tick}: the trail scout's notes shape, so
-- the trail planner reads it unchanged.
local defences=require('compat.defences')
local trail=require('field.trail')
local trip_caution=require('field.trip_caution')
local trail_legs=require('field.trail_legs')
local deadlines=require('field.deadlines')
local contacts=require('field.contact_map')
local dead_ends=require('field.dead_ends')
local ordered=require('field.ordered')
local bases=require('field.bases')
local units=require('campaign.brood_units')
local notes=require('campaign.wave_notes')
local targets=require('campaign.wave_targets')
local order=require('campaign.target_order')
local wave_cards=require('campaign.wave_cards')
local wave_trail={leg=32}

local function length(unit) return math.min(wave_trail.leg,units.sight(unit)) end

local function at(position,card)
  return {target={kind='trail',card=card,sector=contacts.sector(position),goal={x=position.x,y=position.y}}}
end

-- The end of the march: {target=} for the weakest turret the wave's members
-- saw, else for a gun that it or its base saw silent, else for the weakest place of the line its base
-- knows, else {home=true}: its base minds that nothing lies on that heading, by the reason the march ended for.
local function ending(s,wave,tick,reason)
  local turret=order.weakest(s,wave,tick) or wave_cards.silenced(s,wave) or targets.weakest(s,wave.base,order.seen(s,wave),tick)
  if turret then return at(turret.position) end
  local base=bases.get(s,wave.base)
  local t=wave.march and wave.march.trail
  if base and t then
    t.ended=reason
    dead_ends.file(base.book,{trail=t},tick)
  end
  return {home=true}
end

-- What the march knows of the base's book: its turrets, gaps and traps (of the turrets it takes along only those with
-- a reach within its sight, trip_caution.known). The places where a scout stopped on its way along a line are the next scout's.
local function told(base)
  local book=base and base.book
  return book and {defenses=book.defenses,reaches=book.reaches,weak_points=book.weak_points,traps=book.traps,dead_ends=book.dead_ends}
end

-- Starts the march and returns its first step: {position=} for the first leg,
-- or the march's end when no ground around the wave leads anywhere. The march
-- leaves from the living nest of its base nearest the observer: where no probe
-- reads pollution, the air of that nest's chunks gives the heading, as it does
-- for a trail scout (ruling R10).
function wave_trail.begin(s,wave,tick)
  local unit=notes.observer(wave)
  if not unit then return {home=true} end
  local march={}
  local base=bases.get(s,wave.base)
  local nest=bases.home(s,base,unit)
  local start=trail.begin({scout=unit,nest=nest,spec={kind='trail'},field_notes=march},nil,tick,length(unit),told(base))
  if not start.position then return ending(s,wave,tick) end
  march.deadline=deadlines.at(trail.route,deadlines.pace(wave.group.members),tick)
  wave.march=march
  return start
end

-- The march's next step after a leg: {target=} for the best card the wave's
-- notes hold, or, when a delivery already handed its cards to the base, the
-- base's first candidate; the march's end when the trail ends; else {position=}
-- of the next leg. A card that may be a decoy (contacts.lured) comes after
-- the base's first candidate, unless that one may be a decoy or out of reach. A
-- wave its poll visit scanned in this tick is not scanned again. A march of a base with dead ends goes on
-- without a gain (field.trail).
function wave_trail.step(s,wave,tick)
  local march=wave.march
  local own=notes.of(wave)
  if own.scanned~=tick then notes.observe(s,wave,tick) end
  local card,decoy=own.cards[1],false
  if card then
    local base=bases.get(s,wave.base)
    decoy=base~=nil and contacts.lured(own.cards,bases.lures(base.book,tick))[card.id]==true
  end
  local witnessed=(not card or decoy) and targets.candidates(s,wave.base,tick,wave.slots)[1]
  if witnessed and not (card and witnessed.last) then return {target=witnessed} end
  if card then return at(card.position,card) end
  local unit=notes.observer(wave)
  if not unit then return {home=true} end
  if tick>=march.deadline then return ending(s,wave,tick,'budget') end
  local seen={sight=units.sight(unit)}
  for _,d in ipairs(defences.avoidable(own.defenses,defences.wave_reach)) do
    if not d.destroyed then seen[#seen+1]=d end
  end
  march.reaches=own.reaches
  trip_caution.sight(march,seen)
  for _,id in ipairs(ordered.keys(own.gone)) do trip_caution.forget(march.trail,id) end
  local p,reason=trail_legs.plan_leg(march,unit,length(unit))
  if not p then return ending(s,wave,tick,reason) end
  return {position=p}
end

return wave_trail
