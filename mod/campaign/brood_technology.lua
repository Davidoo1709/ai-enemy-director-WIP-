-- What the hostile human forces can defend with: the types of damage their turrets can deal.
-- A global swarm shares the least advanced force's limits.
-- This is only a fairness check. No private research or map data is sent to a model.
local supply=require("campaign.brood_supply")
local tech={}
local graph

-- The game is another one: nothing holds any more.
function tech.invalidate()
  graph=nil
  storage.fed_counter_supply=nil
end

-- A force learned something or lost it. One that has two types of defence has its answers whatever it learns.
function tech.researched()
  local forces=storage.fed_counter_supply and storage.fed_counter_supply.forces or {}
  for index,row in pairs(forces) do
    if not row.complete then forces[index]=nil end
  end
end

-- How long the result of a force without two types of defence holds. Working it out is one step that grows with the
-- recipes: 2 ms with the 650 rules of the base game, 50 to 90 ms with the 8,100 of a mod with 5,000 recipes. So it comes
-- the more rarely the more there are. Only what was researched meanwhile waits for it: a defence that is gone is noticed
-- at once.
local function lifetime() return math.max(300,math.floor(#graph.rules/3)) end

-- The types of damage that the turrets a force can build deal, as a set. Two of them are all that is ever asked for, so
-- such a result holds for as long as the way to it does.
local function defences(force)
  local surface=game.surfaces.nauvis
  graph=graph or prototypes.mod_data["fed-nauvis-counter-supply"].data
  local cache=storage.fed_counter_supply
  if not cache or cache.schema~=5 then
    cache={schema=5,forces={}}
    storage.fed_counter_supply=cache
  end
  local old=cache.forces[force.index]
  if old and (old.complete or game.tick<old.expires) and (old.checked==game.tick or supply.valid(graph,old.proof,force,surface)) then
    old.checked=game.tick
    return old.result
  end
  local known=supply.known(graph,force,surface)
  local result,targets={},{}
  for kind in pairs(graph.defences) do
    if known["defence:"..kind] then result[kind],targets[kind]=true,"defence:"..kind end
  end
  cache.forces[force.index]={result=result,complete=table_size(result)>1,proof=supply.proof(graph,known,targets),checked=game.tick,
    expires=game.tick+lifetime()}
  return result
end

local function another(types,kind)
  for other in pairs(types) do
    if other~=kind then return true end
  end
  return false
end

-- Whether every hostile force can build a turret that deals another type of damage than the given one.
function tech.has_answer(kind)
  local enemy,checked,forces=game.forces.enemy,{},{}
  local function consider(force)
    if force==enemy or force==game.forces.neutral or checked[force.index]
      or enemy.get_friend(force) or enemy.get_cease_fire(force) then return end
    checked[force.index]=true
    forces[#forces+1]=force
  end
  local has_players=false
  for _,player in pairs(game.players) do
    has_players=true
    consider(player.force)
  end
  if not has_players then consider(game.forces.player) end
  for _,force in ipairs(forces) do
    if not another(defences(force),kind) then return false end
  end
  return forces[1]~=nil
end

return tech
