local priorities=require("compat.turret_priorities")
local families=require("compat.enemy_families")
local brood=require("campaign.brood_units")
local function same(a,b) assert(a==b,tostring(a).." ~= "..tostring(b)) end
local function proto(name) return {name=name,type="unit"} end
local base=proto("big-biter")
local explicit=proto("fed-adapted-big-biter-laser-50")
local extra=proto("another-unit")
prototypes=dofile("qa/lua/roles_fixture.lua").install{entity={}}
for name in pairs(prototypes.mod_data["fed-roles"].data.units) do prototypes.entity[name]=proto(name) end
prototypes.entity[explicit.name]=explicit
same(brood.role("big-biter"),"melee")
same(brood.role(extra.name),nil)
-- The adapted units descend from their parents, and the Nightmare tier with its own from the behemoths.
local targets=families.targets()
do
  local names={}
  for _,set in ipairs{"all","laser","laser-and-physical","physical"} do
    for _,step in ipairs{25,50,70,75,80,90} do names[#names+1]="fed-adapted-big-biter-"..set.."-"..step end
  end
  same(table.concat(targets["big-biter"],","),table.concat(names,","))
end
same(#targets["small-spitter"],8)
same(#targets["fed-biter-5"],24)
same(#targets["behemoth-biter"],49)
same(targets["behemoth-spitter"][1],"fed-spitter-5")
for _,list in pairs(targets) do
  for _,name in ipairs(list) do assert(not name:find("scout",1,true),name) end
end
same(families.is_nest("spitter-spawner"),true)
same(families.is_nest("another-spawner"),false)
local force={}
local circuit={set_priority_list=false}
local turret={valid=true,type="ammo-turret",force=force,priority_targets={extra,base,explicit},
  ignore_unprioritised_targets=true,get_control_behavior=function() return circuit end}
-- The engine reads priority_targets as a fresh array, so a caller's earlier
-- read does not grow while it writes.
function turret.set_priority_target(i,name)
  local list={table.unpack(turret.priority_targets)}
  list[i]=prototypes.entity[name]
  turret.priority_targets=list
end
function turret.get_priority_target(i) return turret.priority_targets[i] end
local player={selected=turret,force=force,can_reach_entity=function() return false end,print=function() end}
local allowed=false
game={get_player=function() return player end,permissions={get_group=function() return {allows_action=function() return allowed end} end}}
defines={input_action={select_entity_filter_slot=42}}
priorities.request{player_index=1}
same(#turret.priority_targets,3)
player.can_reach_entity=function() return true end
priorities.request{player_index=1}
same(#turret.priority_targets,3)
allowed=true
player.force={}
priorities.request{player_index=1}
same(#turret.priority_targets,3)
player.force=force
circuit.set_priority_list=true
priorities.request{player_index=1}
same(#turret.priority_targets,3)
circuit.set_priority_list=false
priorities.request{player_index=1}
same(#turret.priority_targets,26)
same(turret.priority_targets[4].name,"fed-adapted-big-biter-all-25")
same(turret.priority_targets[26].name,"fed-adapted-big-biter-physical-90")
same(turret.priority_targets[1],extra)
same(turret.priority_targets[2],base)
same(turret.priority_targets[3],explicit)
same(turret.ignore_unprioritised_targets,true)
same(priorities.apply(turret),"unchanged")
turret.priority_targets={explicit}
same(priorities.apply(turret),"unchanged")
turret.priority_targets={}
same(priorities.apply(turret),"empty")
-- A list with an empty slot between two entries keeps both, and the variants follow the last.
do
  local slots={[1]=proto("small-spitter"),[3]=extra}
  local gapped=setmetatable({valid=true,type="ammo-turret",get_control_behavior=function() end,
    get_priority_target=function(i) return slots[i] end,set_priority_target=function(i,name) slots[i]=prototypes.entity[name] end},
    {__index=function(_,key)
      assert(key=="priority_targets",key)
      local list={}
      for i=1,700 do list[#list+1]=slots[i] end
      return list
    end})
  same(priorities.apply(gapped),"added")
  same(slots[1].name,"small-spitter")
  same(slots[2],nil)
  same(slots[3],extra)
  same(slots[4].name,"fed-adapted-small-spitter-all-25")
  same(slots[11].name,"fed-adapted-small-spitter-physical-50")
  same(slots[12],nil)
  -- A long list, as the action itself makes it: what comes later goes behind it, too.
  for i=1,600 do slots[i]=proto("other-"..i) end
  slots[600]=proto("small-spitter")
  same(priorities.apply(gapped),"added")
  same(slots[300].name,"other-300")
  same(slots[601].name,"fed-adapted-small-spitter-all-25")
end
return true
