-- The adapted units of the data stage (campaign/adapted_prototypes): every biter and spitter once more for each
-- damage type a player's turrets and ammunition deal, each pair of them and all together, and each step. Each is its
-- parent in everything else.
local fixture=dofile("qa/lua/data_fixture.lua")
local adapted=require("campaign.adapted_prototypes")
local function same(actual,expected,what)
  assert(actual==expected,what..": got "..tostring(actual)..", want "..tostring(expected))
end
local function near(actual,expected,what) assert(math.abs(actual-expected)<1e-9,what..": got "..tostring(actual)..", want "..expected) end
local function equal(a,b,what)
  if type(a)~="table" or type(b)~="table" then same(a,b,what) return end
  for key,value in pairs(a) do equal(value,b[key],what.."."..tostring(key)) end
  for key in pairs(b) do assert(a[key]~=nil,what.."."..tostring(key).." missing") end
end

local BUILT={"placeable-player","player-creation"}
local function hit(kind,amount)
  return {type="direct",action_delivery={type="instant",target_effects={type="damage",damage={type=kind,amount=amount}}}}
end
-- The game's turrets as far as the resistances ask: bullets of 5 and 8, a laser of 20, a flamethrower's flames
-- of 1.5 and a rocket of 200. A worm spits acid, and one magazine is made for worms.
local function arm(raw)
  raw.ammo={
    ["firearm-magazine"]={name="firearm-magazine",ammo_category="bullet",ammo_type={action=hit("physical",5)}},
    ["piercing-rounds-magazine"]={name="piercing-rounds-magazine",ammo_category="bullet",ammo_type={action=hit("physical",8)}},
    rocket={name="rocket",ammo_category="rocket",ammo_type={action=hit("explosion",200)}},
    ["worm-round"]={name="worm-round",ammo_category="worm",ammo_type={target_filter={"small-worm-turret"},action=hit("poison",5)}}}
  raw["ammo-turret"]={["gun-turret"]={name="gun-turret",flags=BUILT,attack_parameters={cooldown=6,range=18,ammo_category="bullet"}},
    ["rocket-turret"]={name="rocket-turret",flags=BUILT,attack_parameters={cooldown=60,range=36,ammo_category="rocket"}}}
  raw["electric-turret"]={["laser-turret"]={name="laser-turret",flags=BUILT,attack_parameters={cooldown=40,range=24,damage_modifier=2,
    ammo_type={action=hit("laser",10)}}}}
  raw["fluid-turret"]={["flamethrower-turret"]={name="flamethrower-turret",flags=BUILT,attack_parameters={cooldown=4,range=30,
    fluids={{type="crude-oil"}},ammo_type={action=hit("fire",1.5)}}}}
  raw.turret={["small-worm-turret"]={name="small-worm-turret",flags={"placeable-enemy"},attack_parameters={cooldown=90,range=20,
    ammo_type={action=hit("acid",30)}}}}
end
local PARENTS={"small-biter","medium-biter","big-biter","behemoth-biter","fed-biter-5",
  "small-spitter","medium-spitter","big-spitter","behemoth-spitter","fed-spitter-5"}
-- What the four types make: a set, and how its units are named.
local SETS={{{"physical"}},{{"laser"}},{{"fire"}},{{"explosion"}},
  {{"physical","explosion"},"explosion-and-physical"},{{"physical","fire"},"fire-and-physical"},{{"physical","laser"},"laser-and-physical"},
  {{"explosion","fire"},"explosion-and-fire"},{{"explosion","laser"},"explosion-and-laser"},{{"fire","laser"},"fire-and-laser"},
  {{"physical","explosion","fire","laser"},"all"}}
local STEPS={25,50,70,75,80,90}
local function resistance(unit,kind)
  for _,entry in ipairs(unit.resistances or {}) do if entry.type==kind then return entry end end
  return {}
end

