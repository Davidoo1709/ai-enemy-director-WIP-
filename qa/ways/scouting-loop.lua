-- Stands behind qa/scenarios/scout-loop/control.lua in its copy for qa/record_ways.py and
-- writes the trip of `perimeter-gap`: the scout every 30 ticks, in tiles from the nest.
local STEP=30
local scene_update=perimeter_gap.update

local function tiles(q,p) return {math.floor((p.x-q.o.x)*100+.5)/100,math.floor((p.y-q.o.y)*100+.5)/100} end

function perimeter_gap.update(q,tick)
  scene_update(q,tick)
  local op,ways=q.op,q.ways or {path={},clear={},target=tiles(q,q.objective.position)}
  q.ways=ways
  if not op then return end
  if q.scout.valid and not q.done then
    local p=q.scout.position
    if (tick-q.start)%STEP==0 then
      local at=tiles(q,p)
      ways.path[#ways.path+1]={tick-q.start,at[1],at[2],op.field_notes.stage}
    end
    for _,row in ipairs(q.segments) do
      for _,t in ipairs(row.turrets) do
        ways.clear[row.name]=math.min(ways.clear[row.name] or math.huge,distance(p,t.position)-row.reach)
      end
    end
  end
  if not q.done then return end
  local s,book,rows,chunks=q.nest.surface,bases.book(engagements.state(),q.nest),{},{}
  for _,row in ipairs(q.segments) do
    local places={}
    for i,t in ipairs(row.turrets) do places[i]=tiles(q,t.position) end
    rows[#rows+1]={type=row.name,reach=row.reach,positions=places}
  end
  local cx,cy=math.floor(q.o.x/32),math.floor(q.o.y/32)
  for x=cx-2,cx+6 do
    for y=cy-8,cy+1 do
      local at=tiles(q,{x=x*32,y=y*32})
      chunks[#chunks+1]={at[1],at[2],math.floor(s.get_pollution{x=x*32+16,y=y*32+16}*10+.5)/10}
    end
  end
  local gap,behind=filed_gap(book,q),card(book,q.objective.unit_number)
  helpers.write_file('ways.json',helpers.table_to_json{nest=tiles(q,q.nest.position),turrets=rows,pollution_chunks=chunks,
    gap={at=tiles(q,gap.position),span=gap.span},
    objective={name=q.objective.name,at=ways.target,tied_to=tiles(q,behind.weak_point.position)},
    trip={ended=op.field_notes.trail.ended,entered_reach=q.inside~=nil,clear=ways.clear,ticks=tick-q.start},path=ways.path})
end
