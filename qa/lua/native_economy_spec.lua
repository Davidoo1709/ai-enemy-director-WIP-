-- Factorio map settings sections are live proxies, including both range bounds.
local ok, pacing = pcall(require, 'campaign.native_economy')
assert(ok, 'native difficulty pacing is missing')
local cost = 'enemy_attack_pollution_consumption_modifier'
local fields = {pollution={enabled=true,[cost]=2,ageing=4},
  enemy_expansion={enabled=true,min_expansion_cooldown=100,max_expansion_cooldown=300,settler_group_min_size=10}}
local penalty,subsequent = 'general_entity_collision_penalty','general_entity_subsequent_collision_penalty'
fields.path_finder={[penalty]=10,[subsequent]=3,max_clients_to_accept_any_new_request=10}
local writes = 0
local map = setmetatable({}, {
  __index=function(_,k) return setmetatable({}, {
    __index=fields[k], __newindex=function(_,field,v)
      fields[k][field]=v
      if k=='enemy_expansion' then assert(fields[k].min_expansion_cooldown<=fields[k].max_expansion_cooldown) end
      writes=writes+1
    end}) end,
  __newindex=function() error('a live engine proxy cannot be written back as a Lua dictionary') end
})
local nauvis = {peaceful_mode=false,no_enemies_mode=false}
storage={}
game={surfaces={nauvis=nauvis},map_settings=map}
local options={enabled=true,recruitment='free-units',native_map_pacing=false,difficulty='hard'}
local function apply(difficulty)
  options.difficulty=difficulty
  pacing.sync(options)
end
local function check(c,lo,hi)
  assert(math.abs(fields.pollution[cost]-c)<1e-9)
  assert(fields.enemy_expansion.min_expansion_cooldown==lo and fields.enemy_expansion.max_expansion_cooldown==hi)
  assert(fields.pollution.ageing==4 and fields.enemy_expansion.settler_group_min_size==10)
end
apply('hard')
assert(writes==0)
options.native_map_pacing=true
apply('easy')
check(2.5,125,375)
local before=writes
apply('easy')
assert(writes==before,'reapplying compounded or rewrote preset')
apply('hard')
check(1.6,80,240)
apply('nightmare')
check(1.2,60,180)
apply('medium')
check(2,100,300)
apply('hard')
nauvis.peaceful_mode=true
apply('hard')
check(2,100,300)
nauvis.no_enemies_mode=true
nauvis.peaceful_mode=false
apply('nightmare')
check(2,100,300)
nauvis.no_enemies_mode=false
options.enabled=false
apply('nightmare')
check(2,100,300)
options.enabled=true
options.recruitment='none'
apply('nightmare')
check(2,100,300)
options.recruitment='free-units'
fields.enemy_expansion.enabled=false
apply('hard')
check(1.6,100,300)
fields.pollution.enabled=false
apply('nightmare')
check(2,100,300)
fields.enemy_expansion.enabled=true
fields.pollution.enabled=true
apply('hard')
fields.pollution[cost]=7
fields.enemy_expansion.min_expansion_cooldown=95
apply('nightmare')
-- Keep an external edit; release only the still-owned end of the timer range.
check(7,95,300)
apply('easy')
check(7,95,300)
nauvis.peaceful_mode=true
apply('hard')
nauvis.peaceful_mode=false
apply('hard')
check(7,95,300)
nauvis.no_enemies_mode=true
apply('hard')
nauvis.no_enemies_mode=false
apply('medium')
apply('nightmare')
check(7,95,300)
options.native_map_pacing=false
apply('medium')
check(7,95,300)
options.native_map_pacing=true
apply('nightmare')
check(4.2,57,180)
options.native_map_pacing=false
apply('nightmare')
check(7,95,300)
-- A conflict for only one subsystem leaves the other free to resume.
options.native_map_pacing=true
apply('hard')
fields.pollution[cost]=9
apply('medium')
check(9,95,300)
apply('hard')
check(9,76,240)
options.native_map_pacing=false
apply('hard')
check(9,95,300)
fields.pollution[cost]=7
-- A changed lower bound can exceed the original upper bound. Preserve the
-- externally chosen range when restoring its other half would invert it.
fields.enemy_expansion.min_expansion_cooldown=150
fields.enemy_expansion.max_expansion_cooldown=160
options.native_map_pacing=true
apply('easy')
fields.enemy_expansion.min_expansion_cooldown=195
options.native_map_pacing=false
apply('medium')
check(7,195,200)
-- Path penalty. The Director lifts the price of going through an entity so that units
-- walk round rocks and short walls. It owns that one value, apart from the pacing above.
local function priced(value)
  assert(fields.path_finder[penalty]==value,'path penalty is '..fields.path_finder[penalty]..', not '..value)
  assert(fields.path_finder[subsequent]==3 and fields.path_finder.max_clients_to_accept_any_new_request==10,
    'a field the Director does not own was written')
