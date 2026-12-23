-- What a trip and its base's book hold about defended lines: weak points (gaps in a line, and
-- objectives no turret covers), the ends of lines, the places where the walk along a line
-- stopped, and traps. It says when a row is filed, when it replaces another, and which
-- sighting closes it.
--
-- * weak point: id, position, span (the length of the gap, 0 for an objective), seen, and far,
--   the direction across the line, away from the side it was seen from.
-- * line end: id, position of the last turret, heading of the line, open (how far past the
--   turret the scout saw the line out), seen.
-- * stop: position, dir and side of the walk along the line, seen, and round, the place behind
--   the end of the line, for one beside an end.
local defences=require('compat.defences')
local bases=require('field.bases')
local plane=require('field.plane')
local turret_cover=require('field.turret_cover')
local line_notes={}

local point,dist2,dot=plane.point,plane.dist2,plane.dot
local margin,cluster=turret_cover.margin,turret_cover.cluster
-- Stretches less than 24 tiles apart are one weak point, and one is at least as long. A trip
-- keeps 8.
line_notes.span_min,line_notes.weak_guard=24,8
-- A side of a line ends once the scout has seen 64 tiles past the last seen cover: room
-- for a gap of 38 tiles before the next gun turret, which would else pass for
-- the end of the line.
line_notes.stray=64
-- A trip and a book keep the 16 newest line ends.
line_notes.kept_ends=16
-- A book keeps two places where the walk along a line stopped, one for each side.
local kept_stops=2
local span_min,stray=line_notes.span_min,line_notes.stray

