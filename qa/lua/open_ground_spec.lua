-- A scout can walk away from a nest only over ground that leads 96 tiles out.
-- Terrain is read from tiles against the scout's own collision layers.
package.path='mod/?.lua;'..package.path
local open_ground=require('field.open_ground')

prototypes=dofile('qa/lua/roles_fixture.lua').install{entity={['fed-scout-biter-1']={collision_mask={layers={player=true,is_object=true}}}}}

-- Water collides with the scout's player layer; ground collides with nothing it has.
local water_tile={name='deepwater',collides_with=function(layer) return layer=='player' or layer=='water_tile' end}
local ground_tile={name='grass-1',collides_with=function(layer) return layer=='ground_tile' end}

local reads
local function counted(tile)
  return {name=tile.name,collides_with=function(layer) reads.layers=reads.layers+1 return tile.collides_with(layer) end}
end

local function world(water,generated)
  local looks=0
  local surface={get_tile=function(x,y)
    looks=looks+1
    return counted(water(x,y) and water_tile or ground_tile)
  end,is_chunk_generated=function(c)
    reads.chunks=reads.chunks+1
    return not generated or generated(c)
  end}
  local nest={surface=surface,position={x=0.5,y=0.5}}
  return nest,function() return looks end
end

local function within(x,y,r) return x*x+y*y<=r*r end

do
  reads={layers=0,chunks=0}
  local nest,looks=world(function() return false end)
  assert(open_ground.leaves(nest),'open ground did not lead the scout away')
  assert(looks()<1000,'the search on open ground did not head straight out: '..looks())
  -- One tile kind with two scout layers, and the chunks along the way, are read once each.
  assert(reads.layers==2 and reads.chunks<=9,'the search read a tile kind or a chunk again: '..reads.layers..' '..reads.chunks)
end
print('PASS open ground leads a scout away within a few hundred tiles')

-- The megabase trail nest: an island reaching 60 tiles out in a lake.
do
  reads={layers=0,chunks=0}
  local nest=world(function(x,y) return not within(x,y,60) end)
  assert(not open_ground.leaves(nest),'an island let a scout walk away')
  local shore=world(function(x,y) return x>-20 and not within(x,y,30) end)
  assert(open_ground.leaves(shore),'a nest on the shore of open land was closed')
end
print('PASS an island closes its nest; a shore with land behind it does not')

-- A one-tile causeway from the island to the mainland opens it.
do
  local function causeway(x,y)
    if within(x,y,60) then return false end
    if y==0 and x<0 then return false end
    return x>-120
  end
  assert(open_ground.leaves((world(causeway))),'a causeway did not open the island')
  local dead_end=function(x,y) return not within(x,y,60) and not (y==0 and x>0 and x<90) end
  assert(not open_ground.leaves((world(dead_end))),'a spit of land short of 96 tiles opened the island')
end
print('PASS a causeway opens an island; a spit that ends short does not')

-- Ground in chunks the map has not generated is no ground.
do
  local nest=world(function() return false end,function(c) return within(c.x*32,c.y*32,32) end)
  assert(not open_ground.leaves(nest),'ungenerated chunks counted as ground')
end
print('PASS ungenerated chunks close the ground')

-- The search is exact: ground closed anywhere within 96 tiles closes the
-- nest, and the search never stands outside that disc.
do
  local nest,looks=world(function(x,y) return not within(x,y,90) end)
  assert(not open_ground.leaves(nest),'a closed region of 90 tiles opened the nest')
  assert(looks()<=4*math.pi*91*91,'the search looked outside its disc: '..looks())
end
print('PASS ground closed within 96 tiles closes the nest')

-- Nests of one run share the islands it read whole, and each keeps the verdict its own search
-- gives: from the end of a strip of ground a scout walks away, from its middle it does not.
do
  local strip=function(x,y) return y==0 and math.abs(x-75)<=75 end
  local nest,looks=world(function(x,y) return not strip(x,y) end)
  local function stand(on,x,y) return {surface=on.surface,position={x=x+0.5,y=y+0.5}} end
  local function verdicts(order)
    local known,found={},{}
    for _,x in ipairs(order) do found[x]=open_ground.leaves(stand(nest,x,0),known) end
    return found
  end
  local before=looks()
  local forward=verdicts{75,70,54,0,150}
  -- The strip is read whole once in the run, its ground and the water beside it, not once per nest.
  assert(looks()-before<=3*151+3,'the nests of one strip read its tiles again: '..(looks()-before))
  local backward=verdicts{150,0,54,70,75}
  for _,x in ipairs{0,54,70,75,150} do
    assert(forward[x]==backward[x] and forward[x]==open_ground.leaves(stand(nest,x,0)),
      'the verdict of the nest at '..x..' is not that of its own search')
  end
  assert(forward[75]==false and forward[70]==false and forward[0]==true and forward[150]==true,
    'the middle of the strip walked away, or an end did not')
  assert(forward[54]==true,'a tile 96 tiles away did not lead out')

  -- The same place on another surface is another island, and a tile beside the island is not on it.
  local other=world(function() return false end)
  local known={}
  assert(not open_ground.leaves(stand(nest,75,0),known) and #known==1)
  assert(open_ground.leaves(stand(other,75,0),known),'an island answered for the same place on another surface')
  local islets=world(function(x,y) return not (within(x,y,60) or within(x-70,y,3)) end)
  known={}
  assert(not open_ground.leaves(stand(islets,0,0),known) and #known==1)
  assert(not open_ground.leaves(stand(islets,70,0),known),'a nest beside the island was answered from its tiles')

  -- An island whose first tile is water joins two lands that its nests reach one by one.
  local bridge=world(function(x,y) return not (y==0 and x~=0 and math.abs(x)<=90) end)
  known={}
  assert(not open_ground.leaves(stand(bridge,0,0),known) and #known==0,'an island of a water start tile was kept')
  assert(not open_ground.leaves(stand(bridge,-10,0),known),'the west land was joined to the east land')
end
print('PASS nests of one run share the islands they read and keep their own verdicts')
