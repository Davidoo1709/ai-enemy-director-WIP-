-- What a full bank does on a map without pollution (update 0.33, block 10). Two bases of three
-- nests know a building each of one clean factory, a near and a far one, and the engine forms
-- no group.
--   nightmare  within two minutes both bases have sent a whole wave each, which reach the
--              factory together, and after both died the next attack leaves within five minutes
--   hard       the first wave leaves within four minutes, the next one within ten
--   medium     the first base has one native group, its first wave, and buys a clutch for the
--              next one: once hatched it waits ten minutes at its nests, then it leaves alone
-- Whoever bites the factory dies, as under strong turrets. Everything the enemy does is the
-- product's and the engine's.
local engagements=require('field.engagements')
local intelligence=require('field.intelligence')
local budget=require('campaign.wave_budget')
local map_rules=require('campaign.map_rules')
local waves=require('campaign.waves')
local adoption=require('campaign.wave_adoption')
local wave_registry=require('campaign.wave_registry')

local O={x=900,y=0}
local EVOLUTION=.5
local LIMIT=33000  -- The scene ends with its figures when the waves have not left by then.
local LIMITS={nightmare={first=7200,next=18000,bases=2,apart=900,count=5},hard={first=14400,next=36000,bases=1,count=3},medium={waits=36000,count=2}}

local function at(x,y) return {x=O.x+x,y=O.y+y} end

local function build(name,p,force)
  return (assert(game.surfaces.nauvis.create_entity{name=name,position=p,force=force,raise_built=true},'could not place '..name))
end

