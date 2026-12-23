-- A nest at 0,0 and its trail scout on open ground, for specs that send the scout along
-- lines of turrets. f.wet(p) and f.blocked(p) put water and obstacles on it: a tree, a
-- rock, a cliff or a building. Every read of the scout lies within its sight, of turrets alone and
-- of machines without walls within the ones it has for them: 40 tiles, or as many as the fixture is given.
local intel=require("field.intelligence")
local trail=require("field.trail")
local deadlines=require("field.deadlines")
local bases=require("field.bases")
local units=require("campaign.brood_units")
local contacts=require("field.contact_map")
local live=dofile("qa/lua/live_object.lua")
local rules=dofile("qa/lua/engine_rules.lua")

return function(guns,buildings)
  units.far_sight={guns=guns or 40,buildings=buildings or 40}
  local f={rules={difficulty="medium",alternate_route=true,experience=false}}
  local observer
  local enemy={index=2,get_friend=function() return false end,get_cease_fire=function() return false end}
  local player={index=1}
  local function point(x,y) return {x=x,y=y or 0} end
  local function dist2(a,b) return (a.x-b.x)^2+(a.y-b.y)^2 end
  local function watched(p,radius,sight)
    assert(not observer or math.sqrt(dist2(p,observer.position))+(radius or 0)<=(sight or 40)+1e-9,"The scout read beyond its vision")
  end
  -- The nest reads the air it stands in itself (contacts.air_source).
  local nest_air=contacts.air_source
  contacts.air_source=function(n)
    local scout=observer
    observer=nil
    local source,value=nest_air(n)
    observer=scout
    return source,value
  end
  local surface={name="nauvis",index=1,is_chunk_generated=function() return true end,count_tiles_filtered=function() return 0 end}
  surface.get_tile=function(x,y)
    local wet=f.wet(point(x,y))
    return {name=wet and 'water' or 'grass-1',collides_with=function(layer) return wet and (layer=='player' or layer=='water_tile') end}
  end
  surface.get_pollution=function(p) watched(p) return f.air(p) end
  surface.entity_prototype_collides=function(_,p) watched(p) return f.blocked(p) or f.wet(point(math.floor(p.x),math.floor(p.y))) end
  -- The walls that a far look counts: in its view, and the 8 tiles around a building in it.
  surface.count_entities_filtered=function(q)
    rules.search(q)
    watched(q.position,q.radius<=8 and 0 or q.radius,units.far_sight.buildings)
    local count=0
    for _,e in ipairs(f.units) do
      if e.valid and (e.type=='wall' or e.type=='gate') and dist2(e.position,q.position)<=q.radius^2 then count=count+1 end
    end
    return math.min(count,q.limit or count)
  end
  surface.find_entities_filtered=function(q)
    rules.search(q)
    local kinds,result,turrets={},{},true
    for _,k in ipairs(type(q.type)=="table" and q.type or {q.type}) do
      kinds[k]=true
      turrets=turrets and k:sub(-6)=='turret'
    end
    -- An area is a quarter of the view (contact_map).
    local sight=turrets and units.far_sight.guns or not (kinds.wall or kinds.radar) and kinds.lab and units.far_sight.buildings
      or q.name and units.far_sight.buildings
    if not q.area then watched(q.position,q.radius,sight or nil) end
    local names={}
    for _,name in ipairs(q.name or {}) do names[name]=true end
    local function within(p)
      local a=q.area
      if a then return p.x>=a[1][1] and p.x<=a[2][1] and p.y>=a[1][2] and p.y<=a[2][2] end
      return dist2(p,q.position)<=q.radius^2
    end
    for _,e in ipairs(f.units) do
      if q.limit and #result>=q.limit then break end
      if e.valid and (kinds[e.type] or names[e.name]) and within(e.position) then result[#result+1]=e end
    end
    return result
  end
  local nest={name="biter-spawner",type="unit-spawner",unit_number=40,surface=surface,valid=true,active=true,
    force=enemy,position=point(0),prototype={vision_distance=36}}
  game={surfaces={nauvis=surface},forces={enemy=enemy,player=player,neutral={}}}
  prototypes=dofile('qa/lua/roles_fixture.lua').install{entity={['small-biter']={collision_mask={layers={player=true}}}},
    item={['firearm-magazine']={type='ammo'}}}
  defines={entity_status={working=1,no_power=2,low_power=3,no_ammo=4,no_fuel=5,no_input_fluid=6,not_plugged_in_electric_network=7},command={attack=1,go_to_location=2}}
  storage={}
  f.point,f.dist2,f.units,f.nest,f.surface=point,dist2,{},nest,surface
  f.air=function(p) return math.max(0,p.x)+0.01*p.y end
  f.wet=function() return false end
  f.blocked=function() return false end
  f.s={nests={{id=40,nest=nest}},index={[40]=1}}
  bases.migrate(f.s)
  f.book=bases.book(f.s,nest)

  local next_id=100
  function f.building(kind,name,x,y,prototype)
    next_id=next_id+1
    local e=live('LuaEntity',{type=kind,name=name,surface=surface,force=player,unit_number=next_id,position=point(x,y),valid=true,
      active=true,destructible=true,health=300,max_health=300,status=1,prototype=prototype or {is_building=true}})
    f.units[#f.units+1]=e
    return e
  end
  -- Turret types with the ranges of their base prototypes.
  local weapons={gun={'ammo-turret','gun-turret',18},laser={'electric-turret','laser-turret',24},
    flame={'fluid-turret','flamethrower-turret',30},rocket={'ammo-turret','rocket-turret',36}}
  function f.turret(kind,x,y)
    local w=weapons[kind]
    return f.building(w[1],w[2],x,y,{is_building=true,attack_parameters={range=w[3]}})
  end
  -- A sighting of a turret of the kind as a base's book holds it.
  function f.sighting(kind,id,x,y,seen)
    local w=weapons[kind]
    return {id=id,name=w[2],type=w[1],position=point(x,y),reach=w[3],seen=seen}
  end
  function f.line(kind,x,from,to,spacing)
    for y=from,to,spacing do f.turret(kind,x,y) end
  end

  -- A scout leaves three tiles east of the nest.
  function f.trip(tick,kind,spec)
    local u={type="unit",name="fed-scout-biter-1",surface=surface,force=enemy,unit_number=60,position=point(3),
      valid=true,active=true,prototype={vision_distance=40,speed=.3},health=15}
    local v={source="intel",kind=kind or "trail",nest=nest,position=point(0),id="trail:40:scent",limit=1}
    for k,value in pairs(spec or {}) do v[k]=value end
    local op={id=1,nest=nest,spec=v,origin=nest.position,started=tick,cost=1,scout=u,group={valid=true,members={u}},
      deadline=deadlines.at(trail.route,deadlines.group_pace(.3),tick)}
    observer=u
    local start=intel.begin(f.s,op,tick)
    observer=nil
    op.destination=start and start.position or v.position
    return op
  end
  function f.step(op,tick,arrived)
    observer=op.scout
    local result=intel.step(f.s,op,op.scout,tick,arrived,f.rules)
    observer=nil
    if result and result.position then op.destination=result.position end
    return result
  end
  -- Walks to the destination and arrives there.
  function f.reach(op,tick)
    op.scout.position=point(op.destination.x,op.destination.y)
    return f.step(op,tick,true)
  end
  -- Walks the trip until it has turned home; returns the places it was sent to and the tick.
  function f.run_out(op,tick,limit)
    local places={}
    while op.field_notes.stage=='out' do
      places[#places+1]=point(op.destination.x,op.destination.y)
      assert(#places<=(limit or 90),"The trip did not turn home")
      tick=tick+1
      f.reach(op,tick)
    end
    return places,tick
  end
  function f.run_home(op,tick)
    for i=1,60 do
      local result=f.reach(op,tick+i)
      if result and result.outcome then return result,tick+i end
    end
    error("The scout did not get home")
  end
  return f
end
