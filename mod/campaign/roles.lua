-- The Director's own units and the vanilla units they descend from come from this
-- one table: stats, resistances, tints, names and prices. The data stage builds
-- the prototypes from it and the runtime reads what that wrote (fed-roles), so it
-- touches no game state. Callers read the rows it returns and never change them.
local roles={}

-- `biter` and `spitter` are the vanilla units, tiers 1-4, and their Nightmare
-- tier, fed-biter-5 and fed-spitter-5.
roles.ROLES={"scout","biter","spitter"}
-- Evolution at which each tier unlocks (R1, R2).
roles.UNLOCK={0,0.2,0.5,0.9,0.95}

local SIZES={"small","medium","big","behemoth"}
local CHASSIS={scout="biter",biter="biter",spitter="spitter"}

local function r(flat,percent) return {flat=flat,percent=percent} end
local function resists(entry) return entry.flat>0 or entry.percent>0 end

-- The vanilla Nauvis units as base/prototypes/entity/enemies.lua and
-- enemy-constants.lua define them. They anchor tiers 1-4 (R1) and are the
-- rows of the biter's and the spitter's tiers 1-4. A spitter's damage is its
-- damage_modifier.
local VANILLA={
  biter={
    {hp=15,speed=0.2,damage=7,cooldown=35,range=0.5,vision=30,cost=4,scale=0.5,resist={}},
    {hp=75,speed=0.24,damage=15,cooldown=35,range=1,vision=30,cost=20,scale=0.7,
      resist={physical=r(4,10),explosion=r(0,10)}},
    {hp=375,speed=0.23,damage=30,cooldown=35,range=1.5,vision=30,cost=80,scale=1,
      resist={physical=r(8,10),explosion=r(0,10)}},
    {hp=3000,speed=0.3,damage=90,cooldown=50,range=1.5,vision=30,cost=400,scale=1.2,
      resist={physical=r(12,10),explosion=r(12,10)}}},
  spitter={
    {hp=10,speed=0.185,damage=12,cooldown=100,range=13,min_range=10,vision=30,cost=4,scale=0.5,resist={}},
    {hp=50,speed=0.165,damage=24,cooldown=100,range=14,min_range=10,vision=30,cost=12,scale=0.7,
      resist={explosion=r(0,10)}},
    {hp=200,speed=0.15,damage=36,cooldown=100,range=15,min_range=10,vision=30,cost=30,scale=1,
      resist={explosion=r(0,15)}},
    {hp=1500,speed=0.15,damage=60,cooldown=100,range=16,min_range=10,vision=30,cost=200,scale=1.2,
      resist={explosion=r(0,30)}}}
}

-- Tiers 1-4 of the stat table. A field a row leaves out is its anchor's. A
-- scout never joins an attack, so it has no pollution cost, and its bite is
-- there to get it out where walls shut it in: the engine lets a unit tear down what bars
-- its way, and without a bite it stood there for ever. It is well below its anchor's
-- from tier 2 on.
local TIERS={
  scout={
    {hp=15,speed=0.3,damage=7,vision=40,resist={}},
    {hp=60,speed=0.3,damage=10,vision=40,resist={physical=r(2,10)}},
    {hp=240,speed=0.3,damage=15,vision=40,resist={physical=r(4,15),explosion=r(0,10)}},
    {hp=900,speed=0.3,damage=30,vision=40,resist={physical=r(8,20),explosion=r(4,20)}}},
  biter=VANILLA.biter,
  spitter=VANILLA.spitter
}

-- Mask tints: hue = role, lightness falls from tier 1 to 4 (tint1); tier 5 is a
-- near-black tint1 with the role's accent as tint2. Tiers 1-4 take the role's
-- near-black as tint2, so every tier pairs the role's two palette colors and
-- the overlay darkens the edge the way vanilla's tint2 does. The vanilla biters
-- and spitters keep their vanilla tints. An icon tint multiplies the whole picture and
-- not a mask, so it is a light color of the accent's hue, one for all tiers;
-- qa/role_palette.py checks that icons sharing a picture stay apart.
local TINTS={
  scout={"#e4f1f5","#ccdadd","#b6c3c7","#a1adb1","#1d2527",accent="#ccdadd",icon="#c6d4d7"},
  biter={[5]="#292220",accent="#b65946",icon="#ff9a84"},
  spitter={[5]="#25241e",accent="#cc7300",icon="#ffa854"}
}

-- Clutch price per unit in main-bank credits. A scout is paid in recon credits,
-- one at every tier, as in 0.20.
local TIER_PRICE={1,2,3,5,6}
local SCOUT_PRICE=1

local function complete(role,tier,row)
  local anchor=VANILLA[CHASSIS[role]][tier]
  return {hp=row.hp,speed=row.speed or anchor.speed,damage=row.damage,cooldown=row.cooldown or anchor.cooldown,
    range=row.range or anchor.range,min_range=row.min_range or anchor.min_range,vision=row.vision or anchor.vision,
    resist=row.resist,cost=row.cost,scale=anchor.scale}
end

-- R2: tier 5 is tier 4 with 150 % health, 125 % damage and 150 % pollution
-- cost; each resisted damage type gains 10 percentage points, at most 70
-- (R3); flat decreases stay. The scale grows by 1.1 but stays
-- within R6's 1.3, which 1.2 x 1.1 = 1.32 would otherwise exceed.
local function nightmare(four)
  local resist={}
  for kind,entry in pairs(four.resist) do
    resist[kind]=r(entry.flat,resists(entry) and math.min(70,entry.percent+10) or entry.percent)
  end
  return {hp=four.hp*1.5,speed=four.speed,damage=four.damage*1.25,cooldown=four.cooldown,range=four.range,
    min_range=four.min_range,vision=four.vision,resist=resist,cost=four.cost and four.cost*1.5,
    scale=math.min(1.3,four.scale*1.1)}
end

local function unit_name(role,tier)
  if role=="scout" then return "fed-scout-biter-"..tier end
  return tier==5 and "fed-"..role.."-5" or SIZES[tier].."-"..role
end

local rows,names,owners={},{},{}
for _,role in ipairs(roles.ROLES) do
  local tiers,tints={},TINTS[role]
  for tier,row in ipairs(TIERS[role]) do tiers[tier]=complete(role,tier,row) end
  tiers[5]=nightmare(tiers[4])
  names[role]={}
  for tier,row in ipairs(tiers) do
    row.tint1=tints[tier]
    row.tint2=row.tint1 and (tier==5 and tints.accent or tints[5])
    row.icon=row.tint1 and tints.icon
    local name=unit_name(role,tier)
    names[role][tier]=name
    owners[name]={role=role,tier=tier}
  end
  rows[role]=tiers
end

local function find(role,tier)
  local tiers=rows[role]
  return tiers and tiers[tier]
end

-- {hp, speed, damage, cooldown, range, min_range, vision,
-- resist={[type]={flat,percent}}, cost, scale, tint1, tint2, icon}, or nil when
-- the role has no such tier.
function roles.row(role,tier) return find(role,tier) end
function roles.name(role,tier) return find(role,tier) and names[role][tier] end
function roles.of(name)
  local owner=owners[name]
  if owner then return owner.role,owner.tier end
end
function roles.chassis(role) return CHASSIS[role] end
function roles.anchor(role,tier)
  return find(role,tier) and SIZES[math.min(tier,4)].."-"..CHASSIS[role]
end
function roles.price(role,tier)
  if not find(role,tier) then return nil end
  return role=="scout" and SCOUT_PRICE or TIER_PRICE[tier]
end
return roles
