-- What a turret or a wall of any mod is to a unit, told by what it does and never by its name.
-- compat/weapons describes the prototype, and what it returns is part of the hash that a save
-- compares (compat/rules): so what is known beyond it lives here, beside it. The data stage
-- reads the shots (campaign/turret_priors); prototypes never change while a map runs, so each
-- table is read once.
--
-- * Kinds. A turret that hurts units is one that fires. One that only heals ('support'), or does
--   nothing to a unit or never aims at one ('none'), as a turret that collects loot, has
--   no reach for a unit. One that only slows units down ('hinder') keeps its reach and has no
--   fire. One whose shot nobody can read ('unread') keeps its reach, and its fire is
--   guessed (turret_fire).
-- * Rates. What a base observed of a turret, its fire and its repair, is filed by its class for
--   those of the base game and of Space Age, as every save holds it, and by its name for any
--   other: seven turrets of a mod may share a class and nothing else.
local weapons=require('compat.weapons')
local defences={kept=24}

-- The classes whose rates a book holds by their class.
local CLASSES={gun=true,laser=true,flame=true,artillery=true,wall=true,gate=true,railgun=true,tesla=true}

local shots
function defences.shots()
  if not shots then
    local entry=prototypes and prototypes.mod_data and prototypes.mod_data['fed-turret-priors']
    shots=entry and entry.data or {}
  end
  return shots
end

-- The kind of a turret that does not fire, as above, or nil.
function defences.kind(name)
  local kinds=defences.shots().kinds
  return kinds and kinds[name]
end

-- The turret does units no damage: whatever it does is not fire.
function defences.fireless(name)
  local kind=defences.kind(name)
  return kind~=nil and kind~='unread'
end

-- Whether a unit within its range has to do with the turret at all.
function defences.reaches_units(name)
  local kind=defences.kind(name)
  return kind~='none' and kind~='support'
end

-- The reach of a turret of the profile that a walking unit meets.
function defences.reach(profile,name,quality)
  return defences.reaches_units(name) and weapons.walker_reach(profile,quality) or 0
end

-- The name a rate observed of the turret, or of another building, is filed by.
function defences.key(name,proto)
  local profile=weapons.profile(proto,name,proto.type)
  return (profile.known or not profile.stationary) and profile.class or name
end

-- Whether anything in this game still reads a rate filed by that name.
function defences.rated(key) return CLASSES[key] or prototypes.entity[key]~=nil end

-- At most 24 rates stay, the newest (ties: the first by name goes).
function defences.bound_rates(rates)
  while table_size(rates)>defences.kept do
    local oldest
    for key,row in pairs(rates) do
      local old=oldest and rates[oldest]
      if not old or row.tick<old.tick or row.tick==old.tick and key<oldest then oldest=key end
    end
    rates[oldest]=nil
  end
end

return defences
