-- Lays a drawn base into the world: its ground, the research and the buildings
-- of its player, and the enemy bases around it.
local area=require('area')
local player=require('player')
local world={}

-- Far from the spawn, where no terrain is made yet when the scene sets its rules.
world.ORIGIN={x=4096,y=4096}
world.CHUNKS=11

local function at(x,y) return {x=world.ORIGIN.x+x,y=world.ORIGIN.y+y} end
world.at=at

-- nature: what the map itself grows around the base, trees as a rule.
function world.terrain(s,nature,chunks)
  local gen=s.map_gen_settings
  for name in pairs(gen.autoplace_controls) do
    -- The ores stay in the rules of the map: the mod reads there what the player can build.
    local size=prototypes.autoplace_control[name].category=='resource' and 1 or 0
    if name~='trees' and name~='water' then gen.autoplace_controls[name]={frequency=1,size=size,richness=1} end
  end
  gen.autoplace_controls.water={frequency=1,size=nature.water}
  if nature.cliffs then gen.autoplace_controls.nauvis_cliff={frequency=1,size=nature.cliffs,richness=1}
  else gen.cliff_settings.richness=0 end
  s.map_gen_settings=gen
  -- The enemies of the spawn's own terrain, far away, take no part.
  for _,e in ipairs(s.find_entities_filtered{force='enemy'}) do e.destroy() end
  s.request_to_generate_chunks(world.ORIGIN,chunks or world.CHUNKS)
  s.force_generate_chunk_requests()
  -- The only ore near the factory is what its plan lays under the drills.
  for _,e in ipairs(s.find_entities_filtered{type='resource'}) do e.destroy() end
end

