-- What the waves of the mod went for as they left, from its own wave log. The log keeps the newest
-- waves only, 16 in the released mod, so it is read with every sample, every 600 ticks.
--
-- * open: a target of the base's own that no turret the base knows fires at, nor on the way there.
-- * without a target: the wave follows the smoke.
-- * called: another wave's breach called it before it chose a target.
-- * low: a target of the base's own that the wave goes at with a low chance on every way it weighed, and no other target
--   that it could beat (a peripheral strike).
-- * the busiest target: the 32-tile sector that most waves left for, by their own choice or called.
local aims={}

function aims.new() return {seen={},sent=0,open=0,low=0,blind=0,called=0,sectors={}} end

function aims.open(target)
  return target.kind=='sector' and target.seen_turrets==0 and not target.last
end

local function low(row)
  if not row.corridors or row.plan and row.plan.option=='peripheral' then return false end
  for _,corridor in ipairs(row.corridors) do
    if corridor.band~='low' then return false end
  end
  return true
end

local function add(state,row,start)
  local target=row.target
  state.sent=state.sent+1
  if not target or target.kind=='breach' then state.called=state.called+1
  elseif target.kind=='trail' then state.blind=state.blind+1
  elseif aims.open(target) then
    state.open=state.open+1
    state.first_open=math.min(state.first_open or math.huge,row.tick-start)
  end
  if target and target.kind=='sector' and low(row) then state.low=state.low+1 end
  if target and target.sector and target.kind~='trail' then state.sectors[target.sector]=(state.sectors[target.sector] or 0)+1 end
end

function aims.read(state,rows,start)
  for _,row in ipairs(rows) do
    if not state.seen[row.id] then
      state.seen[row.id]=true
      add(state,row,start)
    end
  end
end

function aims.result(state)
  local busiest={waves=0}
  for sector,waves in pairs(state.sectors) do
    if waves>busiest.waves or waves==busiest.waves and sector<busiest.sector then busiest={sector=sector,waves=waves} end
  end
  return {sent=state.sent,open=state.open,first_open=state.first_open,low=state.low,blind=state.blind,called=state.called,busiest=busiest}
end

return aims
