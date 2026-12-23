-- Power lines: a base that knows an open pole of a power line sends a scout to the end of what it knows of the line, on
-- the side away from its factory, and from there on from pole to pole: a mine or an outpost hangs on it.
-- A pole of a line is one whose wire spans far (weapons.line_poles). book.lines={{position=, seen=}} holds
-- how far scouts came along them: nobody goes there again for 36,000 ticks.
local weapons=require('compat.weapons')
local defences=require('compat.defences')
local bases=require('field.bases')
local plane=require('field.plane')
local turret_cover=require('field.turret_cover')
local tours=require('field.tours')
local power_line={}

local dist2,point,gap,bearing=plane.dist2,plane.point,plane.gap,plane.bearing
-- Two poles within 48 tiles carry one line. An end within 64 tiles of one a scout came to is that end, and
-- with another building of the player so near to it the base knows what hangs there. A line goes on
-- from a pole within 60 degrees of its heading.
local span,same,turn,kept=48,64,60,8

local function is_line_pole(card)
  for _,name in ipairs(weapons.line_poles()) do if card.name==name then return true end end
  return false
end

-- A scout came to the place along a line.
function power_line.walked(book,position,tick)
  book.lines=book.lines or {}
  table.insert(book.lines,1,{position=point(position),seen=tick})
  book.lines[kept+1]=nil
end

-- The line ends at the pole for all the base knows: no other pole within the span lies farther from the middle of the
-- factory, no scout came there lately, and nothing but poles stands beside it.
local function open_end(book,pole,middle,tick)
  local off=dist2(pole.position,middle)
  for _,row in ipairs(book.lines or {}) do
    if tick-row.seen<=bases.memory_ticks and dist2(row.position,pole.position)<=same^2 then return false end
  end
  for _,card in ipairs(book.cards) do
    local near=dist2(card.position,pole.position)
    if is_line_pole(card) then
      if near<=span^2 and dist2(card.position,middle)>off then return false end
    elseif near<=same^2 and card.kind~='electric-pole' then return false end
  end
  return true
end

-- The tour to the end of a line, {places=, line=} with the heading of the line there; nil without an open one. The
-- nearest end goes first (ties: the lower id).
function power_line.plan(book,here,tick)
  local poles={}
  for _,card in ipairs(book.cards) do
    if is_line_pole(card) and card.guns==0 and tick-card.seen<=bases.memory_ticks and tours.fits(here,{card.position}) then poles[#poles+1]=card end
  end
  local middle=poles[1] and tours.factory(book,tick)
  if not middle then return end
  local guns,best,nearest={},nil,nil
  for _,d in ipairs(defences.planned(book)) do if bases.standing(d) then guns[#guns+1]=d end end
  for _,card in ipairs(poles) do
    if not turret_cover.in_reach(guns,card.position) and open_end(book,card,middle,tick) then
      local off=dist2(here,card.position)
      if not best or off<nearest or off==nearest and card.id<best.id then best,nearest=card,off end
    end
  end
  if not best then return end
  -- The line comes from the nearest pole before its end, or else from the factory.
  local from,apart
  for _,card in ipairs(book.cards) do
    local off=dist2(card.position,best.position)
    if card~=best and is_line_pole(card) and off<=span^2 and (not apart or off<apart) then from,apart=card.position,off end
  end
  return {places={point(best.position)},line=bearing(from or middle,best.position)}
end

-- The scout stands at a pole of the line: the next place of its tour, the farthest pole its trip saw on along the
-- line, or nil at the end. It goes to each pole once (tour.gone).
function power_line.onward(tour,cards)
  local at,best,farthest=tour.at,nil,nil
  tour.gone=tour.gone or {}
  for _,card in ipairs(cards) do
    local off=dist2(card.position,at)
    if off>0 and not tour.gone[card.id] and is_line_pole(card) and gap(bearing(at,card.position),tour.line)<=turn
        and (not best or off>farthest or off==farthest and card.id<best.id) then best,farthest=card,off end
  end
  if not best then return end
  tour.line,tour.gone[best.id]=bearing(at,best.position),true
  return point(best.position)
end

return power_line
