-- The enemy adapts to the damage that kills it (campaign/adaptation): what a base learns, which step it answers
-- with, who is exchanged, and that nothing else changes.
package.path='mod/?.lua;'..package.path
local f=dofile('qa/lua/front_fixture.lua')()
settings={global={},startup={}}
data={extend=function(_,rows) for _,row in ipairs(rows) do settings.global[row.name]={value=row.default_value} end end}
dofile('mod/settings.lua')
data=nil
table_size=function(t) local n=0 for _ in pairs(t) do n=n+1 end return n end
prototypes.mod_data={['fed-turret-priors']=f.priors}
dofile('qa/lua/roles_fixture.lua').install(prototypes,{'physical','laser','fire'})
prototypes.entity['gun-turret']={name='gun-turret',type='ammo-turret'}
storage.enemy_director={enabled=true,recruitment='free-units',surface_scope='nauvis',initialized_tick=0}
storage.fed_host_options={}
f.enemy.name='enemy'
f.enemy.get_evolution_factor=function() return 1 end
-- Which types the players have no other defence against; defence_supply_spec runs the rule itself.
local alone={}
package.loaded['campaign.brood_technology']={has_answer=function(kind) return not alone[kind] end}
local adaptation=require('campaign.adaptation')
local deaths=require('campaign.death_memory')
local budget=require('campaign.wave_budget')
local map_rules=require('campaign.map_rules')
local registry=require('campaign.wave_registry')
local units=require('campaign.brood_units')
local wave_log=require('campaign.wave_log')
local notes=require('campaign.wave_notes')

local HERE,FAR='nauvis/6,0','nauvis/-9,0'
local function base_of(id,x) return {id=id,anchor={x=x,y=0},surface=1,members={},book={cards={},defenses={},visits={},radars={}}} end
local s,base
local function level(difficulty) map_rules.change('fed-difficulty',difficulty) end
local function fresh(difficulty)
  base=base_of(1,0)
  s={nests={},index={},bases={[1]=base}}
  storage.fed_combat,storage.fed_adaptation,storage.fed_waves,storage.fed_wave_log=s,nil,nil,nil
  alone={}
  level(difficulty or 'nightmare')
end
-- So many waves of the target size fell to each type at the place.
local function wave_size() return budget.target_slots(budget.rules(map_rules.get()),1) end
local function lose(waves,sector,tick)
  for kind,n in pairs(waves) do deaths.record(s,1,sector or HERE,kind,n*wave_size(),tick or 0) end
end
local function plan(sector,tick)
  local parts={}
  for i,row in ipairs(adaptation.plan(s,base,sector,tick or 0)) do parts[i]=row.kind..' '..math.floor(row.share*100+.5)..' '..row.step end
  return table.concat(parts,', ')
end
local function is(got,want,what) assert(got==want,what..': '..tostring(got)..', want '..tostring(want)) end

