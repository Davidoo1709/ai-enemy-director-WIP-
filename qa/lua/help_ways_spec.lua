-- When the nests around help a nest under attack (update 0.34): only what helpers lost there
-- and guns on their way keep them at home.
local fixture=dofile('qa/lua/front_fixture.lua')
function table_size(t) local n=0 for _ in pairs(t) do n=n+1 end return n end
local combat=require('field.engagements')
local budget=require('campaign.wave_budget')
local help=require('campaign.nest_help')
local notes=require('campaign.wave_notes')
local bases=require('field.bases')
local deaths=require('campaign.death_memory')

local function equal(v,want,label) assert(v==want,label..': expected '..tostring(want)..', got '..tostring(v)) end

-- Nests at the given places, each with its free units; the attacker stands at 8.
local function scene(nests,difficulty)
  local f=fixture()
  defines.behavior_result={fail=1,success=2,deleted=3}
  defines.group_state={gathering=0,moving=1,attacking_distraction=2,attacking_target=3,finished=4}
  f.enemy.get_evolution_factor=function() return 0 end
  prototypes=dofile('qa/lua/roles_fixture.lua').install{item={},get_entity_filtered=function() return {} end,
    entity={['small-biter']={collision_mask={layers={player=true}}}}}
  settings={global={['fed-difficulty']={value=difficulty}}}
  storage.fed_compatibility=require('compat.rules').describe(script.active_mods,{})
  local rules=budget.rules{difficulty=difficulty,experience=false,economy={start_credits=40,credit_cap=40,recruit_max=30}}
  rules.model_missions=true
  storage.fed_director=budget.new(0,rules)
  local w={f=f,nests={},rules=rules}
  for i,row in ipairs(nests) do
    local n=f.entity('unit-spawner','biter-spawner',row[1],row[3] or 0,f.enemy)
    n.health=350
    combat.on_spawned{spawner=n}
    w.nests[i]=n
    for _=1,row[2] do f.guard(n,'small-biter') end
  end
  w.s=combat.state()
  w.attacker=f.entity('character','character',8,0,f.player)
  function w.book(i) return bases.of(w.s,w.nests[i]).book end
  -- The nest is hit from 120 ticks before the tick on; the units sent then, by their nest.
  function w.sent(tick)
    for at=tick-120,tick,60 do
      game.tick=at
      combat.on_damage{entity=w.nests[1],cause=w.attacker,final_damage_amount=5,tick=at}
    end
    help.update(tick,rules,false)
    local by,all={},0
    for _,party in pairs(w.s.helpers or {}) do
      for i,n in ipairs(w.nests) do
        if party.nest==n then by[i],all=(by[i] or 0)+#party.group.members,all+#party.group.members end
      end
    end
    return all,by
  end
  return w
end

-- A wave that died at a base of the player beside the nests says nothing about the fight at
-- home; helpers that died there do.
do
  local function after(record)
    local w=scene({{0,1},{40,20},{-40,20}},'nightmare')
    record(w.s,bases.of(w.s,w.nests[1]).id)
    return (w.sent(60000))
  end
  equal(after(function(s,base) deaths.record(s,base,'nauvis/1,0',nil,112,60000) end),32,'helpers after an attack died next door')
  equal(after(function(s,base) deaths.record_help(s,base,'nauvis/1,0',16,60000) end),0,'helpers after sixteen helpers died')
  equal(after(function(s,base) deaths.record_help(s,base,'nauvis/1,0',16,60000-18000) end),32,'helpers a half-life later')
end
print('PASS only dead helpers keep the nests around from helping')

