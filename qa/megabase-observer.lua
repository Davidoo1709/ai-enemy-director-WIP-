-- Private observer for a supplied world. It adds no entities.
local function inventory(s)
  local result={peaceful=s.peaceful_mode,no_enemies=s.no_enemies_mode}
  for _,kind in ipairs{'unit-spawner','ammo-turret','fluid-turret','electric-turret','assembling-machine','radar'} do
    result[kind]=s.count_entities_filtered{type=kind,force=kind=='unit-spawner' and 'enemy' or 'player'}
  end
  return result
end
script.on_event(defines.events.on_entity_damaged,function(e)
  local unit=e.cause
  if not (unit and unit.valid and unit.type=='unit' and unit.force==game.forces.enemy and
      e.entity.force==game.forces.player and e.final_damage_amount>0) then return end
  local group=unit.commandable and unit.commandable.parent_group
  if not group then return end
  local state=remote.call('factorio-enemy-director','status')
  for _,op in ipairs(state.combat and state.combat.operations or {}) do
    if op.id==group.unique_id then
      local hits=storage.hits or {}
      local name=e.entity.name
      hits[name]=(hits[name] or 0)+1
      storage.hits=hits
      return
    end
  end
end)
script.on_nth_tick(120,function(e)
  local s=game.surfaces.nauvis
  if not storage.start then
    storage.start=e.tick
    storage.map=inventory(s)
  end
  local state=remote.call('factorio-enemy-director','status')
  local seen=storage.maximum or {fronts=0,physical=0}
  seen.fronts=math.max(seen.fronts,state.active_fronts or 0)
  for _,op in ipairs(state.combat and state.combat.operations or {}) do seen.physical=math.max(seen.physical,op.present or 0) end
  storage.maximum=seen
  helpers.write_file('megabase-live.json',helpers.table_to_json{ticks=e.tick-storage.start,status=state.status,
    map=storage.map,hit_events=storage.hits or {},difficulty=state.difficulty,maximum=seen,paid=state.units_committed,operations=state.operation_count,
    roles=state.host and state.host.roles,decisions=state.decision_counts,
    raid_reviews=state.raid_reviews,paid_objective_hits=state.combat.paid_objective_hits,
    trace=state.recent_decisions,credits=state.credits},false,0)
end)
