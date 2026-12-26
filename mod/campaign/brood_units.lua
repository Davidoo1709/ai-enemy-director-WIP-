-- Unit recognition is shared with native recruitment, including during a
-- wave-budget census. It has no dependency on the production or funding code.
local units={}
-- The worms a colony builds, each from the evolution at which the base game's expansions may.
units.fortifications={
  {name="small-worm-turret",evolution=0},
  {name="medium-worm-turret",evolution=.3},
  {name="big-worm-turret",evolution=.5},
  {name="behemoth-worm-turret",evolution=.9}
}

-- The vanilla Nauvis units keep their game names and roles.
local vanilla={}
for _,size in ipairs{"small","medium","big","behemoth"} do
  vanilla[size.."-biter"]="melee"
  vanilla[size.."-spitter"]="ranged"
end

-- The Nightmare tier descends from the behemoths.
units.nightmare={["behemoth-biter"]="fed-biter-5",["behemoth-spitter"]="fed-spitter-5"}

-- The Director's own units carry the fed- prefix. Pure, so the data stage shares it.
function units.own(name) return name:sub(1,4)=="fed-" end

-- An adapted unit is its parent in everything but what it resists (adapted_prototypes).
function units.is_adapted(name) return name:sub(1,12)=="fed-adapted-" end

-- The name of a set of damage types, in whatever order they come. The set of all is called "all".
function units.set_of(kinds)
  local list={table.unpack(kinds)}
  table.sort(list)
  return table.concat(list,"+")
end

-- The Director's units come only from the fed-roles mod-data. It is read
-- once per prototype set: LuaModData.data copies the table on every read, and
-- prototypes never change while a map runs. The sorted list of the adapted units, the scouts,
-- the adapted units of each parent by set of damage types and step, and the names of the sets are
-- built with it. everything: the damage types of the set of all.
local source,catalog,names,scouts,variants,sets,everything
local function rows()
  if source~=prototypes then
    local data=prototypes.mod_data["fed-roles"].data
    source,catalog,names,scouts,variants,sets,everything=prototypes,data.units,{},{},{},{},data.all
    for name,row in pairs(catalog) do
      if row.role=="scout" then scouts[row.tier]=name end
      if row.parent then
        names[#names+1]=name
        local own=variants[row.parent] or {}
        variants[row.parent],sets[row.against]=own,true
        own[row.against]=own[row.against] or {}
        own[row.against][row.step]=name
      end
    end
    table.sort(names)
  end
  return catalog
end

-- {role, tier, chassis, slots, price, evolution, nightmare, range} of a unit of the Director, and
-- {parent, against, step} with them for an adapted one, against being its set of damage types; nil for
-- any other unit or no name.
function units.row(name)
  return name and units.own(name) and rows()[name] or nil
end

-- The adapted units by name, sorted. Every caller shares the list and only reads it.
function units.adapted()
  rows()
  return names
end

-- The unit that an adapted one descends from, else the unit itself.
function units.parent(name)
  local row=units.row(name)
  return row and row.parent or name
end

-- Whether there are units that resist this set of damage types.
function units.is_set(set)
  rows()
  return sets[set]==true
end

-- Whether the set of damage types holds this one.
function units.holds(set,kind)
  if set~="all" then return ("+"..set.."+"):find("+"..kind.."+",1,true)~=nil end
  rows()
  for _,own in ipairs(everything) do
    if own==kind then return true end
  end
  return false
end

-- The unit of the parent that resists the set of damage types by the given percent, or by the most below
-- it there is; the parent itself without any.
function units.against(parent,set,percent)
  rows()
  local own,best=variants[parent] and variants[parent][set] or {},0
  for step in pairs(own) do
    if step<=percent and step>best then best=step end
  end
  return own[best] or parent
end

-- The clutch price of a unit the fed-roles catalog lists, in main-bank
-- credits (a scout's in recon credits); nil for any other unit.
function units.price(name)
  local row=rows()[name]
  return row and row.price
end

-- recon for scouts; otherwise the chassis decides: spitters fight at range, biters in melee.
function units.role(name)
  if vanilla[name] then return vanilla[name] end
  local row=units.row(name)
  if not row then return end
  if row.role=="scout" then return "recon" end
  return row.chassis=="spitter" and "ranged" or "melee"
end

function units.is_scout(name)
  local row=units.row(name)
  return row~=nil and row.role=="scout"
end

-- The scout of the highest tier the evolution has unlocked. Tier 5 hatches
-- only on the Nightmare difficulty.
function units.scout_name(evolution,nightmare)
  rows()
  for tier=#scouts,1,-1 do
    local row=catalog[scouts[tier]]
    if evolution>=row.evolution and (nightmare or not row.nightmare) then return scouts[tier] end
  end
end

-- A scout scans its full vision. Every other observer scans at most 36 tiles.
function units.sight(observer)
  local vision=(observer.prototype and observer.prototype.vision_distance) or 30
  return units.is_scout(observer.name) and vision or math.min(36,vision)
end

-- How far a scout, and nobody else, makes out the turrets of a factory and its important buildings: the
-- script reads them, the vision of the animal stays 40. With a longer one it would run at everything it
-- sees while it waits at its nest, and the game warns of animals that see 50 tiles and more. At 40 it sees
-- them as it sees everything. Turrets go farther than buildings, so that those over a building are seen with it.
units.far_sight={guns=100,buildings=80}
local function far(observer,limit)
  local sight=units.sight(observer)
  return units.is_scout(observer.name) and math.max(sight,limit) or sight
end
function units.gun_sight(observer) return far(observer,units.far_sight.guns) end
function units.building_sight(observer) return far(observer,units.far_sight.buildings) end
function units.origin(unit)
  local s=storage and storage.fed_brood
  local record=s and unit.unit_number and s.stock[unit.unit_number]
  return record and record.origin
end
-- The unit takes the other's place in the stock of its nest.
function units.stand_in(unit,other)
  local s=storage.fed_brood
  local record=s and s.stock[other.unit_number]
  if not record then return end
  record.unit=unit
  s.stock[other.unit_number],s.stock[unit.unit_number]=nil,record
  local herd=s.herds and s.herds[record.origin]
  if herd then herd[other.unit_number],herd[unit.unit_number]=nil,record end
end
local function standby_duration(unit)
  return 2147480000+unit.unit_number%8191
end
-- The unit waits where it stands, or walks to its post first. That is one order: it waits from the start, and
-- where it cannot get to the post it stays where it came to. The engine reads back what is left of such an order.
function units.wait_at_nest(unit,post)
  local wait={type=defines.command.stop,distraction=defines.distraction.by_enemy,ticks_to_wait=standby_duration(unit)}
  if post then
    wait={type=defines.command.compound,structure_type=defines.compound_command.return_last,commands={
      {type=defines.command.go_to_location,destination=post,radius=1,distraction=defines.distraction.by_enemy},wait}}
  end
  unit.commandable.set_command(wait)
end
function units.standby(unit,command)
  if command and command.type==defines.command.compound then command=command.commands[#command.commands] end
  return command and units.origin(unit) and command.type==defines.command.stop
    and command.ticks_to_wait==standby_duration(unit) and command.distraction==defines.distraction.by_enemy
end
return units
