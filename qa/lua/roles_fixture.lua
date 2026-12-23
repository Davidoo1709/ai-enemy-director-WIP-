-- The fed-roles mod-data as data-final-fixes writes it on 2.1.28, derived
-- from the role table, for specs that run runtime code on role units.
-- install(prototypes) adds it and the role units (walkers) to a prototypes fixture and returns
-- that fixture.
local roles=require("campaign.roles")
local fixture={}

-- 2.1.28 size_in_group of the vanilla small, medium, big and behemoth units.
local SLOTS={1,1,2,3,3}

function fixture.units()
  local units={}
  for _,role in ipairs(roles.ROLES) do
    for tier=1,5 do
      local name=roles.name(role,tier)
      if name then
        units[name]={role=role,tier=tier,chassis=roles.chassis(role),slots=SLOTS[tier]*(roles.FACTOR[role] or 1),
          price=roles.price(role,tier),evolution=roles.UNLOCK[tier],nightmare=tier==5,range=roles.row(role,tier).range,
          strong=roles.strong(role,tier),weak=roles.weak(role,tier)}
      end
    end
  end
  return units
end

-- What the role units and the smallest biter walk on, where the fixture does not say it.
function fixture.walkers(entity)
  local mask={layers={player=true}}
  for name in pairs(fixture.units()) do entity[name]=entity[name] or {collision_mask=mask} end
  entity['small-biter']=entity['small-biter'] or {collision_mask=mask}
end

function fixture.install(prototypes)
  prototypes.mod_data=prototypes.mod_data or {}
  prototypes.mod_data["fed-roles"]={data={units=fixture.units()}}
  fixture.walkers(prototypes.entity)
  return prototypes
end

return fixture
