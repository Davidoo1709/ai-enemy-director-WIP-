-- How the waves of a base meet: which of them wait for or walk to the same staging point, the
-- clutch that is called to a wave and follows it, and the merging of two waves into one.
local deadlines=require('field.deadlines')
local funnel=require('field.funnel')
local woods=require('field.woods')
local orders=require('campaign.wave_orders')
local notes=require('campaign.wave_notes')
local cycle=require('campaign.wave_cycle')
local roster=require('campaign.wave_roster')
local adaptation=require('campaign.adaptation')
local wave_log=require('campaign.wave_log')
local wave_registry=require('campaign.wave_registry')
local wave_steps=require('campaign.wave_steps')
local wave_meeting={}

-- Waves that have not left their staging point.
wave_meeting.staying={staging=true,holding=true}
-- Waves on their way to a staging point.
wave_meeting.coming={staging=true}
-- Waves merge only when they hold at staging points within 16 tiles.
wave_meeting.merge_near=16
local STAYING,MERGE_NEAR=wave_meeting.staying,wave_meeting.merge_near

-- A Director clutch serves its base's next cycle: it meets only a wave
-- adopted in or after the tick the clutch was bought, never the wave that
-- bought it or the half that wave split off. The clutch of a migrated brood has
-- no buyer (cycle.migrate).
local function serves(clutch,wave)
  return wave.adopted>=clutch.bought and not (clutch.buyer and (wave.id==clutch.buyer or wave.half_of==clutch.buyer))
end

local function joins(a,b)
  if a.clutch then return serves(a.clutch,b) end
  return not b.clutch or serves(b.clutch,a)
end

-- The target a wave came for and stages for, also while its plan strikes a
-- peripheral one.
function wave_meeting.stages_for(wave) return wave.aim or wave.target end

local pull_out
-- The service of the groups: pull_out(wave, command) gives an order to a wave that may be in a fight.
function wave_meeting.bind(given) pull_out=given.pull_out end

-- A base gathers its groups for a whole day where waves wait for the dark (wave.by_day). Whether two waves, or a
-- wave and a party={slots, members, by_day} that would join it, are then more than one wave may have
-- (orders.split). They stay two. The clutch called to a wave is no part of that.
function wave_meeting.overfull(wave,party)
  if not (wave.by_day or party.by_day) or wave.clutch or party.clutch then return false end
  return wave.slots+party.slots>orders.split_slots
    or table_size(wave.members)+table_size(party.members)>game.map_settings.unit_group.max_unit_group_size
end

-- The matching wave with the lowest unique_id, or nil. It asks no more waves than it must and
-- sorts none: every waiting wave looks for another one each second.
function wave_meeting.lowest(match)
  local found
  for id,wave in pairs(wave_registry.state().records) do
    if (not found or id<found.id) and match(wave) then found=wave end
  end
  return found
end

-- Another wave of the base in one of the phases that stages for the same target
-- sector (the lowest unique_id); with near, only one whose staging point lies within
-- that many tiles of the wave's and that it may merge with. A called clutch has any sector: it looks for a wave
-- whatever the sector, and a wave meets one near its point. A wave whose group the
-- engine took apart keeps its record until the next check and is none.
function wave_meeting.fellow(wave,phases,near)
  return wave_meeting.lowest(function(other)
    return other~=wave and other.group.valid and other.base==wave.base and other.staging and phases[other.phase]
      and other.target and (wave.clutch or near and other.clutch
        or wave_meeting.stages_for(other).sector==wave_meeting.stages_for(wave).sector) and joins(wave,other)
      and (not near or (other.staging.x-wave.staging.x)^2+(other.staging.y-wave.staging.y)^2<=near^2
        and not wave_meeting.overfull(wave,other))
  end)
end

-- The ticks from the staging point of a holding wave along its plan to the goal. The waves of a joint strike ask
-- each other every second, so the length of the way, woods counted, is kept beside it (corridor.rest).
local function rest(wave)
  local corridor=wave.corridor
  if not (corridor and corridor.path) then return 0 end
  corridor.rest=corridor.rest or woods.length({table.unpack(corridor.path,2)})
  return corridor.rest/deadlines.pace(wave.group.members)
end

-- A wave of a joint strike leaves its staging point: when it will be at its goal (wave.strikes).
function wave_meeting.sets_out(wave,tick)
  if wave.blow then wave.strikes=tick+rest(wave) end
end

-- Whether a wave of the joint strike stands at its staging point.
function wave_meeting.stands(blow)
  return wave_meeting.lowest(function(wave) return wave.phase=='holding' and wave.blow~=nil and wave.blow.id==blow end)~=nil
end

