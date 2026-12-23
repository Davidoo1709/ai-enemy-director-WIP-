-- Synthetic content with the awkward traits of real mods, as numbers and shapes: copies of the game's
-- own prototypes with other values. No code and no file of another mod is in here. Each part names
-- the mod and the version its trait was read in; none of them was played together with this one.

-- Turrets ---------------------------------------------------------------------

data:extend{
  {type='ammo-category',name='qa-trail'},{type='ammo-category',name='qa-repair'},{type='ammo-category',name='qa-shell'},
  {type='trigger-target-type',name='qa-loot'},{type='trigger-target-type',name='qa-air'}}

local function damage(amount,kind) return {type='instant',target_effects={{type='damage',damage={amount=amount,type=kind or 'physical'}}}} end
local function direct(delivery) return {type='direct',action_delivery=delivery} end

local function ammo_turret(name,attack)
  local p=table.deepcopy(data.raw['ammo-turret']['gun-turret'])
  p.name,p.next_upgrade,p.fast_replaceable_group=name,nil,nil
  for key,value in pairs(attack) do p.attack_parameters[key]=value end
  data:extend{p}
end
-- One that fires an instant shot of its own.
local function electric_turret(name,action,attack,fields)
  local p=table.deepcopy(data.raw['electric-turret']['laser-turret'])
  p.name,p.next_upgrade,p.fast_replaceable_group=name,nil,nil
  p.attack_parameters={type='projectile',cooldown=60,range=24,ammo_category='laser',projectile_creation_distance=1.4,
    ammo_type={target_type='entity',energy_consumption='800kJ',action=action}}
  for key,value in pairs(attack or {}) do p.attack_parameters[key]=value end
  for key,value in pairs(fields or {}) do p[key]=value end
  data:extend{p}
end
local function magazine(name,category,action,reach)
  local p=table.deepcopy(data.raw.ammo['firearm-magazine'])
  p.name,p.ammo_category,p.ammo_type=name,category,{action=action,range_modifier=reach}
  data:extend{p}
end

-- Factorio+ 2.9.6: a beam draws the trail of the bullet, the damage beside it is instant.
local trail=table.deepcopy(data.raw.beam['laser-beam'])
trail.name,trail.action='qa-trail',nil
data:extend{trail}
magazine('qa-trail-magazine','qa-trail',{type='direct',action_delivery={{type='beam',beam='qa-trail',max_length=60,duration=10},damage(8)}})
ammo_turret('qa-trail-turret',{ammo_category='qa-trail',cooldown=6,range=42})
-- Rampant Arsenal fork 1.0.4: a shotgun turret, whose shell has twelve pellets.
ammo_turret('qa-shotgun-turret',{ammo_category='shotgun-shell',cooldown=45,range=17,turn_range=0.4,damage_modifier=1.5})
-- Bob's Warfare 2.1.0: a magazine that comes first by its name, is stronger, and needs research.
magazine('qa-acid-magazine','bullet',{type='direct',action_delivery=damage(14,'acid')})
data:extend{{type='recipe',name='qa-acid-magazine',enabled=false,ingredients={{type='item',name='firearm-magazine',amount=1}},
  results={{type='item',name='qa-acid-magazine',amount=1}}}}
ammo_turret('qa-better-gun',{range=19,damage_modifier=1.25})
-- Rampant Arsenal: a turret that sets down a cloud which heals 40 a second.
local cloud=table.deepcopy(data.raw['smoke-with-trigger']['poison-cloud'])
cloud.name,cloud.action_cooldown,cloud.duration,cloud.created_effect='qa-repair-cloud',60,1200,nil
cloud.action={type='area',radius=20,action_delivery=damage(-40)}
data:extend{cloud}
magazine('qa-repair-capsule','qa-repair',direct{type='instant',target_effects={{type='create-entity',entity_name='qa-repair-cloud'}}})
ammo_turret('qa-medic-turret',{ammo_category='qa-repair',cooldown=600,range=22})
-- Angel's Exploration 1.1.0: a turret that aims only at what carries loot, and one against aircraft.
electric_turret('qa-collector',direct(damage(20)),{range=60},{attack_target_mask={'qa-loot'}})
electric_turret('qa-flak',direct(damage(20)),{range=60},{ignore_target_mask={'common','ground-unit'}})
-- Krastorio 2 2.1.5: a laser artillery of 224 tiles that shoots at units, a rocket turret of 80 that has a dead zone
-- of 35 and an arc of a seventh, and a turret whose shot is a script.
electric_turret('qa-laser-artillery',direct(damage(1000,'laser')),{range=224,min_range=32,cooldown=120})
electric_turret('qa-rocket-turret',direct(damage(500,'explosion')),{range=80,min_range=35,turn_range=1/7,cooldown=120},{turret_base_has_direction=true})
electric_turret('qa-script-turret',direct{type='instant',target_effects={{type='script',effect_id='qa-script'}}})
-- Rampant Arsenal: a cannon of 28 tiles with a shell that carries 1.25 times as far, as the game's do.
magazine('qa-long-shell','qa-shell',direct(damage(100)),1.25)
ammo_turret('qa-cannon',{ammo_category='qa-shell',cooldown=60,range=28,min_range=10})
-- A turret for the rockets of the game, with the 36 tiles of the one of Space Age.
ammo_turret('qa-rocket-launcher',{ammo_category='rocket',cooldown=60,range=36})
-- Rampant Arsenal: a wall that heals 60 health a second.
local wall=table.deepcopy(data.raw.wall['stone-wall'])
wall.name,wall.max_health,wall.healing_per_tick='qa-mending-wall',1000,1
-- Laser Fence 2.0.4: beams of one tile that bar the way and strike back at who hits them.
local beam=table.deepcopy(data.raw['simple-entity-with-force']['simple-entity-with-force'])
beam.name,beam.hidden,beam.max_health='qa-fence',nil,500
beam.collision_box={{-0.49,-0.49},{0.49,0.49}}
beam.attack_reaction={{range=3,damage_type='physical',action=direct(damage(5,'laser'))}}
-- What the turrets shoot at: it has no resistance and never dies.
local dummy=table.deepcopy(data.raw.unit['small-biter'])
dummy.name,dummy.max_health,dummy.healing_per_tick,dummy.resistances='qa-dummy',1e7,0,nil
-- One that walks at the pace of a group.
local walker=table.deepcopy(dummy)
walker.name,walker.movement_speed='qa-walker',0.15
data:extend{wall,beam,dummy,walker}
