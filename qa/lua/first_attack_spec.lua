-- The first attack of the Director on a new map waits until somebody can answer it (campaign.first_attack):
-- until a force that the enemy fights can make a turret that shoots, a base has heard of one, or an hour
-- has gone by since scouts began to roam. The setting adds a minute before which none leaves.
package.path='mod/?.lua;'..package.path
local first_attack=require('campaign.first_attack')
local budget=require('campaign.wave_budget')

local function entity(name,kind) return {name=name,type=kind,attack_parameters={range=18}} end
prototypes={entity={['gun-turret']=entity('gun-turret','ammo-turret'),['stone-wall']={name='stone-wall',type='wall'},
  ['modded-gun']=entity('modded-gun','electric-turret'),['modded-healer']=entity('modded-healer','electric-turret')},item={},
  mod_data={['fed-turret-priors']={data={kinds={['modded-healer']='support'}}}}}
for name in pairs(prototypes.entity) do prototypes.item[name]={place_result=prototypes.entity[name]} end
local reads=0
-- The engine gives the recipes that have a product of the filter.
prototypes.get_recipe_filtered=function(filters)
  reads=reads+1
  assert(filters[1].filter=='has-product-item' and filters[1].elem_filters[1].filter=='place-result')
  local kinds={}
  for _,row in ipairs(filters[1].elem_filters[1].elem_filters) do
    assert(row.filter=='type')
    kinds[row.type]=true
  end
  assert(kinds['ammo-turret'] and kinds['electric-turret'] and not kinds.wall)
  return {['gun-turret']={products={{type='fluid',name='water'},{type='item',name='gun-turret'}}},
    ['gun-by-other-means']={products={{type='item',name='modded-gun'}}},['a-healer']={products={{type='item',name='modded-healer'}}},
    ['gun-turret-taken-apart']={hidden=true,products={{type='item',name='gun-turret'}}},
    ['gun-turret-salvage']={unlock_results=false,products={{type='item',name='gun-turret'}}}}
end

local enemy,neutral
local function force(index,recipes,friend)
  local list={['stone-wall']={enabled=true},['gun-turret']={enabled=false}}
  for name,enabled in pairs(recipes or {}) do list[name]={enabled=enabled} end
  return {index=index,recipes=list,friend=friend}
end
enemy=force(2,{['gun-turret']=true})
enemy.get_friend=function(other) return other.friend=='friend' end
enemy.get_cease_fire=function(other) return other.friend=='truce' end
neutral=force(3,{['gun-turret']=true})

-- Whether the attack still waits after the update at the tick.
local function waits(o)
  local s={bases={{book={defenses=o.seen or {}}},{book={}}}}
  game={forces={enemy=enemy,neutral=neutral,player=o.player or force(1)},players=o.players or {}}
  local state={grace_until=0}
  first_attack.begin(state)
  local rules=budget.rules{difficulty=o.level or 'hard',exploring=o.exploring,first_attack=o.minute,dynamic_pauses=true,economy={}}
  first_attack.update(state,o.blind or s,o.tick or 600,rules)
  local held=budget.wave_rules(state,rules,o.tick or 600).defense_only
  -- Scouts, colonies and the defence of nests do not wait.
  assert(not budget.defense_only(state,rules,o.tick or 600),'the budget itself is in a pause')
  return held,state,rules
end
local armed=force(1,{['gun-turret']=true})
for label,row in pairs{
  ['no turret anywhere']={true,{}},
  ['no fight and no base yet']={true,{blind={}}},
  ['a map without a player']={false,{player=armed}},
  ['another recipe for a turret']={false,{player=force(1,{['gun-by-other-means']=true})}},
  ['a turret that only heals']={true,{player=force(1,{['a-healer']=true}),seen={{name='modded-healer'}}}},
  ['a hidden recipe that is on from the start']={true,{player=force(1,{['gun-turret-taken-apart']=true})}},
  ['a recipe that unlocks nothing it gives']={true,{player=force(1,{['gun-turret-salvage']=true})}},
  ['one of the players']={false,{players={{force=force(1)},{force=force(5,{['gun-turret']=true})}}}},
  ['the force of nobody']={true,{player=armed,players={{force=force(5)}}}},
  ['a friend of the enemy']={true,{players={{force=force(5,{['gun-turret']=true},'friend')}}}},
  ['a truce']={true,{players={{force=force(5,{['gun-turret']=true},'truce')}}}},
  ['a player of the enemy']={true,{players={{force=enemy}}}},
  ['a neutral player']={true,{players={{force=neutral}}}},
  ['a turret was seen']={false,{seen={{name='gun-turret'}}}},
  ['a wall was seen']={true,{seen={{name='stone-wall'}}}},
  ['a gun of a mod that is gone was seen']={true,{seen={{name='removed-gun'}}}},
  -- An hour after scouts begin to roam: 30 minutes on Hard, 15 on Nightmare, 60 on Medium. Easy, and a
  -- map where nobody may roam, count alike.
  ['Hard, just before']={true,{tick=108000+216000-60}},['Hard']={false,{tick=108000+216000}},
  ['Hard without scouts, just before']={true,{tick=108000+216000-60,exploring='off'}},['Hard without scouts']={false,{tick=108000+216000,exploring='off'}},
  ['Nightmare, just before']={true,{level='nightmare',tick=270000-60}},['Nightmare']={false,{level='nightmare',tick=270000}},
  ['Easy, just before']={true,{level='easy',tick=432000-60}},['Easy']={false,{level='easy',tick=432000}},
  -- The setting.
  ['before the minute']={true,{player=armed,minute=30,tick=30*3600-60}},['at the minute']={false,{player=armed,minute=30,tick=30*3600}},
  ['at the minute without a turret']={true,{minute=30,tick=30*3600}},
} do
  assert(waits(row[2])==row[1],label..': the attack '..(row[1] and 'does not wait' or 'waits'))
end
assert(reads==1,'the recipes were read '..reads..' times')

-- What has begun does not end: the turret may be gone again, and nobody asks any more.
do
  local _,state,rules=waits{seen={{name='gun-turret'}}}
  game.players=nil
  first_attack.update(state,{},1200,rules)
  assert(state.unarmed==nil and not budget.wave_rules(state,rules,1200).defense_only,'the wait began anew')
end
-- A save from before the wait has none, and without a bank nothing waits.
do
  local _,_,rules=waits{}
  assert(not budget.wave_rules({grace_until=0},rules,600).defense_only,'an old save waits')
  rules.first_attack=3600
  assert(budget.wave_rules({grace_until=0},rules,600).defense_only,'the setting does nothing in an old save')
  assert(not budget.wave_rules(nil,rules,600).defense_only)
end
print('PASS the first attack waits until somebody can answer it, and no longer')
