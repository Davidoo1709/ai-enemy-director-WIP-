-- Every waiting wave looks for another one of its base each second: of several it meets the
-- one with the lowest unique_id, and no look sorts the list of all waves.
package.path='mod/?.lua;'..package.path
local f=dofile('qa/lua/front_fixture.lua')()
settings={global={},startup={}}
data={extend=function(_,rows) for _,row in ipairs(rows) do settings.global[row.name]={value=row.default_value} end end}
dofile('mod/settings.lua')
storage.enemy_director={enabled=true,recruitment='free-units',surface_scope='nauvis',initialized_tick=0}
storage.fed_host_options={}
defines.group_state={gathering=0,moving=1,attacking_distraction=2,attacking_target=3,finished=4}
table_size=function(t) local n=0 for _ in pairs(t) do n=n+1 end return n end
script.register_on_object_destroyed=function(object) return object.unique_id end
f.enemy.get_evolution_factor=function() return 0 end
f.map.peaceful_mode=false
prototypes.mod_data={['fed-turret-priors']=f.priors,['fed-roles']={data={units={['small-biter']={role='biter',tier=1,slots=1,price=1,evolution=0}}}}}
storage.fed_link.roles.operation='off'

local waves=require('campaign.waves')
local wave_registry=require('campaign.wave_registry')
local ordered=require('field.ordered')
local budget=require('campaign.wave_budget')
local map_rules=require('campaign.map_rules')
local bases=require('field.bases')
local s=require('field.engagements').state()

-- So many bases, 400 tiles apart, with one wave of two units each that gathers at tick 0.
local function gathering(count)
  storage.fed_waves=nil
  s.nests,s.index,s.bases,s.base_cells,s.queues={},{},nil,nil,nil
  for i=1,count do
    local nest=f.entity('unit-spawner','biter-spawner',400*i,0,f.enemy)
    s.nests[i],s.index[nest.unit_number]={id=nest.unit_number,nest=nest},i
  end
  bases.migrate(s)
  local list={}
  for i=1,count do
    local at=s.nests[i].nest.position
    local g=f.map.create_unit_group{position=at,force=f.enemy}
    g.state=defines.group_state.moving
    for _=1,2 do g.add_member(f.guard(s.nests[i].nest,'small-biter')) end
    list[i]=wave_registry.register(g,bases.of(s,s.nests[i].nest).id,0)
    list[i].phase,list[i].gathers='gathering',0
  end
  return list
end
local function decide(tick)
  game.tick=tick
  waves.decide(tick,budget.wave_rules(nil,budget.rules(map_rules.get()),tick))
end

local keys,sorts=ordered.keys,0
ordered.keys=function(...) sorts=sorts+1 return keys(...) end
for _,count in ipairs{4,64} do
  local list=gathering(count)
  sorts=0
  decide(60)
  for _,wave in ipairs(list) do assert(wave.phase=='gathering','a wave that waits left') end
  assert(sorts==1,count..' waiting waves sorted a list '..sorts..' times')
end
ordered.keys=keys
print('PASS the looks of waiting waves sort nothing')

