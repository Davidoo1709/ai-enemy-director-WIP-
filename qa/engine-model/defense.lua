local active_mods=require('active-mods')
-- What a group that defends a nest does: a player stands at a nest and shoots at it, and a worm
-- stands behind the nest. The group that the colony sends may attack or draw the player to the
-- worm, and asks the model. The scene ends once the group is under the order that was chosen.
local function status() return remote.call('factorio-enemy-director','status') end
local function finish(report)
  report.active_mods=active_mods()
  helpers.write_file('engine-model.json',helpers.table_to_json(report),false,0)
  storage.finished=true
  if report.phase=='complete' then game.server_save('engine-model-proof') end
end

local function setup(s,tick)
  s.request_to_generate_chunks({240,0},3)
  s.force_generate_chunk_requests()
  s.peaceful_mode=false
  for _,e in pairs(s.find_entities_filtered{area={{195,-40},{285,40}}}) do e.destroy() end
  local tiles={}
  for x=200,280 do for y=-32,32 do tiles[#tiles+1]={name='grass-1',position={x,y}} end end
  s.set_tiles(tiles)
  storage.nest=assert(s.create_entity{name='biter-spawner',position={240,0},force='enemy',raise_built=true})
  for i=1,12 do assert(s.create_entity{name='small-biter',position={233,-7+i},force='enemy'}) end
  assert(s.create_entity{name='small-worm-turret',position={230,0},force='enemy'})
  storage.attacker=assert(s.create_entity{name='character',position={258,0},force='player'})
  storage.started=tick
end

script.on_event(defines.events.on_tick,function(event)
  if storage.finished then return end
  local snap=status()
  if not storage.nest then
    if snap.status=='ready' and event.tick%60==58 then setup(game.surfaces.nauvis,event.tick) end
    return
  end
  local attacker=storage.attacker
  if attacker.valid then
    attacker.health=attacker.max_health
    if event.tick%60==0 and storage.nest.valid then
      storage.nest.health=storage.nest.max_health
      storage.nest.damage(7,game.forces.player,'physical',attacker)
    end
  end
  for _,row in ipairs(snap.recent_decisions or {}) do
    if row.event=='choice' and row.role=='tactic' and row.tick>=storage.started and not storage.choice then
      storage.choice={group=row.group,chosen=row.chosen,options=row.options,asked=row.observed,taken=row.tick}
    end
  end
  for _,op in ipairs(snap.combat.operations) do
    if storage.choice and tostring(op.id)==storage.choice.group and op.choice==storage.choice.chosen then
      storage.applied={tick=event.tick,group=op.id,members=op.present}
    end
  end
  if storage.applied then finish{phase='complete',choice=storage.choice,applied=storage.applied,alarms=snap.combat.alarms}
  elseif event.tick-storage.started>=3600 then
    finish{phase='failed',error='No defending group took an order of the model in 3600 ticks',choice=storage.choice,
      alarms=snap.combat.alarms,operations=snap.combat.operations}
  end
end)
