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
-- Woods. While the engine looks for the way of a party of the Director through trees the map has its own price.
local counted,trees={},{}
nauvis.count_entities_filtered=function(q)
  assert(q.type[1]=='tree' and q.type[2]=='simple-entity' and #q.type==2)
  counted[#counted+1]=q.area
  local n=0
  for _,t in ipairs(trees) do
    if t.x>=q.area[1][1] and t.x<q.area[2][1] and t.y>=q.area[1][2] and t.y<q.area[2][2] then n=n+t.n end
  end
  return n
end
defines={group_state={gathering=0,moving=1,attacking_distraction=2,attacking_target=3}}
local next_id=0
local function party(x,y)
  next_id=next_id+1
  return {valid=true,unique_id=next_id,position={x=x or 0,y=y or 0},state=1}
end
-- The order goes to the path finder first, then to the group.
local function order(group,points,command)
  table.insert(points,1,group.position)
  pacing.walk(group,points)
  group.command=command or {type=2}
end
-- The looks of the 60-tick work over so many ticks, and the price after each.
local function pass(ticks,value)
  for _=60,ticks,60 do
    game.tick=game.tick+60
    pacing.sync(options)
    priced(value)
  end
end
-- 300 ticks after the last look that saw a party wait the price of the Director is back.
local function closes()
  pass(240,10)
  pass(60,300)
end
-- The ticks the price was low are kept until as many have passed without it.
local function rested(label)
  assert(not (storage.fed_native_walks and next(storage.fed_native_walks.parties)),label)
  pass(1200,300)
  assert(not storage.fed_native_walks,label)
end
local function fresh(difficulty)
  options.native_pathing=false
  pacing.sync(options)
  storage={}
  fields.path_finder[penalty]=10
  game.tick=960
  options.native_pathing=true
  apply(difficulty or 'nightmare')
end
fresh()
priced(300)
local g=party()
order(g,{{x=100,y=0}})
priced(300)
assert(#counted==4 and not storage.fed_native_walks,'an open walk changes the price')
-- A wood on the last of four stretches, of 41 by 16 tiles, with a tree on less and on more than every tenth.
trees={{x=95,y=5,n=65}}
order(g,{{x=100,y=0}})
priced(300)
trees[1].n=66
order(g,{{x=100,y=0}})
priced(10)
-- Until the group sets out, however short that is, and 300 ticks more: it goes on through the wood for a long time.
pass(120,10)
g.position={x=0,y=1}
pass(60,10)
g.position={x=0,y=1.1}
closes()
rested('the party is not forgotten')
-- Several wait: the last one counts. One whose group is gone, or that has no order any more, waits for nothing.
local a,b,c=party(),party(),party()
for _,group in ipairs{a,b,c} do order(group,{{x=100,y=0}}) end
pass(60,10)
a.position={x=-9,y=0}
pass(360,10)
for key in pairs(b) do b[key]=nil end
setmetatable(b,{__index=function(_,key) assert(key=='valid','a read of a group that is gone') return false end})
pass(360,10)
c.command=nil
closes()
rested('a party without an order waits')
-- One that fights where it stands does not look for a way, one that gathers first soon does, and an order over open ground
-- ends the wait.
for _,state in ipairs{2,3} do
  a=party()
  order(a,{{x=100,y=0}})
  priced(10)
  a.state=state
  closes()
  a.state=0
  pass(60,10)
  a.state=1
  pass(360,10)
  order(a,{{x=0,y=50}})
  closes()
  rested('an order over open ground leaves the party in the list')
end
for _,first in ipairs{true,false} do
  a,b=party(),party()
  for _,group in ipairs{a,b} do order(group,{{x=100,y=0}}) end
  local stays,goes=first and a or b,first and b or a
  -- One that fights keeps its place in the list, before the other or after it.
  goes.state=3
  pass(360,10)
  goes.position={x=9,y=0}
  pass(360,10)
  stays.position={x=9,y=0}
  closes()
  rested('a party that has set out')
end
print('PASS the price of the map holds until a party in woods has set out')

-- An order of several parts: the engine looks for each way as that part begins, and takes the parts it has done
-- out of the command. Here the first and the third lead through trees.
trees={{x=55,y=5,n=66},{x=95,y=205,n=66}}
a=party()
local parts={{},{},{}}
order(a,{{x=100,y=0},{x=100,y=100},{x=100,y=200}},{type=3,commands=parts})
assert(storage.fed_native_walks.parties[a.unique_id].woods[1] and not storage.fed_native_walks.parties[a.unique_id].woods[2]
  and storage.fed_native_walks.parties[a.unique_id].woods[3],'the case')
priced(10)
a.position={x=20,y=0}
closes()
-- It stands in the trees for a while, on its way.
pass(60,300)
a.position={x=100,y=0}
table.remove(parts,1)
pass(60,300)
a.position={x=100,y=100}
table.remove(parts,1)
pass(60,10)
a.position={x=100,y=102}
closes()
rested('the party is not forgotten after its last wood')
-- The wood lies on the second part only, which begins long after the order. Another party has waited before that,
-- and what it took does not count for this one.
fresh()
trees={{x=95,y=205,n=900}}
a,parts=party(),{{},{}}
order(a,{{x=100,y=0},{x=100,y=200}},{type=3,commands=parts})
priced(300)
a.position={x=20,y=0}
pass(60,300)
b=party(0,200)
order(b,{{x=100,y=200}})
pass(60,10)
b.position={x=9,y=200}
closes()
pass(4800,300)
a.position={x=100,y=0}
table.remove(parts,1)
pass(1200,10)
pass(60,300)
print('PASS each part of an order through woods has the price of the map as it begins')

-- No party, and no number of them one after the other, keeps the price low: after 1,200 ticks it rests for as long.
for _,sets_out in ipairs{false,true} do
  fresh()
  trees={{x=95,y=5,n=90}}
  for tick=0,1140,60 do
    g=party()
    order(g,{{x=100,y=0}})
    priced(10)
    if sets_out then g.position={x=9,y=0} end
    if tick<1140 then pass(60,10) end
  end
  pass(60,300)
  order(party(),{{x=100,y=0}})
  priced(300)
  pass(1140,300)
  g=party()
  order(g,{{x=100,y=0}})
  priced(300)
  pass(60,10)
end
-- One that never sets out is given up 2,400 ticks after its order.
for id,row in pairs(storage.fed_native_walks.parties) do if row.group~=g then storage.fed_native_walks.parties[id]=nil end end
pass(1140,10)
pass(1200,300)
assert(not next(storage.fed_native_walks.parties),'a party that never sets out waits for ever')
pass(180,10)
pass(60,300)
rested('a party that never sets out')
-- A short time without the price does not start the count anew. Parties that set out at once, one more each 310 ticks,
-- find it low just after it went back, and still it is low for no more than half of the time.
fresh()
local low,all=0,0
for tick=970,60970,10 do
  game.tick=tick
  if tick%310==40 then
    g=party()
    order(g,{{x=100,y=0}})
    g.position={x=9,y=0}
  end
  if tick%60==0 then pacing.sync(options) end
  if fields.path_finder[penalty]==10 then low=low+1 end
  all=all+1
end
assert(low<=all/2+120 and low>all*.4,'the price is low for '..low..' of '..all..' looks')
-- What a wait left of the 1,200 ticks is there for the next one at once.
fresh()
g=party()
order(g,{{x=100,y=0}})
pass(60,10)
g.position={x=5,y=0}
closes()
g=party()
order(g,{{x=100,y=0}})
priced(10)
pass(780,10)
pass(60,300)
print('PASS the price of the map in woods has an end')

-- A walk along both axes; one without a length has its place looked at.
fresh()
counted,trees={},{}
pacing.walk(party(),{{x=0,y=0},{x=0,y=-40},{x=0,y=-40}})
assert(#counted==3 and counted[1][1][1]==-8 and counted[1][1][2]==-28 and counted[1][2][1]==8 and counted[1][2][2]==8,'the stretches of a walk')
-- The setting goes off, or the difficulty is Easy: nothing is kept, and nothing counted.
trees={{x=95,y=5,n=900}}
order(g,{{x=100,y=0}})
priced(10)
options.native_pathing=false
pacing.sync(options)
priced(10)
assert(not storage.fed_native_walks and not storage.fed_native_pathing)
counted={}
order(g,{{x=100,y=0}})
assert(#counted==0,'without the setting it counts trees')
options.native_pathing=true
apply('easy')
order(g,{{x=100,y=0}})
assert(#counted==0 and not storage.fed_native_walks)

-- A price somebody else sets stays: before the wait, while the price is low, and also in the last tick of that.
fresh()
fields.path_finder[penalty]=55
order(g,{{x=100,y=0}})
priced(55)
pass(60,55)
counted={}
order(g,{{x=100,y=0}})
assert(#counted==0 and not storage.fed_native_walks,'it counts trees for a price it does not own')
for _,moves in ipairs{false,true} do
  fresh()
  g=party()
  order(g,{{x=100,y=0}})
  pass(60,10)
  fields.path_finder[penalty]=55
  if moves then g.position={x=9,y=0} end
  pass(3600,55)
  options.native_pathing=false
  pacing.sync(options)
  priced(55)
end
-- Seen by the next order too, and a map with a price of its own gets that one in woods.
fresh()
order(party(),{{x=100,y=0}})
fields.path_finder[penalty]=55
order(party(),{{x=100,y=0}})
pass(60,55)
options.native_pathing=false
pacing.sync(options)
storage={}
fields.path_finder[penalty]=20
options.native_pathing=true
apply('hard')
priced(100)
g=party()
order(g,{{x=100,y=0}})
priced(20)
g.position={x=9,y=0}
pass(240,20)
pass(60,100)
print('PASS in woods a price somebody else sets is kept')
print('PASS native settings preserve save baselines, external edits and prototype scope')
