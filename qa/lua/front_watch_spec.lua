-- The motion sensors: what one sends to its circuit network, and when it sends nothing.
package.path='mod/?.lua;'..package.path
local watch=require('interface.front_watch')
local behavior={}
local surface={name='nauvis',index=1}
local sensor={name='fed-motion-sensor',unit_number=3,valid=true,active=false,disabled_by_script=false,position={x=10,y=0},
  surface=surface,energy=30,get_or_create_control_behavior=function() return behavior end}
local nearby=true
surface.find_entities_filtered=function(q)
  assert(q.type=='unit','the watch searched for '..tostring(q.type))
  return nearby and {{valid=true}} or {}
end
storage={}
game={forces={enemy={}},tick=0}
local function sent() return behavior.parameters.first_constant end
watch.tick(30,true)
watch.built(sensor)
watch.built(sensor)
assert(#storage.fed_watch.sensors==1 and sensor.operable==false and sent()==0)
watch.built{valid=true,name='arithmetic-combinator',unit_number=4}
assert(#storage.fed_watch.sensors==1,'a combinator is watched')
watch.tick(60,true)
assert(sent()==1)
-- The reading fades by one a second.
nearby=false
watch.tick(119,true)
assert(sent()==1)
watch.tick(120,true)
assert(sent()==0)
nearby=true
watch.tick(150,true)
assert(sent()==1)
sensor.energy=0
watch.tick(180,true)
assert(sent()==0,'a sensor without power sends')
-- A blueprint pasted over the sensor brings the reading of another one.
behavior.parameters={first_constant=14,second_constant=0,operation='+',output_signal={type='virtual',name='signal-fed-motion'}}
watch.tick(200,true)
assert(sent()==0,'a pasted blueprint left a false signal')
-- A reading that stays is not written again.
local kept=behavior.parameters
watch.tick(220,true)
assert(behavior.parameters==kept,'an unchanged reading was written again')
sensor.energy,sensor.disabled_by_script=30,true
watch.tick(240,true)
assert(sent()==0)
sensor.disabled_by_script=false
watch.tick(250,true)
assert(sent()==1)
watch.tick(260,false)
assert(sent()==0,'a sensor sends while the watch is off')
sensor.valid=false
watch.tick(270,true)
assert(#storage.fed_watch.sensors==0 and next(storage.fed_watch.sensor_ids)==nil,'a sensor that is gone stayed')
print('PASS the motion sensor sends what it notices while it has power')

-- A save of 0.34 loses the radar contacts and keeps its sensors.
do
  sensor.valid=true
  storage={fed_watch={feeds={[1]={[7]={id=7,owner=1,action='take'}}},radar_search={[7]={}},sensors={{entity=sensor,id=3}},sensor_ids={[3]=true},cursor=1},
    fed_waves={records={},watched=1300}}
  watch.migrate()
  local s=storage.fed_watch
  assert(s.feeds==nil and s.radar_search==nil and storage.fed_waves.watched==nil,'the contacts stayed in the save')
  assert(#s.sensors==1 and s.sensor_ids[3] and s.cursor==1,'the sensors went with the contacts')
  storage={}
  watch.migrate()
  assert(next(storage)==nil,'migrating a world without sensors wrote storage')
end
print('PASS an older save loses its radar contacts and keeps its sensors')

local exported
remote={call=function() return {
  host={roles={tactic='ready'},private_field='private'},
  status='ready',credits=170,brood={queued=3},active_units=60,colonies={sites=6},
  recent_decisions={{chosen='secret-rally'}},decision_counts={operation={requested=4,applied=3}},
  compatibility={signature='safe'}
} end}
script={active_mods={base='2.0.77',director='0.10.20'},mod_name='director'}
storage.fed_campaign_orders={classified='plan'}
helpers={table_to_json=function(value) exported=value;return '{}' end,write_file=function() end}
local report=require('interface.support_report')
local viewer={index=2,admin=false,print=function() end}
report.export(viewer)
assert(exported.decision_counts.operation.applied==3 and exported.host.roles.tactic=='ready')
for _,field in ipairs{'counts','economy','brood','campaign_orders','colonies','recent_decisions'} do
  assert(not exported[field],field..' disclosed to ordinary player')
end
assert(not exported.host.private_field)
viewer.admin=true
report.export(viewer)
assert(exported.economy.credits==170 and exported.campaign_orders and exported.recent_decisions)
