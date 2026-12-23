-- Two bases of Nightmare strike together, though the ways differ in length (0.40). The bank is full at the
-- start and the engine forms no group; everything the enemy does is the product's and the engine's.
-- One base stands north of a factory, the other west of it behind a line of guns that reaches far
-- to both sides, so that its wave walks round. Each knows one building. The first bites of the
-- two waves come within ten seconds; by the straight lines the way round comes much later.
local engagements=require('field.engagements')
local bases=require('field.bases')
local budget=require('campaign.wave_budget')
local map_rules=require('campaign.map_rules')
local wave_registry=require('campaign.wave_registry')
local roster=require('campaign.wave_roster')

local O={x=900,y=0}
local EVOLUTION,LIMIT,APART=.5,20000,600

local function at(x,y) return {x=O.x+x,y=O.y+y} end
local function build(name,p,force)
  return (assert(game.surfaces.nauvis.create_entity{name=name,position=p,force=force,raise_built=true},'could not place '..name))
end

local function prepare()
  local s=game.surfaces.nauvis
  for x=-320,320,64 do for y=-320,320,64 do s.request_to_generate_chunks(at(x,y),2) end end
  s.force_generate_chunk_requests()
  for _,e in ipairs(s.find_entities_filtered{area={at(-352,-352),at(352,352)}}) do
    if e.valid and e.type~='character' then e.destroy() end
  end
  for _,e in ipairs(s.find_entities_filtered{force='enemy'}) do if e.valid then e.destroy() end end
  local tiles={}
  for x=-352,351 do for y=-352,351 do tiles[#tiles+1]={name='grass-1',position=at(x,y)} end end
  s.set_tiles(tiles)
  s.clear_pollution()
  s.peaceful_mode=false
  game.map_settings.enemy_expansion.enabled=false
  -- The Director's first attack waits for nobody to learn how turrets are made.
  game.forces.player.recipes['gun-turret'].enabled=true
  game.map_settings.pollution.enabled=false
  game.forces.enemy.set_evolution_factor(EVOLUTION,s)
end

-- Four nests at the place, as one base. Returns the first.
local function colony(x,y)
  local first
  for i=0,3 do
    local nest=build('biter-spawner',at(x+7*i,y),'enemy')
    first=first or nest
  end
  return first
end

-- The base of the nest knows the building and the guns as they stand.
local function tell(nest,lab,guns,tick)
  local book=bases.of(engagements.state(),nest).book
  book.cards,book.defenses={},{}
  if lab.valid then
    book.cards[1]={id=lab.unit_number,kind=lab.type,name=lab.name,position=lab.position,origin=nest.unit_number,seen=tick,delivered=tick,
      hops=0,trail={nest.unit_number},productive=true,health=lab.health,max_health=lab.max_health,force_index=lab.force.index,
      purpose='production',purpose_rank=3}
  end
  for _,gun in ipairs(guns) do
    if gun.valid then
      book.defenses[#book.defenses+1]={id=gun.unit_number,name=gun.name,type=gun.type,position=gun.position,
        reach=gun.prototype.attack_parameters.range,seen=tick}
    end
  end
end

local function setup(q)
  q.north,q.west=colony(0,-250),colony(-270,0)
  q.labs={build('lab',at(0,-30),'player'),build('lab',at(-30,10),'player')}
  q.guns={}
  for y=-110,110,11 do
    local gun=build('gun-turret',at(-130,y),'player')
    gun.insert{name='piercing-rounds-magazine',count=200}
    q.guns[#q.guns+1]=gun
  end
end

script.on_event(defines.events.on_tick,(function(native)
  return function(event)
    if native then native(event) end
    if not script.test_arg or not game.get_player(1) or event.tick<60 then return end
    local q=storage.qa_joint
    if not q then
      prepare()
      q={start=event.tick,left={},seen={},bites={}}
      storage.qa_joint=q
      setup(q)
    end
    if q.done then return end
    -- The nests hatch their own units first, and the grace period passes.
    if event.tick==q.start+1200 then
      local state=storage.fed_director
      state.maturity=100
      state.credits=budget.cap(state,budget.rules(map_rules.get()))
      q.full=event.tick
    end
    if not q.full or event.tick%60~=0 then return end
    tell(q.north,q.labs[1],{},event.tick)
    tell(q.west,q.labs[2],q.guns,event.tick)
    for id,wave in pairs(wave_registry.state().records) do
      if not q.seen[id] and wave.blow then
        q.seen[id],q.left[#q.left+1]=true,{base=wave.base,blow=wave.blow.id,tick=event.tick-q.full,slots=wave.slots}
      end
    end
    if q.bites[2] then
      q.done=true
      local a,b=q.bites[1],q.bites[2]
      log('JOINT-STRIKE '..helpers.table_to_json{left=q.left,bites=q.bites,apart=b.tick-a.tick})
      assert(#q.left==2 and q.left[1].base~=q.left[2].base and q.left[1].blow==q.left[2].blow,'the two bases did not strike together')
      assert(b.tick-a.tick<=APART,'the first bites came '..b.tick-a.tick..' ticks apart')
      log('ENEMY-DIRECTOR-PASS joint-strike')
      script.finish_test(true)
    end
    assert(event.tick-q.full<LIMIT,'no two waves struck within '..LIMIT..' ticks')
  end
end)(script.get_event_handler(defines.events.on_tick)))

-- The first bite of each base at one of the buildings that the waves came for.
script.on_event(defines.events.on_entity_damaged,(function(native)
  return function(event)
    native(event)
    local q,cause=storage.qa_joint,event.cause
    if not (q and q.full and cause and cause.valid and cause.type=='unit') or event.entity.name~='lab' then return end
    local wave=roster.of(cause)
    if not wave then return end
    for _,bite in ipairs(q.bites) do
      if bite.base==wave.base then return end
    end
    q.bites[#q.bites+1]={base=wave.base,tick=event.tick-q.full}
  end
end)(script.get_event_handler(defines.events.on_entity_damaged)))
