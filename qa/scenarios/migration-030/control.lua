-- A save written by the 0.20 package goes on under 0.30 (design 5.10.2, item
-- 14). Phase old runs on the 0.20 game package: a trail scout and a raid of one
-- base and a colony job of another are under way, and units of every name 0.30
-- renames are stocked at the nests. It saves. Phase new loads that save with this
-- package and checks what the migration did, then plays 10,000 ticks: the raid
-- is gone and its members idle, the scout and the colony job end as they would
-- have, the old units live under their new names, and the first native group of
-- the migrated base becomes a wave.
--
-- Phases past and present do the same with a save of 0.32 or 0.33. Under way are a
-- guard of a nest, a job no later version knows, a search whose building is
-- gone, with the scout on its way home, and a wave at its target's side. After the load
-- the guard's job and its front are over and its units stand free, the base drops the
-- card of the lost building once the scout is back, the wave goes on under its orders
-- and hits its target, and the books, the bank and the map's knowledge are the old ones.
--
-- 0.34 has no guards any more, so its saves have phases of their own, before and after. Under
-- way are the same search and the same wave, which the radars of the player report as a contact, with a
-- request for ammunition on it. In before-wall the wave is held up by a closed wall around its target. After
-- the load the contacts are gone and the sensor stays, the search and the wave end as above, a player
-- opens the window, and a base that did nothing so far sends a wave of its own at the
-- building it knew in the save. The same phases play with a save of 0.35, which keeps no contacts.
local checkpoint=require('enemy-director-qa-phase')
local engagements=require('field.engagements')
local bridge=require('inference.map_session')
local units=require('campaign.brood_units')
local ordered=require('field.ordered')
local colonies,missions=require('campaign.colonies'),require('field.missions')
local bases=require('field.bases')
local front_watch=require('interface.front_watch')
local director_panel=require('interface.director_panel')
local mod_gui=require('mod-gui')
-- The 0.20 game package has no wave layer.
local function optional(name)
  local ok,module=pcall(require,name)
  return ok and module or nil
end
local waves=optional('campaign.waves')
-- Up to 0.33 the waves kept their records themselves.
local wave_registry=optional('campaign.wave_registry') or waves
local adoption=optional('campaign.wave_adoption')
-- Up to 0.33 the waves told the size they wait for, since 0.34 their budget does.
local sizes=waves and waves.target_slots and waves or optional('campaign.wave_budget')

local NAME='migration-030'
local RUN=10000

-- mod/migrations/0.30.0.json, as this scene expects it. fed-siege-ii-spitter exists in 0.20 only beside a combat mod, so no unit is stocked.
local RENAMED={
  ['fed-scout-biter']='fed-scout-biter-1',
  ['fed-runner-biter']='big-biter',
  ['fed-armored-biter']='big-biter',
  ['fed-siege-spitter']='big-spitter',
  ['fed-reserve-spitter']='medium-spitter'}

local function variant() return script.test_arg or checkpoint end
local function at(o,x,y) return {x=o.x+x,y=o.y+y} end

local function check(condition,message,detail)
  if not condition then
    error(NAME..' '..tostring(variant())..': '..message..(detail and (' '..serpent.line(detail)) or ''),2)
  end
end

local function note(label,value)
  log('MIGRATION-030 '..variant()..' '..label..' '..helpers.table_to_json(value))
end

local function pass(evidence)
  storage.qa_migration.done=true
  note('evidence',evidence)
  log('ENEMY-DIRECTOR-PASS '..NAME)
  script.finish_test(true)
end

local function build(s,name,p,force)
  return assert(s.create_entity{name=name,position=p,force=force or 'player',raise_built=force=='enemy'},
    'could not place '..name)
end

