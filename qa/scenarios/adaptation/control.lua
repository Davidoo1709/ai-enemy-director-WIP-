-- The adapted units (campaign/adapted_prototypes) and their exchange (campaign/adaptation) in the real
-- engine, beside a mod with a damage type and a turret of its own (data.lua).
--
--   units     every adapted unit is its parent but for the resistances of its set, the damage type of the other mod
--             has its units, and a shot of 100 does what the step says. The manual action on a turret's list of targets
--             takes them all
--   units-space-age  the same with Space Age, which has a type of its own: the sixth one has units alone, but none in pairs
--   exchange  a wave of hurt and whole animals sets out: its members are exchanged one after another while it
--             walks; it keeps its group, its order, its number, the health of each and its place in the stock
--   left, gone  a save in which animals wait for their exchange for units against the damage of the other mod. That mod is
--             removed: the save loads and plays on, nobody waits, and the base forgot that damage
--   shut-in   a scout inside a ring of walls gets a walk: it bites its way out and comes to the place
--   written, loaded  a save of 0.40 with its special units on: in the stock, in a wave that walks, as eggs of a clutch, with
--             the memory of its mixes. After the load each is the vanilla unit of its size, the wave goes on, the clutch
--             hatches, and the base knows what it knew
--
-- Every variant logs its measured values as ADAPTATION <variant> <json> and passes only when every
-- expectation held.
local NAME='adaptation'
local units=require('campaign.brood_units')
local turret_priorities=require('compat.turret_priorities')
-- The package of 0.40 writes a save with this scene.
local _,adaptation=pcall(require,'campaign.adaptation')
local _,trials=pcall(require,'campaign.brood_trials')
local checkpoint=require('enemy-director-qa-phase')
local engagements=require('field.engagements')
local bases=require('field.bases')
local nest_registry=require('field.nest_registry')
local wave_registry=require('campaign.wave_registry')
local deaths=require('campaign.death_memory')

local O={x=0,y=0}
local variants={}

