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
  -- The laser turret has the wire connector of one direction, a base that turns needs four.
  if p.turret_base_has_direction then p.circuit_connector=nil end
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
-- Rampant Arsenal: a gun of 45 tiles, which reaches farther than a scout sees everything.
ammo_turret('qa-long-gun',{range=45})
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

-- Buildings and ground --------------------------------------------------------

local function copy(kind,from,name,fields)
  local p=table.deepcopy(data.raw[kind][from])
  p.name,p.next_upgrade,p.fast_replaceable_group,p.hidden=name,nil,nil,nil
  for key,value in pairs(fields) do p[key]=value end
  data:extend{p}
end
local function box(left,top,right,bottom) return {{left,top},{right,bottom}} end
-- Pyanodon Alternative Energy: an aerial plant. The player sees a combinator; over it lies an energy interface of
-- 11 tiles that a script protects.
copy('constant-combinator','constant-combinator','qa-aerial',{})
copy('electric-energy-interface','electric-energy-interface','qa-aerial-core',{collision_box=box(-5.4,-5.4,5.4,5.4),selection_box=box(0,0,0,0)})
-- KS_Power: a wind turbine that is an energy interface.
copy('electric-energy-interface','electric-energy-interface','qa-wind-plant',{collision_box=box(-1.2,-1.2,1.2,1.2),selection_box=box(-1.5,-1.5,1.5,1.5),
  energy_production='500kW'})
-- Pyanodon Alien Life, Krastorio 2 and Angel's cab: helpers nobody can select, by the field or the box; the
-- flag of old, which the engine takes no notice of.
copy('beacon','beacon','qa-field-helper',{selectable_in_game=false})
local flags=table.deepcopy(data.raw.beacon.beacon.flags)
flags[#flags+1]='not-selectable-in-game'
copy('beacon','beacon','qa-flag-helper',{flags=flags})
copy('beacon','beacon','qa-box-helper',{selection_box=box(0,0,0,0)})
-- Pyanodon Alternative Energy: a solar tower of 20 tiles and more; and a building that lies all but beside its centre,
-- as far as the engine allows (a box has to hold the point of the entity).
copy('container','steel-chest','qa-tower',{collision_box=box(-10.3,-10.3,10.3,10.3),selection_box=box(-10.5,-10.5,10.5,10.5),max_health=2000})
copy('container','steel-chest','qa-aside',{collision_box=box(-0.1,-0.9,2.9,0.9),selection_box=box(-0.1,-1,3,1)})
-- Alien Biomes: trees that units walk through. Krastorio 2: a helper of the type of a rock on a layer of its own.
data:extend{{type='collision-layer',name='qa_helper'}}
copy('tree','tree-01','qa-soft-tree',{collision_mask={layers={item=true,object=true,water_tile=true}}})
copy('simple-entity','big-rock','qa-rock-helper',{collision_mask={layers={qa_helper=true}},collision_box=box(-4.4,-4.4,4.4,4.4)})

-- A mod of several thousand recipes ---------------------------------------------

-- In the variant with Nightmare hatching alone, the one startup setting there is. Each part is made of up to four others, down to ore; every fourth has a
-- second way to it, and every eighth gives plates. The first part goes into a power plant, so the graph of what a
-- player can build keeps them all.
if settings.startup['fed-native-hatching'].value=='nightmare' then
  local lists_categories=mods.base:find('^2%.1')~=nil
  local rows,count={},4000
  local function item(name) return {type='item',name=name,icon='__base__/graphics/icons/iron-plate.png',stack_size=100} end
  local function recipe(name,parts,product,extra)
    local ingredients,seen={},{}
    for _,part in ipairs(parts) do
      if not seen[part] then ingredients[#ingredients+1],seen[part]={type='item',name=part,amount=1},true end
    end
    local r={type='recipe',name=name,ingredients=ingredients,results={{type='item',name=product,amount=1}}}
    -- Bob's library 2.1.0 and Angel's refining 2.0.3: categories beside the first.
    if extra and lists_categories then r.categories={'smelting','crafting'}
    elseif extra then r.category,r.additional_categories='smelting',{'crafting'} end
    rows[#rows+1]=r
  end
  for i=1,count do
    local name='qa-part-'..i
    rows[#rows+1]=item(name)
    local parts={'iron-ore'}
    for _,k in ipairs{2*i,2*i+1,3*i+7} do
      if k<=count then parts[#parts+1]='qa-part-'..k end
    end
    recipe(name,parts,name,i%3==0)
    if i%4==0 then recipe(name..'-again',{'qa-part-'..math.min(count,i+97),'copper-ore'},name) end
    if i%8==0 then recipe(name..'-plate',{name},'iron-plate') end
  end
  -- Bob's Power: a generator that burns fuel, the only power for a laser turret here.
  copy('burner-generator','burner-generator','qa-burner-plant',{})
  rows[#rows+1]=item('qa-burner-plant')
  rows[#rows].place_result='qa-burner-plant'
  recipe('qa-burner-plant',{'qa-part-1'},'qa-burner-plant')
  data:extend(rows)
end