-- The wave struck out together with others (wave_cycle, joint strikes) and waits for them at its
-- staging point, no longer than the blow allows: while one of them has not left its nests or is on
-- its way to its own point, and then until its own way takes no less than the longest one of those
-- still before them. One that was hit lately, by whatever gun, stands there no longer.
function wave_meeting.awaits(wave,tick)
  local blow=wave.blow
  if not blow or tick>=blow.ends or wave.hurt and tick-wave.hurt<=wave_steps.lull_ticks then return false end
  if cycle.gathers_for(blow.id) then return true end
  local own=tick+rest(wave)
  return wave_meeting.lowest(function(other)
    if other==wave or not other.blow or other.blow.id~=blow.id or not other.group.valid or next(other.members)==nil then return false end
    if wave_meeting.coming[other.phase] then return true end
    if other.phase=='holding' then return tick+rest(other)>own end
    return other.phase=='dispatched' and other.strikes~=nil and other.strikes>own
  end)~=nil
end

-- The ticks a group of the units takes from one point to another at its pace.
function wave_meeting.walk_ticks(units,from,to) return deadlines.length{from,to}/deadlines.pace(units) end

-- The wave of the base that a clutch of the given units, which stand together
-- with the first of them, can join at its staging point before its hold deadline (the
-- lowest unique_id).
function wave_meeting.host(base,clutch,units,tick)
  return wave_meeting.lowest(function(wave)
    return wave.base==base and wave.group.valid and STAYING[wave.phase] and not wave.clutch and not wave.release_due
      and serves(clutch,wave) and tick+wave_meeting.walk_ticks(units,units[1].position,wave.staging)<=wave.hold_deadline
  end)
end

-- A Director clutch and its base's next wave meet whatever their sectors
-- (5.2.11): the clutch takes the wave's target and walks to its staging point.
-- The merged wave keeps the wave's hold. As it sets out from its nests it adapts to that target.
function wave_meeting.call(clutch,wave,tick)
  if clutch.phase=='adopted' then adaptation.leaves(clutch,wave_meeting.stages_for(wave).sector,tick) end
  clutch.target,clutch.staging,clutch.hold_from,clutch.restaged=wave_meeting.stages_for(wave),wave.staging,wave.hold_from,nil
  clutch.phase,clutch.arrival='staging','staging'
  clutch.steps,clutch.step=orders.walk(clutch,wave.staging,'by_damage'),1
  wave_steps.advance(clutch,tick)
end

-- A called clutch does not wait at a staging point without its wave (ruling
-- N-10): it walks on while a wave it may join is on its way to the point or holds
-- there, else to another it still reaches in time, else back to its nests. With
-- stands it is at the point and needs an order: it holds while the wave comes.
-- One without a living member waits for its check.
function wave_meeting.follow(clutch,tick,stands)
  if next(clutch.members)==nil then return end
  if wave_meeting.fellow(clutch,STAYING,MERGE_NEAR) then
    if not stands then return end
    orders.hold(clutch,{})
    return wave_steps.advance(clutch,tick)
  end
  local wave=wave_meeting.host(clutch.base,clutch.clutch,roster.units(clutch),tick)
  pull_out(clutch,function()
    if wave then wave_meeting.call(clutch,wave,tick) else wave_steps.walk_home(clutch,tick) end
  end)
end

-- The clutch called to the wave's staging point.
function wave_meeting.clutch_for(wave)
  local clutch=cycle.called(wave.base)
  return clutch and STAYING[clutch.phase] and clutch.group.valid and joins(wave,clutch)
    and clutch.staging.x==wave.staging.x and clutch.staging.y==wave.staging.y and clutch or nil
end

-- A host that was a clutch is none any more: it takes the target of the wave.
local function take_target(host,donor)
  if host.clutch then host.target=wave_meeting.stages_for(donor) end
  host.clutch=nil
end

-- The earlier of two ticks, of which either may be missing.
local function earlier(a,b) return a and b and math.min(a,b) or a or b end

-- The two waves merge: the smaller into the larger (ties into the older), and the
-- donor's notes go to the host, which keeps the earlier start of each wait and counts as
-- sent only when both were. If a group turns invalid mid-merge, the other wave keeps
-- what it holds, its own notes included. Returns the wave that stays.
function wave_meeting.merge(wave,other,tick)
  local host,donor=other,wave
  if wave.slots>other.slots or (wave.slots==other.slots and wave.id<other.id) then host,donor=wave,other end
  local holds,gathers=earlier(host.hold_from,donor.hold_from),earlier(host.gathers,donor.gathers)
  local company=earlier(host.company,donor.company)
  orders.merge(host,donor,tick)
  if not host.group.valid then
    wave_steps.vanish(host,tick)
    wave_registry.recount(donor)
    return donor
  end
  if not donor.group.valid or next(donor.members)==nil then
    host.hold_from,host.gathers,host.company,host.sent=holds,gathers,company,host.sent and donor.sent
    notes.absorb(storage.fed_combat,host,donor)
    wave_log.join(host,donor,tick)
    take_target(host,donor)
    donor.phase='merged'
    funnel.count('waves_merged',1)
    wave_registry.remove(donor)
  end
  wave_registry.recount(host)
  return host
end

return wave_meeting
