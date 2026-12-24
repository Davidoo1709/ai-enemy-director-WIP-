-- Where the settlers of a base go after a win, and where they do not (0.40).
--   won     a wave destroys an outpost of four drills, whose belts, poles and wall stay, comes back in call of its base,
--           and founders of the base build one nest there, on a free spot beside them. A second outpost falls to the next
--           wave: nobody founds a nest there before the 20 minutes are over. The scene waits for a while and then turns
--           the clock of that pause on
--   fallen  an artillery turret destroys a nest: does the engine name the gun as the cause, what range does the
--           product read of it, and does a nest nearby send no founders into it any more
-- The scene places what stands, tells the base of one drill and sends the waves; what they do, their report and the
-- founders are the product's and the engine's.
local colonies=require('campaign.colonies')
local sites=require('campaign.colony_sites')
local engagements=require('field.engagements')
local bases=require('field.bases')
local budget=require('campaign.wave_budget')
local map_rules=require('campaign.map_rules')
local adoption=require('campaign.wave_adoption')
local waves=require('campaign.waves')
local wave_registry=require('campaign.wave_registry')

local O={x=700,y=0}
local variants={}

local function at(x,y) return {x=O.x+x,y=O.y+y} end
local function distance(a,b) return math.sqrt((a.x-b.x)^2+(a.y-b.y)^2) end
local function build(name,p,force)
  return (assert(game.surfaces.nauvis.create_entity{name=name,position=p,force=force,raise_built=true},'could not place '..name))
end

