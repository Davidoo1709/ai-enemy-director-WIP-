-- What the support report shows of the Director's waves and trail trips: for each of the 16
-- newest waves that were sent, the target it took and the candidates beside it, the corridors
-- it weighed and the plan it took (approach, staging point, way, suppression set), the events
-- of its way and how it ended; for each of the 16 newest trail trips, where it went and why
-- it turned. Everything is plain data in storage (storage.fed_wave_log, storage.fed_trail_log,
-- the oldest row first): coordinates are rounded to tiles, every list of a row is bounded, and
-- no entity, group or player name is kept. A wave's row is filed by its group's unique_id; a
-- half a split wave sent has no row of its own.
--
-- The log only reads what the wave layer decided; nothing of it decides anything. A corridor
-- kind or a route field that another module adds shows as it is.
local log={waves=16,trails=16,candidates=3,corridors=7,way=8,names=8,events=8}

local WAVES,TRAILS,CANDIDATES,CORRIDORS,WAY,NAMES,EVENTS=log.waves,log.trails,log.candidates,log.corridors,log.way,log.names,log.events
-- The route fields a corridor may carry (field.route), copied when they hold a number, a
-- flag or a place.
local ROUTE={'cells','expanded','length','straight','entered'}
-- The events a row keeps as a mark of its own.
local MARKS={called='called',inside='broke_in'}

local function tile(p)
  if not (p and p.x and p.y) then return end
  return {x=math.floor(p.x+.5),y=math.floor(p.y+.5)}
end

-- A number to the whole, or to a tenth with tenths; nothing for what is no number.
local function whole(v)
  if type(v)=='number' and v==v and v~=math.huge and v~=-math.huge then return math.floor(v+.5) end
end
local function tenth(v)
  if type(v)=='number' and v==v and v~=math.huge and v~=-math.huge then return math.floor(v*10+.5)/10 end
end

local function ring(key)
  local rows=storage[key]
  if not rows then
    rows={}
    storage[key]=rows
  end
  return rows
end