-- One kind of defence: each further step takes fewer deaths than the one before, up to 90 on Nightmare.
do
  fresh()
  is(plan(HERE),'','a base that lost nobody')
  local last,steps,before=0,{},nil
  for i=1,200 do
    lose({physical=.01})
    local step=adaptation.plan(s,base,HERE,0)[1].step
    if step~=last then steps[#steps+1],last={step=step,at=i},step end
  end
  local names={}
  for i,row in ipairs(steps) do
    names[i]=row.step
    local gap=row.at-(steps[i-1] and steps[i-1].at or 0)
    assert(not before or gap<before,'step '..row.step..' took more deaths than the one before')
    before=gap
  end
  is(table.concat(names,' '),'25 50 70 80 90','the steps')
  assert(steps[#steps].at<=150,'the highest step takes '..steps[#steps].at/100 ..' waves')
end
print('PASS a defence of one kind is answered faster and faster')

-- The highest step by difficulty and by the kinds of defence at the target, each with at least 15 percent.
do
  local ONE,TWO,THREE={physical=6},{physical=6,laser=6},{physical=6,laser=6,fire=6}
  for difficulty,most in pairs{easy={25,25,0},medium={50,50,25},hard={80,70,50},nightmare={90,80,70}} do
    for kinds,waves in ipairs{ONE,TWO,THREE} do
      fresh(difficulty)
      lose(waves)
      for _,row in ipairs(adaptation.plan(s,base,HERE,0)) do is(row.step,most[kinds],difficulty..' with '..kinds..' kinds') end
    end
  end
  fresh()
  lose{physical=9,laser=1}
  is(plan(HERE),'physical 90 90','a tenth of the dead is a kind of defence')
end
print('PASS more kinds of defence and a lower difficulty keep the resistance down')

-- What counts is the defence at the target; the lessons of the base fill in where nobody died yet, and those of the
-- bases a messenger reaches count by half.
do
  fresh()
  lose{physical=3}
  lose({laser=3},FAR)
  is(plan(HERE),'physical 96 90','guns at the target')
  is(plan(FAR),'laser 96 90','lasers at the other')
  is(plan('nauvis/40,40'),'laser 50 80, physical 50 80','a place nobody died at')
  is(plan(nil),'laser 50 80, physical 50 80','no place')
  fresh()
  s.bases[2],s.bases[3]=base_of(2,200),base_of(3,900)
  -- The links are bases_spec's: the base reaches the second one and not the third.
  local bases=require('field.bases')
  local links=bases.links
  bases.links=function(_,from,radius) assert(from==base and radius==320) return {{base=2}} end
  deaths.record(s,3,HERE,'physical',9*wave_size(),0)
  is(plan(HERE),'','a base out of reach told of its dead')
  deaths.record(s,2,HERE,'physical',1.7*wave_size(),0)
  is(plan(HERE),'physical 100 50','the half of 1.7 waves of a neighbour')
  level('medium')
  is(plan(HERE),'','a base of Medium sends no messenger')
  bases.links=links
end
print('PASS a base answers the defence at its target, from its own dead and those of its neighbours')

-- The mix fades with the death memory and the step more slowly: a defence that changed is answered anew.
do
  fresh()
  lose{physical=2}
  is(plan(HERE,0),'physical 100 90','two waves')
  is(plan(HERE,72000),'physical 100 50','half of it 20 minutes later')
  is(plan(HERE,400000),'physical 100 0','what is long ago')
  lose({laser=1.5},HERE,90000)
  assert(plan(HERE,90000):find('^laser 9%d 90'),'the new defence is not what counts: '..plan(HERE,90000))
end
print('PASS lessons fade')

-- More than half only while every hostile force can build another defence.
do
  fresh()
  lose{physical=6}
  alone={physical=true}
  is(plan(HERE),'physical 100 50','guns are all there is')
  alone={laser=true}
  is(plan(HERE),'physical 100 90','lasers are all there is')
end
print('PASS the first defence of a map is not made useless')

-- A wave nobody came back from: the base knows how many, and takes the turrets it knows there for their killers.
do
  local function lost(defenses,more)
    fresh()
    base.book.defenses=defenses
    local wave={id=7,base=1,phase='dispatched',target={kind='sector',sector=HERE,goal={x=200,y=0}},slots=0,members={},
      notes={cards={},defenses={},breaches={},repair={},deaths={[HERE]={physical=10,laser=30}}}}
    for key,value in pairs(more or {}) do wave[key]=value end
    notes.file_loss(s,wave,0)
    local row=base.book.deaths[HERE]
    is(row.count,40,'the dead')
    return row.by_type,base.book.lessons
  end
  local function gun(x,gone) return {id=x,name='gun-turret',type='ammo-turret',position={x=x,y=0},reach=18,seen=0,destroyed=gone} end
  local by_type,lessons=lost{gun(190),gun(195)}
  assert(math.abs(by_type.physical-40)<1e-6 and not by_type.laser and math.abs(lessons.physical.count-40)<1e-6,'the guns there are no suspects')
  by_type,lessons=lost{gun(190,5),gun(20)}
  assert(not next(by_type) and not lessons,'a gun that fell, or one far away, is a suspect')
  by_type=lost({gun(190)},{phase='defending',defense={sector=HERE,post={x=0,y=0}}})
  assert(not next(by_type),'who died at a nest was killed by the guns of the target')
end
print('PASS a lost wave teaches its base by the turrets it knows')

-- A wave sets out. Its members are exchanged some in each tick, with their place, health, group and stock record.
local gone={}
local function animal(name,x)
  local u=f.entity('unit',name,x or 0,0,f.enemy)
  u.max_health,u.health,u.orientation=100,100,.25
  u.get_health_ratio=function() return u.health/u.max_health end
  u.commandable={}
  u.destroy=function(o)
    local members=u.commandable.parent_group.members
    for i,e in ipairs(members) do if e==u then table.remove(members,i) break end end
    gone[#gone+1]={unit=u,raised=o and o.raise_destroy}
    u.valid=false
  end
  return u
end
f.map.create_entity=function(q)
  local u=animal(q.name,q.position.x)
  u.raised=q.raise_built
  return u
end
local function wave_of(names,o)
  local group={valid=true,unique_id=501,position={x=0,y=0},members={},force=f.enemy,surface=f.map}
  function group.add_member(u) u.commandable.parent_group=group group.members[#group.members+1]=u end
  local wave={id=501,group=group,base=1,members={},slots=#names,phase='adopted',adopted=0}
  for i,name in ipairs(names) do
    local u=animal(name,i)
    group.add_member(u)
    wave.members[u.unit_number]=u
  end
  for key,value in pairs(o or {}) do wave[key]=value end
  registry.state().records[501]=wave
  return wave
end
local function counted(wave)
  local list,names={},{}
  for _,u in ipairs(wave.group.members) do list[u.name]=(list[u.name] or 0)+1 end
  for name,n in pairs(list) do names[#names+1]=name:gsub('^fed%-adapted%-','')..' '..n end
  table.sort(names)
  return table.concat(names,', ')
end
local function rep(name,n) local list={} for i=1,n do list[i]=name end return list end
game.connected_players={}
do
  fresh()
  lose{physical=6}
  local wave=wave_of(rep('big-biter',12))
  local first=wave.group.members[1]
  first.health=40
  storage.fed_brood={stock={[first.unit_number]={unit=first,origin=7}}}
  adaptation.leaves(wave,HERE,10)
  is(counted(wave),'big-biter 12','before the first tick')
  adaptation.work(11)
  is(counted(wave),'big-biter 7, big-biter-physical-90 5','one tick')
  is(adaptation.status().waiting,7,'who waits')
  for tick=12,14 do adaptation.work(tick) end
  is(counted(wave),'big-biter-physical-90 12','all of them')
  is(table_size(wave.members),12,'the tracked members')
  is(wave.slots,12,'the slots')
  for _,u in ipairs(wave.group.members) do assert(wave.members[u.unit_number]==u and u.raised and u.orientation==.25,'a member the wave does not know') end
  assert(#gone==12 and gone[12].raised and not first.valid,'the old ones stand')
  local number,record=next(storage.fed_brood.stock)
  assert(record.unit.valid and record.unit.unit_number==number and record.origin==7 and record.unit.health==40 and not next(storage.fed_brood.stock,number),
    'the stock lost its animal, or its health')
  is(adaptation.status().exchanged.physical[90],12,'the count')
  is(adaptation.status().waiting,0,'who waits')
  -- The log tells them by what they resist and counts the names as their parents.
  wave_log.sent(wave,nil,nil,nil,nil,20)
  local row=wave_log.rows().waves[1]
  assert(row.adapted['physical 90']==12 and row.units['big-biter']==12,'the row of the log')
  -- The wave sets out again after it came home: whoever fits stays.
  adaptation.leaves(wave,HERE,30)
  is(adaptation.status().waiting,0,'an exchange for the same')
  storage.fed_brood=nil
end
print('PASS a wave that leaves is exchanged bit by bit and stays what it was')

-- Each type has its share of every kind of animal, the rest goes as it is; a type the defence gave up is let go.
do
  fresh()
  lose{physical=6,laser=3,fire=1}
  local names=rep('big-biter',10)
  for i=11,20 do names[i]='big-spitter' end
  local wave=wave_of(names)
  adaptation.leaves(wave,HERE,0)
  for tick=1,5 do adaptation.work(tick) end
  is(counted(wave),'big-biter 1, big-biter-laser-80 3, big-biter-physical-80 6, big-spitter 1, big-spitter-laser-80 3, big-spitter-physical-80 6','the mix')
  fresh()
  lose{fire=6}
  wave=wave_of{'fed-adapted-big-biter-physical-90','fed-adapted-big-biter-fire-50','small-biter','wriggler','fed-scout-biter-1'}
  adaptation.leaves(wave,HERE,0)
  adaptation.work(1)
  is(counted(wave),'big-biter-fire-90 2, fed-scout-biter-1 1, small-biter-fire-50 1, wriggler 1','the new defence')
end
print('PASS the shares of the types, and who has no such unit')

-- Who already resists what his share of the wave has to is left alone, whatever his place among them.
do
  fresh()
  lose{physical=6,laser=6}
  local names=rep('fed-adapted-big-biter-physical-80',6)
  for i=7,12 do names[i]='fed-adapted-big-biter-laser-80' end
  adaptation.leaves(wave_of(names),HERE,0)
  is(adaptation.status().waiting,0,'exchanges for nothing')
end
print('PASS who fits stays')

-- Nobody is exchanged in sight of a player, after ten seconds, in no wave any more, or with the setting off.
do
  local function after(o)
    fresh()
    lose{physical=6}
    if o.off then map_rules.change('fed-adaptation',false) end
    local wave=wave_of(rep('big-biter',3))
    adaptation.leaves(wave,HERE,0)
    is(adaptation.status().waiting,o.off and 0 or 3,'who waits')
    if o.ended then registry.state().records={} end
    game.connected_players=o.player and {{character={position={x=o.player,y=0},surface=f.map}},{}} or {}
    for tick=o.tick or 1,(o.tick or 1)+3 do adaptation.work(tick) end
    map_rules.change('fed-adaptation',true)
    game.connected_players={}
    is(adaptation.status().waiting,0,'the queue')
    return counted(wave)
  end
  local NONE,ALL='big-biter 3','big-biter-physical-90 3'
  is(after{},ALL,'the case')
  is(after{player=50},NONE,'a player beside them')
  is(after{player=90},ALL,'a player far away')
  is(after{tick=601},NONE,'too late')
  is(after{ended=true},NONE,'a wave that ended')
  is(after{off=true},NONE,'the setting off')
end
print('PASS no exchange in sight, late, out of a wave or with the setting off')

-- A clutch hatches adapted by what its base knows, for nothing.
do
  fresh()
  local job={remaining=4,units=rep('big-biter',6)}
  is(table.concat(adaptation.hatchlings(s,base,job,0),','),'big-biter,big-biter,big-biter,big-biter','a base without lessons')
  lose{laser=6}
  local names=adaptation.hatchlings(s,base,job,0)
  is(table.concat(names,','),table.concat(rep('fed-adapted-big-biter-laser-90',4),','),'a base that knows lasers')
  for _,name in ipairs(names) do adaptation.hatched(name) end
  adaptation.hatched('big-biter')
  is(adaptation.status().hatched.laser[90],4,'the count')
  is(#job.units,6,'the eggs')
  is(table.concat(adaptation.hatchlings(s,nil,job,0),','),table.concat(rep('big-biter',4),','),'a nest without a base')
end
print('PASS a clutch hatches adapted')
return true