local function expect(q,condition,message)
  if not condition then q.failures[#q.failures+1]=message end
  return condition
end

local function finish(q)
  q.done=true
  q.m.failures=q.failures
  log('ADAPTATION '..q.variant..' '..helpers.table_to_json(q.m))
  if #q.failures>0 then error(NAME..' '..q.variant..': '..table.concat(q.failures,'; ')) end
  log('ENEMY-DIRECTOR-PASS '..NAME)
  script.finish_test(true)
end

-- Open grass around the middle, without animals and their nests.
local function clear()
  local s=game.surfaces.nauvis
  s.request_to_generate_chunks(O,8)
  s.force_generate_chunk_requests()
  local tiles={}
  for x=-220,220 do for y=-60,60 do tiles[#tiles+1]={name='grass-1',position={x,y}} end end
  s.set_tiles(tiles)
  for _,e in ipairs(s.find_entities_filtered{area={{-220,-60},{220,60}}}) do if e.valid and e.type~='character' then e.destroy() end end
  for _,e in ipairs(s.find_entities_filtered{force='enemy'}) do e.destroy() end
  game.map_settings.enemy_expansion.enabled=false
  return s
end

-- units ---------------------------------------------------------------------

variants.units={}
function variants.units.setup(q)
  local s=clear()
  local types,count={},0
  local everything=prototypes.mod_data['fed-roles'].data.all
  for name,p in pairs(prototypes.get_entity_filtered{{filter='type',type='unit'}}) do
    if units.is_adapted(name) then
      count=count+1
      local row=units.row(name)
      local parent=prototypes.entity[row.parent]
      types[row.against]=(types[row.against] or 0)+1
      local kinds,within,stronger={},{},false
      if row.against=='all' then kinds=everything else for kind in row.against:gmatch('[^+]+') do kinds[#kinds+1]=kind end end
      for _,kind in ipairs(kinds) do
        local mine,his=p.resistances[kind],(parent.resistances or {})[kind] or {percent=0,decrease=0}
        within[kind],stronger=true,stronger or mine.percent>his.percent
        expect(q,math.abs(mine.percent-math.max(row.step/100,his.percent))<1e-6 and mine.decrease>=his.decrease,name..' resists '..kind..' by '..mine.percent)
      end
      expect(q,stronger,name..' resists nothing better than its parent')
      for kind,entry in pairs(parent.resistances or {}) do
        expect(q,within[kind] or p.resistances[kind].percent==entry.percent and p.resistances[kind].decrease==entry.decrease,name..' lost '..kind)
      end
      expect(q,p.get_max_health()==parent.get_max_health() and p.speed==parent.speed and p.vision_distance==parent.vision_distance
        and p.attack_parameters.range==parent.attack_parameters.range,name..' is not its parent')
    end
  end
  q.m.count,q.m.types,q.m.all=count,types,everything
  for _,set in ipairs(everything) do expect(q,(types[set] or 0)>=50,'too few units against '..set) end
  local sets=table_size(types)
  expect(q,#everything==(script.active_mods['space-age'] and 6 or 5) and sets==#everything+10+1 and types.all==52 and count<=52*sets,
    count..' units against '..sets..' sets')
  -- One hit of 100 at whole animals of the largest size.
  q.m.hits={}
  for _,row in ipairs{{'laser',50},{'laser',90},{'qa-plasma',90},{'physical',90},{'laser+physical',80},{'physical+qa-plasma',50},{'all',75}} do
    local set,step=row[1],row[2]
    for _,kind in ipairs(units.is_set(set) and {'laser','qa-plasma','physical'} or {}) do
      local u=s.create_entity{name=units.against('fed-biter-5',set,step),position={0,0},force='enemy'}
      expect(q,u.name=='fed-adapted-fed-biter-5-'..set:gsub('%+','-and-')..'-'..step,'no unit of '..set..' '..step)
      local entry=u.prototype.resistances[kind] or {percent=0,decrease=0}
      local lost=u.damage(100,'player',kind)
      q.m.hits[set..' '..step..' '..kind]=lost
      expect(q,math.abs(lost-(100-entry.decrease)*(1-entry.percent))<0.01,u.name..' lost '..lost)
      if set=='all' or set:find(kind,1,true) then expect(q,entry.percent>=step/100-1e-6,u.name..' does not resist '..kind) end
      u.destroy()
    end
  end
  -- The manual action on a turret whose list names every plain size.
  local gun=s.create_entity{name='gun-turret',position={20,0},force='player'}
  local PLAIN={'small-biter','medium-biter','big-biter','behemoth-biter','small-spitter','medium-spitter','big-spitter','behemoth-spitter'}
  for i,name in ipairs(PLAIN) do gun.set_priority_target(i,name) end
  q.m.priorities=turret_priorities.apply(gun)
  q.m.listed=#gun.priority_targets
  expect(q,q.m.listed==#PLAIN+count+2,'the turret lists '..q.m.listed..' of '..count)
  gun.destroy()
  expect(q,units.against('small-biter','laser',90)=='fed-adapted-small-biter-laser-50','a small one resists more than half')
  finish(q)
end

variants['units-space-age']=variants.units

-- exchange ------------------------------------------------------------------

-- So many waves of the largest size fell to the type of damage.
local function lose(combat,id,kind,waves)
  deaths.record(combat,id,'nauvis/5,0',kind,200*waves,game.tick)
  for _=1,waves do deaths.learn(combat,id,{[kind]=200},0) end
end

variants.exchange={}
-- The scene is about the exchange: its base has every step at once.
for percent in pairs(adaptation.climb or {}) do adaptation.climb[percent]=0 end
-- The script time of the exchanges, which control.lua starts every tick.
local spent
if adaptation.work then
  local work=adaptation.work
  adaptation.work=function(tick)
    if not (storage.qa_adaptation and storage.qa_adaptation.wave and adaptation.status().waiting>0) then return work(tick) end
    spent=spent or helpers.create_profiler(true)
    spent.restart()
    work(tick)
    spent.stop()
    log{'','ADAPTATION-TIME tick ',spent}
  end
end
local GOAL={x=180,y=0}
-- A wave of 60 sets out for a target where so many waves fell to each type of damage. Returns the wave and its base.
local function set_out(q,fell)
  local s=clear()
  local nest=s.create_entity{name='biter-spawner',position={-200,0},force='enemy'}
  local combat=engagements.state()
  nest_registry.remember(combat,nest,game.tick)
  local base=assert(bases.of(combat,nest),'the nest has no base')
  local group=s.create_unit_group{position={-180,0},force='enemy'}
  q.names={'small-biter','big-biter','behemoth-spitter','fed-biter-5','medium-spitter'}
  storage.fed_brood=storage.fed_brood or {scout_jobs={},assault_jobs={},stock={},stock_size=0,local_count={},born=0,spots={},spent=0,failed=0,lost=0}
  for i=0,59 do
    local u=s.create_entity{name=q.names[i%5+1],position={-180+i%10,-3+math.floor(i/10)},force='enemy'}
    if i%2==0 then u.health=u.max_health*0.4 end
    if i<5 then
      storage.fed_brood.stock[u.unit_number]={unit=u,origin=nest.unit_number,home=nest,base=base.id}
      storage.fed_brood.stock_size=storage.fed_brood.stock_size+1
      -- The brood notes the animals of each nest anew at its next look.
      storage.fed_brood.herds=nil
      storage.fed_brood.local_count[nest.unit_number]=i+1
    end
    group.add_member(u)
  end
  local wave=wave_registry.register(group,base.id,game.tick)
  wave.phase,wave.steps,wave.sent='dispatched',{{type='go_to',destination=GOAL,radius=4,distraction='none'}},true
  wave.command_point=GOAL
  group.set_command{type=defines.command.go_to_location,destination=GOAL,radius=4,distraction=defines.distraction.none}
  wave.issued=defines.command.go_to_location
  for kind,waves in pairs(fell) do lose(combat,base.id,kind,waves) end
  game.forces.enemy.set_evolution_factor(0.99,s)
  for _,recipe in pairs{'gun-turret','firearm-magazine','laser-turret','flamethrower-turret'} do game.forces.player.recipes[recipe].enabled=true end
  game.forces.player.enable_all_recipes()
  q.wave,q.group,q.id,q.slots,q.from=wave.id,group,group.unique_id,wave.slots,group.position
  q.m.plan=adaptation.plan(combat,base,'nauvis/5,0',game.tick)
  return wave,base
end
function variants.exchange.setup(q)
  local wave=set_out(q,{physical=4,laser=4})
  local profiler=helpers.create_profiler()
  adaptation.leaves(wave,'nauvis/5,0',game.tick)
  profiler.stop()
  log{'','ADAPTATION-TIME leaves ',profiler}
end
function variants.exchange.update(q,tick)
  local wave=storage.fed_waves.records[q.wave]
  if not expect(q,wave and q.group.valid,'the wave or its group is gone') then return finish(q) end
  local waiting=adaptation.status().waiting
  if waiting>0 and tick-q.start<600 then return end
  -- They heal on their way, so their health is read as the last one is exchanged.
  if not q.ready then
    q.ready,q.m.hurt=tick,0
    for _,u in ipairs(q.group.members) do if u.get_health_ratio()<0.6 then q.m.hurt=q.m.hurt+1 end end
  end
  if tick-q.ready<400 then return end
  local names,adapted,members={},0,q.group.members
  for _,u in ipairs(members) do
    names[u.name]=(names[u.name] or 0)+1
    if units.is_adapted(u.name) then adapted=adapted+1 end
    expect(q,wave.members[u.unit_number]==u,u.name..' is not tracked')
  end
  q.m.names,q.m.adapted,q.m.members,q.m.ticks=names,adapted,#members,q.ready-q.start
  q.m.moved=q.group.position.x-q.from.x
  q.m.status=adaptation.status()
  expect(q,#members==60 and table_size(wave.members)==60 and wave.slots==q.slots,'the wave has '..#members..' members and '..wave.slots..' slots')
  expect(q,adapted==60,adapted..' of 60 resist')
  expect(q,q.m.hurt==30,q.m.hurt..' of 30 are hurt')
  expect(q,q.group.unique_id==q.id and q.group.command and q.group.command.type==defines.command.go_to_location,'the group lost its order')
  expect(q,q.m.moved>10,'the group came on '..q.m.moved..' tiles')
  local kept=0
  for number,record in pairs(storage.fed_brood.stock) do
    if record.unit.valid and record.unit.unit_number==number and units.is_adapted(record.unit.name) then kept=kept+1 end
  end
  expect(q,kept==5,kept..' of 5 kept their place in the stock')
  expect(q,names['fed-adapted-small-biter-laser-and-physical-50']==12 and names['fed-adapted-big-biter-laser-and-physical-80']==12,'the steps are wrong')
  finish(q)
end

-- left, gone ----------------------------------------------------------------

variants.left={}
function variants.left.setup(q)
  local wave,base=set_out(q,{['qa-plasma']=8})
  q.base=base.id
  lose(storage.fed_combat,base.id,'physical',4)
  adaptation.leaves(wave,'nauvis/5,0',game.tick)
end
function variants.left.update(q)
  local queue=storage.fed_adaptation.queue[1]
  if not queue then return end
  expect(q,#queue.rows>30 and queue.rows[1].name:find('qa-plasma',1,true),'nobody waits for a unit of the other mod')
  storage.qa_left={wave=q.wave,base=q.base}
  if checkpoint~='left' then return finish(q) end
  q.done=true
  game.server_save('qa-left')
end

variants.gone={}
function variants.gone.setup(q)
  local left=assert(storage.qa_left,'the save holds nothing')
  expect(q,not prototypes.damage['qa-plasma'],'the other mod is still there')
  expect(q,adaptation.status().waiting==0,adaptation.status().waiting..' still wait')
  local known=deaths.lessons(storage.fed_combat.bases[left.base].book)
  q.m.known=known
  expect(q,not known['qa-plasma'] and known.physical==4,'the lessons of the base')
end
function variants.gone.update(q,tick)
  if tick-q.start<120 then return end
  local wave=storage.fed_waves.records[storage.qa_left.wave]
  local n=0
  for _,u in pairs(wave and wave.members or {}) do if u.valid then n=n+1 end end
  q.m.members=n
  -- Those that were exchanged before the save was written went with the mod; how many depends on the engine.
  expect(q,n>=20,'the wave of the save has '..n..' members')
  finish(q)
end

-- shut in -------------------------------------------------------------------

variants['shut-in']={limit=12000}
variants['shut-in'].setup=function(q)
  local s=clear()
  q.rows={}
  for i,name in ipairs{'fed-scout-biter-1','fed-scout-biter-2','fed-scout-biter-4'} do
    local y=-30+i*15
    local u=s.create_entity{name=name,position={-60,y},force='enemy'}
    for dx=-3,3 do for dy=-3,3 do
      if math.abs(dx)==3 or math.abs(dy)==3 then s.create_entity{name='stone-wall',position={-60+dx,y+dy},force='player'} end
    end end
    local group=s.create_unit_group{position=u.position,force='enemy'}
    group.add_member(u)
    group.set_command{type=defines.command.go_to_location,destination={0,y},radius=2,distraction=defines.distraction.none}
    q.rows[i]={unit=u,group=group,name=name}
  end
  q.walls=s.count_entities_filtered{name='stone-wall'}
end
variants['shut-in'].update=function(q,tick)
  local out=0
  for _,row in ipairs(q.rows) do
    if row.unit.valid and row.unit.position.x>-20 then row.at=row.at or tick-q.start end
    if row.at then out=out+1 end
  end
  if out<#q.rows and tick-q.start<12000 then return end
  local s=game.surfaces.nauvis
  for _,row in ipairs(q.rows) do
    q.m[row.name]={at=row.at,x=row.unit.valid and row.unit.position.x,command=row.group.valid and row.group.command~=nil,state=row.group.valid and row.group.state}
  end
  q.m.walls=q.walls-s.count_entities_filtered{name='stone-wall'}
  expect(q,out==#q.rows,out..' scouts came out')
  finish(q)
end

-- written, loaded -----------------------------------------------------------

local EGGS={'fed-tank-biter-2','fed-artillery-spitter-3','fed-ceramic-biter-4','fed-spitter-5'}
-- What becomes of each special unit.
local HEIRS={['fed-tank-biter-3']='big-biter',['fed-artillery-spitter-4']='behemoth-spitter',['fed-swarm-biter-1']='small-biter',
  ['fed-mirror-biter-5']='fed-biter-5',['fed-runner-biter-2']='medium-biter',['fed-spitter-5']='fed-spitter-5',
  ['fed-tank-biter-2']='medium-biter',['fed-artillery-spitter-3']='big-spitter',['fed-ceramic-biter-4']='behemoth-biter'}

variants.written={}
function variants.written.setup(q)
  local s=clear()
  game.forces.player.enable_all_recipes()
  game.forces.enemy.set_evolution_factor(0.99,s)
  local nest=s.create_entity{name='biter-spawner',position={-200,0},force='enemy'}
  local combat=engagements.state()
  nest_registry.remember(combat,nest,game.tick)
  local base=assert(bases.of(combat,nest),'the nest has no base')
  base.book.defenses[1]={id=1,name='gun-turret',type='ammo-turret',position={x=900,y=900},reach=18,seen=game.tick}
  deaths.record(combat,base.id,'nauvis/5,0','physical',40,game.tick)
  trials.record(base.id,'nauvis/5,0','siege-line','failure',game.tick)
  local kept={}
  local brood=storage.fed_brood
  for i,name in ipairs{'fed-tank-biter-3','fed-artillery-spitter-4','fed-swarm-biter-1','fed-mirror-biter-5'} do
    local u=s.create_entity{name=name,position={-190+i,8},force='enemy'}
    brood.stock[u.unit_number]={unit=u,origin=nest.unit_number,home=nest,base=base.id}
    brood.stock_size,brood.local_count[nest.unit_number]=brood.stock_size+1,(brood.local_count[nest.unit_number] or 0)+1
    units.wait_at_nest(u)
    kept[i]={unit=u,number=u.unit_number,old=name,stocked=true}
  end
  local group=s.create_unit_group{position={-150,0},force='enemy'}
  for i=1,12 do
    local name=i%4==0 and 'fed-spitter-5' or 'fed-runner-biter-2'
    local u=s.create_entity{name=name,position={-150+i%4,i},force='enemy'}
    group.add_member(u)
    kept[#kept+1]={unit=u,number=u.unit_number,old=name}
  end
  local wave=wave_registry.register(group,base.id,game.tick)
  wave.phase,wave.sent,wave.mix,wave.mix_front='dispatched',true,'siege-line','nauvis/5,0'
  wave.steps={{type='go_to',destination=GOAL,radius=4,distraction='none'}}
  wave.command_point,wave.issued=GOAL,defines.command.go_to_location
  group.set_command{type=defines.command.go_to_location,destination=GOAL,radius=4,distraction=defines.distraction.none}
  storage.fed_cycle=storage.fed_cycle or {bases={},bought=0,alone=0,ended={},outcomes={}}
  storage.fed_cycle.bases[base.id]={clutch={preset='siege-line',front='nauvis/5,0',bought=game.tick},owed=nil}
  brood.assault_jobs[nest.unit_number]={nest=nest,units=EGGS,prices={4,5,8,6},remaining=4,due=game.tick+600,expires=game.tick+9000,assault=base.id}
  storage.qa_kept={units=kept,nest=nest,base=base.id,wave=wave.id,generation=storage.fed_generation}
  if checkpoint~='written' then return finish(q) end
  q.done=true
  game.server_save('qa-written')
end

variants.loaded={}
function variants.loaded.setup(q)
  local kept=assert(storage.qa_kept,'the save holds nothing')
  local combat=storage.fed_combat
  for _,row in ipairs(kept.units) do
    expect(q,row.unit.valid and row.unit.name==HEIRS[row.old] and row.unit.unit_number==row.number,row.old..' is '..(row.unit.valid and row.unit.name or 'gone'))
    local record=storage.fed_brood.stock[row.number]
    expect(q,not row.stocked or record and record.unit==row.unit,row.old..' left the stock')
  end
  local job=storage.fed_brood.assault_jobs[kept.nest.unit_number]
  for i,name in ipairs(EGGS) do expect(q,job and job.units[i]==HEIRS[name],'the egg of '..name..' is '..tostring(job and job.units[i])) end
  expect(q,storage.fed_brood_trials==nil,'the memory of the mixes stayed')
  local book=combat.bases[kept.base].book
  expect(q,#book.defenses==1 and storage.fed_generation==kept.generation,'the base forgot what it knew')
  expect(q,book.deaths['nauvis/5,0'].count>39 and not adaptation.plan(combat,combat.bases[kept.base],'nauvis/5,0',game.tick),'the dead of the save')
  local wave=storage.fed_waves.records[kept.wave]
  expect(q,wave and wave.group.valid and table_size(wave.members)==12,'the wave of the save is gone')
  q.from=wave and wave.group.valid and wave.group.position.x
  -- What it loses from now on teaches the base.
  lose(combat,kept.base,'physical',8)
end
function variants.loaded.update(q,tick)
  if tick-q.start<900 then return end
  local kept,hatched=storage.qa_kept,{}
  local wave=storage.fed_waves.records[kept.wave]
  q.m.moved=wave and wave.group.valid and wave.group.position.x-q.from
  expect(q,q.m.moved and q.m.moved>20,'the wave of the save does not go on')
  for _,record in pairs(storage.fed_brood.stock) do
    if record.unit.valid and units.is_adapted(record.unit.name) then hatched[#hatched+1]=record.unit.name end
  end
  for _,other in pairs(storage.fed_waves.records) do
    for _,u in pairs(other.members) do if u.valid and units.is_adapted(u.name) then hatched[#hatched+1]=u.name end end
  end
  q.m.hatched,q.m.status=hatched,adaptation.status()
  expect(q,#hatched>=4,#hatched..' of 4 eggs hatched adapted')
  finish(q)
end

script.on_nth_tick(1,function(event)
  local name=script.test_arg or checkpoint
  if not name or event.tick<60 then return end
  local row=assert(variants[name],NAME..': unknown variant '..tostring(name))
  local q=storage.qa_adaptation
  if q and q.variant~=name then q=nil end
  if not q then
    q={variant=name,start=event.tick,m={},failures={}}
    storage.qa_adaptation=q
    return row.setup(q)
  end
  if not q.done then row.update(q,event.tick) end
end)