local function prepare()
  local s=game.surfaces.nauvis
  for x=-256,256,64 do s.request_to_generate_chunks(at(x,0),3) end
  s.force_generate_chunk_requests()
  for _,e in ipairs(s.find_entities_filtered{area={at(-288,-72),at(288,72)}}) do
    if e.valid and e.type~='character' then e.destroy() end
  end
  for _,e in ipairs(s.find_entities_filtered{force='enemy'}) do if e.valid then e.destroy() end end
  local tiles={}
  for x=-288,287 do for y=-72,71 do tiles[#tiles+1]={name='grass-1',position=at(x,y)} end end
  s.set_tiles(tiles)
  s.clear_pollution()
  s.peaceful_mode=false
  -- The map lets the enemy expand, but the game itself founds nothing meanwhile.
  local expansion=game.map_settings.enemy_expansion
  expansion.enabled=true
  expansion.max_expansion_cooldown=4000000
  expansion.min_expansion_cooldown=4000000
  game.forces.player.recipes['gun-turret'].enabled=true
end

-- won -----------------------------------------------------------------------
local WAVE,QUIET=40,6000
local won={limit=45000}
variants.won=won

-- Four drills with a belt between them, poles and a piece of wall on the side away from the base. The wave cannot raze what is no drill: whatever
-- waves leave of an outpost, the nest must find its place beside it.
local function outpost(x)
  local drills={}
  for i,p in ipairs{{0,-3},{4,-3},{0,3},{4,3}} do drills[i]=build('electric-mining-drill',at(x+p[1],p[2]),'player') end
  local rest={}
  for dx=-12,12 do rest[#rest+1]=build('transport-belt',at(x+dx,0),'player') end
  for _,dx in ipairs{-6,2,10} do rest[#rest+1]=build('medium-electric-pole',at(x+dx,1),'player') end
  for dy=-6,6 do rest[#rest+1]=build('stone-wall',at(x+(x>0 and 14 or -14),dy),'player') end
  for _,e in ipairs(rest) do e.destructible=false end
  return {x=x,drills=drills,rest=rest}
end

-- All that is no drill stands.
local function rest_stands(place)
  for _,e in ipairs(place.rest) do if not e.valid then return false end end
  return true
end

local function falls(place)
  for _,drill in ipairs(place.drills) do if drill.valid then return false end end
  return true
end

local function founded(place)
  return game.surfaces.nauvis.find_entities_filtered{type='unit-spawner',position=at(place.x,0),radius=32}
end

-- The base knows one drill, and an attack group that the product adopts as a wave of the base goes for it.
local function attack(q,place,tick)
  local drill,nest=place.drills[1],q.nests[1]
  bases.of(engagements.state(),nest).book.cards={{id=drill.unit_number,kind=drill.type,name=drill.name,position=drill.position,
    origin=nest.unit_number,seen=tick,delivered=tick,hops=0,trail={nest.unit_number},productive=true,health=drill.health,
    max_health=drill.max_health,force_index=drill.force.index,purpose='production',purpose_rank=3,risk=0,guns=0}}
  local s=game.surfaces.nauvis
  local group=s.create_unit_group{position=at(0,30),force='enemy'}
  for i=1,WAVE do
    group.add_member(build('small-biter',assert(s.find_non_colliding_position('small-biter',at(i%8,30+i%5),12,.5)),'enemy'))
  end
  local eligible=adoption.eligible
  adoption.eligible=function() return true end
  waves.on_gathered{group=group,tick=tick}
  adoption.eligible=eligible
  assert(wave_registry.state().records[group.unique_id],'the product did not adopt the group')
end

function won.setup(q)
  q.nests={}
  for i=0,3 do q.nests[i+1]=build('biter-spawner',at(9*i-14,0),'enemy') end
  q.first,q.second=outpost(130),outpost(-150)
  q.stage='hatch'
end

local function row_of(place)
  for _,row in ipairs(sites.state().won or {}) do
    if distance(row.p,at(place.x,0))<=32 then return row end
  end
end

function won.update(q,tick)
  if tick%60~=0 then return end
  storage.fed_director.credits=30
  if q.stage=='hatch' and tick>=q.start+1800 then
    attack(q,q.first,tick)
    q.stage='first'
  elseif q.stage=='first' then
    if not q.razed and falls(q.first) then q.razed=tick end
    if not q.told and row_of(q.first) then
      q.told=tick
      assert(q.razed,'the base won a place that stands')
    end
    if #founded(q.first)>0 then
      assert(q.told and row_of(q.first).founded,'a nest that nobody was told to found')
      assert(rest_stands(q.first),'the belts, poles and walls are gone')
      assert(distance(founded(q.first)[1].position,row_of(q.first).p)<=16.8,'the nest stands too far from the place')
      q.built=tick
      -- The pause between any two nests that the Director founds is over: the one of won places stays.
      sites.state().settle_ready=nil
      attack(q,q.second,tick)
      q.stage='second'
    end
  elseif q.stage=='second' then
    assert(#founded(q.first)==1,'a second nest at the first outpost')
    if not q.heard and row_of(q.second) then q.heard=tick end
    if not q.turned then
      assert(#founded(q.second)==0,'a nest at the second outpost '..tick-q.built..' ticks after the first')
      if q.heard and tick>=q.heard+QUIET then
        q.turned=tick
        sites.state().won_ready=tick
      end
    elseif #founded(q.second)>0 then
      return {razed=q.razed-q.start,told=q.told-q.razed,built=q.built-q.told,off=distance(founded(q.first)[1].position,at(130,0)),
        second=q.heard-q.built,after_pause=tick-q.turned,counts=colonies.status()}
    end
  end
end

function won.state(q)
  local left={}
  for _,place in ipairs{q.first,q.second} do
    for _,e in ipairs(game.surfaces.nauvis.find_entities_filtered{force='player',position=at(place.x,0),radius=40}) do left[#left+1]=e.name end
  end
  return {stage=q.stage,razed=q.razed,told=q.told,won=#(sites.state().won or {}),left=left,colony=colonies.status()}
end

-- fallen --------------------------------------------------------------------
local fallen={limit=9000}
variants.fallen=fallen

function fallen.setup(q)
  q.nest,q.other=build('biter-spawner',at(0,0),'enemy'),build('biter-spawner',at(-60,0),'enemy')
  for i=1,6 do build('small-biter',at(-66,i),'enemy') end
  -- The first shell is for the first nest.
  q.other.destructible=false
  -- As far from the other nest as the map's own expansion goes at least, and in the range of the gun.
  q.site=at(-158,0)
  q.gun=build('artillery-turret',at(60,0),'player')
  game.forces.player.chart(q.nest.surface,{at(-32,-72),at(224,72)})
end

local function settles(q,tick)
  local rules=budget.rules(map_rules.get())
  rules.model_missions,rules.recruit_limit=true,4
  sites.clear(q.other,q.site,tick)
  for _,v in ipairs(colonies.propose(nil,q.other,tick,rules)) do if v.job=='settle' then return true end end
  return false
end

function fallen.update(q,tick)
  if tick%60~=0 then return end
  q.other.health=q.other.max_health
  if not q.loaded and tick>=q.start+600 then
    assert(settles(q,tick),'nobody would settle without the gun')
    assert(q.gun.insert{name='artillery-shell',count=10}>0)
    q.loaded=tick
  elseif q.fell then
    local row,known=(sites.state().fallen or {})[1],{}
    assert(q.cause==q.gun.name,'the cause of the death is '..tostring(q.cause))
    assert(row and distance(row.p,at(0,0))<1,'the place of the fallen nest does not rest')
    assert(not sites.safe(q.other,at(20,0),tick),'the place is safe')
    -- The gun goes on shooting at the other nest, whose base learns of it.
    for _,gun in ipairs(sites.artillery((bases.book(engagements.state(),q.other)),tick)) do known[#known+1]={x=gun.p.x-O.x,range=gun.range} end
    if not known[1] then return end
    assert(known[1].range>=224,'the range of the gun reads '..known[1].range)
    assert(not settles(q,tick),'founders go into the range of the gun')
    return {fell=q.fell-q.loaded,cause=q.cause,known=known}
  end
end

function fallen.state(q) return {loaded=q.loaded,fell=q.fell,cause=q.cause,other=q.other.valid} end

script.on_event(defines.events.on_tick,(function(native)
  return function(event)
    if native then native(event) end
    if not script.test_arg or not game.get_player(1) or event.tick<60 then return end
    local variant=assert(variants[script.test_arg])
    local q=storage.qa_won
    if not q then
      prepare()
      q={start=event.tick}
      storage.qa_won=q
      variant.setup(q)
    end
    if q.done then return end
    local result=variant.update(q,event.tick)
    if result then
      q.done=true
      log('WON-OUTPOST '..script.test_arg..' '..helpers.table_to_json(result))
      log('ENEMY-DIRECTOR-PASS won-outpost')
      script.finish_test(true)
    elseif event.tick-q.start>=variant.limit then
      error('won-outpost '..script.test_arg..' timed out: '..helpers.table_to_json(variant.state(q)))
    end
  end
end)(script.get_event_handler(defines.events.on_tick)))

-- What the engine says about who destroyed the first nest. The second one outlives the shells that follow.
script.on_event(defines.events.on_entity_died,(function(native)
  return function(event)
    native(event)
    local q=storage.qa_won
    if not (q and q.nest and event.entity==q.nest) then return end
    q.fell,q.cause=event.tick,event.cause and event.cause.valid and event.cause.name or 'nobody'
    game.forces.player.set_ammo_damage_modifier('artillery-shell',-.95)
    q.other.destructible=true
  end
end)(script.get_event_handler(defines.events.on_entity_died)),script.get_event_filter(defines.events.on_entity_died))
