-- The lost routes of a base: the headings on which its scouts were lost lately. A new trail
-- avoids them, and two losses close together send the next scout with an escort.
local plane=require('field.plane')
local lost_routes={}

local gap=plane.gap
-- A lost route is recent for 18,000 ticks; headings within 45 degrees of it
-- are avoided.
local lost_window,lost_gap=18000,45

-- The lost routes still recent at the tick, newest first as the notebook keeps them.
function lost_routes.recent(routes,tick)
  local list={}
  for _,route in ipairs(routes or {}) do
    if route.seen<=tick and tick-route.seen<=lost_window then list[#list+1]=route end
  end
  return list
end

function lost_routes.avoids(recent,heading)
  for _,route in ipairs(recent) do
    if gap(heading,route.heading)<=lost_gap then return true end
  end
  return false
end

-- A new loss within 45 degrees of a recent escorted route is that route's.
function lost_routes.escorted_near(routes,heading,tick)
  for _,route in ipairs(lost_routes.recent(routes,tick)) do
    if route.escorted and gap(heading,route.heading)<=lost_gap then return true end
  end
  return false
end

-- The newest recent lost route with another recent loss within 45 degrees of
-- it, and that other loss: the pair an escort follows. A pair is escorted at
-- most once: rows an escort already followed, and the escort's own loss, do
-- not form another pair while they are recent.
function lost_routes.pair(routes,tick)
  local recent={}
  for _,route in ipairs(lost_routes.recent(routes,tick)) do
    if not route.escorted then recent[#recent+1]=route end
  end
  for i,route in ipairs(recent) do
    for j=i+1,#recent do
      if gap(route.heading,recent[j].heading)<=lost_gap then return route,recent[j] end
    end
  end
end

return lost_routes
