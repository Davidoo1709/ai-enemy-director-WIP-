local active_mods=require('active-mods')
-- Where a wave strikes: a scout follows the smoke to a factory without turrets and brings home
-- two machines, each in a sector of its own. On Nightmare the base spends a full bank on a
-- wave, and at its staging point the model chooses. The scene ends once a wave whose question
-- was answered hits a building.
local function status() return remote.call('factorio-enemy-director','status') end
local function finish(report)
  report.active_mods=active_mods()
  helpers.write_file('engine-model.json',helpers.table_to_json(report),false,0)
  storage.finished=true
  if report.phase=='complete' then game.server_save('engine-model-proof') end
end

local SITES={{x=150,y=-20},{x=150,y=20}}

local function setup(s)
  s.request_to_generate_chunks({64,0},5)
  s.force_generate_chunk_requests()
  s.peaceful_mode=false
  for _,e in ipairs(s.find_entities_filtered{area={{-64,-96},{224,96}}}) do if e.type~='character' then e.destroy() end end
  for _,e in ipairs(s.find_entities_filtered{force='enemy'}) do e.destroy() end
  local tiles={}
  for x=-48,190 do for y=-64,64 do tiles[#tiles+1]={name='grass-1',position={x,y}} end end
  s.set_tiles(tiles)
  game.map_settings.enemy_expansion.enabled=false
  game.forces.enemy.set_evolution_factor(.5,s)
  storage.nests={}
  for _,p in ipairs{{0,0},{0,12},{0,-12}} do
    storage.nests[#storage.nests+1]=assert(s.create_entity{name='biter-spawner',position=p,force='enemy',raise_built=true})
  end
  for _,site in ipairs(SITES) do assert(s.create_entity{name='assembling-machine-1',position=site,force='player'}) end
end

-- The factory's smoke grows denser from the nests to the machines.
local function smoke(s)
  for step=0,4 do
    for row=-1,0 do
      local p={x=step*32+16,y=row*32+16}
      local missing=10*(step+1)-s.get_pollution(p)
      if missing>0 then s.pollute(p,missing) end
    end
  end
end

script.on_event(defines.events.on_entity_damaged,function(event)
  local unit=event.cause
  if storage.finished or not (unit and unit.valid and unit.type=='unit') then return end
  local group=unit.commandable.parent_group
  if storage.choice and group and storage.choice.group=='wave:'..group.unique_id and event.final_damage_amount>0
      and event.entity.force==game.forces.player and not storage.applied then
    storage.applied={tick=event.tick,wave=group.unique_id,target=event.entity.name,damage=event.final_damage_amount}
  end
end)

script.on_event(defines.events.on_tick,function(event)
  if storage.finished then return end
  local s=game.surfaces.nauvis
  local snap=status()
  if not storage.nests then
    if snap.status=='ready' then
      setup(s)
      storage.started,game.speed=event.tick,32
    end
    return
  end
  if event.tick%60==0 then smoke(s) end
  if event.tick%1200==0 then
    log('ENGINE-MODEL tick '..event.tick..' waves '..snap.waves.commanded..' asked '..snap.questions.asked.wave..' credits '..snap.credits
      ..' clutches '..helpers.table_to_json(snap.waves.cycle))
  end
  -- Slow enough for an answer within the 300 ticks a wave waits for it.
  if game.speed>3 and snap.waves.commanded>0 then game.speed=3 end
  for _,row in ipairs(snap.recent_decisions or {}) do
    if not storage.choice and row.event=='choice' and row.role=='operation' and row.group:match('^wave:') then
      storage.choice={group=row.group,chosen=row.chosen,options=row.options,asked=row.observed,taken=row.tick}
    end
  end
  if storage.applied then finish{phase='complete',choice=storage.choice,applied=storage.applied,questions=snap.questions}
  elseif event.tick-storage.started>=24000 then
    finish{phase='failed',error='No wave with an answered question hit a building in 24000 ticks',
      choice=storage.choice,questions=snap.questions,waves=snap.waves}
  end
end)
