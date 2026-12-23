-- What a seen turret fires on a wave (spec 5.2.14 point 4): the rate the base observed for its
-- kind (defences.key), else the prior of its prototype. Read by the estimate of a wave (target_order) and by
-- the order of the candidates (wave_targets).
--
-- * The prior comes from the fed-turret-priors mod-data, which the data stage builds from
--   data.raw (turret_priors): the runtime does not expose a beam, stream or chain reliably. A
--   turret that carries its own ammunition (the laser's beam, the flamethrower's stream, the
--   Tesla's chain) has one row there, an ammo turret one for each magazine it may be loaded
--   with. Nobody looks into the magazine: it counts as loaded with the weakest one that a
--   hostile force can make, a plain one before one that improves on it, and the gun turret
--   of the base game with the firearm magazine. What hits a unit tells the rest.
-- * Every prior counts the research of the force hostile to the enemy that makes the most of that
--   turret and its ammo category: the damage bonus of a hit (LuaForce turret attack and ammo
--   damage modifiers), and the shooting speed, which shortens the pause between two shots and
--   leaves the hits as they are, so that resistances take their part of each. An observed rate holds
--   both already. Quality is ignored: the prior is the normal quality's.
-- * A turret that does no damage has no fire. One whose damage nobody can read (its walk
--   missed a part, or a script deals it) counts as two gun turrets until it was seen
--   firing, and is not known.
local bases=require('field.bases')
local defences=require('compat.defences')
local fire={yardstick='gun-turret',magazine='firearm-magazine',guess=2,least=0.5,most=4}

-- The damage of the TriggerItem arrays into the list as {amount, type}: direct effects, nested
-- results, and the attack results of the projectiles, beams and streams they deliver as far as
-- the runtime exposes them, at most 4 levels deep, each carrier once.
local function damages(actions,hits,visited,depth)
  if not actions or depth>4 then return end
  for _,action in ipairs(actions) do
    for _,delivery in ipairs(action.action_delivery or {}) do
      for _,effect in ipairs(delivery.target_effects or {}) do
        if effect.type=='damage' and effect.damage then
          hits[#hits+1]={amount=effect.damage.amount,type=effect.damage.type}
        elseif effect.type=='nested-result' then damages(effect.action,hits,visited,depth+1) end
      end
      local name=delivery.projectile or delivery.beam or delivery.stream
      local carrier=name and not visited[name] and prototypes.entity[name]
      if carrier then
        visited[name]=true
        damages(carrier.attack_result,hits,visited,depth+1)
        if carrier.type=='projectile' then damages(carrier.final_attack_result,hits,visited,depth+1) end
      end
    end
  end
end

-- The attack of a unit: {hits={{amount, type}}, cooldown} times its damage modifier; nil without
-- attack parameters. Prototypes never change while a map runs, so each is read once.
local attacks={}
function fire.attack(name,proto)
  local known=attacks[name]
  if known~=nil then return known or nil end
  local a=proto.attack_parameters
  local result=false
  if a then
    local hits={}
    damages(a.ammo_type and a.ammo_type.action,hits,{},0)
    for _,hit in ipairs(hits) do hit.amount=hit.amount*(a.damage_modifier or 1) end
    result={hits=hits,cooldown=a.cooldown}
  end
  attacks[name]=result
  return result or nil
end

local function raw(hits)
  local total=0
  for _,hit in ipairs(hits) do total=total+hit.amount end
  return total
end

-- The forces hostile to the enemy.
local function hostile()
  local enemy,neutral,list=game.forces.enemy,game.forces.neutral,{}
  for _,force in pairs(game.forces) do
    if force~=enemy and force~=neutral and not enemy.get_friend(force) and not enemy.get_cease_fire(force) then list[#list+1]=force end
  end
  return list
end

-- How many times the damage of a hit and how many times as fast the force fires the turret with the ammo
-- category that gets the most out of both: (1 + ammo damage modifier) x (1 + turret attack
-- modifier), and 1 + gun speed modifier; 1 and 1 without a force.
local function bonus(forces,name,category)
  local damage,speed=1,1
  for i,force in ipairs(forces) do
    local d=(1+(category and force.get_ammo_damage_modifier(category) or 0))*(1+force.get_turret_attack_modifier(name))
    local v=1+(category and force.get_gun_speed_modifier(category) or 0)
    if i==1 or d*v>damage*speed then damage,speed=d,v end
  end
  return damage,speed
end

-- One of the forces can make the item. A mod whose data stage ran after ours may have taken a recipe away.
local function makes(forces,item)
  for _,name in ipairs(defences.shots().made[item]) do
    for _,force in ipairs(forces) do
      local recipe=force.recipes[name]
      if recipe and recipe.enabled then return true end
    end
  end
  return false
end

-- The magazine a turret counts as loaded with. The rows come sorted by item, so ties go to the
-- first by name.
local function magazine(forces,name,rows)
  local best
  for _,row in ipairs(rows) do
    if name==fire.yardstick and row.item==fire.magazine then return row end
    local own={row=row,made=makes(forces,row.item),damage=raw(row.hits)}
    local first=not best
    if best and own.made~=best.made then first=own.made
    elseif best and row.improved~=best.row.improved then first=not row.improved
    elseif best then first=own.damage<best.damage end
    if first then best=own end
  end
  return best.row
end

-- A seen turret's attack, the prior of its shot with the hostile bonus.
local function turret_attack(name)
  local shots,forces=defences.shots(),hostile()
  local rows=shots.magazines and shots.magazines[name]
  local row=rows and magazine(forces,name,rows) or shots.turrets and shots.turrets[name]
  if not row then return {hits={},cooldown=0,prior_known=defences.fireless(name)} end
  local factor,speed=bonus(forces,name,row.category)
  local hits={}
  for i,hit in ipairs(row.hits) do hits[i]={amount=hit.amount*factor,type=hit.type} end
  return {hits=hits,cooldown=row.cooldown/speed,prior_known=not row.uncertain}
end

-- The row with the rate the book or notes hold in the field by the key (defences.key), or nil: none, or
-- one that expired (ruling T37-5).
function fire.observed(held,field,key,tick)
  local row=held[field] and held[field][key]
  return row and tick-row.tick<=bases.memory_ticks and row or nil
end

-- The hits of a volley at the mean damage of a hit as observed, in the shares of the types
-- they have.
local function scaled(hits,mean)
  local total=raw(hits)
  if total==0 then return hits end
  local list={}
  for i,hit in ipairs(hits) do list[i]={amount=hit.amount*mean*#hits/total,type=hit.type} end
  return list
end

-- What the turret of the prototype fires as the book knows it at the tick: {hits={{amount, type}},
-- raw=the damage of a volley, per_second=, known=}.
function fire.of(book,name,proto,tick)
  local a,row=turret_attack(name),fire.observed(book,'fire',defences.key(name,proto),tick)
  local hits,known=a.hits,row~=nil or a.prior_known
  if row and row.hit then hits=scaled(hits,row.hit) end
  local total=raw(hits)
  local per_second=row and row.rate or a.cooldown>0 and total*60/a.cooldown or 0
  if not known then per_second=name~=fire.yardstick and fire.guess*(fire.rate(book,fire.yardstick,tick) or 0) or 0 end
  return {hits=hits,raw=total,known=known,per_second=per_second}
end

-- The damage per second of the turret of the name as the book knows it, or nil: no loaded mod
-- defines it.
function fire.rate(book,name,tick)
  local proto=prototypes.entity[name]
  return proto and fire.of(book,name,proto,tick).per_second
end

-- What a turret of the name fires in gun turrets, as the book knows both at the tick: from
-- half a one to four, in eighths, so that the sum over a line does not depend on the order
-- of its turrets.
function fire.weight(book,name,tick)
  if name==fire.yardstick then return 1 end
  local own,gun=fire.rate(book,name,tick),fire.rate(book,fire.yardstick,tick)
  if not (own and gun and gun>0) then return 1 end
  return math.floor(math.max(fire.least,math.min(fire.most,own/gun))*8+0.5)/8
end

return fire
