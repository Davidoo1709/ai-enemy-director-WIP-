-- The orders of an admin in the engine (0.41), given through the remote interface, which takes the way of the command: a scout
-- looks at a place and brings home what stands there, calm makes the base forget it, and with credits the base strikes the building
-- beside the place though nobody pollutes, and its wave goes for the player it was told to hunt. On Medium no colony does that by itself.
--
-- The same game is played with each mod of the expansion and with all of them. What they add on Nauvis stands beside the factory:
--   turrets of every quality fire as far as the base would believe, those of Space Age are weapons whose shots it can read,
--   elevated rails are a railway and no goal beside others, and a captive nest is a machine of the player and no base.
local NAME='admin-commands'
local engagements=require('field.engagements')
local bases=require('field.bases')
local contacts=require('field.contact_map')
local intelligence=require('field.intelligence')
local prey=require('field.prey')
local weapons=require('compat.weapons')
local defences=require('compat.defences')
local fire=require('campaign.turret_fire')
local targets=require('campaign.wave_targets')
local roster=require('campaign.wave_roster')

local O={x=900,y=0}
local LIMIT=12000

local function at(x,y) return {x=O.x+x,y=O.y+y} end
local function build(name,p,force,quality)
  return (assert(game.surfaces.nauvis.create_entity{name=name,position=p,force=force or 'player',quality=quality,raise_built=true},
    'could not place '..name))
end
local function order(name,value)
  local done,text=remote.call('factorio-enemy-director',name,value)
  log(text)
  return done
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
  game.map_settings.pollution.enabled=false
  -- The Director's first attack waits for nobody to learn how turrets are made.
  game.forces.player.recipes['gun-turret'].enabled=true
  game.forces.enemy.set_evolution_factor(.3,s)
end

-- What the mods in this game add, far from the way of the wave.
local function additions(q)
  local observer=build('small-biter',at(300,300),'enemy')
  local look=contacts.look_from(observer,40)
  if prototypes.entity['captive-biter-spawner'] then
    local captive=build('captive-biter-spawner',at(290,290))
    local kind=contacts.kind_of(look,captive)
    assert(not contacts.is_nest(captive) and kind.target,'a captive nest is no machine of the player')
    for _,name in ipairs{'rocket-turret','railgun-turret','tesla-turret'} do
      local proto=prototypes.entity[name]
      local reach=defences.reach(weapons.profile(proto),name)
      local weight=fire.weight({},name,game.tick)
      log('ADDITIONS '..name..' reach '..reach..' weight '..weight)
      assert(not defences.fireless(name) and reach==proto.attack_parameters.range and weight>1,name..' is no weapon')
    end
  end
  if prototypes.entity['elevated-straight-rail'] then
    build('rail-support',at(291,310))
    for _,name in ipairs{'elevated-straight-rail','rail-ramp'} do
      local e=build(name,name=='rail-ramp' and at(310,310) or at(291,310))
      local found=game.surfaces.nauvis.find_entities_filtered{position=e.position,radius=2,type=contacts.rails}
      local listed=false
      for _,other in ipairs(found) do listed=listed or other==e end
      assert(listed,name..' is no part of a railway')
    end
  end
  -- A small biter comes nearer to a turret of each quality until that fires.
  q.guns={}
  if script.active_mods.quality then
    for i,quality in ipairs{'normal','uncommon','legendary'} do
      local gun=build('gun-turret',at(-300+100*i,300),nil,quality)
      gun.insert{name='firearm-magazine',count=20}
      q.guns[i]={gun=gun,quality=quality,off=45,biter=build('small-biter',at(-255+100*i,300),'enemy')}
    end
  end
  observer.destroy()
end

