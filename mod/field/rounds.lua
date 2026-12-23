-- Rounds: a scout walks a quarter of the way round what its base knows of a factory, outside every reach, and so sees the
-- sides that no trail comes to. The quarters lie beside the nest first, then behind the factory; each trip of a base
-- takes the first one that is short enough to get home from and that none of its scouts left for in the last
-- 36,000 ticks: as long the base goes by what it learned. book.rounds={[quarter]=tick}.
local bases=require('field.bases')
local plane=require('field.plane')
local lost_routes=require('field.lost_routes')
local turret_cover=require('field.turret_cover')
local tours=require('field.tours')
local rounds={}

-- The places of each quarter, in degrees from the side of the nest.
local quarters={{30,60,90},{-30,-60,-90},{45,90,120,150,180},{-45,-90,-120,-150,-180}}
-- The ring runs at least 48 tiles from the middle, and a little outside the margin of the last thing the base knows.
local least,room=48,4

-- The next round from the place, {places=, centre=} as a trip takes it, and its quarter; nil when the base knows no
-- factory, or every quarter is walked, too long or lies toward a route on which a scout was lost lately.
function rounds.plan(book,here,tick)
  local walked,open=book.rounds or {},{}
  for quarter in ipairs(quarters) do
    if not (walked[quarter] and tick-walked[quarter]<=bases.memory_ticks) then open[#open+1]=quarter end
  end
  local centre,radius
  if open[1] then centre,radius=tours.factory(book,tick) end
  if not centre then return end
  local ring=math.max(least,radius+turret_cover.margin+room)
  local side,recent=plane.bearing(centre,here),lost_routes.recent(book.lost_routes,tick)
  for _,quarter in ipairs(open) do
    local places={}
    for k,angle in ipairs(quarters[quarter]) do places[k]=plane.toward(centre,side+angle,ring) end
    if tours.fits(here,places) and not lost_routes.avoids(recent,plane.bearing(here,places[1])) then
      return {places=places,centre=plane.point(centre)},quarter
    end
  end
end

return rounds
