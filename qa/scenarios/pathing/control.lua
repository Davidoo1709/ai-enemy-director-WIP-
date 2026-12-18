-- Enemy units walk round scenery, a wall dropped before them and the end of a wall line,
-- when the Director lends the map its path penalty (setting fed-native-pathing, difficulty
-- Hard), and chew through them when it does not. The Director commands nothing here: the
-- engine's pathfinder alone moves the units, three tests side by side on a cleared map.
--
--   rows   the units of a wall that was dropped before a chased target, 21 wide
--   line   a group sent to a point behind a wall line that ends 160 tiles from its way
--   ring   a target inside a closed wall ring, which no price may let them round
--
-- Phase "on": the penalty of Hard stands in the map, no wall is touched, the units walk
-- round and the ring is still attacked. Phase "off": the vanilla penalty stands and both
-- walls are damaged.
local NAME='pathing'
local function round(v) return math.floor(v*100+0.5)/100 end

-- Hard price by engine series (campaign.native_economy).
local PRICE={['2.0']=300,['2.1']=100}
local VANILLA=10

local function origin(row) return {x=4000,y=4000+row*1000} end
local function at(row,x,y) local o=origin(row) return {x=o.x+x,y=o.y+y} end

local function prepare()
  local s=game.surfaces.nauvis
  for row=0,2 do
    local o=origin(row)
    for x=o.x-160,o.x+320,32 do
      for y=o.y-352,o.y+352,32 do s.request_to_generate_chunks({x,y},0) end
    end
  end
  s.force_generate_chunk_requests()
  for _,e in ipairs(s.find_entities_filtered{force='enemy'}) do
    if e.valid then e.destroy() end
  end
  for row=0,2 do
    local o=origin(row)
    for _,e in ipairs(s.find_entities_filtered{area={{o.x-192,o.y-384},{o.x+352,o.y+384}}}) do
      if e.valid and e.type~='character' then e.destroy() end
    end
    local tiles={}
    for x=o.x-192,o.x+351 do
      for y=o.y-384,o.y+383 do tiles[#tiles+1]={name='grass-1',position={x,y}} end
    end
    s.set_tiles(tiles)
  end
  s.clear_pollution()
  s.peaceful_mode=false
  game.forces.enemy.set_evolution_factor(0,s)
  return s
end

local function biters(s,row,count)
  local list={}
  for i=1,count do
    local p=s.find_non_colliding_position('small-biter',at(row,0,(i-1)*1.5-(count-1)*0.75),8,0.5)
    list[i]=s.create_entity{name='small-biter',position=p,force='enemy'}
  end
  return list
end

local function health_of(list)
  local total,standing=0,0
  for _,e in ipairs(list) do
    if e.valid then total,standing=total+e.health,standing+1 end
  end
  return total,standing
end

local function watch_walls(q)
  local now=health_of(q.walls)
  if now<q.wall_health and not q.m.wall_hit then q.m.wall_hit=game.tick-q.start end
  q.m.wall_damage=round(q.wall_health-now)
end

local function hit_target(q)
  if not q.target.valid then
    q.m.target_dead=q.m.target_dead or game.tick-q.start
    return true
  end
  if q.target.health<q.target_health and not q.m.target_hit then q.m.target_hit=game.tick-q.start end
end

local function chase(s,q,row,x)
  q.target=s.create_entity{name='character',position=at(row,x,0),force='player'}
  q.target_health=q.target.health
  q.units=biters(s,row,5)
  for _,u in ipairs(q.units) do
    u.commandable.set_command{type=defines.command.attack,target=q.target,distraction=defines.distraction.none}
  end
end

local tests={}

-- A wall of 21 stones is placed 4 tiles before the target once the nearest unit is 10 tiles away.
tests.rows={row=1,limit=2400,setup=function(q,s)
  q.s=s
  chase(s,q,1,40)
end,update=function(q)
  if not q.walls then
    for _,u in ipairs(q.units) do
      if u.valid and u.position.x>origin(1).x+30 then
        q.walls={}
        for y=-10,10 do q.walls[#q.walls+1]=q.s.create_entity{name='stone-wall',position=at(1,36,y),force='player'} end
        q.wall_health=health_of(q.walls)
        break
      end
    end
  else
    watch_walls(q)
  end
  return hit_target(q)
end}

-- A wall along x=100 from 300 tiles north to 160 tiles south of the group's straight way.
tests.line={row=0,limit=4500,setup=function(q,s)
  q.walls={}
  for y=-300,160 do q.walls[#q.walls+1]=s.create_entity{name='stone-wall',position=at(0,100,y),force='player'} end
  q.wall_health=health_of(q.walls)
  q.goal=s.create_entity{name='wooden-chest',position=at(0,140,0),force='player'}
  q.units=biters(s,0,20)
  local g=s.create_unit_group{position=at(0,0,0),force='enemy'}
  for _,u in ipairs(q.units) do g.add_member(u) end
  g.set_command{type=defines.command.go_to_location,destination=at(0,140,0),radius=4,distraction=defines.distraction.none}
  g.start_moving()
end,update=function(q)
  watch_walls(q)
  for _,u in ipairs(q.units) do
    if u.valid and u.position.x>origin(0).x+101 then q.m.crossed=q.m.crossed or game.tick-q.start end
  end
  -- 600 ticks after the first unit stood behind the line the picture is complete.
  return q.m.crossed~=nil and game.tick-q.start-q.m.crossed>600
end}

-- The target stands in a ring of walls with a radius of 6.
tests.ring={row=2,limit=3000,setup=function(q,s)
  q.walls={}
  for x=34,46 do
    for y=-6,6 do
      if x==34 or x==46 or y==-6 or y==6 then
        q.walls[#q.walls+1]=s.create_entity{name='stone-wall',position=at(2,x,y),force='player'}
      end
    end
  end
  q.wall_health=health_of(q.walls)
  chase(s,q,2,40)
end,update=function(q)
  watch_walls(q)
  return q.m.wall_hit~=nil
end}

local order={'rows','line','ring'}

local function judge(on,m)
  local rows,line,ring=m.rows,m.line,m.ring
  assert(ring.wall_hit,NAME..': the closed ring was never attacked '..helpers.table_to_json(ring))
  if on then
    assert(rows.wall_damage==0,NAME..': the dropped wall was damaged '..helpers.table_to_json(rows))
    assert(rows.target_hit,NAME..': the units never reached the target behind the dropped wall '..helpers.table_to_json(rows))
    assert(line.wall_damage==0,NAME..': the wall line was damaged '..helpers.table_to_json(line))
    assert(line.crossed,NAME..': the group never passed the line '..helpers.table_to_json(line))
  else
    assert(rows.wall_damage>0,NAME..': the dropped wall was not attacked '..helpers.table_to_json(rows))
    assert(line.wall_damage>0,NAME..': the wall line was not attacked '..helpers.table_to_json(line))
  end
end

script.on_nth_tick(1,function(event)
  local phase=script.test_arg
  if not phase or event.tick<60 then return end
  local q=storage.qa_pathing
  if not q then
    local series=script.active_mods.base:match('^2%.0%.') and '2.0' or '2.1'
    local price=game.map_settings.path_finder.general_entity_collision_penalty
    local expected=phase=='on' and PRICE[series] or VANILLA
    assert(price==expected,NAME..': the map holds a path penalty of '..price..', not '..expected)
    q={start=event.tick,m={}}
    storage.qa_pathing=q
    local s=prepare()
    for _,name in ipairs(order) do
      local test=tests[name]
      q[name]={m={},start=event.tick}
      test.setup(q[name],s)
    end
    return
  end
  if q.done then return end
  local pending=false
  for _,name in ipairs(order) do
    local t,test=q[name],tests[name]
    if not t.finished then
      if test.update(t) or event.tick-t.start>=test.limit then
        t.finished=true
        t.m.timed_out=(event.tick-t.start>=test.limit) or nil
        t.m.ticks=event.tick-t.start
        log('PATHING '..phase..' '..name..' '..helpers.table_to_json(t.m))
      else
        pending=true
      end
    end
  end
  if pending then return end
  q.done=true
  judge(phase=='on',{rows=q.rows.m,line=q.line.m,ring=q.ring.m})
  log('ENEMY-DIRECTOR-PASS '..NAME)
  script.finish_test(true)
end)
