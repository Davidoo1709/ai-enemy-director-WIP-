-- The dead ends of a base: the headings on which its scouts, or a wave on the march, followed the
-- pollution and saw nothing of the player. One that ran out of time while it still followed the pollution is none:
-- what it looked for lies farther on that heading.
--
-- Smoke does not always rise toward the factory. A wood swallows it on the way, and what is left
-- lies thickest at some spot near the nest: a trail climbs there, finds no more
-- gain and turns home after two legs. The next one would read the same air and do the same, and a base
-- that knows no target buys nothing, so its bank fills up for nothing. So a trail of a base with dead ends
-- leaves on another heading, and like a scout that roams it goes on without a gain until it finds one.
local plane=require('field.plane')
local lost_routes=require('field.lost_routes')
local dead_ends={kept=8,ticks=36000}

local KEPT,TICKS=dead_ends.kept,dead_ends.ticks

-- The dead ends the base still minds, the newest first.
function dead_ends.recent(book,tick)
  local list={}
  for _,row in ipairs(book and book.dead_ends or {}) do
    if row.seen<=tick and tick-row.seen<TICKS then list[#list+1]=row end
  end
  return list
end

-- When a trail on the heading last came to nothing, 0 for one none has taken, and how far the heading lies from
-- the nearest dead end, in degrees: the base tries the headings in turns, the one farthest from all others first.
function dead_ends.tried(recent,heading)
  local last,off=0,180
  for _,row in ipairs(recent) do
    if lost_routes.avoids({row},heading) then last=math.max(last,row.seen) end
    off=math.min(off,plane.gap(heading,row.heading))
  end
  return last,off
end

-- A trip is home whose notes show nothing of the player, or a wave ends its march so.
function dead_ends.file(book,notes,tick)
  local t=notes.trail
  -- A tour followed no pollution.
  if t and t.tour then return end
  -- The first gain ends the roaming of a trail (field.trail_legs).
  if t and t.ended=='budget' and not t.roam then return end
  if not (t and t.sent) or #(notes.cards or {})>0 or #(notes.defenses or {})>0 or #(t.turrets or {})>0 then return end
  book.dead_ends=book.dead_ends or {}
  table.insert(book.dead_ends,1,{heading=t.sent.heading,seen=tick})
  book.dead_ends[KEPT+1]=nil
end

return dead_ends
