-- The enemy grows with the land that is built on (field.factory_size). 400 chunks hold a chest each. The count finds all
-- of them, the factor follows, and of four enemy bases side by side, of which one knows a building, all strike it
-- together as one strike with one plan. The count goes on in the loaded save, and ends with the setting.
local engagements=require('field.engagements')
local bases=require('field.bases')
local budget=require('campaign.wave_budget')
local factory_size=require('field.factory_size')
local map_rules=require('campaign.map_rules')
local wave_registry=require('campaign.wave_registry')
local checkpoint=require('enemy-director-qa-phase')

local SIDE,LIMIT=20,20000
local FACTOR=(SIDE*SIDE/30)^.728
local surface=function() return game.surfaces.nauvis end

local function build(name,x,y,force)
  return (assert(surface().create_entity{name=name,position={x=x,y=y},force=force,raise_built=true},'could not place '..name))
end

local function prepare(q)
  local s=surface()
  s.request_to_generate_chunks({x=320,y=160},15)
  s.force_generate_chunk_requests()
  for _,e in ipairs(s.find_entities_filtered{area={{-160,-320},{800,640}}}) do
    if e.valid and e.type~='character' then e.destroy() end
  end
  for _,e in ipairs(s.find_entities_filtered{force={'enemy','player'}}) do if e.valid and e.type~='character' then e.destroy() end end
  local tiles={}
  for x=-160,799 do for y=-320,639 do tiles[#tiles+1]={name='grass-1',position={x=x,y=y}} end end
  s.set_tiles(tiles)
  s.clear_pollution()
  s.peaceful_mode=false
  game.map_settings.enemy_expansion.enabled=false
  game.map_settings.pollution.enabled=false
  game.forces.player.recipes['gun-turret'].enabled=true
  game.forces.enemy.set_evolution_factor(.5,s)
  for x=0,SIDE-1 do for y=0,SIDE-1 do build('wooden-chest',32*x+16,32*y+16,'player') end end
  q.lab=build('lab',300,60,'player')
  q.nests={}
  for i=0,3 do
    for k=0,2 do
      local nest=build('biter-spawner',150+80*i+7*k,-200,'enemy')
      if k==0 then q.nests[i+1]=nest end
    end
  end
end

local function tell(q,tick)
  local book=bases.of(engagements.state(),q.nests[2]).book
  local lab,nest=q.lab,q.nests[2]
  if lab.valid then
    book.cards={{id=lab.unit_number,kind=lab.type,name=lab.name,position=lab.position,origin=nest.unit_number,seen=tick,delivered=tick,
      hops=0,trail={nest.unit_number},productive=true,health=lab.health,max_health=lab.max_health,force_index=lab.force.index,
      purpose='production',purpose_rank=3}}
  end
end

-- The waves of each strike by its number.
local function strikes(q)
  for id,wave in pairs(wave_registry.state().records) do
    if wave.blow and not q.seen[id] then
      assert(wave.blow.shared,'the waves of a strike share no plan')
      q.seen[id],q.waves[wave.blow.id]=true,(q.waves[wave.blow.id] or 0)+1
    end
  end
  local most=0
  for _,count in pairs(q.waves) do most=math.max(most,count) end
  return most
end

local function grow(q,tick)
  if not q.start then
    q.start,q.seen,q.waves=tick,{},{}
    prepare(q)
    -- A server else takes a real second for sixty ticks.
    game.speed=10
    return
  end
  if tick==q.start+1200 then
    local state=storage.fed_director
    state.maturity=100
    state.credits=budget.cap(state,budget.rules(map_rules.get()))
  end
  if tick%60~=0 then return end
  tell(q,tick)
  local rules=budget.rules(map_rules.get())
  if storage.fed_factory and storage.fed_factory.rounds>=2 and not q.counted then
    q.counted=tick-q.start
    assert(factory_size.chunks()==SIDE*SIDE,'counted '..factory_size.chunks()..' chunks')
    assert(math.abs(rules.growth-FACTOR)<1e-9,'the factor is '..rules.growth)
    local status=remote.call('factorio-enemy-director','status')
    assert(status.factory_chunks==SIDE*SIDE and status.factory_factor==rules.growth and status.known_nests==#engagements.state().nests)
  end
  if q.counted and strikes(q)>=3 then
    log('FACTORY-GROWTH '..helpers.table_to_json{counted=q.counted,struck=tick-q.start,waves=q.waves,income=storage.fed_director.last_income})
    q.done=true
    return true
  end
  assert(tick-q.start<LIMIT,'no three bases struck together within '..LIMIT..' ticks')
end

local function reload(q)
  local s=storage.fed_factory
  if not q.loaded then
    assert(s and s.count>=SIDE*SIDE-20 and s.chunks,'the save lost the count')
    -- The game sets the wreck of a new player beside the field, and that is a building of his.
    for _,e in ipairs(surface().find_entities_filtered{area={{-64,-64},{64,0}},force='player'}) do
      if e.type~='character' then e.destroy() end
    end
    q.loaded=s.rounds
    return
  end
  if q.off then
    assert(not s and budget.rules(map_rules.get()).growth==1,'the setting off leaves the count')
    return true
  end
  if s.rounds>q.loaded+1 then
    -- The strike has razed some of them.
    assert(s.count<=SIDE*SIDE and s.count>=SIDE*SIDE-20,'the loaded save counts '..s.count)
    settings.global['fed-factory-growth']={value=false}
    q.off=true
  end
end

local function pass(q)
  q.finished=true
  log('ENEMY-DIRECTOR-PASS factory-growth')
  script.finish_test(true)
end

script.on_event(defines.events.on_tick,(function(native)
  return function(event)
    if native then native(event) end
    local phase=script.test_arg or checkpoint
    if not phase or event.tick<60 then return end
    storage.qa_growth=storage.qa_growth or {}
    local q=storage.qa_growth
    if q.finished then return end
    if phase=='reload' then
      if event.tick%30==0 and reload(q) then pass(q) end
    elseif not q.done and grow(q,event.tick) then
      -- The run for the save of the next phase has no player and only saves.
      if checkpoint then game.server_save('qa-grow') else pass(q) end
    end
  end
end)(script.get_event_handler(defines.events.on_tick)))
