-- What an attack on a nest calls out in the engine (update 0.33, topic E).
--   help       a car that keeps shooting at a nest without units is met by the units of
--              another base, which walk home and are free again after the fight
--   home-wave  a small wave that gathers at the nest fights the car, walks back and waits on
--   shelled    an artillery turret shells the nest from out of its sight, and the next wave
--              of the base attacks the turret
-- The car's shots are damage by script with the car as their cause. Everything the enemy does
-- is the product's and the engine's.
local engagements=require('field.engagements')
local bases=require('field.bases')
local intelligence=require('field.intelligence')
local recruitment=require('field.recruitment')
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

local function biters(p,count)
  local list={}
  for i=1,count do
    local spot=assert(game.surfaces.nauvis.find_non_colliding_position('small-biter',{p.x+6,p.y+i%5},12,.5))
    list[i]=build('small-biter',spot,'enemy')
  end
  return list
end

-- The units that stand with the nest, which hatches more all the time, are gone.
local function strip(nest,kept)
  for _,u in ipairs(nest.surface.find_entities_filtered{position=nest.position,radius=30,type='unit',force='enemy'}) do
    if u.commandable.spawner==nest and not kept[u.unit_number] then u.destroy() end
  end
end

local function prepare()
  local s=game.surfaces.nauvis
  for x=-64,320,64 do s.request_to_generate_chunks(at(x,0),3) end
  s.force_generate_chunk_requests()
  for _,e in ipairs(s.find_entities_filtered{area={at(-96,-72),at(352,72)}}) do
    if e.valid and e.type~='character' then e.destroy() end
  end
  for _,e in ipairs(s.find_entities_filtered{force='enemy'}) do if e.valid then e.destroy() end end
  local tiles={}
  for x=-96,351 do for y=-72,71 do tiles[#tiles+1]={name='grass-1',position=at(x,y)} end end
  s.set_tiles(tiles)
  s.clear_pollution()
  s.peaceful_mode=false
  game.map_settings.enemy_expansion.enabled=false
end

-- The car stands 34 tiles from the nest, where the nest still sees it, and shoots at it once
-- a second. The units at the nest do not see it.
local function shoot(q,tick)
  if not q.car or (tick-q.first)%60~=0 then return end
  q.nest.health=q.nest.max_health
  q.nest.damage(5,game.forces.player,'physical',q.car)
end

local function begin_fight(q,tick)
  q.car,q.first=build('car',at(0,34),'player'),tick
end

-- help ----------------------------------------------------------------------
local help={}
variants.help=help

function help.setup(q)
  q.nest=build('biter-spawner',at(0,0),'enemy')
  q.donors,q.team={},{}
  for i,p in ipairs{{44,0},{52,18},{60,-12},{70,6}} do q.donors[i]=build('biter-spawner',at(p[1],p[2]),'enemy') end
end

function help.update(q,tick)
  strip(q.nest,{})
  local s=engagements.state()
  -- The nests hatch their own units first.
  if tick==q.start+1800 then begin_fight(q,tick) end
  for id,party in pairs(s.helpers or {}) do
    q.parties=q.parties or {}
    q.parties[id]=true
    q.sent=q.sent or {tick=tick-q.first,units=0}
    if not q.known or not q.known[id] then
      q.known=q.known or {}
      q.known[id]=true
      q.sent.units=q.sent.units+#party.group.members
      for _,u in ipairs(party.group.members) do q.team[#q.team+1]={unit=u,nest=party.nest} end
      assert(party.group.command and party.group.command.type==defines.command.attack_area,'the helpers got no attack')
    end
  end
  if q.car and q.hitter and not q.met then
    q.met=tick-q.first
    assert(q.met<=600,'the car was met after '..q.met..' ticks')
  end
  -- The fight goes on for ten seconds after the helpers came, then the car is gone.
  if q.met and q.car and tick>=q.first+q.met+600 then
    assert(next(s.helpers),'the helpers left in the middle of the fight')
    q.car.destroy()
    q.car,q.over=nil,tick
  end
  if not q.over then return end
  if next(s.helpers) then return end
  q.home=q.home or tick-q.over
  -- All parties ended: the units that live are no party's and in no group, stand at their
  -- nest before long, and none was left with an order to stand. A nest can call those that
  -- are bound to it again; the engine takes the others for its groups.
  local lives,free,called=0,0,0
  for _,row in ipairs(q.team) do
    local u=row.unit
    if u.valid then
      assert(not recruitment.pledged(u.unit_number),'a unit is pledged to a party that ended')
      local command=u.commandable.command
      assert(not (command and command.type==defines.command.stop),'a helper was left standing')
      lives=lives+1
      if distance(u.position,row.nest.position)<=24 and not u.commandable.parent_group then free=free+1 end
      if recruitment.eligible(u,row.nest) then called=called+1 end
    end
  end
  if free<lives or 2*called<lives then return end
  local director,counts=storage.fed_director,storage.fed_funnel
  assert(director.spent==0 and not next(director.booked),'the help was booked')
  assert(counts.help_calls>=1 and counts.help_donors>=2 and counts.help_donors<=4 and counts.helpers_sent==q.sent.units
    and q.sent.units>=6 and q.sent.units<=16,'the counts of the help')
  return {first_sent=q.sent.tick,units=q.sent.units,donors=counts.help_donors,met=q.met,home=q.home,free=free,callable=called,calls=counts.help_calls}
end

-- home-wave -----------------------------------------------------------------
local home={}
variants['home-wave']=home

function home.setup(q)
  q.nest=build('biter-spawner',at(0,0),'enemy')
  q.lab,q.orders=build('lab',at(300,0),'player'),0
end

function home.completed(q,event)
  if q.wave and event.unit_number==q.wave.id then q.orders=q.orders+1 end
end

function home.update(q,tick)
  strip(q.nest,q.wave and q.wave.members or {})
  if tick==q.start+120 then
    local group=game.surfaces.nauvis.create_unit_group{position=at(6,-6),force='enemy'}
    for _,u in ipairs(biters(at(0,-6),6)) do group.add_member(u) end
    local eligible=adoption.eligible
    adoption.eligible=function() return true end
    waves.on_gathered{group=group,tick=tick}
    adoption.eligible=eligible
    q.wave=assert(wave_registry.state().records[group.unique_id],'the product did not adopt the group')
    assert(q.wave.phase=='gathering','a small wave does not wait')
    intelligence.impact(engagements.state(),q.nest,q.lab,tick)
    q.gathers=q.wave.gathers
  end
  if tick==q.start+240 then begin_fight(q,tick) end
  local wave=q.wave
  if not wave then return end
  assert(wave.group.valid and wave_registry.state().records[wave.id],'the wave is gone: '..wave.phase..' '..serpent.line(storage.fed_waves.released))
  if q.car and q.hitter and not q.met then
    q.met=tick-q.first
    assert(wave.phase=='defending' and q.met<=600,'the car was met after '..q.met..' ticks in phase '..wave.phase)
    q.met_orders=q.orders
  end
  if q.met and q.car and tick>=q.first+q.met+600 then
    assert(wave.phase=='defending','the wave left in the middle of the fight')
    q.car.destroy()
    q.car,q.over,q.before=nil,tick,q.orders
  end
  if not q.over then return end
  if wave.phase=='defending' then
    if not wave.defense.base then q.back=q.back or tick-q.over end
    return
  end
  if not q.waits then
    q.waits,q.idle=tick-q.over,q.orders-q.before
    assert(wave.phase=='gathering' and wave.gathers==q.gathers,'the wave does not wait on: '..wave.phase)
    assert(distance(wave.group.position,wave.defense.post)<=20,'the wave waits elsewhere')
    -- Its wait is over: it is sent as if nothing had been.
    wave.gathers=tick-3*3600
    return
  end
  if wave.phase=='gathering' then return end
  local event=wave.early and wave.early[1] or storage.fed_wave_log[1].events[1]
  assert(event.what=='defend' and event.tick>=q.first,'the log lacks the call')
  assert(storage.fed_funnel.help_waves==1 and storage.fed_director.spent==0)
  return {met=q.met,orders_to_fight=q.met_orders,orders_in_fight=q.before-q.met_orders,orders_after=q.idle,back=q.back,waits=q.waits,
    phase=wave.phase}
end

-- shelled -------------------------------------------------------------------
local shelled={}
variants.shelled=shelled

function shelled.setup(q)
  q.nest=build('biter-spawner',at(0,0),'enemy')
  local gun=build('artillery-turret',at(150,0),'player')
  assert(gun.insert{name='artillery-shell',count=10}>0)
  q.gun=gun
  -- A shell of full force destroys the nest.
  game.forces.player.set_ammo_damage_modifier('artillery-shell',-.95)
  game.forces.player.chart(q.nest.surface,{at(-64,-64),at(224,64)})
end

function shelled.update(q,tick)
  strip(q.nest,{})
  local base=bases.of(engagements.state(),q.nest)
  local book=base and base.book
  if q.shot and not q.card then
    assert(book and #book.cards==1,'a shell filed '..(book and #book.cards or 'no')..' cards')
    local card=book.cards[1]
    assert(card.id==q.gun.unit_number and card.kind=='artillery-turret' and distance(card.position,q.gun.position)<.1 and card.purpose_rank==5,
      'the card is not the gun')
    q.card=tick-q.start
    q.gun.get_inventory(defines.inventory.artillery_turret_ammo).clear()
  end
  if not q.card then return end
  if not q.wave then
    -- A wave of full size is sent at once.
    local group=game.surfaces.nauvis.create_unit_group{position=at(-20,-6),force='enemy'}
    for _,u in ipairs(biters(at(-26,-6),14)) do group.add_member(u) end
    local eligible=adoption.eligible
    adoption.eligible=function() return true end
    waves.on_gathered{group=group,tick=tick}
    adoption.eligible=eligible
    q.wave=assert(wave_registry.state().records[group.unique_id],'the product did not adopt the group')
    assert(q.wave.target and q.wave.target.card and q.wave.target.card.id==q.gun.unit_number,'the next wave has another target')
  end
  if not q.hitter then return end
  return {shot=q.shot,card=q.card,gun_attacked=tick-q.start}
end

script.on_event(defines.events.on_tick,(function(native)
  return function(event)
    if native then native(event) end
    if not script.test_arg or not game.get_player(1) or event.tick<60 then return end
    local variant=assert(variants[script.test_arg])
    local q=storage.qa_help
    if not q then
      prepare()
      q={start=event.tick}
      storage.qa_help=q
      variant.setup(q)
    end
    if q.done then return end
    if q.car then shoot(q,event.tick) end
    local result=variant.update(q,event.tick)
    if result then
      q.done=true
      log('NEST-HELP '..script.test_arg..' '..helpers.table_to_json(result))
      log('ENEMY-DIRECTOR-PASS nest-help')
      script.finish_test(true)
    end
    assert(event.tick-q.start<9000,'nest-help '..script.test_arg..' timed out')
  end
end)(script.get_event_handler(defines.events.on_tick)))

-- The car takes no harm and remembers who hit it first; the first shell that hits the nest.
script.on_event(defines.events.on_entity_damaged,(function(native)
  return function(event)
    native(event)
    local q=storage.qa_help
    if not q then return end
    local cause=event.cause
    if q.car and event.entity==q.car then
      q.car.health=q.car.max_health
      local group=cause and cause.valid and cause.type=='unit' and cause.commandable.parent_group
      local party=group and (engagements.state().helpers or {})[group.unique_id]
      if party or q.wave and group and group.unique_id==q.wave.id then q.hitter=cause.unit_number end
    elseif q.gun and event.entity==q.nest and cause==q.gun then q.shot=q.shot or event.tick-q.start
    elseif q.gun and event.entity==q.gun and q.wave and q.wave.members[cause.unit_number] then q.hitter=cause.unit_number end
  end
end)(script.get_event_handler(defines.events.on_entity_damaged)))

script.on_event(defines.events.on_ai_command_completed,(function(native)
  return function(event)
    native(event)
    local q=storage.qa_help
    if q and variants[script.test_arg].completed then variants[script.test_arg].completed(q,event) end
  end
end)(script.get_event_handler(defines.events.on_ai_command_completed)))