local function watch_guns(q)
  for i=#q.guns,1,-1 do
    local row=q.guns[i]
    if row.biter.valid and row.biter.health==row.biter.max_health then
      row.off=row.off-.05
      row.biter.teleport{x=row.gun.position.x+row.off,y=row.gun.position.y}
      assert(row.off>1,'a turret does not fire')
    else
      local reach=defences.reach(weapons.of(row.gun),row.gun.name,row.gun.quality.range_multiplier)
      log('ADDITIONS '..row.quality..' fires at '..row.off..', believed '..reach)
      -- The turret unfolds while the biter comes 2 tiles nearer.
      assert(row.off<=reach+.5 and row.off>=reach-4,'a '..row.quality..' turret reaches '..row.off..' tiles, not '..reach)
      table.remove(q.guns,i)
    end
  end
end

local function setup(q)
  local nest
  for i=0,3 do nest=build('biter-spawner',at(7*i,-250),'enemy') end
  q.nest=nest
  q.lab=build('lab',at(0,0))
  build('small-electric-pole',at(4,4))
  additions(q)
end

local function knows(q)
  local book=bases.of(engagements.state(),q.nest).book
  for _,card in ipairs(book.cards) do
    if card.id==q.lab.unit_number then return true end
  end
  return false
end

prey.players=function() return storage.qa_orders and storage.qa_orders.people or {} end
prey.named=function(name)
  for _,person in ipairs(prey.players()) do if person.name==name then return person.index end end
end

local steps={}
-- The nests hatch their own units first.
function steps.wait(q,tick)
  if tick<1200 then return end
  assert(not knows(q),'the base knows the factory before anybody looked')
  assert(order('scout',{x=O.x+1,y=O.y})==true)
  return 'look'
end
function steps.look(q,tick)
  if not knows(q) then return end
  q.m.seen=tick
  assert(order('calm')==true and not knows(q) and storage.fed_director.credits==0,'the base remembers')
  assert(order('attack',{x=O.x+200,y=O.y+200})==false,'a strike at nothing')
  assert(order('hunt','Anna')==false,'a hunt for nobody')
  assert(order('credits',1000)==true)
  -- He stands beside the lab.
  local body=build('character',at(6,0))
  q.people={{index=1,name='Anna',character=body}}
  q.body=body
  assert(order('hunt','Anna')==true and knows(q),'the base does not know where to strike')
  assert(targets.candidates(engagements.state(),bases.of(engagements.state(),q.nest).id,game.tick,20)[1].card.id==q.lab.unit_number)
  assert(order('pause',1)==true and order('attack',{x=O.x,y=O.y})==false and order('resume')==true and order('resume')==false)
  return 'strike'
end
function steps.strike(q)
  return q.m.lab and q.m.hunted and 'done' or nil
end

script.on_event(defines.events.on_tick,(function(native)
  return function(event)
    if native then native(event) end
    if not script.test_arg or not game.get_player(1) or event.tick<60 then return end
    local q=storage.qa_orders
    if not q then
      prepare()
      q={start=event.tick,step='wait',m={}}
      storage.qa_orders=q
      setup(q)
    end
    if q.step=='done' then return end
    local tick=event.tick-q.start
    watch_guns(q)
    if tick%60==0 then q.step=steps[q.step](q,tick) or q.step end
    if q.step=='done' then
      assert(#q.guns==0,'a turret did not fire')
      log('ADMIN-ORDERS '..helpers.table_to_json(q.m))
      log('ENEMY-DIRECTOR-PASS '..NAME)
      script.finish_test(true)
    end
    assert(tick<LIMIT,'nothing came of the step '..q.step)
  end
end)(script.get_event_handler(defines.events.on_tick)))

script.on_event(defines.events.on_entity_damaged,(function(native)
  return function(event)
    native(event)
    local q,cause=storage.qa_orders,event.cause
    if not (q and q.step=='strike' and cause and cause.valid and cause.type=='unit' and roster.of(cause)) then return end
    if event.entity==q.lab then q.m.lab=q.m.lab or event.tick-q.start end
    if event.entity==q.body then q.m.hunted=q.m.hunted or event.tick-q.start end
  end
end)(script.get_event_handler(defines.events.on_entity_damaged)))
