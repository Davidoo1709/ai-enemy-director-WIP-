-- What only the engine knows of the awkward traits of other mods (data.lua), against what the mod makes of
-- them (compat/defences, campaign/turret_priors).
--
--   turrets  each turret beside a unit that stands: what it is taken for, what it does to the unit against
--            what the estimate expects, and from how far; and a fence, a healing wall and a
--            turret of a force without players
--   rocket   one explosive rocket at a unit that walks off: in how many events it hits, how far away, and that
--            nobody learns a longer reach from it
--
-- Every variant logs its measured values as AWKWARD <variant> <json> and passes only when every
-- expectation held.
local NAME='awkward'
local contacts=require('field.contact_map')
local intel=require('field.intelligence')
local engagements=require('field.engagements')
local defences=require('compat.defences')
local weapons=require('compat.weapons')
local fire=require('campaign.turret_fire')

local function at(o,x,y) return {x=o.x+x,y=o.y+y} end
local function round(v) return math.floor(v*1000+0.5)/1000 end
local function expect(q,condition,message)
  if not condition then q.failures[#q.failures+1]=message end
  return condition
end

local variants={}

local function finish(q)
  q.done=true
  q.m.failures=q.failures
  log('AWKWARD '..q.variant..' '..helpers.table_to_json(q.m))
  if #q.failures>0 then error(NAME..' '..q.variant..': '..table.concat(q.failures,'; ')) end
  log('ENEMY-DIRECTOR-PASS '..NAME)
  script.finish_test(true)
end

-- Grass without anything on it.
local function clear(s,o,x1,y1,x2,y2)
  for x=o.x+x1,o.x+x2+32,32 do
    for y=o.y+y1,o.y+y2+32,32 do s.request_to_generate_chunks({x,y},1) end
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
end
local function build(s,name,p,force)
  return (assert(s.create_entity{name=name,position=p,force=force or 'player'},'could not place '..name))
end

-- rocket --------------------------------------------------------------------

-- The rocket follows its target far beyond the 36 tiles it was fired from (compat/defences, stray damage).
local rocket={limit=1200}
variants.rocket=rocket
function rocket.setup(q)
  local s=game.surfaces.nauvis
  game.map_settings.enemy_expansion.enabled=false
  for _,e in ipairs(s.find_entities_filtered{force='enemy'}) do e.destroy() end
  local o={x=1000,y=0}
  clear(s,o,-16,-16,240,16)
  q.turret=s.create_entity{name='qa-rocket-launcher',position=o,force='player',direction=defines.direction.east}
  q.turret.insert{name='explosive-rocket',count=1}
  q.walker=build(s,'qa-walker',at(o,22,0),'enemy')
  q.walker.commandable.set_command{type=defines.command.go_to_location,destination=at(o,230,0),distraction=defines.distraction.none}
  q.notes,q.m.hits={},{}
end

function rocket.damaged(q,event)
  if event.entity~=q.walker then return end
  local p,o=q.walker.position,q.turret.position
  q.m.hits[#q.m.hits+1]={after=event.tick-q.start,cause=event.cause and event.cause.name or 'none',type=event.damage_type.name,
    damage=round(event.final_damage_amount),off=round(math.sqrt((p.x-o.x)^2+(p.y-o.y)^2))}
  if event.cause==q.turret then defences.hit(q.notes,nil,event) end
end

function rocket.update(q,tick)
  if tick<q.start+900 then return end
  local first=q.m.hits[1]
  if expect(q,first,'the rocket hit nothing') then
    expect(q,first.off>36,'the rocket hit within its range, at '..first.off..' tiles: the scene shows nothing')
    for _,hit in ipairs(q.m.hits) do expect(q,hit.cause=='qa-rocket-launcher','the cause of a hit is '..hit.cause) end
  end
  expect(q,not (q.notes.far or q.notes.reaches),'a rocket that followed a unit taught a longer reach')
  finish(q)
end

-- turrets -------------------------------------------------------------------

local turrets={limit=2400}
variants.turrets=turrets
local WINDOW=1200
-- Each turret, how far before it the unit stands, what it loads, and what the mod takes it for: the kind (nil: it
-- fires), the reach, and the part of the damage expected that arrives at least (nil: none may).
local ROWS={
  {'qa-trail-turret',14,'qa-trail-magazine',nil,42,.9},
  -- The pellets spread: some go past a single unit, but more than one of twelve arrives.
  {'qa-shotgun-turret',6,'shotgun-shell',nil,17,.25},
  {'qa-better-gun',14,'firearm-magazine',nil,19,.9},
  {'qa-medic-turret',14,'qa-repair-capsule','support',0},
  {'qa-collector',14,nil,'none',0},
  {'qa-flak',14,nil,'none',0},
  {'qa-laser-artillery',100,nil,nil,224,.9},
  {'qa-rocket-turret',50,nil,nil,80,.9},
  {'qa-rocket-turret',20,nil,nil,80,0},
  {'qa-script-turret',14,nil,'unread',24},
  -- Loaded with shells that carry farther, from beyond its 28 tiles.
  {'qa-cannon',33,'qa-long-shell',nil,28,.9}}

function turrets.setup(q)
  local s=game.surfaces.nauvis
  s.peaceful_mode=false
  game.map_settings.enemy_expansion.enabled=false
  for _,e in ipairs(s.find_entities_filtered{force='enemy'}) do e.destroy() end
  q.rows,q.m.turrets={},{}
  for i,row in ipairs(ROWS) do
    -- 300 tiles apart, so that the laser artillery reaches its own unit alone.
    local o={x=1000,y=(i-6)*300}
    clear(s,o,-16,-16,row[2]+16,16)
    local turret=s.create_entity{name=row[1],position=o,force='player',direction=defines.direction.east}
    if row[3] then turret.insert{name=row[3],count=200}
    else
      build(s,'substation',at(o,-6,0))
      local source=build(s,'electric-energy-interface',at(o,-6,4))
      source.electric_buffer_size,source.power_production,source.energy=1e12,1e10,1e12
    end
    local dummy=build(s,'qa-dummy',at(o,row[2],0),'enemy')
    dummy.commandable.set_command{type=defines.command.stop,ticks_to_wait=turrets.limit,distraction=defines.distraction.none}
    dummy.health=dummy.max_health/2
    local profile=weapons.of(turret)
    local label=row[1]..'@'..row[2]
    local known=fire.of({},row[1],turret.prototype,game.tick)
    local reach=defences.reach(profile,row[1])
    q.rows[dummy.unit_number]={label=label,row=row,turret=turret,dummy=dummy,total=0,expected=known.per_second,notes={}}
    q.m.turrets[label]={kind=defences.kind(row[1]) or 'fires',key=defences.key(row[1],turret.prototype),reach=reach,expected=round(known.per_second),
      known=known.known}
    expect(q,defences.kind(row[1])==row[4],label..' is taken for '..tostring(defences.kind(row[1])))
    expect(q,math.abs(reach-row[5])<0.01,label..' reaches '..reach)
    expect(q,defences.key(row[1],turret.prototype)==row[1],label..' is filed as '..defences.key(row[1],turret.prototype))
  end

  -- A fence is a wall to the units: the dying beam is a wall that fell, and is no building to strike at.
  local o={x=1400,y=-3000}
  clear(s,o,-40,-40,40,40)
  local beams={}
  for y=-6,6 do beams[#beams+1]=build(s,'qa-fence',at(o,10,y+.5)) end
  q.scout=build(s,'small-biter',at(o,0,0),'enemy')
  q.scout.commandable.set_command{type=defines.command.stop,ticks_to_wait=turrets.limit,distraction=defines.distraction.none}
  q.beam=beams[7]
  local fence=q.beam.prototype
  q.m.fence={names=defences.fences(),is_building=fence.is_building,type=fence.type,
    collides=not s.can_place_entity{name='small-biter',position=q.beam.position,force='enemy'}}
  expect(q,#q.m.fence.names==1 and q.m.fence.names[1]=='qa-fence','the fences are '..serpent.line(q.m.fence.names))
  expect(q,contacts.player_defense(q.beam) and q.m.fence.collides,'a beam is no defense, or lets units through')
  local panel=build(s,'solar-panel',at(o,14,0))
  local _,cards=intel.wave_scan({cards={},defenses={}},q.scout,game.tick,o)
  expect(q,#cards==1 and cards[1].id==panel.unit_number,'a unit sees '..#cards..' buildings behind the fence')
  -- The healing wall gets back what it lost, and the prototype says so.
  q.wall=build(s,'qa-mending-wall',at(o,-20,0))
  q.wall.health=500
  expect(q,q.wall.prototype.healing_per_tick==1,'healing_per_tick is '..tostring(q.wall.prototype.healing_per_tick))
  -- A turret in a force without players is not seen until it hit a unit.
  local inner=game.create_force('qa-inner')
  local hidden=build(s,'gun-turret',at(o,-14,-14),inner)
  local function seen() return #contacts.turrets(q.scout,30,64) end
  q.m.forces={players=#inner.players,before=seen()}
  contacts.fired(engagements.state(),hidden)
  q.m.forces.after=seen()
  expect(q,q.m.forces.before==0 and q.m.forces.after==1,'the scan shows '..q.m.forces.before..' and then '..q.m.forces.after..' turrets of a force without players')
  hidden.destroy()
end

function turrets.damaged(q,event)
  local row=q.rows[event.entity.unit_number]
  if not row then return end
  row.cause=event.cause and event.cause.name or 'none'
  row.first=row.first or event.tick
  if event.tick-row.first<WINDOW then row.total=row.total+event.final_damage_amount end
  if event.cause==row.turret then defences.hit(row.notes,nil,event) end
end

function turrets.died(q,event)
  if event.entity==q.beam then q.fell=true end
end

function turrets.update(q,tick)
  if tick==q.start+60 then
    q.m.wall_healed=q.wall.health-500
    expect(q,q.m.wall_healed>=50,'the wall healed '..q.m.wall_healed..' in 60 ticks')
    q.beam.die('enemy')
    expect(q,q.fell,'the death of a beam raises no event')
  end
  if tick<q.start+1800 then return end
  for _,row in pairs(q.rows) do
    local m,least=q.m.turrets[row.label],row.row[6]
    m.dealt,m.cause=round(row.total*60/WINDOW),row.cause
    m.learned=row.notes.reaches and row.notes.reaches[row.row[1]]
    if not least or least==0 then expect(q,row.total<=0,row.label..' hurts the unit by '..m.dealt)
    else
      expect(q,row.expected>0 and m.dealt>=least*row.expected and m.dealt<=1.15*row.expected,row.label..' deals '..m.dealt..', not '..m.expected)
      expect(q,row.cause==row.row[1],row.label..': the damage comes from '..tostring(row.cause))
    end
  end
  local cannon=q.m.turrets['qa-cannon@33']
  expect(q,cannon.learned==1.25,'the longer reach of the shells was learned as '..tostring(cannon.learned))
  finish(q)
end

-- events --------------------------------------------------------------------

local function current()
  local q=storage.qa_awkward
  if q and not q.done then return q,variants[q.variant] end
end

-- The product's handler goes on and the scenario listens after it.
for name,key in pairs{on_entity_damaged='damaged',on_entity_died='died'} do
  local id=defines.events[name]
  local product,filters=script.get_event_handler(id),script.get_event_filter(id)
  script.on_event(id,function(event)
    product(event)
    local q,row=current()
    if q and row[key] then row[key](q,event) end
  end,filters)
end

-- The mod itself has the handler of every 15 ticks.
script.on_nth_tick(1,function(event)
  local name=script.test_arg
  if not name or event.tick<60 then return end
  local q=storage.qa_awkward
  if not q then
    local row=assert(variants[name],NAME..': unknown variant '..tostring(name))
    q={variant=name,start=event.tick,m={},failures={}}
    storage.qa_awkward=q
    row.setup(q)
    return
  end
  if q.done then return end
  variants[q.variant].update(q,event.tick)
  if not q.done and event.tick-q.start>=variants[q.variant].limit then
    expect(q,false,'timed out')
    finish(q)
  end
end)
