local woods = require('field.woods')
local native = {}
local factors = {easy=1.25, medium=1, hard=0.80, nightmare=0.60}

-- Data stage. Only these Wube prototypes opt into a different birth interval.
function native.hatching(spawners, preset)
  local factor = factors[preset]
  if not factor or factor == 1 then return end
  for _, name in ipairs{'biter-spawner', 'spitter-spawner'} do
    local spawner = spawners[name]
    if spawner then
      local old = spawner.spawning_cooldown
      spawner.spawning_cooldown = {old[1] * factor, old[2] * factor}
    end
  end
end

local cost = 'enemy_attack_pollution_consumption_modifier'
local low, high = 'min_expansion_cooldown', 'max_expansion_cooldown'
local penalty = 'general_entity_collision_penalty'
local fields = {pollution={cost}, enemy_expansion={low, high}, path_finder={penalty}}
-- Only these sections carry an enabled switch of the map.
local switchable = {pollution=true, enemy_expansion=true}

-- The price of going through an entity, by difficulty. The pathfinder goes through
-- rocks and walls when the detour costs more than that, so a higher price makes units
-- walk round them. Easy keeps the vanilla 10. The 2.0 engine needs about three times
-- the price of 2.1 for the same detour (measured, not explained).
local prices = {
  ['2.0']={medium=100, hard=300, nightmare=1000},
  ['2.1']={medium=30, hard=100, nightmare=300}
}
-- To the pathfinder a tree is an entity like a wall, and it has one price for both. Units do not fell
-- trees, they squeeze through at a small part of their pace, and that is worth a detour of some
-- tiles, not of 300. With the prices above no way leads close enough past the trees: 30 medium biters
-- before 40 tiles of wood (0.32 trees a tile, no way round, 2.1.28) set out after 550 ticks in place of 190, and
-- in 3,500 ticks none came through in place of 26. So the map has its own price while a party of
-- the Director walks through woods: from its order on for 3,600 ticks, longer than any leg.
local woods_ticks, woods_again = 3600, 300

local function scaled(key, base, factor)
  if key == penalty then return math.max(base, factor) end
  if key == cost then
    local value = base * factor
    if value == math.huge then return base end
    return math.max(math.min(base, 0.1), value)
  end
  if base == 0 then return 0 end
  return math.max(1, math.min(4294967295, math.floor(base * factor + 0.5)))
end

-- Sections returned by game.map_settings are live proxies. Only write the
-- fields we own, and keep the expansion range ordered between writes.
local function sync_section(state, name, factor)
  local owned = state[name]
  if owned == false or (not factor and not owned) then return end
  local values = game.map_settings[name]
  if switchable[name] and not values.enabled then factor = nil end
  if not factor and not owned then return end

  local keys = fields[name]
  local conflict = false
  if owned then
    for _, key in ipairs(keys) do
      if values[key] ~= owned.applied[key] then conflict = true end
    end
  else
    owned = {base={}, applied={}}
    for _, key in ipairs(keys) do
      owned.base[key] = values[key]
      owned.applied[key] = values[key]
    end
  end

  local targets = {}
  for _, key in ipairs(keys) do
    targets[key] = values[key]
    if values[key] == owned.applied[key] then
      targets[key] = owned.base[key]
      if factor and not conflict then targets[key] = scaled(key, targets[key], factor) end
    end
  end
  if name ~= 'enemy_expansion' or targets[low] <= targets[high] then
    if name == 'enemy_expansion' and targets[low] > values[high] then values[high] = targets[high] end
    for _,key in ipairs(keys) do
      if values[key] ~= targets[key] then values[key] = targets[key] end
    end
  end
  if conflict then
    -- Yield this subsystem until the current opt-in session ends.
    state[name] = false
  elseif factor then
    for _, key in ipairs(keys) do owned.applied[key] = values[key] end
    state[name] = owned
  else
    state[name] = nil
  end
end

-- The map is the Director's to change: its rules are on, it commands free units and
-- Nauvis has enemies.
local function active(options)
  if not (options.enabled and options.recruitment == 'free-units') or game.simulation then return false end
  local surface = game.surfaces.nauvis
  return surface and not surface.peaceful_mode and not surface.no_enemies_mode
end

-- Each setting keeps its own state, so switching one never moves what the other lent.
local function pace(options)
  local factor
  if options.native_map_pacing and active(options) then
    factor = factors[options.difficulty]
    if factor == 1 then factor = nil end
  end
  local state = storage.fed_native_map_pacing
  if not factor and not state then return end
  state = state or {}
  sync_section(state, 'pollution', factor)
  sync_section(state, 'enemy_expansion', factor)
  -- A neutral difficulty or temporarily inactive map releases ordinary ownership.
  -- Preserve any yielded sections until the player explicitly ends the opt-in.
  storage.fed_native_map_pacing = options.native_map_pacing and next(state) and state or nil
end

local function route(options)
  local price
  if options.native_pathing and active(options) then
    local legacy = script.active_mods and script.active_mods.base:match('^2%.0%.')
    price = prices[legacy and '2.0' or '2.1'][options.difficulty]
  end
  if storage.fed_native_woods and (not price or game.tick >= storage.fed_native_woods) then storage.fed_native_woods = nil end
  if storage.fed_native_woods then price = nil end
  local state = storage.fed_native_pathing
  if not price and not state then return end
  state = state or {}
  sync_section(state, 'path_finder', price)
  storage.fed_native_pathing = options.native_pathing and next(state) and state or nil
end

-- A party gets the order to walk over the points now: where that leads through woods the price of the
-- map holds for it. storage.fed_native_woods is the tick until which it does.
function native.walk(points)
  local till = storage.fed_native_woods
  if not (till or storage.fed_native_pathing) then return end
  local tick = game.tick
  if till and till - tick > woods_ticks - woods_again then return end
  if woods.on_walk(game.surfaces.nauvis, points) < woods.thick then return end
  storage.fed_native_woods = tick + woods_ticks
  local state = storage.fed_native_pathing
  if not state then return end
  sync_section(state, 'path_finder')
  storage.fed_native_pathing = next(state) and state or nil
end

-- True while either setting is on or still holds a value of the map.
function native.engaged(options)
  return options.native_map_pacing or options.native_pathing
    or storage.fed_native_map_pacing ~= nil or storage.fed_native_pathing ~= nil
end

function native.sync(options)
  pace(options)
  route(options)
end

return native
