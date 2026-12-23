-- Turret damage priors (ruling T19-priors): the data stage reads the damage
-- of every turret that carries its own ammunition from data.raw into the
-- fed-turret-priors mod-data, the same table on every machine.
package.path='mod/?.lua;'..package.path
local priors=require('campaign.turret_priors')

local raw=dofile('qa/lua/turret_raw.lua')
local function damage(amount,kind)
  return {type='instant',target_effects={{type='damage',damage={amount=amount,type=kind}}}}
end

local function row(table,name) return table.turrets[name] end
local function hits(r)
  local out={}
  for i,h in ipairs(r.hits) do out[i]=h.type..'='..string.format('%.4g',h.amount) end
  return table.concat(out,',')
end

do
  local built=priors.build(raw())
  -- Laser: one beam hit of 10 per shot (the engine triggers it with the
  -- shot), times the damage modifier 2, every 40 ticks.
  local laser=row(built,'laser-turret')
  assert(laser and hits(laser)=='laser=20' and laser.cooldown==40 and laser.category=='laser','laser '..tostring(laser and hits(laser)))
  -- Tesla: the start beam, 120 electric. The chain only jumps on to other
  -- targets (measured in both engines: one hit of 120 per shot).
  assert(hits(row(built,'tesla-turret'))=='electric=120' and row(built,'tesla-turret').uncertain==nil,
    'tesla '..hits(row(built,'tesla-turret')))
  -- A beam triggered every damage interval: 60 / 20 = 3 hits per shot.
  assert(hits(row(built,'pulse-turret'))=='electric=12','pulse '..hits(row(built,'pulse-turret')))
  -- Flamethrower, per shot of 4 ticks with the first fluid (crude oil, no
  -- modifier), as measured in both engines: the sticker's 16.67 every 10
  -- ticks, 3 from each of the two particles the stream spawns, and the ground
  -- fire at its full multiplier, 13 / 60 x 6 per tick. Together 268 a second.
  local flame=row(built,'flamethrower-turret')
  assert(hits(flame)=='fire=6.667,fire=6,fire=5.2' and flame.cooldown==4 and flame.category=='flamethrower' and not flame.uncertain,
    'flamethrower '..hits(flame))
  -- Every 10 ticks the stream spawns only until its timeout of 8 ticks; the
  -- fluid's modifier 1.5 counts for all three.
  assert(hits(row(built,'oil-turret'))=='fire=25,fire=18,fire=19.5','oil '..hits(row(built,'oil-turret')))
  -- A sticker and a fire that end before the next shot count their own time
  -- once, and a fire no fuel strengthens burns at its base damage.
  assert(hits(row(built,'torch-turret'))=='fire=10,fire=30','torch '..hits(row(built,'torch-turret')))
  -- A projectile's action and its final action; the first ammo category.
  local rocket=row(built,'rocket-emplacement')
  assert(hits(rocket)=='physical=10,explosion=40' and rocket.category=='rocket','rocket '..hits(rocket))
  -- Ammo turrets take their damage from magazines; a turret whose ammunition
  -- deals no damage has no prior.
  assert(row(built,'gun-turret')==nil and row(built,'light-turret')==nil,'a turret without own damage has a prior')
  -- The same data stage builds the same table.
  local again=priors.build(raw())
  for name,r in pairs(built.turrets) do
    assert(hits(again.turrets[name])==hits(r) and again.turrets[name].cooldown==r.cooldown,name..' differs between builds')
  end
  assert(next(priors.build({}).turrets)==nil,'a data stage without turrets has priors')
end
print('PASS the data stage reads the damage of turrets that carry their own ammunition')

-- A walk that misses part of the damage marks its row uncertain: a delivery
-- it does not follow, a carrier the data stage does not hold, or results
-- nested deeper than it goes. A carrier it follows to the end never does,
-- and carriers of different types may share a name.
do
  local function own(...) return {type='turret',attack_parameters={cooldown=30,ammo_type={action={type='direct',action_delivery={...}}}}} end
  local function nested(depth)
    local delivery=damage(7,'fire')
    for _=1,depth do
      delivery={type='instant',target_effects={{type='nested-result',action={type='direct',action_delivery=delivery}}}}
    end
    return delivery
  end
  local built=priors.build{
    turret={
      odd=own(damage(5,'physical'),{type='flame-thrower'}),
      missing=own(damage(5,'physical'),{type='projectile',projectile='gone'}),
      unstuck=own(damage(5,'physical'),{type='instant',target_effects={type='create-sticker',sticker='gone'}}),
      deep=own(damage(5,'physical'),nested(7)),
      shallow=own(damage(5,'physical'),nested(6)),
      twins=own({type='stream',stream='twin'},{type='beam',beam='twin'}),
      again=own({type='beam',beam='twin'},{type='beam',beam='twin'})},
    stream={twin={action={type='direct',action_delivery=damage(3,'fire')}}},
    beam={twin={action={type='direct',action_delivery=damage(4,'electric')}}}}
  for _,name in ipairs{'odd','missing','deep','unstuck'} do
    assert(hits(row(built,name))=='physical=5' and row(built,name).uncertain==true,name..' is not uncertain')
  end
  assert(hits(row(built,'shallow'))=='physical=5,fire=7' and row(built,'shallow').uncertain==nil,'shallow is uncertain')
  assert(hits(row(built,'twins'))=='fire=3,electric=4' and row(built,'twins').uncertain==nil,
    'a beam was taken for the stream of its name: '..hits(row(built,'twins')))
  assert(hits(row(built,'again'))=='electric=4' and row(built,'again').uncertain==nil,'a carrier counted twice')
  for name,r in pairs(priors.build(raw()).turrets) do assert(r.uncertain==nil,name..' is uncertain') end
end
print('PASS a prior that misses part of the damage is marked uncertain')

-- The runtime reads the table only from mod-data: no runtime module loads
-- the data-stage builder.
do
  for _,path in ipairs{'mod/campaign/target_order.lua','mod/control.lua'} do
    local file=assert(io.open(path,'rb'))
    local text=file:read('*a')
    file:close()
    assert(not text:find("require%s*%(?%s*[\"'][^\"']*turret_priors"),path..' loads the data-stage priors')
  end
  local file=assert(io.open('mod/data-final-fixes.lua','rb'))
  local text=file:read('*a')
  file:close()
  assert(text:find('name="fed-turret-priors",data=require("campaign.turret_priors").build(data.raw)',1,true),
    'data-final-fixes does not publish the priors')
end
print('PASS the priors reach the runtime only as fed-turret-priors mod-data')