-- The line goes on at its end where a scout finds no way between the last turret and the
-- next one: ahead of the end, or abreast of it where the line turns a corner. A way leads
-- through where both reaches and the margin off each leave room. A turret of the last one's
-- cluster is no other, and one abreast of the end with another as deep behind it belongs
-- to a second row that ends there too. With since only a turret seen after that tick
-- carries a line on.
function line_notes.goes_on(turrets,e,since)
  local r=math.rad(e.heading)
  local dir={x=math.cos(r),y=math.sin(r)}
  -- The end holds how far the scout saw the line out: the last turret's cover and the stray.
  local cover=e.open-stray
  local behind,abreast={},{}
  for _,turret in ipairs(turrets) do
    local d={x=turret.position.x-e.position.x,y=turret.position.y-e.position.y}
    local d2,u,w=dot(d,d),dot(d,dir),d.x*dir.y-d.y*dir.x
    if u<-cluster then behind[#behind+1]=w
    elseif d2>=cluster^2 and d2<(cover+turret.reach+margin)^2 and (not since or turret.seen>since) then
      if u>cluster then return true end
      abreast[#abreast+1]=w
    end
  end
  for _,w in ipairs(abreast) do
    local row=false
    for _,other in ipairs(behind) do row=row or math.abs(other-w)<=cluster end
    if not row then return true end
  end
  return false
end

-- The ends at which one of the turrets carries the line on leave the list.
function line_notes.drop_ends(list,turrets)
  for i=#(list or {}),1,-1 do
    if line_notes.goes_on(turrets,list[i]) then table.remove(list,i) end
  end
end

-- The trip files the end of a line it has been round, unless a turret it saw carries the
-- line on. The newest date of an end stands.
function line_notes.file_end(notes,e,tick)
  if line_notes.goes_on(notes.trail.turrets,e) then return end
  local list=notes.line_ends or {}
  notes.line_ends=list
  for i=#list,1,-1 do
    if list[i].id==e.id then table.remove(list,i) end
  end
  table.insert(list,1,{id=e.id,position=point(e.position),heading=e.heading,open=e.open,seen=tick})
  if #list>line_notes.kept_ends then table.remove(list) end
end

function line_notes.weak_point(p,span,seen)
  return {id=string.format('%d,%d',math.floor(p.x+.5),math.floor(p.y+.5)),position=point(p),span=span,seen=seen}
end

-- The book's gaps (spec 5.7.3): each stays for 36,000 ticks after it was
-- seen, or until a unit saw it covered, by a turret seen after it that no
-- unit saw gone since. Only a report can show one covered. The ends of lines
-- and the places where the walk along one stopped stay as long.
function line_notes.expire_gaps(book,tick)
  for _,list in ipairs{book.weak_points or {},book.line_ends or {},book.stops or {}} do
    for i=#list,1,-1 do
      if tick-list[i].seen>bases.memory_ticks then table.remove(list,i) end
    end
  end
end
-- A filed line end goes once a turret seen after it, that no unit saw gone since, carries
-- the line on.
function line_notes.close_ends(book)
  local list,carriers=book.line_ends or {},{}
  if #list==0 then return end
  for _,d in ipairs(defences.planned(book)) do
    if bases.standing(d) then carriers[#carriers+1]=d end
  end
  for i=#list,1,-1 do
    if line_notes.goes_on(carriers,list[i],list[i].seen) then table.remove(list,i) end
  end
end
function line_notes.close_gaps(book)
  local list,turrets=book.weak_points or {},defences.planned(book)
  for i=#list,1,-1 do
    local w=list[i]
    for _,d in ipairs(turrets) do
      if d.seen>w.seen and bases.standing(d) and turret_cover.covered({d},w.position) then
        table.remove(list,i)
        break
      end
    end
  end
end

-- A trap ends once a unit saw gone what covered it since the trap was proven, or saw since
-- then that no turret covers it, and no turret the base knows does (spec 5.2.7). looked(trap)
-- gives the tick of such a look, or nil.
function line_notes.open_traps(book,looked)
  local list,turrets=book.traps or {},defences.planned(book)
  for i=#list,1,-1 do
    local look=looked and looked(list[i])
    local gone,guarded=look and look>list[i].seen,false
    for _,d in ipairs(turrets) do
      if turret_cover.covered({d},list[i].position) then
        guarded=guarded or bases.standing(d)
        gone=gone or math.max(d.destroyed or 0,d.unconfirmed or 0)>list[i].seen
      end
    end
    if gone and not guarded then table.remove(list,i) end
  end
end

-- Stretches less than 24 tiles apart are one weak point; an uncovered
-- objective is one weak point per position.
local function same(a,b)
  if a.span>0 and b.span>0 then return dist2(a.position,b.position)<span_min^2 end
  return a.id==b.id
end

-- The newest observation of a weak point replaces older ones and leads the
-- list. Beyond the limit the oldest uncovered objective is dropped first, so
-- an objective never pushes out a stretch; with none the oldest stretch goes.
-- False when the row was not kept.
function line_notes.file_weak_point(list,row,limit)
  for i=#list,1,-1 do
    if same(list[i],row) then
      if list[i].seen>row.seen then return false end
      table.remove(list,i)
    end
  end
  table.insert(list,1,row)
  if #list>limit then
    local drop=#list
    for i=#list,1,-1 do
      if list[i].span==0 then drop=i break end
    end
    table.remove(list,drop)
  end
  return list[1]==row
end

-- The stretch weak point a sighting refers to, as the list holds it now.
function line_notes.find_weak_point(list,w)
  for _,row in ipairs(list) do
    if row.span>0 and dist2(row.position,w.position)<span_min^2 then return row end
  end
end

-- At delivery each card of the trip that lies on the far side of a stretch
-- the trip filed is tied to that weak point when the straight way from its
-- middle to the card keeps reach + 8 tiles from every turret in the trip's
-- caution list (the 64 newest it saw), wherever the scout stood when it saw
-- the card: the nearest such weak point (ties: the lower id). Cards on the
-- scout's own side are never tied. A filed gap the trail was still on its way
-- to counts like one the trip filed.
function line_notes.tie(notes)
  local t=notes.trail
  local filed=t and t.filed
  if not filed then return end
  local gaps={t.revisit}
  for _,w in ipairs(notes.weak_points or {}) do gaps[#gaps+1]=w end
  for _,card in ipairs(notes.cards) do
    local best,room
    for _,w in ipairs(gaps) do
      local line=w.span>0 and filed[w.id]
      local d={x=card.position.x-w.position.x,y=card.position.y-w.position.y}
      if line and dot(d,line.far)>0 and turret_cover.open_way(t.turrets,w.position,card.position) then
        local d2=dot(d,d)
        if not best or d2<room or d2==room and w.id<best.id then best,room=w,d2 end
      end
    end
    if best then card.weak_point={id=best.id,position=point(best.position),seen=best.seen} end
  end
end

-- The book takes over where the trip's walk along a line stopped, behind what it still
-- holds: the next trails go on there, one place each. A place the trip was sent to and did
-- not reach comes back, but not when the budget ended the way there: it would again. A
-- trip that has been round the end of a line and had the time to look behind it has found
-- the way, and the base forgets the rest of that line.
function line_notes.file_stops(book,notes)
  local t=notes.trail
  if t.ended~='budget' and #(notes.line_ends or {})>0 then
    book.stops=nil
    return
  end
  local list=t.stops or {}
  if t.resume and t.ended~='budget' then list[#list+1]=t.resume end
  if #list==0 then return end
  book.stops=book.stops or {}
  for _,stop in ipairs(list) do book.stops[#book.stops+1]=stop end
  while #book.stops>kept_stops do table.remove(book.stops,1) end
end

return line_notes
