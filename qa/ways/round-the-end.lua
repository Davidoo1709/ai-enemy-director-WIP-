-- Stands behind qa/scenarios/engine-calls/control.lua in its copy for qa/record_ways.py and
-- writes the wave of `round`: its leading group and every unit every 30 ticks, in tiles from the nest.
local STEP=30
local scene_update=round_end.update

local function tiles(v) return math.floor(v*10+.5)/10 end

function round_end.update(q,tick)
  if (tick-q.start)%STEP==0 then
    local lead=q.wave.group.valid and q.wave.group.position
    local row={tick=tick-q.start,phase=q.wave.phase,units={},
      group=lead and {tiles(lead.x-q.o.x),tiles(lead.y-q.o.y)} or q.ways[#q.ways].group}
    for i,u in ipairs(q.units) do
      -- A dead unit keeps its place in the row, so that each one can be followed.
      row.units[i]=u.valid and {tiles(u.position.x-q.o.x),tiles(u.position.y-q.o.y)} or false
    end
    q.ways=q.ways or {}
    q.ways[#q.ways+1]=row
  end
  local target,guns,wall=q.target.valid and {name=q.target.name,at={q.target.position.x-q.o.x,q.target.position.y-q.o.y}} or q.stood,{},{from=math.huge,to=-math.huge}
  q.stood=target
  scene_update(q,tick)
  if not q.done then return end
  for i,gun in ipairs(q.guns) do guns[i]={gun.position.x-q.o.x,gun.position.y-q.o.y} end
  for _,e in ipairs(q.line) do
    if e.name=='stone-wall' then
      local x,y=e.position.x-q.o.x,e.position.y-q.o.y
      wall.x,wall.from,wall.to=x,math.min(wall.from,y-.5),math.max(wall.to,y+.5)
    end
  end
  helpers.write_file('ways.json',helpers.table_to_json{nest={0,0},target=target,
    wall=wall,guns={reach=18,at=guns},
    wave={units=#q.units,name='medium-biter',living=q.m.living,damaged=q.m.hurt,nearest_gun=q.near,ended=q.m.ended},ways=q.ways})
end
