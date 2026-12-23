-- A data stage with the turrets of the base game and of Space Age, their ammunition, and a few
-- odd ones of nobody's mod. Shapes and numbers copy the prototypes of 2.0.77 and 2.1.28, which are
-- alike in these (data/base/prototypes/entity/turrets.lua, beams.lua, fire.lua, item.lua;
-- data/space-age/prototypes/entity/turrets.lua, beams.lua, active-triggers.lua, item.lua).
local function damage(amount,kind)
  return {type='instant',target_effects={{type='damage',damage={amount=amount,type=kind}}}}
end
-- A magazine whose shot repeats so many times, and carries so many times as far as the gun.
local function ammo(category,delivery,count,reach)
  return {type='ammo',ammo_category=category,ammo_type={range_modifier=reach,
    action={type='direct',repeat_count=count,action_delivery=delivery}}}
end
local function recipe(name,part)
  return {ingredients={{type='item',name=part,amount=1}},results={{type='item',name=name,amount=1}}}
end
return function()
  return {
    ['electric-turret']={
      ['laser-turret']={type='electric-turret',name='laser-turret',attack_parameters={type='beam',cooldown=40,range=24,
        damage_modifier=2,ammo_category='laser',ammo_type={energy_consumption='800kJ',
          action={type='direct',action_delivery={type='beam',beam='laser-beam',max_length=24,duration=40}}}}},
      ['tesla-turret']={type='electric-turret',name='tesla-turret',attack_parameters={type='beam',cooldown=120,range=30,
        ammo_category='tesla',ammo_type={energy_consumption='12MJ',action={type='direct',action_delivery={type='instant',
          target_effects={
            {type='nested-result',action={type='direct',action_delivery={type='chain',chain='chain-tesla-turret-chain'}}},
            {type='nested-result',action={type='direct',action_delivery={type='beam',beam='chain-tesla-turret-beam-start',
              duration=30}}}}}}}}},
      -- A modded beam the engine triggers every damage interval.
      ['pulse-turret']={type='electric-turret',name='pulse-turret',attack_parameters={cooldown=60,
        ammo_type={action={type='direct',action_delivery={type='beam',beam='pulse-beam',duration=60}}}}},
      -- A modded turret that only sets fire, slowly.
      ['torch-turret']={type='electric-turret',name='torch-turret',attack_parameters={cooldown=600,
        ammo_type={action={type='direct',action_delivery={type='instant',target_effects={
          {type='create-sticker',sticker='spark'},{type='create-fire',entity_name='ember'}}}}}}},
      -- A modded turret whose ammunition deals no damage.
      ['light-turret']={type='electric-turret',name='light-turret',attack_parameters={cooldown=60,
        ammo_type={action={type='direct',action_delivery={type='instant',target_effects={{type='create-sticker',sticker='slime'}}}}}}}},
    ['fluid-turret']={
      ['flamethrower-turret']={type='fluid-turret',name='flamethrower-turret',attack_parameters={type='stream',cooldown=4,
        range=30,fluids={{type='crude-oil'},{type='heavy-oil',damage_modifier=1.05},{type='light-oil',damage_modifier=1.1}},
        ammo_category='flamethrower',ammo_type={action={type='direct',
          action_delivery={type='stream',stream='flamethrower-fire-stream'}}}}},
      ['oil-turret']={type='fluid-turret',name='oil-turret',attack_parameters={cooldown=10,fluids={{type='light-oil',
        damage_modifier=1.5}},ammo_type={action={type='direct',action_delivery={type='stream',stream='flamethrower-fire-stream'}}}}}},
    turret={
      -- A modded rocket emplacement: a projectile with a final explosion.
      ['rocket-emplacement']={type='turret',name='rocket-emplacement',attack_parameters={cooldown=30,ammo_categories={'rocket'},
        ammo_type={action={type='direct',action_delivery={type='projectile',projectile='test-rocket'}}}}}},
    ['ammo-turret']={
      ['gun-turret']={type='ammo-turret',name='gun-turret',attack_parameters={cooldown=6,range=18,ammo_category='bullet'}},
      ['rocket-turret']={type='ammo-turret',name='rocket-turret',attack_parameters={cooldown=120,range=36,min_range=15,ammo_category='rocket'}},
      ['railgun-turret']={type='ammo-turret',name='railgun-turret',attack_parameters={cooldown=170,range=40,min_range=3.5,turn_range=.2,
        ammo_category='railgun'}}},
    ammo={
      ['firearm-magazine']=ammo('bullet',damage(5,'physical')),
      ['piercing-rounds-magazine']=ammo('bullet',damage(8,'physical')),
      ['uranium-rounds-magazine']=ammo('bullet',damage(24,'physical')),
      ['railgun-ammo']=ammo('railgun',damage(10000,'physical')),
      ['shotgun-shell']=ammo('shotgun-shell',{type='projectile',projectile='shotgun-pellet'},12),
      rocket=ammo('rocket',{type='projectile',projectile='rocket'}),
      ['explosive-rocket']=ammo('rocket',{type='projectile',projectile='explosive-rocket'}),
      ['atomic-bomb']=ammo('rocket',{type='projectile',projectile='atomic-rocket'},nil,1.5)},
    recipe={
      ['firearm-magazine']=recipe('firearm-magazine','iron-plate'),
      ['piercing-rounds-magazine']=recipe('piercing-rounds-magazine','firearm-magazine'),
      ['uranium-rounds-magazine']=recipe('uranium-rounds-magazine','piercing-rounds-magazine'),
      ['shotgun-shell']=recipe('shotgun-shell','copper-plate'),
      ['railgun-ammo']=recipe('railgun-ammo','copper-cable'),
      rocket=recipe('rocket','explosives'),['explosive-rocket']=recipe('explosive-rocket','rocket'),
      ['atomic-bomb']=recipe('atomic-bomb','uranium-235'),
      -- A recycler gives nobody a magazine.
      ['piercing-rounds-magazine-recycling']={hidden=true,ingredients={{type='item',name='piercing-rounds-magazine',amount=1}},
        results={{type='item',name='firearm-magazine',amount=1}}}},
    beam={
      ['laser-beam']={type='beam',name='laser-beam',damage_interval=20,action_triggered_automatically=false,
        action={type='direct',action_delivery=damage(10,'laser')}},
      ['chain-tesla-turret-beam-start']={type='beam',name='chain-tesla-turret-beam-start',damage_interval=20,
        action_triggered_automatically=false,action={type='direct',action_delivery=damage(120,'electric')}},
      ['chain-tesla-turret-beam-bounce']={type='beam',name='chain-tesla-turret-beam-bounce',damage_interval=20,
        action_triggered_automatically=false,action={type='direct',action_delivery=damage(120,'electric')}},
      ['pulse-beam']={type='beam',name='pulse-beam',damage_interval=20,action_triggered_automatically=true,
        action={type='direct',action_delivery=damage(4,'electric')}}},
    ['chain-active-trigger']={['chain-tesla-turret-chain']={type='chain-active-trigger',name='chain-tesla-turret-chain',
      max_jumps=10,action={type='direct',action_delivery={type='beam',beam='chain-tesla-turret-beam-bounce',duration=30}}}},
    sticker={['fire-sticker']={type='sticker',name='fire-sticker',duration_in_ticks=1800,damage_interval=10,
      damage_per_tick={amount=1000/60,type='fire'}},
      spark={type='sticker',name='spark',duration_in_ticks=50,damage_interval=5,damage_per_tick={amount=1,type='fire'}},
      slime={type='sticker',name='slime',duration_in_ticks=50}},
    fire={['fire-flame']={type='fire',name='fire-flame',damage_per_tick={amount=13/60,type='fire'},maximum_damage_multiplier=6,
      damage_multiplier_increase_per_added_fuel=1,damage_multiplier_decrease_per_tick=0.005,initial_lifetime=120},
      ember={type='fire',name='ember',damage_per_tick={amount=0.25,type='fire'},maximum_damage_multiplier=6,initial_lifetime=120}},
    stream={['flamethrower-fire-stream']={type='stream',name='flamethrower-fire-stream',particle_spawn_interval=2,
      particle_spawn_timeout=8,
      action={{type='area',radius=2.5,action_delivery={type='instant',target_effects={{type='create-sticker',sticker='fire-sticker'},
        {type='damage',damage={amount=3,type='fire'}}}}},
        {type='direct',action_delivery={type='instant',target_effects={{type='create-fire',entity_name='fire-flame'}}}}}}},
    projectile={
      ['shotgun-pellet']={type='projectile',name='shotgun-pellet',action={type='direct',action_delivery=damage(5,'physical')}},
      rocket={type='projectile',name='rocket',turn_speed=0.003,action={type='direct',action_delivery=damage(200,'explosion')}},
      ['explosive-rocket']={type='projectile',name='explosive-rocket',turn_speed=0.003,action={type='direct',action_delivery={type='instant',target_effects={
        {type='damage',damage={amount=50,type='explosion'}},
        {type='nested-result',action={type='area',radius=3.5,action_delivery=damage(100,'explosion')}}}}}},
      -- The bomb sends its waves out from there; what they deal stands here for all of them.
      ['atomic-rocket']={type='projectile',name='atomic-rocket',turn_speed=0.003,action={type='direct',action_delivery=damage(900,'explosion')}},
      ['test-rocket']={type='projectile',name='test-rocket',
      action={type='direct',action_delivery=damage(10,'physical')},
      final_action={type='area',radius=3,action_delivery=damage(40,'explosion')}}},
  }
end
