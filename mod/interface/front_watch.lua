-- The motion sensors of the players: each sends how many enemies it notices to its circuit network.
local watch={}

local function state()
  if not storage.fed_watch then storage.fed_watch={sensors={},sensor_ids={},cursor=1} end
  return storage.fed_watch
end

function watch.built(entity)
  if not entity or not entity.valid or entity.name~='fed-motion-sensor' then return end
  local s=state()
  if s.sensor_ids[entity.unit_number] then return end
  s.sensor_ids[entity.unit_number]=true
  s.sensors[#s.sensors+1]={entity=entity,id=entity.unit_number}
  entity.operable=false
  entity.get_or_create_control_behavior().parameters={first_constant=0,second_constant=0,operation='+',
    output_signal={type='virtual',name='signal-fed-motion'}}
end

local function measure(s,tick,enabled)
  for _=1,math.min(#s.sensors,48) do
    if s.cursor>#s.sensors then s.cursor=1 end
    local reading=s.sensors[s.cursor]
    if not reading then break end
    local e=reading.entity
    if not e.valid then
      s.sensor_ids[reading.id]=nil
      s.sensors[s.cursor]=s.sensors[#s.sensors]
      s.sensors[#s.sensors]=nil
    else
      -- Factorio puts a constant zero-output combinator to sleep even while
      -- it has power and a connected wire. A new reading must wake it. What the
      -- combinator sends is read from itself: a blueprint pasted over it can bring
      -- the reading of another sensor.
      local powered=enabled and not e.disabled_by_script and e.energy>0 and e.surface.name=='nauvis'
      if powered then
        local enemies=e.surface.find_entities_filtered{position=e.position,radius=12,force=game.forces.enemy,type='unit',limit=20}
        if #enemies>0 then reading.seen,reading.count=tick,#enemies end
      else reading.seen=nil end
      local output=reading.seen and math.max(0,reading.count-math.floor((tick-reading.seen)/60)) or 0
      local behavior=e.get_or_create_control_behavior()
      if (behavior.parameters.first_constant or 0)~=output then
        behavior.parameters={first_constant=output,second_constant=0,operation='+',
          output_signal={type='virtual',name='signal-fed-motion'}}
      end
      s.cursor=s.cursor+1
    end
  end
end

function watch.tick(tick,enabled) measure(state(),tick,enabled) end

-- Up to 0.34 the radars of a force reported the enemies they saw as contacts for the panel.
function watch.migrate()
  local s=storage.fed_watch
  if s then s.feeds,s.radar_search=nil,nil end
  if storage.fed_waves then storage.fed_waves.watched=nil end
end

return watch