-- What a party and a wave that defends a nest lost counts as both; what a wave lost at its
-- target does not.
do
  local w=scene({{0,1},{40,9}},'hard')
  local base=bases.of(w.s,w.nests[1]).id
  local HOME,FAR='nauvis/0,0','nauvis/9,9'
  equal((w.sent(735)),6,'the party')
  local _,party=next(w.s.helpers)
  for _,u in ipairs(party.group.members) do combat.death(u) end
  party.group.members={}
  help.tend(765)
  equal(deaths.count(w.s,base,HOME,765),6,'the deaths of the party')
  equal(deaths.count_help(w.s,base,HOME,765),6,'the deaths of the party among the helpers')

  local function wave(phase)
    return {id=1,base=base,phase=phase,slots=9,group={valid=true,position={x=5,y=0},members={}},
      defense={sector=HOME},target={kind='sector',sector=FAR}}
  end
  local unit=w.f.entity('unit','small-biter',5,0,w.f.enemy)
  local function told(sector) return deaths.count(w.s,base,sector,765),deaths.count_help(w.s,base,sector,765) end
  local function expect(sector,all,helpers,label)
    local a,b=told(sector)
    equal(a,all,label)
    equal(b,helpers,label..', helpers')
  end
  local function clean() w.book(1).deaths,w.book(1).help_deaths=nil,nil end
  clean()
  local defender=wave('defending')
  notes.death(defender,unit,{name='physical'},2)
  notes.death(defender,unit,{name='laser'},1)
  -- It goes on to its target and loses more there.
  defender.phase='dispatched'
  notes.death(defender,unit,{name='laser'},4)
  assert(notes.deliver(w.s,defender,765),'the wave did not deliver')
  expect(HOME,3,3,'the defended nest')
  expect(FAR,4,0,'the target')
  notes.death(defender,unit,{name='laser'},1)
  assert(notes.deliver(w.s,defender,765),'the wave did not deliver again')
  expect(HOME,3,3,'the defended nest after a second delivery')
  expect(FAR,5,0,'the target after a second delivery')

  -- Merged into another wave, and lost with it.
  clean()
  local lost,donor=wave('defending'),wave('defending')
  notes.death(lost,unit,nil,2)
  notes.death(donor,unit,nil,3)
  notes.absorb(w.s,lost,donor)
  notes.file_loss(w.s,lost,765)
  expect(HOME,5,5,'the nest a lost wave defended')
end
print('PASS the losses of parties and of waves that defend a nest are the helpers\' losses')

-- An outpost of the player between the fight and the donor: nobody walks through its guns.
do
  local function gun(id,x,y,more)
    local d={id=id,name='gun-turret',type='ammo-turret',position={x=x,y=y},reach=18,seen=500}
    for k,v in pairs(more or {}) do d[k]=v end
    return d
  end
  -- The units sent by a nest at 130 when each book holds what the case gives it.
  local function sent(first,second,nests,tick)
    local w=scene(nests or {{0,1},{130,20}},'nightmare')
    w.book(1).defenses,w.book(2).defenses=first,second
    local all,by=w.sent(tick or 735)
    return all,by,w
  end
  local function row(x,y,more)
    local list={}
    for i=1,12 do list[i]=gun(9000+i,x,y+3*i,more) end
    return list
  end
  equal((sent({},{})),17,'units with a free way')
  equal((sent(row(65,-18),{})),0,'units through guns the attacked base knows')
  equal((sent({},row(65,-18))),0,'units through guns their own base knows')
  equal((sent(row(65,40),row(65,40))),17,'units past guns beside the way')
  equal((sent(row(65,-18,{destroyed=600}),{})),17,'units through guns seen destroyed')
  -- The latest news counts, whichever base has it.
  equal((sent(row(65,-18,{destroyed=600}),row(65,-18))),17,'units through guns another base saw destroyed later')
  equal((sent(row(65,-18),row(65,-18,{destroyed=600}))),17,'units through guns their own base saw destroyed later')
  equal((sent(row(65,-18,{unconfirmed=600}),row(65,-18,{seen=700}))),0,'units through guns seen standing again')
  equal((sent(row(65,-18,{destroyed=500}),row(65,-18))),17,'units through guns seen and destroyed in one tick')
  equal((sent(row(65,-18),row(65,-18,{destroyed=500}))),17,'units through guns destroyed in the tick they were seen')
  -- Guns that reach the fight are what they come for.
  equal((sent({gun(9000,20,0)},{})),17,'units to a fight under guns')
  -- Another nest whose way is free comes instead, in the same decision.
  local all,by=sent(row(65,-18),{},{{0,1},{100,20},{0,20,110}})
  assert(all==17 and by[3]==17,'the nest with the free way did not come')
  -- The nest behind the guns keeps its place for the next fight, and comes once they are gone.
  local w
  all,by,w=sent(row(65,-18),{})
  assert(all==0,'units through guns before they fell')
  w.book(1).defenses={}
  equal((w.sent(855)),17,'units once the guns are gone')
end
print('PASS nobody is sent to a fight through guns the bases around know')
