-- A factory without any smoke, 240 tiles from the only base of the map (update 0.33, topic B).
--   nightmare, hard  a scout roams, sees the factory, walks home, and the base attacks it
--   scouts           the base learns of the factory and stays at home
--   off              no scout hatches
--   cleared          the player destroys the base while a scout stands idle at it: the scout goes too
-- The map has run long enough for the first trip. Everything else is the product's and the
-- engine's.
local engagements=require('field.engagements')
local bases=require('field.bases')
local budget=require('campaign.wave_budget')
local map_rules=require('campaign.map_rules')
local wave_registry=require('campaign.wave_registry')
local units=require('campaign.brood_units')

-- Far from the spawn, where no terrain is made yet when the scene sets its rules.
local O={x=4096,y=4096}
local CHUNKS=14
local EVOLUTION=.5
-- The factory lies to the south-east, the second direction of the round.
local FACTORY={x=170,y=170}
local ATTACKS={nightmare=true,hard=true}
-- Longest waits: for the report of the scout, and from there for the first bite.
local REPORT,BITE,QUIET=20000,16000,12000

local rules=budget.rules
budget.rules=function(options)
  local r=rules(options)
  if r.roam then r.roam={tiles=r.roam.tiles,after=0} end
  return r
end

local function at(x,y) return {x=O.x+x,y=O.y+y} end
local function build(name,p,force)
  return (assert(game.surfaces.nauvis.create_entity{name=name,position=p,force=force,raise_built=true},'could not place '..name))
end

local function prepare()
  local s=game.surfaces.nauvis
  local gen=s.map_gen_settings
  for name in pairs(gen.autoplace_controls) do gen.autoplace_controls[name]={frequency=1,size=0} end
  gen.cliff_settings.richness=0
  s.map_gen_settings=gen
  for _,e in ipairs(s.find_entities_filtered{force='enemy'}) do e.destroy() end
  s.request_to_generate_chunks(O,CHUNKS)
  s.force_generate_chunk_requests()
  local reach=32*CHUNKS
  local area={at(-reach,-reach),at(reach,reach)}
  local tiles={}
  for _,tile in ipairs(s.find_tiles_filtered{area=area,collision_mask='water_tile'}) do tiles[#tiles+1]={name='grass-1',position=tile.position} end
  s.set_tiles(tiles)
  for _,e in ipairs(s.find_entities_filtered{area=area}) do if e.valid and e.type~='character' then e.destroy() end end
  s.clear_pollution()
  s.peaceful_mode=false
  game.map_settings.enemy_expansion.enabled=false
  -- The Director's first attack waits for nobody to learn how turrets are made.
  game.forces.player.recipes['gun-turret'].enabled=true
  game.map_settings.pollution.enabled=false
  game.forces.enemy.set_evolution_factor(EVOLUTION,s)
end

local function setup(q)
  for _,p in ipairs{{0,0},{0,12},{12,0}} do
    q.nests[#q.nests+1]=build('biter-spawner',at(p[1],p[2]),'enemy')
  end
  q.labs={}
  for i=0,3 do q.labs[i+1]=build('lab',at(FACTORY.x+4*i,FACTORY.y),'player') end
  local state=storage.fed_director
  state.maturity,state.recon_credits=100,4
  state.credits=budget.cap(state,budget.rules(map_rules.get()))
end

local function scouts()
  local jobs=storage.fed_brood and next(storage.fed_brood.scout_jobs)
  return jobs~=nil or ((storage.fed_funnel or {}).scouts_hatched_auto or 0)>0
end

local function idle_scouts()
  local list={}
  for _,u in ipairs(game.surfaces.nauvis.find_entities_filtered{type='unit',force='enemy'}) do
    if units.is_scout(u.name) and not u.commandable.parent_group then list[#list+1]=u end
  end
  return list
end

-- The last nest dies in the tick in which a scout stands idle, nil until that scout has had
-- time to go.
local function cleared(q,tick)
  if not q.idle then
    local list=idle_scouts()
    assert(#list>0 or tick-q.start<=REPORT,'no scout stands idle at its nest')
    if #list>0 then
      q.idle,q.cleared=list,tick
      for _,nest in ipairs(q.nests) do nest.die('player') end
    end
    return
  end
  if tick-q.cleared<180 then return end
  for _,u in ipairs(q.idle) do assert(not u.valid,'a scout stands on the map without a nest') end
  return {}
end

-- What the variant came to, nil while it goes on.
local function course(q,tick)
  local variant=script.test_arg
  if variant=='cleared' then return cleared(q,tick) end
  local base=bases.of(engagements.state(),q.nests[1])
  for _,trip in pairs(engagements.state().missions or {}) do
    if trip.spec.kind=='roam' and not q.trips[trip.spec.id] then
      q.trips[trip.spec.id]=true
      q.left[#q.left+1]={tick=tick-q.start,turn=trip.spec.turn}
    end
  end
  if variant=='off' then
    assert(not scouts() and #q.left==0,'a colony that must not explore sent scouts')
    return tick-q.start>=QUIET and {} or nil
  end
  if not q.found then
    for _,card in ipairs(base and base.book.cards or {}) do
      if card.kind=='lab' then q.found=tick-q.start end
    end
    assert(q.found or tick-q.start<=REPORT,'the factory was not found: '..helpers.table_to_json{trips=q.left,trails=storage.fed_trail_log,counts=storage.fed_funnel})
    return
  end
  local sent=next(wave_registry.state().records)~=nil
  if not ATTACKS[variant] then
    assert(not sent and not (storage.fed_cycle and next(storage.fed_cycle.bases)),'a colony that may only scout attacks')
    return tick-q.start-q.found>=QUIET and {} or nil
  end
  if sent and not q.sent then q.sent=tick-q.start end
  assert(q.bite or tick-q.start-q.found<=BITE,'the factory was not attacked')
  return q.bite and {} or nil
end

script.on_event(defines.events.on_tick,(function(native)
  return function(event)
    if native then native(event) end
    if not script.test_arg or not game.get_player(1) or event.tick<60 then return end
    local q=storage.qa_clean
    if not q then
      prepare()
      q={start=event.tick,nests={},trips={},left={}}
      storage.qa_clean=q
      setup(q)
    end
    if q.done or event.tick%60~=0 then return end
    if course(q,event.tick) then
      q.done=true
      log('CLEAN-FACTORY '..script.test_arg..' '..helpers.table_to_json{trips=q.left,found=q.found,sent=q.sent,bite=q.bite})
      log('ENEMY-DIRECTOR-PASS clean-factory')
      script.finish_test(true)
    end
  end
end)(script.get_event_handler(defines.events.on_tick)))

script.on_event(defines.events.on_entity_damaged,(function(native)
  return function(event)
    native(event)
    local q=storage.qa_clean
    if not q or event.entity.name~='lab' or not event.force or event.force.name~='enemy' then return end
    q.bite=q.bite or event.tick-q.start
  end
end)(script.get_event_handler(defines.events.on_entity_damaged)))
