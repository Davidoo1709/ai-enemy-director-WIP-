local units=require("campaign.brood_units")
local families={}

function families.is_nest(name)
  return name=="biter-spawner" or name=="spitter-spawner"
end

-- Stable order for the manual turret action: what descends from a unit, by name. The Nightmare tier
-- descends from the behemoths, and the adapted units from their parents.
function families.targets()
  local present={}
  local function add(parent,name)
    present[parent]=present[parent] or {}
    table.insert(present[parent],name)
  end
  for behemoth,name in pairs(units.nightmare) do add(behemoth,name) end
  for _,name in ipairs(units.adapted()) do
    local parent=units.parent(name)
    add(parent,name)
    for behemoth,top in pairs(units.nightmare) do
      if top==parent then add(behemoth,name) end
    end
  end
  return present
end

return families
