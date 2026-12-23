-- What a building of the player is: its class, and its worth in solid raw resources.
local worth={}

local CLASS={['ammo-turret']='turrets',['electric-turret']='turrets',['fluid-turret']='turrets',['artillery-turret']='turrets',
  wall='walls',gate='walls',
  ['assembling-machine']='production',furnace='production',['mining-drill']='production',lab='production',
  ['rocket-silo']='production',
  boiler='power',generator='power',['solar-panel']='power',accumulator='power',['electric-pole']='power',
  ['offshore-pump']='power',reactor='power'}

function worth.class(e) return CLASS[e.type] or 'other' end

-- The works of a place are what its turrets and walls stand for.
function worth.works(e)
  local class=worth.class(e)
  return class~='turrets' and class~='walls'
end

-- Solid raw resources (ore, coal, stone, wood) in one item, by the recipes of
-- the running engine. An item without a recipe of its own name is raw itself.
-- Fluids count nothing.
local costs={}
function worth.raw(name)
  if costs[name] then return costs[name] end
  local recipe=prototypes.recipe[name]
  if not recipe then
    costs[name]=1
    return 1
  end
  local sum,made=0,0
  for _,part in ipairs(recipe.ingredients) do
    if part.type=='item' then sum=sum+part.amount*worth.raw(part.name) end
  end
  for _,product in ipairs(recipe.products) do
    if product.name==name then made=made+(product.amount or (product.amount_min+product.amount_max)/2) end
  end
  costs[name]=sum/made
  return costs[name]
end

function worth.of(e)
  local items=e.prototype.items_to_place_this
  return items and items[1] and worth.raw(items[1].name)*items[1].count or 0
end

return worth
