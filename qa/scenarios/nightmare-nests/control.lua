-- The units a nest hatches, by startup setting (design 5.3.4). Forty nests of
-- the two Nauvis kinds stand in smoke at a fixed evolution, and every unit the
-- engine hatches is counted by name and taken away, so the nest hatches on.
--
--   default        vanilla units only, also at evolution 1
--   nightmare      fed-native-hatching nightmare: the Nightmare tier hatches beside the behemoths
--
-- A variant passes when the nests' own entries (the prototype read) and the
-- units that hatched are exactly the expected ones. It logs NIGHTMARE-NESTS <variant>
-- <json>.
local NAME='nightmare-nests'

local SPAWNERS={'biter-spawner','spitter-spawner'}
-- What the curves hatch at 1.0: medium, big and behemoth ones.
local LATE={'medium-biter','big-biter','behemoth-biter','medium-spitter','big-spitter','behemoth-spitter'}
local TOP={'fed-biter-5','fed-spitter-5'}
local VARIANTS={default={evolution=1,hatches=LATE,unlisted=TOP},
  nightmare={evolution=1,hatches={TOP[1],TOP[2],table.unpack(LATE)},listed=TOP}}

-- Units to hatch before the sets are read: the rarest expected unit has a
-- share of about one in a hundred of the hatches.
local SAMPLE=3000
local LIMIT=60000

local function at(o,x,y) return {x=o.x+x,y=o.y+y} end

local function sorted(set)
  local names={}
  for name in pairs(set) do names[#names+1]=name end
  table.sort(names)
  return names
end

local function setup(variant)
  local row=VARIANTS[variant]
  local o={x=4000,y=4000}
  local s=game.surfaces.nauvis
  for x=o.x-64,o.x+128,32 do
    for y=o.y-64,o.y+128,32 do s.request_to_generate_chunks({x,y},0) end
  end
  s.force_generate_chunk_requests()
  for _,e in ipairs(s.find_entities_filtered{area={{o.x-64,o.y-64},{o.x+128,o.y+128}}}) do
    if e.valid and e.type~='character' then e.destroy() end
  end
  for _,e in ipairs(s.find_entities_filtered{force='enemy'}) do e.destroy() end
  s.peaceful_mode=false
  game.map_settings.enemy_evolution.enabled=false
  game.map_settings.enemy_expansion.enabled=false
  game.forces.enemy.set_evolution_factor(row.evolution,s)
  local nests={}
  for i=0,39 do
    local name=i%4==3 and 'spitter-spawner' or 'biter-spawner'
    local nest=assert(s.create_entity{name=name,position=at(o,(i%8)*10,math.floor(i/8)*10),force='enemy'},'no room for a nest')
    nests[#nests+1]=nest
  end
  return {variant=variant,start=game.tick,nests=nests,hatched={},count=0,logged={}}
end

-- What the two spawner prototypes list, whatever the evolution.
local function listed_entries()
  local entries={}
  for _,name in ipairs(SPAWNERS) do
    for _,entry in ipairs(prototypes.entity[name].result_units) do entries[entry.unit]=true end
  end
  return entries
end

local function finish(q,m,failures)
  q.done=true
  m.failures=failures
  log('NIGHTMARE-NESTS '..q.variant..' '..helpers.table_to_json(m))
  if #failures>0 then error(NAME..' '..q.variant..': '..table.concat(failures,'; ')) end
  log('ENEMY-DIRECTOR-PASS '..NAME)
  script.finish_test(true)
end

local function judge(q)
  local row=VARIANTS[q.variant]
  local failures,m={},{evolution=row.evolution,count=q.count,ticks=game.tick-q.start,hatched=q.hatched}
  local function expect(ok,message) if not ok then failures[#failures+1]=message end end
  local expected={}
  for _,name in ipairs(row.hatches) do expected[name]=true end
  for _,name in ipairs(sorted(expected)) do
    expect(prototypes.entity[name],name..' is no prototype')
    expect((q.hatched[name] or 0)>0,name..' never hatched')
  end
  for _,name in ipairs(sorted(q.hatched)) do expect(expected[name],name..' hatched, which this setting does not expect') end
  local entries=listed_entries()
  m.listed=sorted(entries)
  for _,name in ipairs(row.listed or {}) do expect(entries[name],name..' is in no nest') end
  for _,name in ipairs(row.unlisted or {}) do expect(not entries[name],name..' is in a nest') end
  finish(q,m,failures)
end

script.on_event(defines.events.on_entity_spawned,(function()
  local id=defines.events.on_entity_spawned
  local product=assert(script.get_event_handler(id),'the product listens to no hatching')
  return function(event)
    product(event)
    local q=storage.qa_nightmare_nests
    if not q or q.done then return end
    local unit=event.entity
    q.hatched[unit.name]=(q.hatched[unit.name] or 0)+1
    q.count=q.count+1
    unit.destroy()
  end
end)(),script.get_event_filter(defines.events.on_entity_spawned))

script.on_nth_tick(60,function(event)
  local variant=script.test_arg
  if not variant or event.tick<60 then return end
  assert(VARIANTS[variant],NAME..': unknown variant '..tostring(variant))
  local q=storage.qa_nightmare_nests
  if not q then
    q=setup(variant)
    storage.qa_nightmare_nests=q
    return
  end
  if q.done then return end
  for _,nest in ipairs(q.nests) do nest.surface.pollute(nest.position,400) end
  if q.count>=SAMPLE then return judge(q) end
  if event.tick-q.start>=LIMIT then
    q.done=true
    error(NAME..' '..variant..': '..q.count..' units hatched in '..LIMIT..' ticks '..helpers.table_to_json(q.hatched))
  end
end)
