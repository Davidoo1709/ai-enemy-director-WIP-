-- The classic base and the measure of the war map (qa/scenarios/war-map), without an engine.
package.path='qa/scenarios/war-map/?.lua;'..package.path
local plan=require('plan')
local classic=require('bases.classic')
local ORDER=require('kit.turn').ORDER

-- A generator as the engine's: random(n) and random(a,b), alike for close seeds.
local function generator(map_seed)
  local state=plan.seed(map_seed)
  state=state-state%342
  return function(a,b)
    state=(state*1103515245+12345)%2147483648
    local low,high=b and a or 1,b or a
    return low+math.floor(state/2147483648*(high-low+1))
  end
end

local function counts(drawn)
  local by={}
  for _,row in ipairs(drawn.buildings) do by[row.name]=(by[row.name] or 0)+1 end
  return by
end

-- Every seed gives the same factory: the sides change places, not numbers. Only
-- the power line grows with the way to the outposts, and a wall gives way to it.
local first=counts(plan.draw(classic,generator(1)))
local arrangements={}
for seed=1,200 do
  local drawn=plan.draw(classic,generator(seed))
  for name,n in pairs(counts(drawn)) do
    if name~='big-electric-pole' and name~='stone-wall' then
      assert(n==first[name],'seed '..seed..' has '..n..' '..name..', seed 1 has '..tostring(first[name]))
    end
  end
  local main,iron,coal=drawn.places[1],drawn.places[2],drawn.places[3]
  local key={}
  for _,side in ipairs(ORDER) do key[#key+1]=main.kinds[side] end
  key[#key+1]=iron.x..','..iron.y..','..coal.x..','..coal.y..','..iron.kinds.north
  arrangements[table.concat(key,' ')]=true
  assert(iron.kinds.north~=coal.kinds.north,'both outposts have one kind')
  assert(#drawn.nests==4,'four enemy bases')
  -- The figures up to 0.34 are of this base as it lies: it is never turned.
  assert(drawn.quarters==0 and not drawn.flip and main.half==48,'the classic base is turned')
  for _,nest in ipairs(drawn.nests) do
    local far=math.sqrt(nest.x^2+nest.y^2)
    -- 170 to 200 tiles, and both coordinates are rounded down.
    assert(far>=168 and far<=202,'a base at '..far..' tiles')
  end
end
local different=0
for _ in pairs(arrangements) do different=different+1 end
assert(different>100,'only '..different..' arrangements in 200 seeds')

-- The measure: what counts as destroyed, and what it is worth.
prototypes={
  recipe={
    ['stone-wall']={ingredients={{type='item',name='stone-brick',amount=5}},products={{name='stone-wall',amount=1}}},
    ['stone-brick']={ingredients={{type='item',name='stone',amount=2}},products={{name='stone-brick',amount=1}}},
    ['laser-turret']={ingredients={{type='item',name='steel-plate',amount=20},{type='fluid',name='sulfuric-acid',amount=7}},
      products={{name='laser-turret',amount=2}}},
    ['steel-plate']={ingredients={{type='item',name='iron-plate',amount=5}},products={{name='steel-plate',amount=1}}},
    ['iron-plate']={ingredients={{type='item',name='iron-ore',amount=1}},products={{name='iron-plate',amount=1}}}},
  entity={}}
defines={events={on_unit_group_created=1,on_unit_added_to_group=2,on_unit_group_finished_gathering=3,
  on_entity_damaged=4,on_entity_died=5,on_ai_command_completed=6},behavior_result={fail=1,success=2,deleted=3},entity_status={working=1},command={attack=1,go_to_location=2,stop=3,wander=4,build_base=5},group_state={moving=1,wander_in_group=2}}
local handlers={}
script={active_mods={base='2.1.28'},on_event=function(id,fn) handlers[id]=fn end}
game={forces={enemy={get_evolution_factor=function() return .5 end}}}
local measure=require('measure')

local q={origin={x=1000,y=1000},nests={{x=200,y=0}},places={{name='main',x=0,y=0,half=48,
  kinds={north='light',east='firm',south='firm',west='heavy'}},{name='iron',x=-200,y=0,half=20,kinds={}}}}
-- What stands in the world, for a count of the works of a place.
local standing={}
local surface={map_gen_settings={seed=7},find_entities_filtered=function(q)
  local list={}
  for _,e in ipairs(q.area and standing or {}) do
    if e.position.x>=q.area[1][1] and e.position.x<=q.area[2][1] and e.position.y>=q.area[1][2] and e.position.y<=q.area[2][2] then list[#list+1]=e end
  end
  return list
end}
remote={interfaces={}}
local attacked={}
measure.listen(function() return q end,function(_,tick,place,side) attacked[#attacked+1]=tick..' '..place.name..' '..side end)

local player,enemy={name='player'},{name='enemy'}
local function entity(name,kind,force,x,y,id)
  return {valid=true,name=name,type=kind,force=force,surface=surface,position={x=1000+x,y=1000+y},unit_number=id,max_health=75,
    prototype={is_building=force==player,items_to_place_this={{name=name,count=1}}}}
end
local biter=entity('medium-biter','unit',enemy,0,-50,11)
local wall=entity('stone-wall','wall',player,0,-48.5)
handlers[5]{entity=wall,force=enemy,cause=biter,tick=50}
q.record=measure.new(surface,q,60,600)
local r=q.record
assert(r.destroyed.total==0,'an event before the run counts')
handlers[1]{group={unique_id=3,position={x=1200,y=1000},is_script_driven=false},tick=70}
handlers[2]{group={unique_id=3},unit=biter,tick=71}
handlers[3]{group={valid=true,unique_id=3,members={biter}},tick=90}
handlers[4]{entity=wall,force=enemy,cause=biter,final_damage_amount=12,tick=100}
handlers[4]{entity=wall,force=player,cause=nil,final_damage_amount=12,tick=101}
assert(r.hits.damage==12 and r.hits.first==40 and attacked[1]=='100 main north' and not attacked[2],'only the enemy attacks a side')
handlers[5]{entity=wall,force=enemy,cause=biter,tick=110}
handlers[5]{entity=entity('laser-turret','electric-turret',player,60,0),force=enemy,tick=120}
handlers[5]{entity=entity('stone-wall','wall',player,0,48.5),force=player,tick=130}
handlers[5]{entity=entity('stone-wall','wall',player,0,48.5),tick=131}
assert(r.destroyed.total==2 and r.destroyed.class.walls==1 and r.destroyed.class.turrets==1,'what the enemy did not destroy counts')
assert(r.other_deaths['stone-wall']==2,'a death of another cause is not kept apart')
assert(r.value.total==60 and r.value.class.walls==10,'a wall is ten stones, a laser turret here half of a hundred ore')
assert(r.destroyed.first==50 and r.destroyed.place['main-north']==1 and r.destroyed.place['main-east']==1,'time and place of a loss')
handlers[5]{entity=biter,force=player,cause=entity('gun-turret','ammo-turret',player,0,-44),tick=140}
local g=r.groups[3]
assert(g.destroyed==1 and g.value==10 and g.damage==12 and g.hit.at=='main-north' and g.dead['main-north']==1,'the group of the attacker')
assert(r.aliens.lost==1 and r.aliens.by['gun-turret']==1 and r.member[11]==nil,'the unit lost')
assert(r.inside.units==0 and r.inside.value==0,'a wall, a turret and a unit outside count as a breakthrough')

-- Behind the line: the wave that a script divided counts once, and a building
-- within the wall, not a turret there.
local function march(id,script_made,unit)
  if not r.groups[id] then handlers[1]{group={unique_id=id,position={x=1200,y=1000},is_script_driven=script_made},tick=200} end
  handlers[2]{group={unique_id=id},unit=unit,tick=201}
end
local one,two,three=entity('medium-biter','unit',enemy,0,-44,21),entity('medium-biter','unit',enemy,0,-38,22),entity('medium-spitter','unit',enemy,0,42,23)
march(4,false,one) march(4,false,two) march(5,true,two) march(6,false,three)
local pipe=entity('stone-wall','boiler',player,0,-40)
handlers[4]{entity=pipe,force=enemy,cause=one,final_damage_amount=1,tick=210}
assert(r.inside.units==0,'a unit among the turrets is behind them')
handlers[5]{entity=pipe,force=enemy,cause=two,tick=220}
handlers[5]{entity=entity('stone-wall','furnace',player,0,49),force=enemy,tick=221}
handlers[5]{entity=entity('laser-turret','electric-turret',player,0,40),force=enemy,tick=222}
assert(r.inside.value==10 and r.inside.buildings==1 and r.inside.class.power==10,'the value within the wall')
assert(r.inside.main.value==10 and r.inside.main.buildings==1 and r.inside.main.class.power==10
  and r.inside.outposts.value==0 and r.inside.outposts.buildings==0,'the value within the wall of the main place')
handlers[5]{entity=entity('stone-wall','assembling-machine',player,-200,0),force=enemy,tick=223}
handlers[5]{entity=entity('laser-turret','electric-turret',player,-200,18),force=enemy,tick=224}
assert(r.inside.value==20 and r.inside.buildings==2 and r.inside.class.production==10 and r.inside.class.power==10,
  'the value within the wall of every place')
assert(r.inside.outposts.value==10 and r.inside.outposts.buildings==1 and r.inside.outposts.class.production==10
  and r.inside.outposts.class.power==nil,'the value within the wall of an outpost, apart from the main place')
assert(r.inside.main.value==10 and r.inside.main.class.production==nil,'an outpost adds nothing to the main place')
handlers[4]{entity=pipe,force=enemy,cause=two,final_damage_amount=1,tick=230}
handlers[5]{entity=three,force=player,tick=240}
assert(r.inside.units==1 and r.inside.places.main==170,'the first unit behind the line breaks it')
handlers[4]{entity=pipe,force=enemy,cause=one,final_damage_amount=1,tick=241}
one.position={x=1000,y=1000}
handlers[4]{entity=pipe,force=enemy,cause=one,final_damage_amount=1,tick=242}
three.position={x=1000,y=1038}
march(6,false,three)
handlers[5]{entity=three,force=player,tick=250}
assert(r.inside.units==3 and r.groups[4].inside.main==170 and not r.groups[5].inside and r.groups[6].inside.main==190,
  'the groups behind the line')

-- How the enemy went about it: the attacks count a divided wave once.
table_size=function(t) local n=0 for _ in pairs(t) do n=n+1 end return n end
prototypes.entity=setmetatable({},{__index=function(_,name) return {items_to_place_this={{name=name}}} end})
helpers={write_file=function() end,table_to_json=function() end}
storage={war={player={placed=0}}}
log=function() end
surface.count_entities_filtered=function() return 0 end
assert(r.aliens.before_first==0,'units that fell after the first building count before it')
assert(r.idle.fought[22]==230 and r.idle.fought[21]==242,'a unit that hurts a building fights')
measure.finish(q,surface)
assert(r.attacks.sent==1 and r.attacks.hit==2 and r.attacks.inside==2,'the attacks: '..r.attacks.sent..' sent, '..r.attacks.hit..' hit, '..r.attacks.inside..' inside')
assert(r.idle.seconds==0 and not r.scouts,'without the mod there are no scouts')
handlers[5]{entity=wall,force=enemy,cause=biter,tick=700}
assert(r.destroyed.total==7,'an event after the run counts')

-- A place is razed when under a quarter of the worth of its works stands, turrets and walls left out.
local razed=require('razed')
standing={}
for i=1,8 do standing[i]=entity('stone-wall','furnace',player,-200,i-5) end
standing[9]=entity('stone-wall','wall',player,-200,5)
standing[10]=entity('laser-turret','electric-turret',player,-200,6)
standing[11]=entity('stone-wall','furnace',player,-200,21)
local state=razed.new(surface,q)
assert(state[1].worth==0 and state[2].worth==80,'the works of the place are worth '..state[2].worth)
local function tear(i,tick)
  razed.lost(state,surface,q,q.places[2],standing[i],tick)
  table.remove(standing,i)
end
for i=6,1,-1 do tear(i,i) end
assert(razed.result(state).total==0,'a place of which a quarter stands is razed')
tear(1,70)
local result=razed.result(state)
assert(result.total==1 and result.first==70 and result.places.iron==1 and result.places.main==nil,'the place is not razed')
tear(1,80)
assert(razed.result(state).total==1,'one razing counts twice')
-- It counts once more only after half of it stood again, and what was put up since the last look counts at once.
local function rebuild(n) for _=1,n do table.insert(standing,1,entity('stone-wall','furnace',player,-200,0)) end end
rebuild(3)
razed.look(state,surface,q)
tear(1,90) tear(1,91)
assert(razed.result(state).total==1,'a place that never stood again is razed again')
rebuild(4)
razed.look(state,surface,q)
tear(1,100) tear(1,101)
rebuild(6)
tear(1,102) tear(1,103) tear(1,104)
assert(razed.result(state).total==1,'what the robots put up meanwhile does not count')
for i=1,5 do tear(1,110+i) end
result=razed.result(state)
assert(result.total==2 and result.first==70,'the second razing of a place is missed: '..result.total)

-- The watchdog tells of a group that has an order and neither moves nor hurts anything, once for each stand.
local stalled=require('stalled')
state=stalled.new()
local counts={[1]={script=true},[2]={},[3]={sent=5}}
local group={valid=true,position={x=1010,y=1020},members={1,2},command={type=defines.command.go_to_location}}
local others={{valid=true,position={x=0,y=0},members={},command={type=defines.command.attack}},{valid=true,position={x=0,y=0},members={},command={type=defines.command.stop}}}
stalled.watch(state,1,group) stalled.watch(state,2,others[1]) stalled.watch(state,3,others[2])
local clock=0
local function look(n,each)
  for i=1,n do
    clock=clock+60
    if each then each(i) end
    stalled.look(state,counts,q.origin,clock)
  end
end
look(60)
assert(#state.told==0,'a stand of under 3,600 ticks is told')
look(1)
assert(#state.told==1 and state.told[1].since==60 and state.told[1].x==10 and state.told[1].y==20 and state.told[1].units==2,
  'a wave that stands with an order is not told, or one that gathers or waits is')
look(10)
assert(#state.told==1 and state.told[1].ticks==4200,'the stand is not one, or its length is wrong')
group.position={x=1013,y=1020}
look(50)
counts[1].damage=5
look(60)
assert(#state.told==1 and state.told[1].ticks==4200,'a group that walked or hurt a building stalls')
counts[1].damage=6
-- A wait that no failure caused counts for nothing.
look(121,function(i) group.command={type=defines.command[i%2==0 and 'go_to_location' or 'stop']} end)
assert(#state.told==2 and state.told[2].ticks==7200,'a wait between two orders counts, or the ticks under them do not')
look(1,function() group.command=nil end)
group.valid=false
look(1)
assert(not state.groups[1] and #stalled.result(state)==2,'a group that is gone is watched on')

-- A wave whose orders all fail as in the engine: 5 ticks after each it stops for 60, so nearly every look finds the
-- stop. In the same group, and with a new one for every third failure, which the mod makes some tiles beside the old
-- one before the watchdog hears of the failure, or with the news of the new one after that. One failure alone is no
-- stand, nor is a walk that gets on.
for _,case in ipairs{'same','before','after','waits','walks'} do
  state=stalled.new()
  local id,failed=1,0
  local groups={{script=true}}
  local function form(before)
    local made={valid=true,position={x=1000+id%2*9,y=1000},members={1},command={type=defines.command.stop}}
    groups[id]={script=true}
    stalled.watch(state,id,made)
    if before then stalled.follow(state,id,before) end
    return made
  end
  local wave=form()
  for tick=1,8000 do
    local at=tick%65
    if at==0 then
      stalled.completed(state,id,defines.behavior_result.success)
      wave.command={type=defines.command.go_to_location}
      if case=='walks' then wave.position={x=wave.position.x+1,y=1000} end
    elseif at==5 then
      local old=id
      wave.command={type=defines.command.stop}
      local fails=case~='waits' or failed==0
      if fails then failed=failed+1 end
      local result=defines.behavior_result[fails and 'fail' or 'success']
      if case=='after' and failed%3==0 then stalled.completed(state,old,result) end
      if (case=='before' or case=='after') and failed%3==0 then
        wave.valid,id=false,id+1
        wave=form(old)
      end
      if not (case=='after' and failed%3==0) then stalled.completed(state,old,result) end
      stalled.completed(state,old,defines.behavior_result.deleted)
    end
    if tick%60==0 then stalled.look(state,groups,q.origin,tick) end
  end
  local told=stalled.result(state)
  assert(state.failed==failed,case..': '..state.failed..' failed orders are told, not '..failed)
  if case=='waits' or case=='walks' then assert(#told==0,'a wave that '..case..' is told as a stand')
  else assert(#told==1 and told[1].since==60 and told[1].ticks==7920 and state.groups[id].ordered==7920,case..': a wave whose orders all fail is not told as one stand') end
end
-- A group that a script divides keeps its clock, and what fails for the one is not the other's.
state=stalled.new()
local one={valid=true,position={x=0,y=0},members={1},command={type=defines.command.stop}}
local two={valid=true,position={x=0,y=0},members={2},command={type=defines.command.stop}}
stalled.watch(state,1,one) stalled.watch(state,2,two)
stalled.look(state,{{script=true},{script=true}},q.origin,60)
stalled.follow(state,2,1)
stalled.completed(state,1,defines.behavior_result.fail)
for tick=120,3660,60 do stalled.look(state,{{script=true},{script=true}},q.origin,tick) end
assert(#state.told==1 and state.told[1].id==1,'a failure counts for another group')

-- The game's expansion party on its way is under an order, one that builds its nest is not.
for _,case in ipairs{'moving','wander_in_group'} do
  state=stalled.new()
  stalled.watch(state,1,{valid=true,position={x=0,y=0},members={1},command={type=defines.command.build_base},state=defines.group_state[case]})
  for tick=60,3660,60 do stalled.look(state,{{sent=5}},q.origin,tick) end
  assert(#state.told==(case=='moving' and 1 or 0),'an expansion party in the state '..case)
end

-- What the waves of the mod left for, from its log: read again and again, each wave counts once.
local aims=require('aims')
state=aims.new()
local function wave(id,tick,kind,sector,guns,last) return {id=id,tick=tick,target=kind and {kind=kind,sector=sector,seen_turrets=guns,last=last}} end
local rows={wave(1,500,'trail'),wave(2,600,'sector','a',2),wave(3,700,'breach','b'),wave(4,800)}
aims.read(state,rows,60) aims.read(state,rows,60)
result=aims.result(state)
assert(result.sent==4 and result.blind==1 and result.called==2 and result.open==0 and not result.first_open
  and result.busiest.waves==1 and result.busiest.sector=='a','the waves are told wrong')
table.remove(rows,1)
rows[#rows+1]=wave(5,900,'sector','b',0,'unreachable')
rows[#rows+1]=wave(6,1000,'sector','b',0)
rows[#rows+1]=wave(7,1100,'sector','c',0)
aims.read(state,rows,60)
result=aims.result(state)
assert(result.sent==7 and result.open==2 and result.first_open==940 and result.busiest.sector=='b' and result.busiest.waves==3,
  'the open targets or the busiest one are told wrong')

-- A wave leaves with a low chance when no way it weighed has a better one and it strikes no other target.
for i,case in ipairs{{{'low','low'},'suppress',1},{{'low','medium'},'breach',0},{{'low'},'peripheral',0},{nil,'direct',0},{{'low'},'direct',0,'breach'}} do
  local row=wave(20+i,1200,case[4] or 'sector','d',3)
  for _,band in ipairs(case[1] or {}) do
    row.corridors=row.corridors or {}
    table.insert(row.corridors,{band=band})
  end
  row.plan={option=case[2]}
  state=aims.new()
  aims.read(state,{row},60)
  assert(aims.result(state).low==case[3],'case '..i..' of the low chances is told wrong')
end

-- The whole of it in a run with a measuring package of the mod: the figures reach the record.
standing={}
rebuild(4)
q.record=measure.new(surface,q,60,60000)
r=q.record
local status={wave_log={waves=rows},funnel={waves_dispatched=6,cards_delivered=1,scouts_hatched_auto=4,recon_launched=3,by_kind={recon_launched={trail=2,round=1}}},waves={cycle={}},active_recon=1}
local members={{x=1000,y=1000},{x=1000,y=900},{x=1000,y=958}}
remote={interfaces={['factorio-enemy-director']={},['factorio-enemy-director-qa']={}},call=function(name,what)
  if what=='status' then return status end
  if what=='bases' then return {{open=0,told=0},{open=2,told=1},{open=1,told=1}} end
  return {{what='inside',tick=5,members=members},{what='dig',tick=6}}
end}
r.aims=require('aims').new()
q.player,surface.get_total_pollution={},function() return 0 end
measure.watch(q,surface,60+19980)
assert(not r.known,'the bases are asked too early')
measure.watch(q,surface,60+20040)
measure.watch(q,surface,60+20100)
assert(r.known.tick==20040 and r.known.bases==3 and r.known.open==2 and r.known.told==1,'what the bases know is told wrong')
measure.sample(q,surface,600)
assert(r.samples[1].director.sent==6 and r.aims.sent==6,'a sample does not read the wave log')
handlers[1]{group={unique_id=90,valid=true,position={x=1200,y=1000},is_script_driven=true},tick=990}
handlers[2]{group={unique_id=90},unit={unit_number=900},tick=990}
handlers[1]{group={unique_id=91,valid=true,position={x=1200,y=1000},is_script_driven=true},tick=991}
r.stalled.groups[90].group.valid=false
handlers[2]{group={unique_id=91},unit={unit_number=900},tick=991}
handlers[6]{unit_number=90,result=defines.behavior_result.fail,tick=991}
assert(r.stalled.groups[91].failed,'the new group of a wave does not go on with the clock of the old one')
for i=1,4 do handlers[5]{entity=table.remove(standing),force=enemy,tick=1000+i} end
measure.finish(q,surface)
assert(r.aims.first_open==940 and r.scouts.hatched==4 and r.scouts.kinds.round==1 and r.razed.total==1 and r.razed.first==944 and #r.stalled==0 and r.failed==1 and r.origin==q.origin,'a figure is not in the record')
assert(r.trace[1].units==3 and r.trace[1].outside==2 and not r.trace[1].members and r.trace[2].what=='dig','the trace does not tell who stands outside')
