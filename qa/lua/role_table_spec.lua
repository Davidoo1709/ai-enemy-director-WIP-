-- The role table (design 5.3.1, 5.3.2, 5.3.5, 5.4.1 and the 5.5.4 prices).
-- roles.lua loads with nothing but the standard library, so the data stage
-- and the runtime can both read it.
local library={}
for _,key in ipairs{"assert","error","ipairs","next","pairs","select","tonumber","tostring","type","math","string","table"} do
  library[key]=_G[key]
end
setmetatable(library,{__index=function(_,key) error("roles.lua reads the global "..tostring(key),2) end,
  __newindex=function(_,key) error("roles.lua writes the global "..tostring(key),2) end})
local sealed=assert(loadfile("mod/campaign/roles.lua","t",library))()
local roles=require("campaign.roles")

local function same(actual,expected,what)
  assert(actual==expected,what..": got "..tostring(actual)..", want "..tostring(expected))
end
local function near(actual,expected,what)
  assert(type(actual)=="number" and math.abs(actual-expected)<1e-9,what..": got "..tostring(actual)..", want "..tostring(expected))
end
local function maybe(actual,expected,what)
  if expected==nil then same(actual,nil,what) else near(actual,expected,what) end
end
local function joined(types) return table.concat(types,",") end

same(joined(roles.ROLES),"scout,biter,spitter","role ids")
same(joined(roles.UNLOCK),"0,0.2,0.5,0.9,0.95","tier unlocks")
-- The sealed copy builds the same table as the required one.
local function equal(a,b,what)
  if type(a)~="table" or type(b)~="table" then same(a,b,what) return end
  for key,value in pairs(a) do equal(value,b[key],what.."."..tostring(key)) end
  for key in pairs(b) do assert(a[key]~=nil,what.."."..tostring(key).." only in the required copy") end
end
for _,role in ipairs(roles.ROLES) do
  same(sealed.chassis(role),roles.chassis(role),"sealed "..role.." chassis")
  for tier=1,6 do
    local what="sealed "..role.." tier "..tier
    for _,read in ipairs{"name","row","price","anchor"} do
      equal(sealed[read](role,tier),roles[read](role,tier),what.." "..read)
    end
  end
end

local function row(hp,speed,damage,cooldown,range,min_range,cost,resist)
  return {hp=hp,speed=speed,damage=damage,cooldown=cooldown,range=range,min_range=min_range,cost=cost,resist=resist}
