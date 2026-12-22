-- The working check of a base, played without enemies (config.peace) by
-- qa/war_bases.py: a base is worth attacking only if it runs. In the second half
-- of the run every machine has to have done its work, with power for all, coal in
-- every boiler and rounds in every turret.
local idle=require('idle')
local works={}

local MACHINES={'mining-drill','furnace','assembling-machine','lab','boiler','generator','radar','roboport','inserter',
  'electric-turret','offshore-pump'}
-- Of a kind of machine that waits for others so much has to be at work all the
-- time: a drill waits for room on its belt and a lab for its science.
local SHARE={['mining-drill']=.6,lab=.3}

local function each(s,types) return s.find_entities_filtered{force='player',type=types} end

local function where(q,e) return e.name..' at '..e.position.x-q.origin.x..','..e.position.y-q.origin.y end

local NAMES={}
for name,id in pairs(defines.entity_status) do NAMES[id]=name end

local function sample(q,s,state)
  local status=defines.entity_status
  local bad={[status.no_power]='no power',[status.low_power]='low power',
    [status.not_plugged_in_electric_network]='no pole',[status.no_fuel]='no fuel'}
  state.samples=state.samples+1
  for _,e in ipairs(each(s,MACHINES)) do
    local id=e.unit_number
    if e.status==status.working then state.working[id]=(state.working[id] or 0)+1
    else state.waiting[id]=e.status end
    if bad[e.status] then state.faults[where(q,e)]=bad[e.status] end
  end
  for _,train in ipairs(game.train_manager.get_trains{surface=s}) do
    if train.station then
      state.stops[train.id]=state.stops[train.id] or {}
      state.stops[train.id][train.station.backer_name]=true
    end
  end
end

local function finished(s)
  local list={}
  for _,e in ipairs(each(s,{'furnace','assembling-machine'})) do list[e.unit_number]=e.products_finished end
  return list
end

local function judge(q,s,state)
  local report={samples=state.samples,machines={},faults=state.faults}
  local before=state.finished
  for _,e in ipairs(each(s,MACHINES)) do
    local share=(state.working[e.unit_number] or 0)/state.samples
    -- A pumpjack rests while its pipe is full.
    local row=report.machines[e.name] or {count=0,working=0,least=e.name~='pumpjack' and SHARE[e.type] or nil}
    report.machines[e.name]=row
    row.count,row.working=row.count+1,row.working+share
    if before[e.unit_number] and e.products_finished==before[e.unit_number] then
      report.faults[where(q,e)]='made nothing, '..(NAMES[state.waiting[e.unit_number]] or 'working')
    elseif e.type=='mining-drill' and e.status==defines.entity_status.no_minable_resources then
      report.faults[where(q,e)]='has no ore'
    end
  end
  for name,row in pairs(report.machines) do
    row.working=row.working/row.count
    if row.least and row.working<row.least then report.faults[name]='works '..math.floor(100*row.working)..'% of the time' end
  end
  for _,turret in ipairs(each(s,{'ammo-turret','electric-turret','fluid-turret'})) do
    if not idle.loaded(turret) then report.faults[where(q,turret)]='not loaded' end
  end
  for _,train in ipairs(game.train_manager.get_trains{surface=s}) do
    if table_size(state.stops[train.id] or {})<2 then report.faults['train '..train.id]='does not run' end
  end
  local standing=s.count_entities_filtered{force='player'}
  if standing~=state.standing then report.faults['the base']='has '..standing..' of '..state.standing..' buildings' end
  report.buildings=standing
  report.ok=next(report.faults)==nil
  return report
end

-- True when the run is over.
function works.update(q,s,tick,ticks)
  local state=q.works or {samples=0,working={},waiting={},faults={},stops={},standing=s.count_entities_filtered{force='player'}}
  q.works=state
  local t=tick-q.record.start
  if t==ticks/2 then state.finished=finished(s) end
  if t>ticks/2 then sample(q,s,state) end
  if t~=ticks then return false end
  helpers.write_file('works.json',helpers.table_to_json(judge(q,s,state)),false,0)
  return true
end

return works