for _,engine in ipairs{"2.0","2.1"} do
  local raw=fixture(engine).raw
  arm(raw)
  dofile("mod/data.lua")
  local before={}
  for _,name in ipairs(PARENTS) do before[name]=table.deepcopy(raw.unit[name]) end
  dofile("mod/data-final-fixes.lua")
  local count,catalog=0,raw["mod-data"]["fed-roles"].data.units
  for _,name in ipairs(PARENTS) do
    local parent=raw.unit[name]
    equal(parent,before[name],engine.." "..name.." itself")
    for _,set in ipairs(SETS) do
      local kinds,label=set[1],set[2] or set[1][1]
      local least,within=100,{}
      for _,kind in ipairs(kinds) do least,within[kind]=math.min(least,resistance(parent,kind).percent or 0),true end
      for _,step in ipairs(STEPS) do
        local full="fed-adapted-"..name.."-"..label.."-"..step
        local unit,what=raw.unit[full],engine.." "..full
        if step<=least or name:find("^small") and step>50 then
          same(unit,nil,what.." is of no use, or too strong")
        else
          assert(unit,what.." is missing")
          count=count+1
          local parts={""}
          for _,kind in ipairs(kinds) do
            local entry,own=resistance(unit,kind),resistance(parent,kind)
            same(entry.percent,math.max(step,own.percent or 0),what.." percent of "..kind)
            assert(entry.decrease>=(own.decrease or 0),what.." lost its flat part of "..kind)
            if parts[2] then parts[#parts+1]=", " end
            parts[#parts+1]={"fed-adapted.part",{"?",{"fed-damage-type."..kind},{"damage-type-name."..kind},kind},tostring(entry.percent)}
          end
          -- Its look is its parent's as well.
          for key,value in pairs(parent) do
            if not ({name=1,order=1,resistances=1,localised_name=1,hidden_in_factoriopedia=1})[key] then equal(unit[key],value,what.." "..key) end
          end
          for _,other in ipairs(parent.resistances or {}) do
            if not within[other.type] then equal(resistance(unit,other.type),other,what.." "..other.type) end
          end
          assert(unit.hidden_in_factoriopedia and unit.factoriopedia_alternative==name,what.." floods the Factoriopedia")
          equal(unit.localised_name,{"fed-adapted.name",parent.localised_name or {"entity-name."..name},label=="all" and {"fed-adapted.all",tostring(step)} or parts},what.." name")
          local row=catalog[full]
          same(row.parent.." "..row.against.." "..row.step,name.." "..label:gsub("%-and%-","+").." "..step,what.." in the catalog")
          for _,key in ipairs{"role","tier","chassis","slots","price","range"} do same(row[key],catalog[name][key],what.." "..key) end
        end
      end
    end
    for _,kind in ipairs{"acid","poison","impact","electric"} do
      same(raw.unit["fed-adapted-"..name.."-"..kind.."-50"],nil,engine.." a unit against "..kind..", which nobody deals")
    end
  end
  -- 4 types, 6 pairs and all at 6 steps for 8 units and at 2 for the small ones, less the explosions that spitters
  -- resist already.
  same(count,(4+6+1)*(8*6+2*2)-2,engine.." adapted units")
  equal(raw["mod-data"]["fed-roles"].data.all,{"physical","explosion","fire","laser"},engine.." the types of the set of all")
  -- The flat part answers many small hits by the size of the animal: the usual bullet is 5, the laser 20. It leaves
  -- fire and heavy blasts alone, and from the highest step of Nightmare on there is none beside that of the parent.
  local function flat(name,kind) return resistance(raw.unit[name],kind).decrease end
  near(flat("fed-adapted-small-biter-laser-50","laser"),0,"a small biter against lasers")
  near(flat("fed-adapted-medium-biter-laser-80","laser"),1.8,"a medium biter against lasers")
  near(flat("fed-adapted-behemoth-biter-laser-80","laser"),3.6,"a behemoth against lasers")
  near(flat("fed-adapted-fed-spitter-5-laser-80","laser"),4.4,"a Nightmare spitter against lasers")
  near(flat("fed-adapted-fed-spitter-5-laser-90","laser"),0,"the highest step against lasers")
  near(flat("fed-adapted-fed-spitter-5-laser-50","laser"),2.8,"a lower step")
  near(flat("fed-adapted-behemoth-biter-physical-80","physical"),12.9,"a behemoth against bullets")
  near(flat("fed-adapted-behemoth-biter-physical-90","physical"),12,"the highest step against bullets")
  -- Each type of a set by its own hits, and none from 80 on for a pair and from 75 on for all.
  near(flat("fed-adapted-behemoth-biter-laser-and-physical-70","laser"),3.1,"a pair against lasers")
  near(flat("fed-adapted-behemoth-biter-laser-and-physical-70","physical"),12.8,"a pair against bullets")
  near(flat("fed-adapted-behemoth-biter-laser-and-physical-75","laser"),3.3,"a pair at 75")
  near(flat("fed-adapted-behemoth-biter-laser-and-physical-80","laser"),0,"a pair at 80")
  near(flat("fed-adapted-behemoth-biter-laser-and-physical-90","laser"),0,"a pair at 90")
  near(flat("fed-adapted-behemoth-biter-all-50","laser"),2.2,"all against lasers")
  near(flat("fed-adapted-behemoth-biter-all-70","laser"),3.1,"all at 70")
  near(flat("fed-adapted-behemoth-biter-all-75","laser"),0,"all at 75")
  near(flat("fed-adapted-behemoth-biter-explosion-90","explosion"),12,"a behemoth against blasts")
  near(flat("fed-adapted-behemoth-biter-fire-90","fire"),0,"a behemoth against fire")
  data,settings,mods,table.deepcopy=nil,nil,nil,nil
end
print("PASS the adapted units on 2.0 and 2.1")

-- The types of another mod come in by themselves, with the name the mod gives them, those of the most turrets first. No
-- more than five have units in pairs, so that there are not too many. Alone they have, and any further type that a turret
-- deals, up to ten. The set of all holds every type. A type nobody defines and a minor part of a shot are none.
do
  local raw=fixture("2.1").raw
  arm(raw)
  raw["damage-type"].plasma={type="damage-type",name="plasma",localised_name={"plasma-name"}}
  for i=1,9 do
    raw["damage-type"]["odd-"..i]={type="damage-type",name="odd-"..i}
    raw.ammo["odd-"..i]={name="odd-"..i,ammo_category="odd",ammo_type={action=hit("odd-"..i,5)}}
  end
  raw["electric-turret"].plasma={name="plasma",flags=BUILT,attack_parameters={cooldown=30,range=20,ammo_type={action={
    type="direct",action_delivery={type="instant",target_effects={{type="damage",damage={type="plasma",amount=50}},
      {type="damage",damage={type="impact",amount=5}},{type="damage",damage={type="gone",amount=50}}}}}}}}
  for i=1,2 do
    raw["electric-turret"]["odd-"..i]={name="odd-"..i,flags=BUILT,attack_parameters={cooldown=30,range=20,ammo_type={action=hit("odd-"..i,50)}}}
  end
  dofile("mod/data.lua")
  dofile("mod/data-final-fixes.lua")
  local data_of_mod=raw["mod-data"]["fed-roles"].data
  local alone,pairs_of,count={},{},0
  for _,row in pairs(data_of_mod.units) do
    if row.against then
      count=count+1
      local one,two=row.against:match("^([^+]+)%+?(.*)$")
      if two=="" then alone[one]=true else pairs_of[one],pairs_of[two]=true,true end
    end
  end
  local function names(set)
    local list={}
    for name in pairs(set) do list[#list+1]=name end
    table.sort(list)
    return table.concat(list," ")
  end
  same(names(alone),"all explosion fire laser odd-1 odd-2 physical plasma","who has units alone")
  same(names(pairs_of),"explosion fire odd-1 odd-2 physical","who has units in pairs")
  same(count,(5+10+1+2)*52-2,"the number of units")
  equal(data_of_mod.all,{"physical","explosion","odd-1","odd-2","fire","laser","plasma","odd-3","odd-4","odd-5","odd-6","odd-7","odd-8","odd-9"},"all")
  same(resistance(raw.unit["fed-adapted-big-biter-all-75"],"odd-9").percent,75,"a type of ammunition alone")
  same(resistance(raw.unit["fed-adapted-big-biter-all-75"],"impact").percent,nil,"a type nobody deals")
  equal(raw.unit["fed-adapted-big-biter-plasma-50"].localised_name[3][2],{"fed-adapted.part",{"?",{"fed-damage-type.plasma"},{"plasma-name"},"plasma"},"50"},"the name")
  data,settings,mods,table.deepcopy=nil,nil,nil,nil
end
-- However many types the turrets of a mod deal, ten have units alone.
do
  local kinds={}
  for i=1,12 do kinds[i]="kind-"..i end
  same(#adapted.sets(kinds,12),10+10+1,"the sets of twelve types")
  same(#adapted.sets(kinds,0),5+10+1,"the sets of twelve types that no turret deals")
  same(#adapted.sets({"physical"},1),1+1,"the sets of one type")
end
print("PASS the damage types of other mods")
return true
