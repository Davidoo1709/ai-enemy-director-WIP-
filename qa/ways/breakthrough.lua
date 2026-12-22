-- A mod beside the war map for qa/record_ways.py: it writes every enemy unit near the factory
-- every STEP ticks between two moments, the losses up to then as the map's own measure counts
-- them, and the base as it stood at the start. It only reads, so the war goes as it went without it.
local export=require('__war-map__/export')
local world=require('__war-map__/world')
local config=require('config')
local STEP=20

local function tiles(v) return math.floor(v*10+.5)/10 end

script.on_init(function()
  storage.ways={start=nil,rows={},losses={}}
  export.write({},game.surfaces.nauvis,config.base,config.ground)
end)

script.on_event(defines.events.on_entity_died,function(event)
  local e,ways=event.entity,storage.ways
  if not ways.start or e.force.name~='player' or not e.prototype.is_building or not event.force or event.force.name~='enemy' then return end
  ways.losses[#ways.losses+1]={event.tick-ways.start,e.name,math.floor(e.position.x-world.ORIGIN.x),math.floor(e.position.y-world.ORIGIN.y)}
end)

script.on_nth_tick(STEP,function(event)
  local ways,o=storage.ways,world.ORIGIN
  -- The map begins its record in the same tick: it looks every 60.
  if event.tick%60==0 then ways.start=ways.start or event.tick end
  local tick=ways.start and event.tick-ways.start
  if not tick or tick<config.from or ways.done then return end
  local row={tick=tick,units={}}
  for i,u in ipairs(game.surfaces.nauvis.find_entities_filtered{force='enemy',type='unit',
      area={{o.x-config.near,o.y-config.near},{o.x+config.near,o.y+config.near}}}) do
    row.units[i]={u.unit_number,u.name,tiles(u.position.x-o.x),tiles(u.position.y-o.y)}
  end
  ways.rows[#ways.rows+1]=row
  if tick>=config.to then
    ways.done=true
    helpers.write_file('ways.json',helpers.table_to_json{ways=ways.rows,losses=ways.losses},false,0)
    log('WAYS-RECORDED')
  end
end)
