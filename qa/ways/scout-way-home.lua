-- Stands behind qa/scenarios/scout-loop/control.lua in its copy for qa/record_ways.py and
-- writes the way home of `trail-home`: the scout every 5 ticks, in tiles from the nest.
local STEP=5
local scene_update=trail_home.update

local function tiles(q,p) return {math.floor((p.x-q.o.x)*100+.5)/100,math.floor((p.y-q.o.y)*100+.5)/100} end

function trail_home.update(q,tick)
  scene_update(q,tick)
  local op,ways=q.op,q.ways or {path={}}
  q.ways=ways
  if not op then return end
  local stage=op.field_notes.stage
  if q.scout.valid and not q.done and (stage=='back' or stage=='home') then
    local at=tiles(q,q.scout.position)
    if q.gun and q.gun.seen and not ways.seen_at then ways.seen_at=at end
    if (tick-q.start)%STEP==0 then ways.path[#ways.path+1]={tick-q.start,at[1],at[2],stage} end
  end
  if not q.done then return end
  local gun,lag=q.gun,q.lag
  helpers.write_file('ways.json',helpers.table_to_json{nest=tiles(q,q.nest.position),
    gun={at=tiles(q,gun.entity.position),reach=gun.reach,margin=margin,placed=gun.placed},
    events={gun_seen=gun.seen.tick,gun_seen_distance=gun.seen.distance,seen_at=ways.seen_at,put_back=lag.put.tick,
      left_the_spot=lag.left,delivered=tick-q.start,deadline=q.deadline-q.start},path=ways.path})
end
