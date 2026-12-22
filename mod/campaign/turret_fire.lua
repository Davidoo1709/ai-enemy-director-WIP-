-- What a seen turret fires on a wave (spec 5.2.14 point 4): the rate the base observed for its
-- class, else the prior of its prototype. Read by the estimate of a wave (target_order) and by
-- the order of the candidates (wave_targets).
--
-- * A turret that carries its own ammunition (the laser's beam,
--   the flamethrower's stream, the Tesla's chain) takes its prior from the
--   fed-turret-priors mod-data, which the data stage builds from data.raw
--   (turret_priors). It is known unless the table marks it uncertain (its
--   walk missed part of the damage). Every prior counts the strongest damage
--   bonus a force hostile to the enemy holds for that turret and its ammo
--   category (LuaForce turret attack and ammo damage modifiers). Quality is
--   ignored: the prior is the normal quality's. Any other prior is known
--   only when it comes from instant, projectile or artillery damage of the
--   turret's own ammunition, or of the first magazine of an ammo turret:
--   the runtime does not expose a beam, stream or chain reliably, and the
--   first ammunition of a fluid or electric turret's category is a handheld
--   weapon's; nor is one known whose damage lies deeper than the walk
--   reads.
local bases=require('field.bases')
local weapons=require('compat.weapons')
local fire={yardstick='gun-turret',least=0.5,most=4}

-- The prototype types whose final attack result the runtime reads.
local FINAL={projectile=true,['artillery-projectile']=true}
-- The deliveries whose damage the runtime exposes reliably.
local EXPOSED={instant=true,projectile=true,artillery=true}

-- The damage of the TriggerItem arrays into list as {amount, type}:
-- direct effects, nested results, and the attack results of the
-- projectiles, beams and streams they deliver as far as the runtime exposes
-- them (a final attack result only on projectiles), at most 4 levels deep,
-- each carrier once, into walk.hits. A delivery whose damage the runtime
-- does not expose reliably, or an action deeper than that, marks the walk
-- uncertain.
local function damages(actions,walk,depth)
  if not actions then return end
  if depth>4 then
    walk.uncertain=true
    return
  end
  for _,action in ipairs(actions) do
    for _,delivery in ipairs(action.action_delivery or {}) do
      if not EXPOSED[delivery.type] then walk.uncertain=true end
      for _,effect in ipairs(delivery.target_effects or {}) do
        if effect.type=='damage' and effect.damage then
          walk.hits[#walk.hits+1]={amount=effect.damage.amount,type=effect.damage.type}
        elseif effect.type=='nested-result' then damages(effect.action,walk,depth+1) end
      end
      local name=delivery.projectile or delivery.beam or delivery.stream
      local carrier=name and not walk.visited[name] and prototypes.entity[name]
      if carrier then
        walk.visited[name]=true
        damages(carrier.attack_result,walk,depth+1)
        if FINAL[carrier.type] then damages(carrier.final_attack_result,walk,depth+1) end
      end
    end
  end
end

-- A prototype's attack: {hits={{amount, type}}, cooldown, category,
-- uncertain} with its own ammunition, else the first of its category by
-- name, times its damage modifier; nil without attack parameters. Prototypes
-- never change while a map runs, so each is read once.
local attacks={}
function fire.attack(name,proto)
  local known=attacks[name]
  if known~=nil then return known or nil end
  local a=proto.attack_parameters
  local result=false
  if a then
    local walk={hits={},visited={},uncertain=false}
    damages(a.ammo_type and a.ammo_type.action,walk,0)
    local own=#walk.hits>0
    local category=a.ammo_categories and a.ammo_categories[1]
    local first=not own and category and weapons.ammo(category)[1]
    if first then
      local typ=prototypes.item[first.name].get_ammo_type('turret')
      damages(typ and typ.action,walk,0)
    end
    for _,hit in ipairs(walk.hits) do hit.amount=hit.amount*(a.damage_modifier or 1) end
    result={hits=walk.hits,cooldown=a.cooldown,category=category,
      uncertain=#walk.hits==0 or walk.uncertain or not (own or proto.type=='ammo-turret')}
  end
  attacks[name]=result
  return result or nil
end

-- The data-stage priors of turrets that carry their own ammunition, by
-- name; prototypes never change while a map runs, so the table is read once.
local table_priors
local function prior_row(name)
  if table_priors==nil then
    local entry=prototypes.mod_data['fed-turret-priors']
    table_priors=entry and entry.data.turrets or false
  end
  return table_priors and table_priors[name]
end

-- The strongest damage bonus a force hostile to the enemy holds for the
-- turret and the ammo category: (1 + ammo damage modifier) x (1 + turret
-- attack modifier); 1 without such a force.
local function bonus(name,category)
  local enemy,neutral=game.forces.enemy,game.forces.neutral
  local best
  for _,force in pairs(game.forces) do
    if force~=enemy and force~=neutral and not enemy.get_friend(force) and not enemy.get_cease_fire(force) then
      local f=(1+(category and force.get_ammo_damage_modifier(category) or 0))*(1+force.get_turret_attack_modifier(name))
      if not best or f>best then best=f end
    end
  end
  return best or 1
end

-- A seen turret's attack, its data-stage prior or else its prototype's,
-- times the hostile bonus; nil without attack parameters.
local function turret_attack(name,proto)
  local row=prior_row(name) or fire.attack(name,proto)
  if not row then return end
  local factor=bonus(name,row.category)
  local hits={}
  for i,hit in ipairs(row.hits) do hits[i]={amount=hit.amount*factor,type=hit.type} end
  return {hits=hits,cooldown=row.cooldown,prior_known=not row.uncertain}
end

local function raw(hits)
  local total=0
  for _,hit in ipairs(hits) do total=total+hit.amount end
  return total
end

-- The row with the rate the book or notes hold for the class in the field, or nil: none, or
-- one that expired (ruling T37-5).
function fire.observed(held,field,class,tick)
  local row=held[field] and held[field][class]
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

-- What the turret of the class fires as the book knows it at the tick: {hits={{amount, type}},
-- raw=the damage of a volley, per_second=, known=}.
function fire.of(book,name,proto,class,tick)
  local a,row=turret_attack(name,proto),fire.observed(book,'fire',class,tick)
  local hits=a and a.hits or {}
  if row and row.hit then hits=scaled(hits,row.hit) end
  local total=raw(hits)
  return {hits=hits,raw=total,known=row~=nil or a~=nil and a.prior_known,
    per_second=row and row.rate or (a and a.cooldown>0 and total*60/a.cooldown or 0)}
end

-- The damage per second of the turret of the name as the book knows it, or nil.
local function rate(book,name,tick)
  local proto=prototypes.entity[name]
  local shot=proto and fire.of(book,name,proto,weapons.profile(proto,name,proto.type).class,tick)
  return shot and shot.known and shot.per_second or nil
end

-- What a turret of the name fires in gun turrets, as the book knows both at the tick: from
-- half a one to four, in eighths, so that the sum over a line does not depend on the order
-- of its turrets. One whose fire is not known counts as one gun turret.
function fire.weight(book,name,tick)
  if name==fire.yardstick then return 1 end
  local own,gun=rate(book,name,tick),rate(book,fire.yardstick,tick)
  if not (own and gun and gun>0) then return 1 end
  return math.floor(math.max(fire.least,math.min(fire.most,own/gun))*8+0.5)/8
end

return fire
