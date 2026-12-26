-- The fed-roles mod-data as data-final-fixes writes it on 2.1.28, derived
-- from the role table, for specs that run runtime code on the Director's units.
-- install(prototypes) adds it and those units (walkers) to a prototypes fixture and returns
-- that fixture. types: the damage types that adapted units resist, alone, in pairs and all together,
-- physical and laser when not given. of_turrets: so many of them, from the first on, are dealt by
-- turrets and have units of their own beyond the fifth.
local roles=require("campaign.roles")
local adapted=require("campaign.adapted_prototypes")
local fixture={}

-- 2.1.28 size_in_group of the vanilla small, medium, big and behemoth units.
local SLOTS={1,1,2,3,3}

local TYPES={"physical","laser"}

function fixture.units(types,of_turrets)
  local units={}
  for _,role in ipairs(roles.ROLES) do
    for tier=1,5 do
      local name,row=roles.name(role,tier),roles.row(role,tier)
      local function entry()
        return {role=role,tier=tier,chassis=roles.chassis(role),slots=SLOTS[tier],
          price=roles.price(role,tier),evolution=roles.UNLOCK[tier],nightmare=tier==5,range=row.range}
      end
      units[name]=entry()
      for _,set in ipairs(role~="scout" and adapted.sets(types or TYPES,of_turrets or 0) or {}) do
        local least=100
        for _,kind in ipairs(set.kinds) do least=math.min(least,row.resist[kind] and row.resist[kind].percent or 0) end
        for _,step in ipairs(adapted.steps) do
          if step>least and (tier>1 or step<=adapted.small_most) then
            local variant=entry()
            variant.parent,variant.against,variant.step=name,set.name,step
            units["fed-adapted-"..name.."-"..set.name:gsub("%+","-and-").."-"..step]=variant
          end
        end
      end
    end
  end
  return units
end

-- What these units and the smallest biter walk on, where the fixture does not say it.
function fixture.walkers(entity)
  local mask={layers={player=true}}
  for name in pairs(fixture.units()) do entity[name]=entity[name] or {collision_mask=mask} end
  entity['small-biter']=entity['small-biter'] or {collision_mask=mask}
end

function fixture.install(prototypes,types,of_turrets)
  prototypes.mod_data=prototypes.mod_data or {}
  prototypes.mod_data["fed-roles"]={data={units=fixture.units(types,of_turrets),all=types or TYPES}}
  fixture.walkers(prototypes.entity)
  return prototypes
end

return fixture
