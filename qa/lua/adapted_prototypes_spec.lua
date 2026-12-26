-- The adapted units of the data stage (campaign/adapted_prototypes): for every biter and spitter one for each
-- damage type a player's turrets and ammunition deal and each step, its parent in everything else.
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
    for _,kind in ipairs{"physical","laser","fire","explosion"} do
      local own=resistance(parent,kind)
      for _,step in ipairs{25,50,70,80,90} do
        local full="fed-adapted-"..name.."-"..kind.."-"..step
        local unit,what=raw.unit[full],engine.." "..full
        if step<=(own.percent or 0) or name:find("^small") and step>50 then
          same(unit,nil,what.." is of no use, or too strong")
        else
          assert(unit,what.." is missing")
          count=count+1
          local entry=resistance(unit,kind)
          same(entry.percent,step,what.." percent")
          assert(entry.decrease>=(own.decrease or 0),what.." lost its flat part")
          for key,value in pairs(parent) do
            if not ({name=1,order=1,resistances=1,localised_name=1,run_animation=1,attack_parameters=1,icon=1,icons=1,
                hidden_in_factoriopedia=1})[key] then equal(unit[key],value,what.." "..key) end
          end
          for _,other in ipairs(parent.resistances or {}) do
            if other.type~=kind then equal(resistance(unit,other.type),other,what.." "..other.type) end
          end
          same(unit.attack_parameters.range,parent.attack_parameters.range,what.." range")
          equal(unit.attack_parameters.ammo_type,parent.attack_parameters.ammo_type,what.." bite")
          same(unit.corpse,parent.corpse,what.." corpse")
          assert(unit.hidden_in_factoriopedia and unit.factoriopedia_alternative==name,what.." floods the Factoriopedia")
          equal(unit.localised_name,{"fed-adapted.name",parent.localised_name or {"entity-name."..name},{"?",{"damage-type-name."..kind},kind},tostring(step)},what.." name")
          local row=catalog[full]
          same(row.parent..row.against..row.step,name..kind..step,what.." in the catalog")
          for _,key in ipairs{"role","tier","chassis","slots","price","range"} do same(row[key],catalog[name][key],what.." "..key) end
        end
      end
    end
    for _,kind in ipairs{"acid","poison","impact","electric"} do
      same(raw.unit["fed-adapted-"..name.."-"..kind.."-50"],nil,engine.." a unit against "..kind..", which nobody deals")
    end
  end
  -- 4 types with 5 steps for 8 units and 2 for the small ones, less the explosions that spitters resist already.
  same(count,4*(8*5+2*2)-2,engine.." adapted units")
  -- The flat part answers many small hits by the size of the animal: the usual bullet is 5, the laser 20. It leaves
  -- fire and heavy blasts alone, and the highest step has none beside that of the parent.
  local function flat(name,kind) return resistance(raw.unit[name],kind).decrease end
  near(flat("fed-adapted-small-biter-laser-50","laser"),0,"a small biter against lasers")
  near(flat("fed-adapted-medium-biter-laser-80","laser"),1.8,"a medium biter against lasers")
  near(flat("fed-adapted-behemoth-biter-laser-80","laser"),3.6,"a behemoth against lasers")
  near(flat("fed-adapted-fed-spitter-5-laser-80","laser"),4.4,"a Nightmare spitter against lasers")
  near(flat("fed-adapted-fed-spitter-5-laser-90","laser"),0,"the highest step against lasers")
  near(flat("fed-adapted-fed-spitter-5-laser-50","laser"),2.8,"a lower step")
  near(flat("fed-adapted-behemoth-biter-physical-80","physical"),12.9,"a behemoth against bullets")
  near(flat("fed-adapted-behemoth-biter-physical-90","physical"),12,"the highest step against bullets")
  near(flat("fed-adapted-behemoth-biter-explosion-90","explosion"),12,"a behemoth against blasts")
  near(flat("fed-adapted-behemoth-biter-fire-90","fire"),0,"a behemoth against fire")
  -- The colors lean to the type, more with each step; the shadow and the opacity stay.
  local function red(name)
    local tint
    for _,layer in ipairs(raw.unit[name].run_animation.layers) do
      if layer.draw_as_shadow then same(layer.tint,nil,name.." shadow") end
      if layer.tint and not layer.tint_as_overlay then tint=layer.tint end
    end
    same(tint.a or tint[4],1,name.." opacity")
    return tint.r or tint[1]
  end
  assert(red("big-biter")<red("fed-adapted-big-biter-laser-25") and red("fed-adapted-big-biter-laser-25")<red("fed-adapted-big-biter-laser-90"),
    "a step against lasers does not show")
  same(raw.unit["fed-adapted-big-biter-laser-90"].icons[1].icon,"__base__/graphics/icons/big-biter.png","the picture of the icon")
  data,settings,mods,table.deepcopy=nil,nil,nil,nil
end
print("PASS the adapted units on 2.0 and 2.1")

-- The types of another mod come in by themselves, with the name the mod gives them, those of the most turrets first, and
-- no more than ten; a type nobody defines and a minor part of a shot are none.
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
  dofile("mod/data.lua")
  dofile("mod/data-final-fixes.lua")
  local types,n={},0
  for name,row in pairs(raw["mod-data"]["fed-roles"].data.units) do
    if row.against and not types[row.against] then types[row.against],n=true,n+1 end
  end
  same(n,adapted.most_types,"types")
  for _,kind in ipairs{"physical","laser","fire","plasma","explosion","odd-1","odd-5"} do assert(types[kind],"no unit against "..kind) end
  assert(not types.impact and not types.gone and not types["odd-6"],"a type too many")
  equal(raw.unit["fed-adapted-big-biter-plasma-50"].localised_name,{"fed-adapted.name",{"entity-name.big-biter"},{"plasma-name"},"50"},"the name")
  equal(raw.unit["fed-adapted-big-biter-odd-1-50"].localised_name[3],{"?",{"damage-type-name.odd-1"},"odd-1"},"a type its mod never named")
  data,settings,mods,table.deepcopy=nil,nil,nil,nil
end
print("PASS the damage types of other mods")
return true
