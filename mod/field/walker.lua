-- What bars the way of a unit: whatever shares a collision layer with it. Water does not as such: the
-- units wade through the game's shallow water, and a mod may cover coasts with it.
--
-- What one unit does where it stands asks the layers of that unit: its way into a line, the place
-- it hatches on, the water it sees. A plan is made for a whole wave, of any species and before anybody
-- goes, so it asks for the smallest recruit. The species of the game share its layers.
local walker={smallest='small-biter'}

function walker.layers(name) return prototypes.entity[name or walker.smallest].collision_mask.layers end

-- Whether what lies on the layers stands in the unit's way.
function walker.meets(layers,name)
  for layer in pairs(walker.layers(name)) do
    if layers[layer] then return true end
  end
  return false
end

-- Whether the unit cannot walk on the tile. The layers of a kind of tile are read once: prototypes never
-- change while a map runs.
local kinds={}
function walker.barred(tile,name)
  name=name or walker.smallest
  local known=kinds[name] or {}
  kinds[name]=known
  local kind=tile.name
  local barred=known[kind]
  if barred==nil then
    barred=false
    for layer in pairs(walker.layers(name)) do barred=barred or tile.collides_with(layer) end
    known[kind]=barred
  end
  return barred
end

return walker
