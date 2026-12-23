-- Connect a real motion sensor and a charged substation network. The production handlers read
-- the sensor; what the wire carries is the engine's.
local id=defines.wire_connector_id
local signal={type="virtual",name="signal-fed-motion"}

local function setup(tick,player)
  local map=game.surfaces.nauvis
  map.request_to_generate_chunks({336,96},3)
  map.force_generate_chunk_requests()
  for _,e in ipairs(map.find_entities_filtered{area={{305,71},{370,130}}}) do
    if e.type~="character" then e.destroy() end
  end
  local tiles={}
  for x=305,370 do for y=71,130 do tiles[#tiles+1]={name="grass-1",position={x,y}} end end
  map.set_tiles(tiles)
  local function build(name,x,y)
    local e=assert(map.create_entity{name=name,position={x,y},force=player.force,raise_built=true})
    e.destructible=false
    return e
  end
  local sensor=build("fed-motion-sensor",332,96)
  local pole=build("substation",335,93)
  -- A radar that sees the animals sends the player no alert.
  local radar=build("radar",339,97)
  local out=sensor.get_wire_connector(id.combinator_output_red,true)
  assert(out.connect_to(pole.get_wire_connector(id.circuit_red,true)),"circuit wiring failed")
  local group=assert(map.create_unit_group{position={327,99},force="enemy"})
  local units={}
  for i=1,3 do
    units[i]=assert(map.create_entity{name="small-biter",position={328,96+i},force="enemy"})
    group.add_member(units[i])
  end
  group.set_command{type=defines.command.stop,distraction=defines.distraction.none}
  assert(#group.members==3 and sensor.operable==false)
  storage.qa_instruments={started=tick,sensor=sensor,pole=pole,radar=radar,group=group,units=units,stage="unpowered"}
end

local function wire(q)
  local network=q.pole.get_circuit_network(id.circuit_red)
  return network and network.get_signal(signal) or 0
end

local function alerts(player)
  local count=0
  for _,kinds in pairs(player.get_alerts{type=defines.alert_type.custom}) do
    for _,list in pairs(kinds) do count=count+#list end
  end
  return count
end

script.on_nth_tick(1,function(event)
  local tick,player=event.tick,game.get_player(1)
  if not player or tick<300 then return end
  if not storage.qa_instruments then setup(tick,player) end
  local q=storage.qa_instruments
  if tick-q.started>=3000 then error("front instruments timed out in "..q.stage) end
  if q.stage=="unpowered" then
    if tick-q.started<125 then return end
    assert(wire(q)==0,"a sensor without power sent a signal")
    q.battery=assert(q.sensor.surface.create_entity{name="accumulator",position={335,96},force=player.force})
    q.battery.energy=q.battery.electric_buffer_size
    q.stage="listening"
  elseif q.stage=="listening" then
    if tick%60==0 and tick-q.started<450 then
      log("INSTRUMENT-READING "..helpers.table_to_json{wire=wire(q),programmed=q.sensor.get_or_create_control_behavior().parameters.first_constant,
        sensor_power=q.sensor.energy,sensor_awake=q.sensor.active,disabled=q.sensor.disabled_by_script,group=q.group.valid})
    end
    if wire(q)~=3 or q.radar.status~=defines.entity_status.working then return end
    q.peak,q.heard=3,q.heard or tick
    -- Long enough for a look of the front watch at every animal a radar sees.
    if tick-q.heard<180 then return end
    assert(player.force.is_chunk_visible(q.radar.surface,{10,3}),"the radar does not see the animals")
    assert(alerts(player)==0,"a radar that sees an animal put an alert on the map")
    q.left=tick
    for _,u in ipairs(q.units) do u.destroy() end
    q.stage="decay"
  elseif q.stage=="decay" then
    local level=wire(q)
    if level>0 and level<q.peak then q.intermediate=true end
    if tick-q.left<360 then return end
    assert(q.intermediate and level==0,"signal did not decay through the physical circuit")
    log("FRONT-INSTRUMENTS "..helpers.table_to_json{wire_peak=q.peak,wire_final=level})
    log("ENEMY-DIRECTOR-PASS front-instruments")
    script.finish_test(true)
  end
end)
