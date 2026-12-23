-- Waves that leave in the dark only (the setting fed-night-attacks).
--
-- * Dark is the half of the night round its darkest hour: from the middle of dusk to the middle of dawn.
-- * By day a clutch waits at its nests and a wave at its base (wave_cycle, wave_home), and an open hole
--   draws both out at any time. What is out goes on by day.
-- * Clutches that wait keep their places in the stock, so nobody waits for a night that does not come:
--   not where the sun stands still or always shines, not for one that is over in ten seconds, and
--   not where the next one is more than a day of the base game away.
local night={}

local LONGEST_WAIT,SHORTEST=25000,600

-- Whether waves wait for the dark on the surface now.
function night.awaited(surface)
  if surface.always_day or surface.freeze_daytime then return false end
  local from,to=(surface.dusk+surface.evening)/2,(surface.morning+surface.dawn)/2
  local now,day=surface.daytime,surface.ticks_per_day
  if now>=from and now<to or (to-from)*day<SHORTEST then return false end
  return (from-now)%1*day<=LONGEST_WAIT
end

return night
