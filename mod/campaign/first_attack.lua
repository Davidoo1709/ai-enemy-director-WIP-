-- When the Director sends its first attack of its own on a new map: not before somebody could answer it.
--
-- * It waits until a force that the enemy fights can make a turret that shoots, or a unit has
--   told its base of one, or an hour has gone by since scouts began to roam (rules.armed_by): nobody
--   keeps the attacks away for good by building no turret. Once that is so it stays so.
-- * The setting fed-first-attack names a minute of the map before which none leaves either.
-- * Until then no clutch is bought and none leaves alone, as in a pause of the budget. The groups of
--   the game itself come and go as ever, and so do scouts, colonies and the defence of nests.
-- * Only a map that is new to the mod waits (state.unarmed): a save from before 0.40 goes on as it was.
local weapons=require('compat.weapons')
local defences=require('compat.defences')
local first_attack={}

-- Whether an entity of the name is a turret that shoots: one that heals or collects loot is none.
local function shoots(name)
  local proto=prototypes.entity[name]
  return proto~=nil and weapons.profile(proto,name,proto.type).offensive and not defences.fireless(name)
end

local recipes
-- The names of the recipes that make such a turret. One that takes other things apart, as those of the
-- recycler, is hidden or unlocks nothing it gives, and may be on from the start. Prototypes never change
-- while a map runs, so they are read once.
local function turret_recipes()
  if recipes then return recipes end
  local kinds={}
  for i,kind in ipairs(weapons.turrets) do kinds[i]={filter='type',type=kind} end
  recipes={}
  for name,recipe in pairs(prototypes.get_recipe_filtered{
      {filter='has-product-item',elem_filters={{filter='place-result',elem_filters=kinds}}}}) do
    local makes=not recipe.hidden and recipe.unlock_results~=false
    for _,product in ipairs(makes and recipe.products or {}) do
      local item=product.type=='item' and prototypes.item[product.name]
      if item and item.place_result and shoots(item.place_result.name) then
        recipes[#recipes+1]=name
        break
      end
    end
  end
  return recipes
end

-- One of the forces the enemy fights can make one: those of the players, or on a map without any
-- player the force player.
local function made()
  local enemy=game.forces.enemy
  local forces={}
  for _,player in pairs(game.players) do forces[player.force.index]=player.force end
  if not next(forces) then forces[game.forces.player.index]=game.forces.player end
  for _,force in pairs(forces) do
    if force~=enemy and force~=game.forces.neutral and not enemy.get_friend(force) and not enemy.get_cease_fire(force) then
      for _,name in ipairs(turret_recipes()) do
        local recipe=force.recipes[name]
        if recipe and recipe.enabled then return true end
      end
    end
  end
  return false
end

-- A base has heard of one.
local function seen(s)
  for _,base in pairs(s and s.bases or {}) do
    for _,d in ipairs(base.book.defenses or {}) do
      if shoots(d.name) then return true end
    end
  end
  return false
end

-- The map is new to the mod.
function first_attack.begin(state) state.unarmed=true end

-- Every 60 ticks, until the wait is over.
function first_attack.update(state,s,tick,rules)
  if state.unarmed and (tick>=rules.armed_by or made() or seen(s)) then state.unarmed=nil end
end

return first_attack