end
options.native_pathing=false
options.native_map_pacing=false
options.difficulty='hard'
storage={}
fields.pollution[cost]=2
fields.enemy_expansion.min_expansion_cooldown,fields.enemy_expansion.max_expansion_cooldown=100,300
before=writes
pacing.sync(options)
assert(writes==before and storage.fed_native_pathing==nil and not pacing.engaged(options),'path penalty written while off')
-- A 0.32 save holds pacing state but no path state: the first sync after the update lends the value.
options.native_pathing=true
assert(pacing.engaged(options))
for series,prices in pairs{['2.1.28']={easy=10,medium=30,hard=100,nightmare=300},
    ['2.0.77']={easy=10,medium=100,hard=300,nightmare=1000}} do
  script={active_mods={base=series}}
  for _,difficulty in ipairs{'easy','medium','hard','nightmare'} do
    apply(difficulty)
    priced(prices[difficulty])
  end
  before=writes
  apply('nightmare')
  assert(writes==before,'reapplying rewrote the path penalty')
  options.native_pathing=false
  apply('nightmare')
  priced(10)
  assert(storage.fed_native_pathing==nil,'the path state outlived the setting')
  options.native_pathing=true
end
script={active_mods={base='2.1.28'}}
-- Every condition that ends the lending gives the saved value back, and only that value.
apply('hard')
priced(100)
apply('easy')
priced(10)
apply('hard')
options.enabled=false
apply('hard')
priced(10)
options.enabled=true
apply('hard')
priced(100)
options.recruitment='none'
apply('hard')
priced(10)
options.recruitment='free-units'
nauvis.peaceful_mode=true
apply('hard')
priced(10)
nauvis.peaceful_mode=false
nauvis.no_enemies_mode=true
apply('hard')
priced(10)
nauvis.no_enemies_mode=false
apply('hard')
priced(100)
-- A foreign write is kept and the Director yields until the setting is switched off and on.
fields.path_finder[penalty]=55
apply('nightmare')
priced(55)
apply('easy')
priced(55)
options.native_pathing=false
assert(pacing.engaged(options),'a yielded path penalty is no longer watched')
apply('hard')
priced(55)
assert(storage.fed_native_pathing==nil and not pacing.engaged(options))
options.native_pathing=true
apply('hard')
priced(100)
options.native_pathing=false
apply('hard')
priced(55)
-- A map that already sets its own price: the base is kept and never lowered.
fields.path_finder[penalty]=20
options.native_pathing=true
apply('hard')
priced(100)
apply('medium')
priced(30)
options.native_pathing=false
apply('medium')
priced(20)
fields.path_finder[penalty]=500
options.native_pathing=true
apply('hard')
priced(500)
options.native_pathing=false
apply('hard')
priced(500)
fields.path_finder[penalty]=10
-- Pacing and path penalty own different things. Switching one never moves what the other lent.
options.native_pathing=true
options.native_map_pacing=true
apply('hard')
priced(100)
check(1.6,80,240)
options.native_map_pacing=false
apply('hard')
priced(100)
check(2,100,300)
options.native_map_pacing=true
apply('hard')
options.native_pathing=false
apply('hard')
priced(10)
check(1.6,80,240)
options.native_pathing=true
apply('hard')
-- Pacing yields to a foreign write; the path penalty goes on, and the other way round.
fields.pollution[cost]=9
apply('nightmare')
priced(300)
check(9,60,180)
options.native_map_pacing=false
apply('nightmare')
check(9,100,300)
priced(300)
fields.path_finder[penalty]=77
options.native_map_pacing=true
apply('hard')
priced(77)
check(7.2,80,240)
options.native_pathing=false
options.native_map_pacing=false
apply('hard')
priced(77)
check(9,100,300)
fields.path_finder[penalty]=10
fields.pollution[cost]=2
assert(storage.fed_native_pathing==nil and storage.fed_native_map_pacing==nil)
print('PASS path penalty follows difficulty and engine series, yields, and is independent of pacing')
-- The startup setting changes just the two base prototypes. Real engine
-- timings and independent startup/runtime switches are covered by the probe.
local spawners={['biter-spawner']={spawning_cooldown={360,120}},['spitter-spawner']={spawning_cooldown={480,100}},
  ['unrelated-spawner']={spawning_cooldown={600,100}}}
pacing.hatching(spawners,'map-default')
assert(spawners['biter-spawner'].spawning_cooldown[1]==360)
pacing.hatching(spawners,'nightmare')
assert(spawners['biter-spawner'].spawning_cooldown[1]==216 and spawners['biter-spawner'].spawning_cooldown[2]==72)
assert(spawners['spitter-spawner'].spawning_cooldown[1]==288 and spawners['spitter-spawner'].spawning_cooldown[2]==60)
assert(spawners['unrelated-spawner'].spawning_cooldown[1]==600)
print('PASS native settings preserve save baselines, external edits and prototype scope')