local function prepare()
  local s=game.surfaces.nauvis
  for x=-224,352,64 do s.request_to_generate_chunks(at(x,0),3) end
  s.force_generate_chunk_requests()
  for _,e in ipairs(s.find_entities_filtered{area={at(-256,-72),at(384,72)}}) do
    if e.valid and e.type~='character' then e.destroy() end
  end
  for _,e in ipairs(s.find_entities_filtered{force='enemy'}) do if e.valid then e.destroy() end end
  local tiles={}
  for x=-256,383 do for y=-72,71 do tiles[#tiles+1]={name='grass-1',position=at(x,y)} end end
  s.set_tiles(tiles)
  s.clear_pollution()
  s.peaceful_mode=false
  game.map_settings.enemy_expansion.enabled=false
  -- The Director's first attack waits for nobody to learn how turrets are made.
  game.forces.player.recipes['gun-turret'].enabled=true
  game.map_settings.pollution.enabled=false
  game.forces.enemy.set_evolution_factor(EVOLUTION,s)
end

local function setup(q)
  q.targets,q.nests={},{}
  for i,row in ipairs{{-120,-8},{200,8}} do
    local x,side=row[1],row[2]
    for j,p in ipairs{{0,0},{0,12},{0,-12}} do
      local nest=build('biter-spawner',at(x+p[1],p[2]),'enemy')
      if j==1 then q.nests[i]=nest end
    end
    q.targets[i]=build('lab',at(i==1 and -6 or 6,side),'player')
  end
end

-- The bases learn their target and the colony is rich.
local function enrich(q,tick)
  local s,state=engagements.state(),storage.fed_director
  for i,nest in ipairs(q.nests) do intelligence.impact(s,nest,q.targets[i],tick) end
  state.maturity=100
  state.credits=budget.cap(state,budget.rules(map_rules.get()))
  q.full,q.credits=tick,state.credits
end

-- The waves that left their nests, by base.
local function departures(q,tick)
  for _,wave in pairs(wave_registry.state().records) do
    if not q.seen[wave.id] then
      q.seen[wave.id]=true
      q.left[#q.left+1]={base=wave.base,tick=tick-q.full,slots=wave.slots,native=wave.id==q.native or nil}
    end
  end
end

-- Six biters gather at the first base, as a group of the engine does.
local function native_group(q,tick)
  local group=game.surfaces.nauvis.create_unit_group{position=at(-120,-24),force='enemy'}
  for i=1,6 do group.add_member(build('small-biter',at(-126+2*i,-24),'enemy')) end
  local eligible=adoption.eligible
  adoption.eligible=function() return true end
  waves.on_gathered{group=group,tick=tick}
  adoption.eligible=eligible
  q.native=group.unique_id
  assert(wave_registry.state().records[q.native],'the group became no wave')
end

local function finish(q,level)
  local limit=LIMITS[level]
  local first=q.left[1]
  if limit.waits then
    local alone=q.left[2]
    assert(first.native and alone.base==first.base,level..': the clutch is not of the base that had a wave')
    assert(q.ready,level..': the base bought no clutch')
    local wait=alone.tick-q.ready
    assert(wait>=limit.waits and wait<=limit.waits+600,level..': the clutch left '..wait..' ticks after it was ready')
    return
  end
  assert(first.tick<=limit.first,level..': the first wave left after '..first.tick..' ticks')
  local bases,two={},{}
  for _,row in ipairs(q.left) do
    if not bases[row.base] then
      bases[row.base],two[#two+1]=true,row
    end
  end
  assert(#two>=limit.bases,level..': only '..#two..' bases attacked')
  assert(two[limit.bases].tick<=limit.first+1800,level..': the last base left after '..two[limit.bases].tick..' ticks')
  if limit.apart then
    local apart=math.abs(q.bites[1]-q.bites[2])
    assert(apart<=limit.apart,level..': the bites came '..apart..' ticks apart')
  end
  for i=2,#q.left do
    assert(q.left[i].tick-q.left[i-1].tick<=limit.next,level..': a gap of '..q.left[i].tick-q.left[i-1].tick..' ticks')
  end
end

script.on_event(defines.events.on_tick,(function(native)
  return function(event)
    if native then native(event) end
    local level=script.test_arg
    if not level or not game.get_player(1) or event.tick<60 then return end
    local limit,q=assert(LIMITS[level]),storage.qa_bank
    if not q then
      prepare()
      q={start=event.tick,seen={},left={},bites={}}
      storage.qa_bank=q
      setup(q)
    end
    if q.done then return end
    -- The nests hatch their own units first, and the grace period passes.
    if event.tick==q.start+1200 then
      enrich(q,event.tick)
      if limit.waits then native_group(q,event.tick) end
    end
    if not q.full or event.tick%60~=0 then return end
    departures(q,event.tick)
    -- The last clutch that stood ready at the first base.
    local row=q.native and storage.fed_cycle.bases[q.left[1].base]
    if row and row.clutch and row.clutch.ready then q.ready=row.clutch.ready-q.full end
    local over=#q.left>=limit.count
    local last=LIMIT+(limit.waits or 0)
    local spent=event.tick-q.full>=last
    if spent or over and (not limit.apart or q.bites[1] and q.bites[2]) then
      q.done=true
      local state=storage.fed_director
      log('IDLE-BANK '..level..' '..helpers.table_to_json{full=q.credits,left=q.left,bites=q.bites,income=state.last_income,
        credits=state.credits,bought=storage.fed_cycle and storage.fed_cycle.bought,ready=q.ready,tick=event.tick-q.full})
      assert(not spent,level..': only '..#q.left..' waves left in '..last..' ticks, bites at '..helpers.table_to_json(q.bites))
      finish(q,level)
      log('ENEMY-DIRECTOR-PASS idle-bank')
      script.finish_test(true)
    end
  end
end)(script.get_event_handler(defines.events.on_tick)))

-- Who bites a building dies, and the building takes no harm.
script.on_event(defines.events.on_entity_damaged,(function(native)
  return function(event)
    native(event)
    local q=storage.qa_bank
    local cause=event.cause
    if not q or not cause or not cause.valid or cause.type~='unit' then return end
    for i,target in ipairs(q.targets) do
      if event.entity==target then
        q.bites[i]=q.bites[i] or event.tick-q.full
        target.health=target.max_health
        cause.die('player')
      end
    end
  end
end)(script.get_event_handler(defines.events.on_entity_damaged)))
