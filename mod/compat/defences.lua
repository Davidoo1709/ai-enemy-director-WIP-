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
local weapons=require('compat.weapons')
local defences={}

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

return defences