end
-- The stat table (design 5.3.2) with tier 5: health, speed, damage (bite, or the
-- spitter's damage_modifier), cooldown, range, min_attack_distance, pollution
-- cost, resistances as {flat, percent}. A scout has a bite of its own, to get out where it is shut
-- in, and never joins an attack, so it has no cost.
local TABLE={
  spitter={
    row(10,.185,12,100,13,10,4,{}),
    row(50,.165,24,100,14,10,12,{explosion={0,10}}),
    row(200,.15,36,100,15,10,30,{explosion={0,15}}),
    row(1500,.15,60,100,16,10,200,{explosion={0,30}}),
    row(2250,.15,75,100,16,10,300,{explosion={0,40}})},
  scout={
    row(15,.3,7,35,.5,nil,nil,{}),
    row(60,.3,10,35,1,nil,nil,{physical={2,10}}),
    row(240,.3,15,35,1.5,nil,nil,{physical={4,15},explosion={0,10}}),
    row(900,.3,30,50,1.5,nil,nil,{physical={8,20},explosion={4,20}}),
    row(1350,.3,37.5,50,1.5,nil,nil,{physical={8,30},explosion={4,30}})},
  biter={
    row(15,.2,7,35,.5,nil,4,{}),
    row(75,.24,15,35,1,nil,20,{physical={4,10},explosion={0,10}}),
    row(375,.23,30,35,1.5,nil,80,{physical={8,10},explosion={0,10}}),
    row(3000,.3,90,50,1.5,nil,400,{physical={12,10},explosion={12,10}}),
    row(4500,.3,112.5,50,1.5,nil,600,{physical={12,20},explosion={12,20}})},
}
-- Visual scale: the anchor's 0.5 / 0.7 / 1.0 / 1.2. Tier 5 is
-- 1.1 times tier 4, at most 1.3 (preflight F11: the behemoth's 1.32 breaks R6).
local SCALE={.5,.7,1,1.2,1.3}

for _,role in ipairs(roles.ROLES) do
  for tier=1,6 do
    local want,got,what=TABLE[role][tier],roles.row(role,tier),role.." tier "..tier
    if not want then
      same(got,nil,what)
    else
      for _,field in ipairs{"hp","speed","damage","cooldown","range"} do near(got[field],want[field],what.." "..field) end
      maybe(got.min_range,want.min_range,what.." min_range")
      maybe(got.cost,want.cost,what.." cost")
      near(got.vision,role=="scout" and 40 or 30,what.." vision")
      near(got.scale,SCALE[tier],what.." scale")
      local count=0
      for kind,entry in pairs(got.resist) do
        local written=want.resist[kind]
        assert(written,what.." resists "..kind.." beyond the stat table")
        same(entry.flat,written[1],what.." "..kind.." flat")
        same(entry.percent,written[2],what.." "..kind.." percent")
        count=count+1
      end
      for _ in pairs(want.resist) do count=count-1 end
      same(count,0,what.." resistance count")
    end
  end
end
same(roles.row("nest",1),nil,"unknown role")

for tier,range in ipairs{13,14,15,16,16} do same(roles.row("spitter",tier).range,range,"spitter range "..tier) end

-- Prices (design 5.5.4); a scout costs one recon credit at every tier.
for role,prices in pairs{scout={1,1,1,1,1},biter={1,2,3,5,6},spitter={1,2,3,5,6}} do
  for tier=1,5 do same(roles.price(role,tier),prices[tier],role.." tier "..tier.." price") end
end

-- The palette (design 5.4.1). Tiers 1-4 set tint1; tier 5 is near-black with
-- the role's accent as tint2. The vanilla biters and
-- spitters keep their vanilla tints. A retuned tint changes here and in
-- roles.lua together.
local PALETTE={
  scout={"#e4f1f5","#ccdadd","#b6c3c7","#a1adb1","#1d2527",accent="#ccdadd"},
  spitter={[5]="#25241e",accent="#cc7300"},
  biter={[5]="#292220",accent="#b65946"},
}
for _,role in ipairs(roles.ROLES) do
  for tier=1,5 do
    local got=roles.row(role,tier)
    if got then
      same(got.tint1,PALETTE[role][tier],role.." tier "..tier.." tint1")
      -- Tiers 1-4 take the role's tier-5 near-black as tint2 (ruling T12-c4).
      local second=PALETTE[role][tier] and (tier==5 and PALETTE[role].accent or PALETTE[role][5])
      same(got.tint2,second,role.." tier "..tier.." tint2")
    end
  end
end

-- Names, owners and anchors: five scouts, the eight vanilla units and the Nightmare tier.
local WANT={scout={"fed-scout-biter-1","fed-scout-biter-2","fed-scout-biter-3","fed-scout-biter-4","fed-scout-biter-5"},
  biter={"small-biter","medium-biter","big-biter","behemoth-biter","fed-biter-5"},
  spitter={"small-spitter","medium-spitter","big-spitter","behemoth-spitter","fed-spitter-5"}}
for role,names in pairs(WANT) do
  local chassis=role=="spitter" and "spitter" or "biter"
  same(roles.chassis(role),chassis,role.." chassis")
  for tier,name in ipairs(names) do
    same(roles.name(role,tier),name,role.." tier "..tier)
    same(joined{roles.of(name)},role..","..tier,name.." owner")
    same(roles.anchor(role,tier),WANT[chassis][math.min(tier,4)],name.." anchor")
  end
end
for _,name in ipairs{"fed-scout-biter","fed-tank-biter-3","fed-artillery-spitter-3","small-worm-turret"} do
  same(roles.of(name),nil,name.." owner")
end
return true