-- Dry ground without trees and rocks, as under any factory.
local function level(s,x,y,rx,ry,wanted)
  local box={at(x-rx,y-ry),at(x+rx,y+ry)}
  local tiles={}
  for _,tile in ipairs(s.find_tiles_filtered{area=box,collision_mask='water_tile'}) do
    if not wanted or wanted(tile.position) then tiles[#tiles+1]={name='grass-1',position=tile.position} end
  end
  s.set_tiles(tiles)
  for _,e in ipairs(s.find_entities_filtered{area=box,type={'tree','simple-entity','cliff','fish'}}) do
    if not wanted or wanted(e.position) then e.destroy() end
  end
end

-- packs: the science whose technologies are all known; known: single ones beyond
-- it; next: what the labs work at instead, technologies that change no battle.
function world.research(force,wanted)
  local packs,open={},{}
  for _,name in ipairs(wanted.next or {}) do open[name]=true end
  for _,name in ipairs(wanted.packs) do packs[name]=true end
  local names={}
  for name,technology in pairs(force.technologies) do
    local fits=technology.enabled and not open[name]
    for _,pack in ipairs(technology.research_unit_ingredients) do fits=fits and packs[pack.name] end
    if fits then names[#names+1]=name end
  end
  for _,name in ipairs(wanted.known) do names[#names+1]=name end
  for _,name in ipairs(names) do force.technologies[name].researched=true end
  -- Before there are robots the game keeps no ghosts, but a player remembers what
  -- stood where: they are his notes for the next visit (player.visit).
  force.create_ghost_on_entity_death=true
end

-- The labs never run out of work: what they have finished they begin again.
function world.study(force,wanted)
  if not wanted.next or #force.research_queue>0 then return end
  for _,name in ipairs(wanted.next) do force.technologies[name].researched=false end
  force.research_queue=wanted.next
end

local MARGIN=8
local function ground(s,drawn)
  for _,place in ipairs(drawn.places) do
    local rx,ry=area.reach(place)
    -- Around an outline the wild ground comes as close to every wall as it does to a straight one.
    level(s,place.x,place.y,rx+MARGIN,ry+MARGIN,place.outline and function(p)
      return area.depth(place,p.x-world.ORIGIN.x-place.x,p.y-world.ORIGIN.y-place.y)>-MARGIN
    end)
  end
  local tiles={}
  for i,tile in ipairs(drawn.water) do tiles[i]={name=tile.name,position=at(tile.x,tile.y)} end
  s.set_tiles(tiles)
  for _,row in ipairs(drawn.cliffs) do
    assert(s.create_entity{name='cliff',position=at(row.x,row.y),cliff_orientation=row.orientation},'no room for a cliff')
  end
  for _,row in ipairs(drawn.ore) do
    -- By itself new ore takes the cliffs beside it away.
    s.create_entity{name=row.name,position=at(row.x,row.y),amount=row.amount,enable_cliff_removal=false}
  end
end

local function drill_ore(s,name,p)
  for dx=-2,2 do
    for dy=-2,2 do
      local tile={x=p.x+dx,y=p.y+dy}
      if not s.find_entity(name,tile) then s.create_entity{name=name,position=tile,amount=100000} end
    end
  end
end

-- A train on its rails, with coal, that goes to and fro between its stops.
local STAY=600
local function run_train(s,train)
  local first
  for _,row in ipairs(train.stock) do
    local e=assert(s.create_entity{name=row.name,position=at(row.x,row.y),direction=defines.direction[row.direction],force=game.forces.player,
      -- The first one would move up to its stop, away from the others.
      snap_to_train_stop=false},'no rails for a '..row.name)
    if e.type=='locomotive' then e.insert{name='coal',count=150} end
    first=first or e
  end
  local records={}
  for i,station in ipairs(train.stops) do
    records[i]={station=station,wait_conditions={{type='time',compare_type='or',ticks=STAY}}}
  end
  first.train.schedule={current=1,records=records}
  first.train.manual_mode=false
end

-- A new pole takes a wire to its neighbours by itself, but not to one that has
-- five already: where two networks are left within reach the player joins them.
local function join_networks(s,poles)
  local copper=defines.wire_connector_id.pole_copper
  for _,pole in ipairs(poles) do
    for _,other in ipairs(s.find_entities_filtered{type='electric-pole',position=pole.position,radius=pole.prototype.get_max_wire_distance()}) do
      if other.electric_network_id~=pole.electric_network_id then
        pole.get_wire_connector(copper,true).connect_to(other.get_wire_connector(copper,true))
      end
    end
  end
end

-- roles, stocks, chests and line of q tell the scripted player what is his to do.
function world.factory(q,s,drawn)
  local force=game.forces.player
  ground(s,drawn)
  local poles={}
  for _,row in ipairs(drawn.buildings) do
    local p=at(row.x,row.y)
    if row.line then level(s,row.x,row.y,2,2) end
    if row.ore and row.name=='electric-mining-drill' then drill_ore(s,row.ore,p) end
    local e=assert(s.create_entity{name=row.name,position=p,force=force,recipe=row.recipe,type=row.type,mirror=row.mirror,
      direction=row.direction and defines.direction[row.direction]},'the map has no room for '..row.name..' at '..row.x..','..row.y)
    if row.station then e.backer_name=row.station end
    if row.role then
      q.roles[e.position.x..','..e.position.y]={role=row.role,ore=row.ore,item=row.item}
      if row.role=='stock' then q.stocks[#q.stocks+1]=e.position
      else q.chests[#q.chests+1]={name=row.name,at=e.position,role=row.role,ore=row.ore,item=row.item} end
    end
    if row.line then q.line[#q.line+1]={name=row.name,at=e.position} end
    if e.electric_buffer_size then e.energy=e.electric_buffer_size end
    if e.type=='electric-pole' then poles[#poles+1]=e end
    player.equip(s,e,row)
  end
  join_networks(s,poles)
  for _,train in ipairs(drawn.trains) do run_train(s,train) end
  for _,tree in ipairs(drawn.trees) do s.create_entity{name=tree.name,position=at(tree.x,tree.y)} end
end

-- Spawners in a ring, every third one of spitters, and worms in a wider one.
function world.nests(q,s)
  for _,nest in ipairs(q.nests) do
    local function ring(count,first,far,name)
      for i=0,count-1 do
        local angle=math.rad(nest.turn+first+360/count*i)
        local kind=type(name)=='function' and name(i) or name
        local p=s.find_non_colliding_position(kind,at(nest.x+math.cos(angle)*far,nest.y+math.sin(angle)*far),32,1)
        s.create_entity{name=kind,position=assert(p,'no room for a nest'),force='enemy'}
      end
    end
    local far=math.max(11,1.8*nest.spawners)
    ring(nest.spawners,0,far,function(i) return i%3==2 and 'spitter-spawner' or 'biter-spawner' end)
    ring(nest.worms,30,far+8,nest.worm)
  end
end

function world.smoke(s,thick,chunks)
  for i=-chunks,chunks do
    for j=-chunks,chunks do
      local amount=thick*(1-math.sqrt(i*i+j*j)/chunks)
      if amount>0 then s.pollute(at(32*i,32*j),amount) end
    end
  end
end

return world