local function push(rows,row,limit)
  rows[#rows+1]=row
  while #rows>limit do table.remove(rows,1) end
end

-- The row of the wave, newest first.
local function find(id)
  local rows=storage.fed_wave_log or {}
  for i=#rows,1,-1 do
    if rows[i].id==id then return rows[i] end
  end
end

-- The names with their counts, the most frequent first (then by name), at most NAMES of
-- them: the same names on every peer whatever the order the table was filled in.
local function counted(names)
  local list={}
  for name,count in pairs(names) do list[#list+1]={name=name,count=count} end
  table.sort(list,function(a,b)
    if a.count~=b.count then return a.count>b.count end
    return a.name<b.name
  end)
  local result={}
  for i=1,math.min(NAMES,#list) do result[list[i].name]=list[i].count end
  return next(result) and result or nil
end

-- The units of the wave by name, as many names as a row holds, and how many units there are.
local function units_of(wave)
  local names,count={},0
  for _,unit in pairs(wave.members) do
    if unit.valid then names[unit.name],count=(names[unit.name] or 0)+1,count+1 end
  end
  return counted(names),count
end

local function target_row(target)
  if not target then return end
  local card=target.card
  return {kind=target.kind,sector=target.sector,goal=tile(target.goal),card_kind=card and card.kind,card_name=card and card.name,
    purpose_rank=card and card.purpose_rank,score=tenth(target.score),seen_turrets=target.seen_turrets,
    loss=tenth(target.loss),last=target.last}
end

-- The base's candidates for the wave, the one it took marked.
local function candidate_rows(candidates,target)
  local rows={}
  for i=1,math.min(CANDIDATES,#candidates) do
    local c=candidates[i]
    rows[i]={sector=c.sector,score=tenth(c.score),seen_turrets=c.seen_turrets,loss=tenth(c.loss),last=c.last,
      chosen=target~=nil and c.sector==target.sector or nil}
  end
  return rows[1] and rows or nil
end

local function corridor_rows(corridors)
  local rows={}
  for i=1,math.min(CORRIDORS,#corridors) do
    local c=corridors[i]
    local estimate=c.estimate or {}
    rows[i]={kind=c.kind,exposure=whole(c.exposure),set=c.set and #c.set,cost=whole(c.cost),killable=estimate.killable,
      band=estimate.band}
  end
  return rows[1] and rows or nil
end

-- The way as its points: a long one keeps its first points and its goal.
local function way_rows(path)
  local rows={}
  local count=#path
  for i=1,math.min(WAY,count) do rows[i]=tile(path[i]) end
  if count>WAY then rows[WAY]=tile(path[count]) end
  return rows
end

local function plan_row(wave,option)
  local c=option.corridor or {}
  local names={}
  for _,turret in ipairs(c.set or {}) do names[turret.name]=(names[turret.name] or 0)+1 end
  return {option=option.kind,corridor=c.kind,staging=tile(wave.staging or c.staging),restaged=wave.restaged,
    way=c.path and way_rows(c.path),set=counted(names)}
end

local function route_row(route)
  if type(route)~='table' then return end
  local row
  for _,field in ipairs(ROUTE) do
    local v=route[field]
    if type(v)=='table' then v=tile(v)
    elseif type(v)=='number' then v=whole(v) end
    if v~=nil then
      row=row or {}
      row[field]=v
    end
  end
  return row
end

-- A wave that leaves its base: its target (none for a wave a breach called before it chose
-- one), the candidates its base held, the corridors it weighed (the cache of the plan, in the
-- order of the plan), the plan option it took ({kind=, corridor=}, none for a breach or a
-- trail) and its staging point, with the times it moved to another. A wave is logged once,
-- and what it kept for its row (wave.early, wave.weighed) goes.
function log.sent(wave,target,candidates,corridors,option,tick)
  if find(wave.id) then return end
  local corridor=option and option.corridor
  local units,animals=units_of(wave)
  push(ring('fed_wave_log'),{id=wave.id,base=wave.base,tick=tick,slots=wave.slots,animals=animals,units=units,
    target=target_row(target),candidates=candidate_rows(candidates or {},target),corridors=corridor_rows(corridors or {}),
    plan=option and (option.kind or corridor) and plan_row(wave,option) or nil,route=route_row(corridor and corridor.route),
    events=wave.early},WAVES)
  wave.early,wave.weighed=nil,nil
end

-- A turn of the wave's way: what it was and where, with a number the caller wants shown. A
-- wave that has not been sent has no row yet: it carries its events (wave.early) until then.
-- That a wave was called to a breach or came inside stays in its row (called, broke_in) when
-- the event leaves the list; the half that a split wave sent breaks in for the whole wave.
function log.event(wave,what,at,n,tick)
  local row=find(wave.id)
  local marked=row or what=='inside' and wave.half_of and find(wave.half_of)
  if marked and MARKS[what] then marked[MARKS[what]]=true end
  local event={tick=tick,what=what,at=tile(at),n=whole(n)}
  if row then
    row.events=row.events or {}
    push(row.events,event,EVENTS)
  elseif not wave.sent then
    wave.early=wave.early or {}
    push(wave.early,event,EVENTS)
  end
end

-- A wave took another's units: their events are one list, by tick, in the row of the wave when
-- it was sent before.
function log.join(wave,other)
  if not other.early then return end
  local row,events=find(wave.id),{}
  for _,list in ipairs{row and row.events or wave.early or {},other.early} do
    for _,event in ipairs(list) do
      local at=#events+1
      while at>1 and events[at-1].tick>event.tick do at=at-1 end
      table.insert(events,at,event)
    end
  end
  while #events>EVENTS do table.remove(events,1) end
  if row then row.events=events else wave.early=events end
  other.early=nil
end

-- Where the wave is, else where its last order sent it.
local function whereabouts(wave)
  local group=wave.group
  return group and group.valid and group.position or wave.command_point
end

-- How the wave ended; its first end stands.
function log.ended(wave,outcome,tick)
  local row=find(wave.id)
  if not row or row.outcome then return end
  row.outcome={what=outcome,tick=tick,slots_left=wave.slots,at=tile(whereabouts(wave))}
end

-- The steps a probe took along each side of the line: the side it started on counts the
-- stations it filed (once it switched) or its steps so far, the other side the steps since.
-- A side is -1 or 1, as the probe turns.
local function sides(probe)
  if not probe then return end
  local first=probe.switched and (probe.start_side or -probe.side) or probe.side
  local early,late=probe.steps,0
  if probe.switched then early,late=math.max(0,#probe.path-1),probe.steps end
  if first==-1 then return {left=early,right=late} end
  return {left=late,right=early}
end

-- The sides of the line the probe saw out.
local function out_of(probe)
  if not probe then return end
  local seen=probe.seen_out or {}
  return {left=seen.left==true,right=seen.right==true}
end

-- A trail trip that ends (way_home.finish): the nest it left, the legs it walked and where it
-- turned, with the reason, and what its probe found. A trip that went round the end of a
-- line shows the probe that led it there, unless it probes another line.
function log.trail(op,reason,tick)
  local notes=op.field_notes
  local t=notes.trail
  local probe=t.perimeter or t.rounded
  local nest=op.nest and op.nest.valid and op.nest.position
  push(ring('fed_trail_log'),{base=op.base,nest=tile(nest),tick=tick,legs=#t.legs,['end']=reason,at=tile(t.legs[#t.legs]),
    steps=sides(probe),seen_out=out_of(probe),weak_points=#(notes.weak_points or {}),line_ends=#(notes.line_ends or {}),
    cards=#(notes.cards or {})},TRAILS)
end

local function happened(row,what)
  if row[MARKS[what]] then return true end
  -- A row of 0.34 and older has only its list of events.
  for _,event in ipairs(row.events or {}) do
    if event.what==what then return true end
  end
  return false
end

-- What a wave went for: the breach it was called to, the pollution trail, or a building with
-- its name. A row of 0.34 and older knows only the building's type.
local function aim(row)
  local target=row.target
  if happened(row,'called') or not target or target.kind=='breach' then return {kind='breach'} end
  if target.card_kind then return {kind=target.card_kind:find('turret',1,true) and 'turret' or 'building',name=target.card_name} end
  -- A march without a building ends at the turret it found (wave_trail).
  return {kind=target.goal and 'turret' or 'trail'}
end

-- The units of a row of 0.34 and older are counted from its names.
local function sent_animals(row)
  if row.animals then return row.animals end
  local count=0
  for _,n in pairs(row.units or {}) do count=count+n end
  return count
end

local ENDS={destroyed='beaten',done='home'}

-- The newest waves that were sent, at most so many, newest first, for the player to read:
-- {tick=, animals=, target={kind=, name=}, result=}. A wave that came inside broke in, whatever
-- became of it. For one without an end, now_of(id) says how it stands, nil when it is gone.
function log.recent(limit,now_of)
  local rows,recent=storage.fed_wave_log or {},{}
  for i=#rows,math.max(1,#rows-limit+1),-1 do
    local row=rows[i]
    local result=happened(row,'inside') and 'broke_in' or row.outcome and ENDS[row.outcome.what]
      or not row.outcome and now_of(row.id) or 'ended'
    recent[#recent+1]={tick=row.tick,animals=sent_animals(row),target=aim(row),result=result}
  end
  return recent
end

-- The rows for the report: the waves and the trails, oldest first. Reading creates nothing.
function log.rows()
  return {waves=storage.fed_wave_log or {},trails=storage.fed_trail_log or {}}
end

-- A save from before the log starts it empty.
function log.migrate()
  ring('fed_wave_log')
  ring('fed_trail_log')
end

return log
