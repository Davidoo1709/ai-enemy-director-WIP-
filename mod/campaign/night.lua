-- Waves that leave in the dark only (the setting fed-night-attacks).
--
-- * Dark is the half of the night round its darkest hour: from the middle of dusk to the middle of dawn.
-- * By day a clutch waits at its nests and a wave at its base (wave_cycle, wave_home), and an open hole
--   draws both out at any time. What is out goes on by day.
-- * Clutches that wait keep their places in the stock, so nobody waits for a night that does not come:
--   not where the sun stands still or always shines, not for one that is over in ten seconds, and
--   not where the next one is more than a day of the base game away.
--
-- Waves that come when a place is dark (without that setting). A base whose scouts found machines without
-- power twice at one time of day (field/industry_survey) knows when the turrets there may stand without it as well. A wave
-- whose target lies there leaves so that it arrives then: up to a minute later than it would leave, or earlier, where it
-- would come too late. It goes where it would go anyway, and without such a place nothing changes.
local survey=require('field.industry_survey')
local night={}

local LONGEST_WAIT,SHORTEST=25000,600
local STRIKE_WAIT=3600
night.strike_wait=STRIKE_WAIT

-- Whether waves wait for the dark on the surface now.
function night.awaited(surface)
  if surface.always_day or surface.freeze_daytime then return false end
  local from,to=(surface.dusk+surface.evening)/2,(surface.morning+surface.dawn)/2
  local now,day=surface.daytime,surface.ticks_per_day
  if now>=from and now<to or (to-from)*day<SHORTEST then return false end
  return (from-now)%1*day<=LONGEST_WAIT
end

-- Whether the base with the book knows of any place that goes dark.
function night.knows_dark(book,surface,tick,rules)
  return not rules.night_attacks and survey.next_outage(book,surface,tick,tick)~=nil
end

-- The tick at which a wave leaves that walks so many ticks to its goal and would leave at the tick it is due, or nil:
-- then it does as always.
function night.departure(book,surface,goal,walk,due,tick)
  local from,to=survey.next_outage(book,surface,tick,tick+walk,goal)
  if not from then return end
  if due+walk<from then
    local leaves=math.ceil(from-walk)
    return leaves<=due+STRIKE_WAIT and leaves or nil
  end
  return due+walk>to and tick+walk>=from and tick or nil
end

return night