-- Of the waves that wait at one base each meets the lowest, in whatever order the table
-- holds them.
do
  local log=require('campaign.wave_log')
  local join,met=log.join,{}
  local list=gathering(4)
  local number={}
  for i,wave in ipairs(list) do wave.base,number[wave]=list[1].base,i end
  log.join=function(host,donor,tick) met[#met+1]=number[host]..'<'..number[donor] return join(host,donor,tick) end
  local plain=pairs
  dofile('qa/lua/descending_pairs.lua')
  decide(60)
  pairs,log.join=plain,join
  assert(table.concat(met,' ')=='1<2 1<3 1<4','who met whom: '..table.concat(met,' '))
end
print('PASS a wave meets the one with the lowest id')

-- Two that waited by day do not merge beyond the size of one wave. The clutch called to one meets it whatever
-- its size, else it would be called there again and again.
do
  local wave_meeting=require('campaign.wave_meeting')
  local list=gathering(2)
  for i,wave in ipairs(list) do
    wave.phase,wave.staging,wave.slots,wave.base='holding',{x=10*i,y=100},80,list[1].base
    wave.target={kind='sector',sector=1}
  end
  assert(wave_meeting.fellow(list[1],{holding=true},16)==list[2],'two waves of a night do not meet')
  list[1].by_day=true
  assert(not wave_meeting.fellow(list[1],{holding=true},16) and not wave_meeting.fellow(list[2],{holding=true},16),'160 slots merge')
  assert(wave_meeting.fellow(list[1],{holding=true})==list[2],'they stage at two points')
  list[2].clutch={bought=0}
  assert(wave_meeting.fellow(list[1],{holding=true},16)==list[2] and wave_meeting.fellow(list[2],{holding=true},16)==list[1],
    'a called clutch does not meet its wave')
end
print('PASS waves that waited by day merge up to the size of one wave')

-- A wave of a joint strike waits at its staging point while another one of it is on its way to its
-- own or has not left its nests, at most until the blow is over.
do
  local wave_meeting=require('campaign.wave_meeting')
  local awaits=wave_meeting.awaits
  local list=gathering(3)
  storage.fed_cycle=nil
  for i,wave in ipairs(list) do
    wave.phase,wave.staging='holding',{x=400*i,y=100}
    wave.blow=i<3 and {id=7,ends=900} or {id=8,ends=900}
  end
  list[2].phase='staging'
  assert(awaits(list[1],600),'a wave does not wait for the other on its way')
  -- For a clutch of the blow that is still at its nests one of them stands there, or none does.
  assert(wave_meeting.stands(7) and wave_meeting.stands(8) and not wave_meeting.stands(9))
  list[1].phase='staging'
  assert(not wave_meeting.stands(7),'a wave on its way stands')
  list[1].phase='holding'
  -- Whoever is shot at there waits for nobody.
  list[1].hurt=400
  assert(not awaits(list[1],600) and awaits(list[1],601),'a wave waits under fire')
  list[1].hurt=nil
  assert(not awaits(list[2],600),'the last one waits for those that are there')
  assert(not awaits(list[3],600),'a wave waits for another blow')
  assert(not awaits(list[1],900),'a wave waits for ever')
  local members=list[2].members
  list[2].members={}
  assert(not awaits(list[1],600),'a wave waits for the dead')
  list[2].members=members
  for _,phase in ipairs{'holding','dispatched','breach','home'} do
    list[2].phase=phase
    assert(not awaits(list[1],600),'a wave waits for one that is '..phase)
  end
  -- Both are there: the one with the longer way from its staging point goes first, the other as much
  -- later as its own is shorter. Small biters walk so many tiles a tick.
  local pace=require('field.deadlines').pace(list[1].group.members)
  for i,wave in ipairs(list) do
    wave.phase,wave.corridor='holding',{path={{x=0,y=0},{x=0,y=100},{x=0,y=100+pace*(i==1 and 120 or 300)}}}
  end
  assert(awaits(list[1],600) and not awaits(list[2],600),'the shorter way does not wait for the longer one')
  wave_meeting.sets_out(list[2],600)
  list[2].phase='dispatched'
  assert(math.abs(list[2].strikes-900)<.01 and awaits(list[1],720) and not awaits(list[1],780),'it does not go in time')
  assert(not awaits(list[3],600))
  -- A wood on its own way makes that the longer one.
  local count=f.map.count_entities_filtered
  local looks=0
  f.map.count_entities_filtered=function(q) looks=looks+1 local a=q.area return (a[2][1]-a[1][1])*(a[2][2]-a[1][2]) end
  for _,wave in ipairs(list) do wave.corridor={path=wave.corridor.path} end
  assert(not awaits(list[1],600),'the wood on the way of a wave takes no time')
  -- The way stays the same while the wave holds, so its woods are counted once.
  assert(looks>0)
  looks=0
  assert(not awaits(list[1],660) and looks==0,'the woods were counted again')
  f.map.count_entities_filtered=count
  list[2].phase,list[2].strikes='home',nil
  storage.fed_cycle={bases={[1]={clutch={ready=0,leaves=700,blow={id=7,ends=900}}}},ended={},outcomes={}}
  assert(awaits(list[1],600),'a wave does not wait for one that has not left yet')
  -- It holds for them by its default, up to its own deadline, and leaves with the time of its strike.
  list[1].hold_deadline=700
  local decisions=require('campaign.wave_decisions')
  assert(decisions.hold(s,list[1],660)==true and decisions.hold(s,list[1],700)==false,'the wave does not hold for those that strike with it')
  list[1].blow=nil
  assert(not awaits(list[1],600),'a wave without a blow waits')
  wave_meeting.sets_out(list[1],600)
  assert(not list[1].strikes)
end
print('PASS a wave waits at its staging point for those that strike with it')

-- While it waits for them it does not stand in a block: it rests for 4 seconds, walks 20 tiles back toward its base and
-- to its staging point again. Its plan stays the next step.
do
  defines.behavior_result={success=0,fail=1,deleted=2,in_progress=3}
  local wave=gathering(1)[1]
  local g,plan=wave.group,{type='go_to',destination={x=0,y=500},radius=8,distraction='none'}
  wave.staging,wave.hold_deadline,wave.blow={x=400,y=100},9000,{id=7,ends=9000}
  wave.target={kind='trail'}
  storage.fed_cycle={bases={[99]={clutch={ready=0,leaves=9000,blow={id=7,ends=9000}}}},ended={},outcomes={}}
  g.position={x=400,y=100}
  require('campaign.wave_orders').hold(wave,{plan})
  local function ends(tick,result)
    g=wave.group
    g.command,game.tick=nil,tick
    waves.on_command_completed{unit_number=g.unique_id,result=defines.behavior_result[result or 'success'],tick=tick}
    g=wave.group
    assert(wave.phase=='holding' and wave.step==1 and wave.steps[2]==plan,'the wave lost its plan')
    return wave.steps[1]
  end
  local function rests(step) return step.type=='stop' and step.ticks==240 and g.command.type==defines.command.stop end
  assert(rests(ends(600)),'it does not rest first')
  local step=ends(840)
  assert(step.type=='go_to' and step.to.x==400 and step.to.y==80 and step.distraction=='by_damage','it does not walk toward its base')
  g.position={x=400,y=80}
  assert(rests(ends(960)),'it does not rest there')
  step=ends(1200)
  assert(step.type=='go_to' and step.to.y==100,'it does not walk back to its staging point')
  assert(rests(ends(1260,'fail')),'a walk that failed is given again')
  -- Where a gun it knows reaches the way back, or water lies on it, it stands: it was to go to its base now.
  g.position={x=400,y=100}
  local book,tile=bases.get(s,wave.base).book,f.map.get_tile
  book.defenses={{id=90,name='gun-turret',type='ammo-turret',position={x=400,y=70},reach=15,seen=0}}
  assert(rests(ends(1300)),'it walks under a gun')
  book.defenses={}
  f.map.get_tile=function(_,y) return {name=y==90 and 'water' or 'grass-1',collides_with=function() return y==90 end} end
  assert(rests(ends(1340)),'it walks round a lake')
  f.map.get_tile=tile
  assert(ends(1380).to.y==80,'it does not walk again')
  -- One that waits for another reason stands.
  wave.blow=nil
  require('campaign.target_order').coming=function() return true end
  require('campaign.wave_orders').hold(wave,{plan})
  assert(ends(1500).ticks==600,'a wave without a blow strolls')
end
print('PASS a wave that waits for a joint strike does not stand still')

-- A larger wave that takes in one that waits for company waits no longer than that one would have.
do
  local list=gathering(2)
  local larger,few=list[1],list[2]
  larger.slots,few.slots,few.company=9,2,500
  local stays=require('campaign.wave_meeting').merge(few,larger,60)
  assert(stays==larger and larger.company==500,'the wait of the few is forgotten')
end
print('PASS a wait for company outlives a merge')