-- Fixture ground: generated, cleared of every entity and native enemy, grass only.
local function prepare(o,x1,y1,x2,y2)
  local s=game.surfaces.nauvis
  for x=o.x+x1,o.x+x2+64,64 do
    for y=o.y+y1,o.y+y2+64,64 do s.request_to_generate_chunks({x,y},1) end
  end
  s.force_generate_chunk_requests()
  for _,e in ipairs(s.find_entities_filtered{area={{o.x+x1,o.y+y1},{o.x+x2,o.y+y2}}}) do
    if e.valid and e.type~='character' then e.destroy() end
  end
  local tiles={}
  for x=o.x+x1,o.x+x2-1 do
    for y=o.y+y1,o.y+y2-1 do tiles[#tiles+1]={name='grass-1',position={x,y}} end
  end
  s.set_tiles(tiles)
  return s
end

-- The unit-number ledger of what the old phase stocked, kept for the new phase.
local function remember(q,unit,name)
  q.stocked[#q.stocked+1]={number=unit.unit_number,old=name,unit=unit}
end

-- A unit stocked as the 0.20 brood keeps it: homed at the nest and waiting there.
local function stock(q,nest,name,dx,dy)
  local b=storage.fed_brood
  check(b and b.stock,'brood state missing before stocking')
  local p=nest.surface.find_non_colliding_position(name,at(nest.position,dx,dy),6,1)
  local u=assert(nest.surface.create_entity{name=name,position=p,force=nest.force},'could not place '..name)
  b.stock[u.unit_number]={unit=u,origin=nest.unit_number,home=nest}
  -- The brood notes the animals of each nest anew at its next look.
  b.stock_size,b.herds=b.stock_size+1,nil
  b.local_count[nest.unit_number]=(b.local_count[nest.unit_number] or 0)+1
  units.wait_at_nest(u)
  remember(q,u,name)
  return u
end

local function defenders(nest)
  local count=0
  for _,u in ipairs(nest.surface.find_entities_filtered{position=nest.position,radius=20,force=nest.force,type='unit'}) do
    if u.commandable and u.commandable.spawner==nest then count=count+1 end
  end
  return count
end

-- A chunk at least at its reading: a polluter's plume.
local function plume(s,cells)
  for _,cell in ipairs(cells) do
    local p={x=cell.x*32+16,y=cell.y*32+16}
    local now=s.get_pollution(p)
    if now<cell.value then s.pollute(p,cell.value-now) end
  end
end

local function chunk_of(p) return {x=math.floor(p.x/32),y=math.floor(p.y/32)} end

-- The model's menu is answered through the bridge, as the host does.
local function connect()
  local link=storage.fed_link
  link.roles={operation='ready',tactic='ready'}
  link.world,link.session='qa','migration-030'
  link.pending=link.pending or {}
end

local function keep_link(tick)
  local link=storage.fed_link
  if not link.roles or link.session~='migration-030' then connect() end
  link.last_packet=tick
end

local function menu()
  local p=storage.fed_link.pending['operation:front']
  if p and not p.choice and p.expires>=game.tick then return p end
end

local function answer(p,option)
  local link=storage.fed_link
  local console=bridge.console_input()
  local index
  if not console then index=game.is_multiplayer() and 0 or (game.connected_players[1] and game.connected_players[1].index) end
  bridge.receive({tick=game.tick,player_index=index,source_port=link.host_port,payload=helpers.table_to_json{
    v=1,kind='choice',world=link.world,session=link.session,role='operation',group='front',request=p.request,
    generation=p.generation,option=option}},console)
  check(p.choice==option,'the bridge rejected the menu reply',option)
end

-- Answers the menu with the first option matching the pattern; a menu without
-- one is withdrawn, so the planner drafts again.
local function pick(pattern)
  local p=menu()
  if not p then return end
  local ids={}
  for id in pairs(p.options) do if id:match(pattern) then ids[#ids+1]=id end end
  table.sort(ids)
  if ids[1] then
    answer(p,ids[1])
    return ids[1],p
  end
  bridge.cancel('operation','front')
end

-- old -----------------------------------------------------------------------

local old={}

-- Two bases. The first has two stocked scouts and a goal 24 tiles away that a
-- plume leads to. The second stands in smoke until the engine counts it stressed,
-- which offers its colony jobs.
function old.setup(tick)
  local o1,o2={x=816,y=-784},{x=-784,y=816}
  local s=prepare(o1,-64,-64,64,64)
  prepare(o2,-64,-64,64,64)
  for _,e in ipairs(s.find_entities_filtered{force='enemy'}) do
    if e.valid then e.destroy() end
  end
  s.clear_pollution()
  s.peaceful_mode=false
  game.map_settings.enemy_expansion.enabled=false
  -- Fixture defenders stay at home: plumes never buy native attacks.
  game.map_settings.pollution.enemy_attack_pollution_consumption_modifier=1000
  -- One registry for the fixture: only nests built below are Director nests.
  storage.fed_combat=nil
  local q={stocked={},stage='setup',o1=o1,o2=o2}
  q.nest1=build(s,'biter-spawner',o1,'enemy')
  q.nest2=build(s,'biter-spawner',o2,'enemy')
  q.goal=build(s,'solar-panel',at(o1,24,0))
  for _,name in ipairs{'fed-scout-biter','fed-scout-biter'} do stock(q,q.nest1,name,-15,-4) end
  local d=storage.fed_director
  d.grace_until,d.next_wave=0,0
  d.credits,d.recon_credits=12,3
  -- The first base's plume: its chunk and the next one east.
  local c=chunk_of(o1)
  q.cells={{x=c.x,y=c.y,value=20},{x=c.x+1,y=c.y,value=40},{x=c.x+2,y=c.y,value=40}}
  c=chunk_of(o2)
  q.smoke={{x=c.x,y=c.y,value=30}}
  return q
end

-- The raid, the trail scout and the colony job are all in the books at once.
function old.update(q,tick)
  local d=storage.fed_director
  local s=engagements.state()
  local jobs=storage.fed_colonies
  local ground=game.surfaces.nauvis
  plume(ground,q.cells)
  plume(ground,q.smoke)
  if q.stage=='setup' then
    -- The engine spawns each nest's own defenders before the scene starts.
    if defenders(q.nest1)>=5 and defenders(q.nest2)>=3 then q.stage='trail' end
  elseif q.stage=='trail' then
    local id=pick('^trail:'..q.nest1.unit_number..':')
    if id then q.trail,q.stage=id,'trail-out' end
  elseif q.stage=='trail-out' then
    for mid,op in pairs(s.missions or {}) do
      if op.spec.id==q.trail then q.mid,q.stage=mid,'raid' end
    end
  elseif q.stage=='raid' then
    check(s.missions[q.mid],'the scout trip ended before the raid was offered')
    local id=pick('^raid:'..q.nest1.unit_number..':'..q.goal.unit_number..'$')
    if id then q.raid,q.stage,q.chosen=id,'raid-out',tick end
  elseif q.stage=='raid-out' then
    for id,op in pairs(s.operations) do
      if op.objective==q.goal then q.raid_id,q.stage=id,'colony' end
    end
    check(q.stage=='colony' or tick-q.chosen<300,'the chosen raid did not launch')
  elseif q.stage=='colony' then
    check(s.operations[q.raid_id] and s.missions[q.mid],'the raid or the scout ended before the colony job')
    local id=pick('^colony:'..q.nest2.unit_number..':')
    if id then q.colony,q.stage=id,'colony-out' end
  elseif q.stage=='colony-out' then
    for id,m in pairs(jobs and jobs.missions or {}) do
      if m.spec.id==q.colony then q.cid=id end
    end
    if q.cid then
      check(s.operations[q.raid_id] and s.missions[q.mid],'the raid or the scout ended as the colony job left')
      local trip=s.missions[q.mid]
      storage.qa_old_state={mission=q.mid,raid=q.raid_id,colony=q.cid,site=jobs.missions[q.cid].origin,
        scout_kind=trip.spec.kind,booked=table_size(d.booked),recon_booked=table_size(d.recon_booked),tick=tick,
        raid_members=#s.operations[q.raid_id].group.members,colony_members=#jobs.missions[q.cid].group.members}
      storage.qa_old_state.raid_units={}
      for _,u in ipairs(s.operations[q.raid_id].group.members) do
        storage.qa_old_state.raid_units[#storage.qa_old_state.raid_units+1]=u.unit_number
      end
      q.stage='saved'
      -- The old brood spends the units it holds at the start of the trips; the
      -- others are stocked now, so that the save holds them.
      local i=0
      for _,name in ipairs(ordered.keys(RENAMED)) do
        if name~='fed-scout-biter' then
          i=i+1
          stock(q,i%2==0 and q.nest1 or q.nest2,name,-12+2*i,6)
        end
      end
      local numbers={}
      for _,row in ipairs(q.stocked) do numbers[#numbers+1]={number=row.number,old=row.old} end
      storage.qa_old_units=numbers
      q.nest1,q.nest2,q.goal,q.stocked,q.cells,q.smoke=nil,nil,nil,nil,nil,nil
      if checkpoint=='old' then game.server_save('qa-old')
      else pass(storage.qa_old_state) end
    end
  end
end

-- new -----------------------------------------------------------------------

-- A base grows: five nests beside its old one, in smoke the engine gathers its
-- first native group from. The engine sends a pollution group at what pollutes: boilers
-- burn wood, and the nests take a further 100 of smoke a second, so that it gathers soon.
local function grow(nest,count)
  local ground=nest.surface
  game.map_settings.pollution.enemy_attack_pollution_consumption_modifier=1
  game.map_settings.unit_group.min_group_gathering_time=1200
  game.map_settings.unit_group.max_group_gathering_time=1800
  for _,p in ipairs{{-14,10},{14,10},{0,12},{-14,-6},{14,-6}} do build(ground,'biter-spawner',at(nest.position,p[1],p[2]),'enemy') end
  local boilers,pipes={},{}
  for i=0,count-1 do
    local b=at(nest.position,-12+i*4,-12)
    boilers[#boilers+1]=build(ground,'boiler',b)
    local water,steam=build(ground,'infinity-pipe',at(b,2,0.5)),build(ground,'infinity-pipe',at(b,0,-1.5))
    water.set_infinity_pipe_filter{name='water',percentage=1,mode='at-least'}
    steam.set_infinity_pipe_filter{name='steam',percentage=0,mode='exactly'}
    pipes[#pipes+1],pipes[#pipes+2]=water,steam
  end
  return boilers,pipes
end

local function smoke(nest,boilers,tick)
  for _,b in ipairs(boilers) do
    if b.valid then
      local fuel=b.get_fuel_inventory()
      if fuel.get_item_count('wood')<30 then fuel.insert{name='wood',count=50} end
    end
  end
  if tick%60==0 then nest.surface.pollute(nest.position,100) end
end

local new={}
local NEST2={x=-784,y=816}

function new.setup(tick)
  local saved=storage.qa_old_state
  check(saved and storage.qa_old_units,'the checkpoint holds no 0.20 fixture')
  local s=engagements.state()
  local d=storage.fed_director
  local alive={}
  for _,u in ipairs(game.surfaces.nauvis.find_entities_filtered{force='enemy',type='unit'}) do alive[u.unit_number]=u end
  check(not s.operations[saved.raid],'the 0.20 raid was not retired')
  check(not d.booked[saved.raid],'the retired raid is still booked',d.booked)
  for _,number in ipairs(saved.raid_units) do
    local unit=alive[number]
    check(unit,'a member of the retired raid is gone')
    check(not unit.commandable.parent_group,'a member of the retired raid is still in a group')
  end
  local trip=s.missions and s.missions[saved.mission]
  check(trip and trip.deadline,'the scout trip was not migrated',trip)
  check(storage.fed_colonies and storage.fed_colonies.missions[saved.colony],'the colony job was lost')
  for _,row in ipairs(storage.qa_old_units) do
    local unit=alive[row.number]
    check(unit,'the unit '..row.old..' is gone')
    check(unit.name==RENAMED[row.old],'the unit '..row.old..' lives as '..unit.name..', not '..RENAMED[row.old])
    local record=storage.fed_brood.stock[row.number]
    check(record and record.unit==unit,'the brood stock lost the unit '..row.old)
  end
  local nest=assert(game.surfaces.nauvis.find_entity('biter-spawner',NEST2),'the old nest is gone')
  local boilers=grow(nest,4)
  local base=assert(bases.of(s,nest),'the old nest has no base')
  return {saved=saved,stage='run',nest=nest,boilers=boilers,base=base.id}
end

function new.update(q,tick)
  local s=engagements.state()
  local saved=q.saved
  if not q.done_scout and not s.missions[saved.mission] then
    q.done_scout=tick-q.start
    check(not storage.fed_director.recon_booked[saved.mission] and not storage.fed_director.booked[saved.mission],
      'the finished scout trip left a booking',{storage.fed_director.booked,storage.fed_director.recon_booked})
  end
  if not q.done_colony and not storage.fed_colonies.missions[saved.colony] then
    q.done_colony=tick-q.start
    check(not storage.fed_colonies.sites[saved.site].mission,'the finished colony job left the site busy')
  end
  if not q.wave then
    for _,id in ipairs(ordered.keys(wave_registry.state().records)) do
      local wave=wave_registry.state().records[id]
      q.wave={id=id,base=wave.base,tick=tick-q.start,script=wave.group.is_script_driven}
      check(wave.base==q.base,'the first native group became a wave of base '..tostring(wave.base)..', not of the migrated base '..q.base)
      check(not wave.group.is_script_driven,'the wave is not a vanilla group')
    end
  end
  -- The group's first attack may reach the boilers, so they are stoked last.
  smoke(q.nest,q.boilers,tick)
  if tick-q.start>=RUN then
    check(q.done_scout,'the migrated scout trip did not end in '..RUN..' ticks')
    check(q.done_colony,'the migrated colony job did not end in '..RUN..' ticks')
    check(q.wave,'no native group became a wave in '..RUN..' ticks')
    pass{scout_ended=q.done_scout,colony_ended=q.done_colony,wave=q.wave,ticks=tick-q.start}
  end
end

-- past ----------------------------------------------------------------------

local past={}
local GUARDED,SEARCHER,ATTACKER={x=-784,y=816},{x=816,y=-784},{x=816,y=816}

-- A card of a building as a scout delivered it long ago.
local function card(nest,e,tick)
  return {id=e.unit_number,kind=e.type,name=e.name,position={x=e.position.x,y=e.position.y},origin=nest.unit_number,seen=tick,
    delivered=tick,hops=0,trail={nest.unit_number},productive=true,health=e.health,max_health=e.max_health,force_index=e.force.index}
end

-- Three bases with a nest each on empty ground. The searcher has two scouts and a building the
-- base will miss, the attacker a building for the wave. Of all jobs and trips only those
-- named and the search are wanted here.
local function three_bases(job)
  local s=prepare(GUARDED,-64,-64,64,64)
  prepare(SEARCHER,-64,-64,64,64)
  prepare(ATTACKER,-64,-64,64,64)
  for _,e in ipairs(s.find_entities_filtered{force='enemy'}) do if e.valid then e.destroy() end end
  s.clear_pollution()
  s.peaceful_mode=false
  game.map_settings.enemy_expansion.enabled=false
  game.map_settings.pollution.enemy_attack_pollution_consumption_modifier=1000
  storage.fed_combat=nil
  local q={stocked={},stage='setup'}
  q.guarded=build(s,'biter-spawner',GUARDED,'enemy')
  q.searcher=build(s,'biter-spawner',SEARCHER,'enemy')
  q.attacker=build(s,'biter-spawner',ATTACKER,'enemy')
  for _=1,2 do stock(q,q.searcher,'fed-scout-biter-1',-15,-4) end
  q.lost=build(s,'solar-panel',at(SEARCHER,50,0))
  q.goal=build(s,'solar-panel',at(ATTACKER,56,0))
  local d=storage.fed_director
  d.grace_until,d.next_wave=0,0
  local work,trip=colonies.launch,missions.launch
  colonies.launch=function(v,...) if v.job==job then return work(v,...) end end
  missions.launch=function(combat,v,...) if v.kind=='search' then return trip(combat,v,...) end end
  -- A server that writes the save plays in real time.
  if checkpoint then game.speed=8 end
  return q
end

function past.setup() return three_bases('guard') end

local function mission(rows,fits)
  for _,id in ipairs(ordered.keys(rows or {})) do if fits(rows[id]) then return rows[id] end end
end

local function settled(q)
  return defenders(q.guarded)>=5 and defenders(q.attacker)>=3 and defenders(q.searcher)>=3
end

local function known(nest,e,tick)
  local book=bases.book(engagements.state(),nest)
  book.cards[#book.cards+1]=card(nest,e,tick)
end

-- The searcher's building goes; its base still knows it and sends a scout to look.
local function lose(q,tick)
  known(q.searcher,q.lost,tick-4000)
  q.lost_id=q.lost.unit_number
  q.lost.destroy()
end

-- A group of the base game sets out at once, as if it had the mass a wave waits for.
local function set_out(q,tick)
  local surface=game.surfaces.nauvis
  local group=surface.create_unit_group{position=at(ATTACKER,8,-8),force='enemy'}
  for i=1,10 do
    group.add_member(assert(surface.create_entity{name='small-biter',position=at(ATTACKER,4+i,-8),force='enemy'}))
  end
  known(q.attacker,q.goal,tick)
  local eligible,slots=adoption.eligible,sizes.target_slots
  adoption.eligible,sizes.target_slots=function() return true end,function() return 0 end
  waves.on_gathered{group=group,tick=tick}
  adoption.eligible,sizes.target_slots=eligible,slots
  q.wave=group.unique_id
  check(wave_registry.state().records[q.wave],'the group became no wave')
end

function past.update(q,tick)
  local s=engagements.state()
  -- Smoke would send scouts on its trail before any search, so the nest only counts as one in smoke.
  local site=storage.fed_colonies and storage.fed_colonies.sites[q.guarded.unit_number]
  if site then site.stressed,site.dirty,site.clean=true,2,0 end
  local d=storage.fed_director
  d.credits,d.recon_credits=12,3
  local guard=mission(storage.fed_colonies and storage.fed_colonies.missions,function(m) return m.spec.job=='guard' end)
  local search=mission(s.missions,function(m) return m.spec.kind=='search' end)
  if q.stage=='setup' then
    if settled(q) then q.stage='guard' end
  elseif q.stage=='guard' then
    -- The guard stands at its nest.
    if guard and guard.stop then
      lose(q,tick)
      q.stage='search'
    end
  elseif q.stage=='search' then
    if search then
      set_out(q,tick)
      q.stage='under-way'
    end
  elseif q.stage=='under-way' then
    local wave=wave_registry.state().records[q.wave]
    check(search and guard and wave and wave.group.valid,'the guard, the search or the wave ended before the save')
    if not (search.field_notes.missing and wave.target) then return end
    check(search.field_notes.missing==q.lost_id,'the old version notes a missing building otherwise',search.field_notes.missing)
    local members={}
    for id in pairs(guard.members) do members[#members+1]=id end
    storage.qa_past={guard=guard.id,members=members,nest=guard.origin,search=search.id,lost=q.lost_id,wave=q.wave,phase=wave.phase,
      slots=wave.slots,booked=table_size(d.booked),credits=d.credits,recon_credits=d.recon_credits,spent=d.spent,
      signature=storage.fed_compatibility.signature,goal=q.goal,adopted=storage.fed_funnel.waves_adopted}
    check(d.booked[guard.id],'the guard is not booked as a front')
    q.stage='saved'
    for _,name in ipairs{'guarded','searcher','attacker','lost','goal','stocked'} do q[name]=nil end
    game.speed=1
    if checkpoint=='past' then game.server_save('qa-past')
    else pass{guard=guard.id,members=#members,search=search.id,wave=q.wave,phase=wave.phase} end
  end
end

-- present -------------------------------------------------------------------

local present={}

function present.setup(tick)
  local saved=storage.qa_past
  check(saved,'the checkpoint holds no fixture of 0.32 or 0.33')
  local s,d=engagements.state(),storage.fed_director
  local searcher=assert(game.surfaces.nauvis.find_entity('biter-spawner',SEARCHER))
  local attacker=assert(game.surfaces.nauvis.find_entity('biter-spawner',ATTACKER))
  local trip=s.missions[saved.search]
  check(trip,'the search was lost')
  local missing=trip.field_notes.missing
  check(type(missing)=='table' and missing[saved.lost],'the note of the missing building was not taken over',missing)
  local wave=wave_registry.state().records[saved.wave]
  check(wave and wave.group.valid and wave.target,'the wave was lost')
  check(#bases.book(s,searcher).cards==1 and #bases.book(s,attacker).cards==1,'the bases lost what they knew')
  check(d.credits>=saved.credits and d.spent==saved.spent and d.recon_credits>=saved.recon_credits,'the bank changed',
    {d.credits,d.spent,d.recon_credits})
  check(storage.fed_funnel.waves_adopted==saved.adopted,'the counts began anew')
  return {saved=saved,searcher=searcher}
end

function present.update(q,tick)
  local s,saved=engagements.state(),q.saved
  local jobs=storage.fed_colonies
  if not q.done_guard and not jobs.missions[saved.guard] then
    q.done_guard=tick-q.start
    check(not jobs.sites[saved.nest].mission,'the guarded nest is still busy')
  end
  if q.done_guard and not q.free and not storage.fed_director.booked[saved.guard] then
    q.free=tick-q.start
    local standing=0
    for _,u in ipairs(game.surfaces.nauvis.find_entities_filtered{force='enemy',type='unit',position=GUARDED,radius=64}) do
      for _,id in ipairs(saved.members) do
        if u.unit_number==id then
          standing=standing+1
          check(not u.commandable.parent_group,'a guard is still in its group')
        end
      end
    end
    check(standing==#saved.members,'guards were lost with their job',standing)
  end
  check(q.free or tick-q.start<120,'the guard or its front outlived the update')
  if not q.done_search and not s.missions[saved.search] then
    q.done_search=tick-q.start
    check(#bases.book(s,q.searcher).cards==0,'the base still believes in the building its scout found gone')
  end
  if not q.hit and not saved.goal.valid then q.hit=tick-q.start end
  if q.done_search and q.hit and tick-q.start>=1200 then
    pass{guard=q.done_guard,front=q.free,search=q.done_search,hit=q.hit,saved_phase=saved.phase,slots=saved.slots}
  end
  check(tick-q.start<RUN,'the search or the wave did not end',{q.done_search,q.hit})
end

-- before --------------------------------------------------------------------

local before={}

function before.setup(tick)
  local q=three_bases()
  local s=q.goal.surface
  q.kept=build(s,'solar-panel',at(GUARDED,50,0))
  q.sensor=s.create_entity{name='fed-motion-sensor',position=at(ATTACKER,-40,30),force='player',raise_built=true}
  -- One radar has power and sees the wave. With 64 more around it a look at the radars is
  -- cut into parts, which 0.34 keeps in the save.
  build(s,'radar',at(ATTACKER,1.5,-41.5))
  build(s,'electric-energy-interface',at(ATTACKER,6,-42))
  build(s,'substation',at(ATTACKER,4,-46))
  for i=0,63 do build(s,'radar',at(ATTACKER,-61.5+3*(i%16),-61.5+3*math.floor(i/16))) end
  if variant()=='before-wall' then
    for x=46,65 do
      for y=-10,9 do
        if x<48 or x>63 or y<-8 or y>7 then build(s,'stone-wall',at(ATTACKER,x+0.5,y+0.5)) end
      end
    end
  end
  return q
end

-- Half of the wave has been within four tiles of the wall for a second.
local function at_wall(q,wave,tick)
  local near=0
  for _,u in ipairs(wave.group.members) do
    if u.surface.count_entities_filtered{name='stone-wall',position=u.position,radius=4}>0 then near=near+1 end
  end
  if near*2<#wave.group.members then q.wall_since=nil else q.wall_since=q.wall_since or tick end
  return q.wall_since and tick-q.wall_since>=60
end

function before.update(q,tick)
  local s,d=engagements.state(),storage.fed_director
  d.credits,d.recon_credits=12,3
  local search=mission(s.missions,function(m) return m.spec.kind=='search' end)
  if q.stage=='setup' then
    if settled(q) then
      known(q.guarded,q.kept,tick)
      lose(q,tick)
      q.stage='search'
    end
  elseif q.stage=='search' then
    if search then
      set_out(q,tick)
      q.stage='under-way'
    end
  elseif q.stage=='under-way' then
    local wave=wave_registry.state().records[q.wave]
    local watch,index=storage.fed_watch,game.forces.player.index
    -- Nobody plays on a server that writes the save, and then the engine shows a force no
    -- ground, whatever its radars do. There the contact is put in as 0.34 keeps it.
    if front_watch.claim and #game.connected_players==0 and wave then
      local p=wave.group.position
      watch.feeds[index]={[q.wave]={id=q.wave,x=math.floor(p.x),y=math.floor(p.y),tick=tick,direction='E'}}
      watch.radar_search={[q.wave]={first=2,cells={{0,0,224},{0,0,112},{0,112,112},{112,0,112},{112,112,112}},seen=tick}}
    end
    q.seen={missing=search and search.field_notes.missing~=nil,target=wave and wave.target~=nil}
    if front_watch.claim then
      local feed=watch.feeds[index]
      q.seen.contact,q.seen.cut=feed~=nil and feed[q.wave]~=nil,watch.radar_search~=nil
    end
    check(search and wave and wave.group.valid,'the search or the wave ended before the save',{q.seen,wave and wave.phase})
    for _,there in pairs(q.seen) do if not there then return end end
    if variant()=='before-wall' and not at_wall(q,wave,tick) then return end
    if front_watch.claim then
      check(front_watch.claim(game.forces.player,q.wave,1,'ammo',tick),'the contact took no request for ammunition')
      check(storage.fed_waves.watched,'0.34 keeps no turn of its looks at the waves')
    end
    storage.qa_before={search=search.id,lost=q.lost_id,wave=q.wave,phase=wave.phase,members=#wave.group.members,spent=d.spent,
      credits=d.credits,recon_credits=d.recon_credits,goal=q.goal,kept=q.kept,kept_id=q.kept.unit_number,sensor=q.sensor,
      adopted=storage.fed_funnel.waves_adopted,version=script.active_mods[script.mod_name],
      wall=q.wall_since and q.goal.surface.count_entities_filtered{name='stone-wall'}}
    -- A save with a player holds the old window, open.
    local player=game.get_player(1)
    if player then
      director_panel.open(player,'waiting')
      storage.qa_before.window=player.gui.screen.enemy_director_panel~=nil
      check(storage.qa_before.window,'the old window did not open')
    end
    q.stage='saved'
    for _,name in ipairs{'guarded','searcher','attacker','lost','goal','kept','sensor','stocked'} do q[name]=nil end
    game.speed=1
    if checkpoint==variant() then game.server_save('qa-'..checkpoint)
    else pass{search=search.id,wave=q.wave,phase=wave.phase,members=#wave.group.members,wall=storage.qa_before.wall} end
  end
end

-- after ---------------------------------------------------------------------

local after={}

-- A player opens the window with the button of the mod, or finds the old one of his save, and
-- looks at each tab.
local function window(player,old)
  local function raise(name,element)
    script.get_event_handler(defines.events[name]){name=defines.events[name],tick=game.tick,player_index=player.index,element=element}
  end
  if old then
    -- He comes back to the window he left open, which is built anew.
    raise('on_player_joined_game')
  else
    raise('on_gui_click',assert(mod_gui.get_button_flow(player).enemy_director_open,'no button of the mod'))
  end
  local panel=assert(player.gui.screen.enemy_director_panel,'the window did not open')
  local pane=assert(panel.body,'the old window stayed').pane
  local names={}
  for i,tab in ipairs(pane.tabs) do
    pane.selected_tab_index=i
    raise('on_gui_selected_tab_changed',pane)
    check(#tab.content.content.children>0,'the tab '..tab.content.name..' is empty')
    names[i]=tab.content.name
  end
  check(table.concat(names,' ')=='overview settings resistances help','the window has other tabs',names)
  return names
end

function after.setup(tick)
  local saved=storage.qa_before
  check(saved,'the checkpoint holds no fixture of 0.34 or 0.35')
  check(script.active_mods[script.mod_name]~=saved.version,'the version did not change')
  local s,d,ground=engagements.state(),storage.fed_director,game.surfaces.nauvis
  local searcher=assert(ground.find_entity('biter-spawner',SEARCHER))
  local attacker=assert(ground.find_entity('biter-spawner',ATTACKER))
  local idle=assert(ground.find_entity('biter-spawner',GUARDED))
  local trip=s.missions[saved.search]
  check(trip and trip.group.valid and trip.field_notes.missing[saved.lost],'the search or what it found was lost')
  local records=wave_registry.state().records
  local wave=records[saved.wave]
  check(wave and wave.group.valid and wave.target and wave.phase==saved.phase and #wave.group.members==saved.members,
    'the wave was lost or changed',wave and {wave.phase,#wave.group.members})
  for name,nest in pairs{searcher=searcher,attacker=attacker,idle=idle} do
    check(#bases.book(s,nest).cards==1,'the base lost what it knew: '..name)
  end
  check(bases.book(s,idle).cards[1].id==saved.kept_id,'the idle base knows another building')
  check(d.credits>=saved.credits and d.spent==saved.spent and d.recon_credits>=saved.recon_credits,'the bank changed',
    {d.credits,d.spent,d.recon_credits})
  check(storage.fed_funnel.waves_adopted==saved.adopted,'the counts began anew')
  local watch=storage.fed_watch
  check(not watch.feeds and not watch.radar_search and not storage.fed_waves.watched,'the contacts stayed in the save')
  check(#watch.sensors==1 and watch.sensors[1].entity==saved.sensor,'the motion sensor was lost')
  local earlier={}
  for id in pairs(records) do earlier[id]=true end
  -- A base knows twelve buildings at most, so one boiler must do beside the one of the save.
  local boilers,pipes=grow(idle,1)
  return {stage='run',saved=saved,searcher=searcher,idle=idle,base=assert(bases.of(s,idle)).id,boilers=boilers,pipes=pipes,earlier=earlier}
end

function after.update(q,tick)
  local s,saved=engagements.state(),q.saved
  local player=game.get_player(1)
  if player and not q.tabs then q.tabs=window(player,saved.window) end
  if not q.done_search and not s.missions[saved.search] then
    q.done_search=tick-q.start
    check(#bases.book(s,q.searcher).cards==0,'the base still believes in the building its scout found gone')
  end
  if not q.hit and not saved.goal.valid then q.hit=tick-q.start end
  for _,id in ipairs(ordered.keys(wave_registry.state().records)) do
    local wave=wave_registry.state().records[id]
    if not q.earlier[id] and wave.base==q.base then
      if not q.next_wave then
        q.next_wave=tick-q.start
        -- What drew the group goes, so that the building of the save is all its base can send it at.
        for _,e in ipairs(q.boilers) do e.destroy() end
        for _,e in ipairs(q.pipes) do e.destroy() end
      end
      if wave_registry.sent_phases[wave.phase] then q.sent=q.sent or tick-q.start end
    end
  end
  if not q.next_hit and not saved.kept.valid then
    q.next_hit=tick-q.start
    check(q.sent,'the building of the idle base fell to no wave of it')
  end
  smoke(q.idle,q.boilers,tick)
  if q.done_search and q.hit and q.next_hit then
    pass{search=q.done_search,hit=q.hit,next_wave=q.next_wave,sent=q.sent,next_hit=q.next_hit,tabs=q.tabs,old_window=saved.window,
      saved_phase=saved.phase,wall=saved.wall}
  end
  check(tick-q.start<2*RUN,'the search, the wave or the next attack did not end',{q.done_search,q.hit,q.next_wave,q.sent})
end

local variants={old=old,new=new,past=past,present=present,before=before,after=after,['before-wall']=before,['after-wall']=after}

script.on_nth_tick(1,function(event)
  local name=variant()
  if not name or event.tick<600 then return end
  local row=variants[name]
  check(row,'unknown variant')
  local tick=event.tick
  if name=='old' then keep_link(tick) end
  local q=storage.qa_migration
  if q and q.variant~=name then q=nil end
  if not q then
    -- A save with a player begins later than tick 600, and the Director builds its state first.
    if not (storage.fed_brood and storage.fed_brood.stock) then return end
    q=row.setup(tick)
    q.variant,q.start=name,tick
    storage.qa_migration=q
    note('setup',{tick=tick})
    return
  end
  if q.stage=='saved' or q.done then return end
  row.update(q,tick)
  check(tick-q.start<30000,'timed out in stage '..tostring(q.stage))
end)
