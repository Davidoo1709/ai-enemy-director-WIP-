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
-- Five types have units alone and in pairs, the sixth alone, and the seventh is only among those that the units against
-- all damage resist.
dofile('qa/lua/roles_fixture.lua').install(prototypes,{'physical','laser','fire','explosion','electric','plasma','odd'},6)
prototypes.entity['gun-turret']={name='gun-turret',type='ammo-turret'}
prototypes.entity['laser-turret']={name='laser-turret',type='electric-turret'}
f.priors.data.turrets['laser-turret']={hits={{amount=20,type='laser'}},cooldown=40,category='laser'}
prototypes.damage={physical={},laser={},fire={}}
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
-- So many waves of the target size, or of the part of it, fell to each type at the place, of the base or another.
local function wave_size() return budget.target_slots(budget.rules(map_rules.get()),1) end
local function lose(waves,sector,tick,o)
  local id,size,sum=o and o.base or 1,wave_size()*(o and o.part or 1),0
  for kind,n in pairs(waves) do
    sum=sum+n
    deaths.record(s,id,sector or HERE,kind,n*size,tick or 0)
  end
  local times=math.ceil(sum)
  for _=1,times do
    local fell={}
    for kind,n in pairs(waves) do fell[kind]=n*size/times end
    deaths.learn(s,id,fell,size*(1-sum/times))
  end
end
-- What a wave resists, and the defence it answers: the share of each kind and the step against it.
local function plan(sector,tick)
  local answer=adaptation.plan(s,base,sector,tick or 0)
  if not answer then return '' end
  local parts={}
  for i,row in ipairs(answer.kinds) do parts[i]=row.kind..' '..math.floor(row.share*100+.5)..' '..row.step end
  return (answer.against or 'nothing')..' '..answer.step..': '..table.concat(parts,', ')
end
-- The highest steps a player has set, or nil for those of the mod.
local rules_of_map=map_rules.get
local function highest(steps)
  map_rules.get=steps and function() return setmetatable({resistances=steps},{__index=rules_of_map()}) end or rules_of_map
end
local function is(got,want,what) assert(got==want,what..': '..tostring(got)..', want '..tostring(want)) end

-- What a base learns is looked at without the time it takes to climb; that has a row of its own at the end.
local CLIMB={}
for percent,ticks in pairs(adaptation.climb) do CLIMB[percent],adaptation.climb[percent]=ticks,0 end

-- One kind of defence: each further step takes fewer deaths than the one before, up to 90 on Nightmare.
do
  fresh()
  is(plan(HERE),'','a base that lost nobody')
  local last,steps,before=0,{},nil
  for i=1,700 do
    lose({physical=.01})
    local step=adaptation.plan(s,base,HERE,0).step
    if step~=last then steps[#steps+1],last={step=step,at=i},step end
  end
  local names={}
  for i,row in ipairs(steps) do
    names[i]=row.step
    local gap=row.at-(steps[i-1] and steps[i-1].at or 0)
    assert(not before or gap<before,'step '..row.step..' took more deaths than the one before')
    before=gap
  end
  is(table.concat(names,' '),'25 50 70 75 80 90','the steps')
end
print('PASS a defence of one kind is answered faster and faster')

-- The step after each beaten wave. Waves of half the target size, or half an hour apart, teach as much.
do
  for difficulty,want in pairs{easy='0 0 0 0 0 25 25 25',medium='0 0 25 25 25 50 50 50',hard='0 25 50 50 70 80 80 80',nightmare='0 25 50 50 70 80 90 90'} do
    for _,o in ipairs{{part=1,every=0},{part=.5,every=0},{part=.5,every=162000}} do
      fresh(difficulty)
      local got={}
      for i=1,8 do
        lose({physical=1},HERE,i*o.every,o)
        got[i]=adaptation.plan(s,base,HERE,i*o.every).step
      end
      is(table.concat(got,' '),want,difficulty..', waves of '..o.part..' every '..o.every)
    end
  end
  -- A few animals are no wave, and a wave that lost a part of itself is that part of a lesson.
  fresh()
  for _=1,8 do deaths.learn(s,1,{physical=2},0) end
  is(deaths.lessons(base.book).physical,2,'eight times two animals')
  fresh()
  deaths.learn(s,1,{physical=20,unknown=10},70)
  is(deaths.lessons(base.book).physical,.2,'a fifth of a wave')
  assert(not deaths.lessons(base.book).unknown,'what nobody could name taught something')
  fresh()
  for _=1,400 do deaths.learn(s,1,{physical=5,laser=5},90) end
  assert(#base.book.lessons<=10,'the lessons grow without end: '..#base.book.lessons)
end
print('PASS the highest step comes with the sixth or seventh beaten wave, half of it with the third')

-- Every animal resists every kind of defence at the target that does at least 15 percent, up to a step by the difficulty
-- and the number of kinds.
do
  local ONE,TWO,THREE={physical=8},{physical=6,laser=6},{physical=6,laser=6,fire=6}
  for difficulty,want in pairs{easy='physical 25, laser+physical 25, all 25',medium='physical 50, laser+physical 50, all 25',
      hard='physical 80, laser+physical 70, all 50',nightmare='physical 90, laser+physical 80, all 75'} do
    local got={}
    for kinds,waves in ipairs{ONE,TWO,THREE} do
      fresh(difficulty)
      lose(waves)
      local answer=adaptation.plan(s,base,HERE,0)
      got[kinds]=answer.against..' '..answer.step
    end
    is(table.concat(got,', '),want,difficulty)
  end
  fresh()
  lose{physical=9,laser=1}
  is(plan(HERE),'physical 90: physical 90 90','a tenth of the dead is a kind of defence')
end
print('PASS a wave resists all kinds of the defence, less the more there are and the lower the difficulty')

-- A player sets the highest step for each difficulty and number of kinds: any of them can be reached on any difficulty, 0 is
-- no adaptation, and small animals and those who can build nothing else are spared as before.
do
  local function all_of(row) return {easy=row,medium=row,hard=row,nightmare=row} end
  local WAVES={{physical=8},{physical=6,laser=6},{physical=6,laser=6,fire=6}}
  for _,difficulty in ipairs{'easy','medium','hard','nightmare'} do
    for _,step in ipairs{0,25,50,70,75,80,90} do
      highest(all_of{step,step,step})
      for kinds,waves in ipairs(WAVES) do
        fresh(difficulty)
        lose(waves)
        local answer=adaptation.plan(s,base,HERE,0)
        is((answer.against or 'nothing')..' '..answer.step,(step==0 and 'nothing' or ({'physical','laser+physical','all'})[kinds])..' '..step,difficulty..' with '..kinds..' kinds')
      end
    end
  end
  fresh('easy')
  highest{easy={90,0,50}}
  lose(WAVES[2])
  is(adaptation.plan(s,base,HERE,0).step,0,'none against two kinds')
  lose({fire=8},FAR)
  alone={fire=true}
  is(plan(FAR):match('^[^:]+'),'fire 50','fire is all there is')
  is(adaptation.hatchlings(s,base,{remaining=1,units={'small-biter'}},0)[1],'fed-adapted-small-biter-fire-50','a small one')
  highest()
end
print('PASS a player sets how far the resistances go')

-- What counts is the defence at the target; the lessons of the base fill in where nobody died yet, and those of the
-- bases a messenger reaches count by half.
do
  fresh()
  lose{physical=4}
  lose({laser=4},FAR)
  is(plan(HERE),'physical 90: physical 97 90','guns at the target')
  is(plan(FAR),'laser 90: laser 97 90','lasers at the other')
  is(plan('nauvis/40,40'),'laser+physical 80: laser 50 90, physical 50 90','a place nobody died at')
  is(plan(nil),'laser+physical 80: laser 50 90, physical 50 90','no place')
  fresh()
  s.bases[2],s.bases[3]=base_of(2,200),base_of(3,900)
  -- The links are bases_spec's: the base reaches the second one and not the third.
  local bases=require('field.bases')
  local links=bases.links
  local read=0
  bases.links=function(_,from,radius)
    assert(radius==320)
    read=read+1
    return from.id==1 and {{base=2}} or {}
  end
  lose({physical=8},HERE,0,{base=3})
  lose({physical=3},HERE,0,{base=2})
  is(plan(HERE),'','a base heard its neighbours before it asked')
  -- Each base that asks hears them, one after another and not in the same tick, and again after half a minute.
  local function heard() local list={} for id,b in ipairs(s.bases) do list[id]=b.heard and b.heard.tick or '-' end return table.concat(list,' ') end
  for id=3,1,-1 do adaptation.ask(s.bases[id],1) adaptation.ask(s.bases[id],1) end
  for tick=1,12 do adaptation.work(tick) end
  is(heard(),'- 12 6','who heard after twelve ticks')
  for tick=13,30 do adaptation.work(tick) end
  is(heard()..', '..read,'18 12 6, 3','who heard, and how often links were read')
  is(plan(HERE),'physical 50: physical 100 50','three waves of a neighbour in reach')
  adaptation.ask(base,1000)
  for tick=1000,1010 do adaptation.work(tick) end
  is(read,3,'a base heard the same twice')
  adaptation.ask(base,1818)
  for tick=1818,1824 do adaptation.work(tick) end
  is(read,4,'a base heard nothing new')
  level('medium')
  is(plan(HERE),'','a base of Medium sends no messenger')
  adaptation.ask(base,9000)
  adaptation.work(9000)
  is(read,4,'a base of Medium asked')
  bases.links=links
end
print('PASS a base answers the defence at its target, from its own dead and those of its neighbours')

-- The mix at a place fades with the death memory, the lessons not by time but as later defeats take their place: a
-- defence that changed is answered anew.
do
  fresh()
  lose{physical=8}
  is(plan(HERE,0),'physical 90: physical 100 90','eight waves')
  is(plan(HERE,4000000),'physical 90: physical 100 90','the same long after')
  local steps={}
  for i=1,8 do
    lose({laser=1},HERE,4000000+i*36000)
    steps[i]=plan(HERE,4000000+i*36000)
  end
  is(steps[1],'laser+physical 80: laser 83 90, physical 18 90','one wave after the change')
  is(steps[3],'laser+physical 80: laser 90 90, physical 10 90','guns count until they do less than a tenth')
  is(steps[4]:match('^[^:]+'),'laser 90','four waves after it')
  is(steps[8],'laser 90: laser 100 90','eight waves after it')
end
print('PASS a changed defence is answered anew')

-- More than half only while every hostile force can build another defence.
do
  fresh()
  lose{physical=8}
  alone={physical=true}
  is(plan(HERE),'physical 50: physical 100 50','guns are all there is')
  alone={laser=true}
  is(plan(HERE),'physical 90: physical 100 90','lasers are all there is')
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
  assert(math.abs(by_type.physical-40)<1e-6 and not by_type.laser and #lessons==1 and math.abs(lessons[1].physical-1)<1e-6,'the guns there are no suspects')
  local function laser(x,y) return {id=x,name='laser-turret',type='electric-turret',position={x=x,y=y or 0},reach=24,seen=0} end
  -- Those on its way met it first, though it was sent far behind them; one aside of the way did not.
  by_type=lost{gun(60),gun(68),laser(190,40)}
  assert(math.abs(by_type.physical-40)<1e-6 and not by_type.laser,'the guns on the way are no suspects')
  by_type=lost({gun(60),laser(100,80)},{target={kind='sector',sector=HERE,goal={x=200,y=0},way={{x=0,y=0},{x=100,y=80},{x=200,y=0}}}})
  assert(by_type.laser and not by_type.physical,'the wave did not go by the way of its target')
  by_type,lessons=lost{gun(190,5),gun(20,3),gun(100,2)}
  assert(not next(by_type) and not lessons,'a gun that fell is a suspect')
  -- Where the base knows none on the way, those beside the target.
  by_type=lost{laser(190,40),{id=1,name='gun-turret',type='ammo-turret',position={x=0,y=150},reach=18,seen=0}}
  assert(by_type.laser and not by_type.physical,'the laser beside the target is no suspect')
  by_type=lost({gun(190)},{phase='defending',defense={sector=HERE,post={x=0,y=0}}})
  assert(not next(by_type),'who died at a nest was killed by the guns of the target')
  by_type=lost({gun(60),laser(190)},{breach_sector=HERE,way={position={x=70,y=0},slots=40}})
  assert(by_type.physical and not by_type.laser,'who was called to a hole died at the target')
  by_type,lessons=lost({gun(190)},{slots=40})
  assert(math.abs(lessons[1].physical-.5)<1e-6,'half a wave taught as much as a whole one')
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
  lose{physical=8}
  local wave=wave_of(rep('big-biter',12))
  local first=wave.group.members[1]
  first.health=40
  storage.fed_brood={stock={[first.unit_number]={unit=first,origin=7}}}
  adaptation.leaves(wave,HERE,10)
  is(counted(wave),'big-biter 12','before the first tick')
  is(adaptation.status().waiting,12,'who waits before the plan')
  adaptation.work(12)
  is(counted(wave),'big-biter 7, big-biter-physical-90 5','one tick')
  is(adaptation.status().waiting,7,'who waits')
  for tick=13,15 do adaptation.work(tick) end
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
  adaptation.work(31)
  is(adaptation.status().waiting,0,'an exchange for the same')
  -- Who is alive is not weakened, where the highest step is lower now or 0.
  for _,steps in ipairs{{80,70,50},{0,0,0}} do
    highest{nightmare=steps}
    adaptation.leaves(wave,HERE,35)
    adaptation.work(36)
    is(adaptation.status().waiting,0,'who waits to be weakened')
    is(counted(wave),'big-biter-physical-90 12','a lower step')
  end
  highest()
  -- After another lesson the log counts each only as what it is now.
  for _=1,8 do deaths.learn(s,1,{laser=wave_size()},0) end
  deaths.record(s,1,HERE,'laser',90*wave_size(),40)
  adaptation.leaves(wave,HERE,40)
  for tick=41,44 do adaptation.work(tick) end
  is(counted(wave),'big-biter-laser-90 12','the new lesson')
  row=wave_log.rows().waves[1]
  assert(row.adapted['laser 90']==12 and not row.adapted['physical 90'],'the log counts who was exchanged twice')
  storage.fed_brood=nil
end
print('PASS a wave that leaves is exchanged bit by bit and stays what it was')

-- Every animal of the wave resists the same, a small one no more than half; a type the defence gave up is let go. Who
-- stops as much already or has no such unit goes as it is.
do
  fresh()
  lose{physical=6,laser=3,fire=1}
  local names=rep('big-biter',10)
  for i=11,20 do names[i]='big-spitter' end
  local wave=wave_of(names)
  adaptation.leaves(wave,HERE,0)
  for tick=6,10 do adaptation.work(tick) end
  is(counted(wave),'big-biter-laser-and-physical-80 10, big-spitter-laser-and-physical-80 10','guns and lasers')
  fresh()
  lose{fire=8}
  wave=wave_of{'fed-adapted-big-biter-physical-90','fed-adapted-big-biter-all-50','fed-adapted-big-biter-fire-and-laser-90','small-biter','wriggler','fed-scout-biter-1'}
  adaptation.leaves(wave,HERE,0)
  adaptation.work(6)
  is(counted(wave),'big-biter-fire-90 2, big-biter-fire-and-laser-90 1, fed-scout-biter-1 1, small-biter-fire-50 1, wriggler 1','the new defence')
end
print('PASS all animals of a wave get the same')

-- Nobody is exchanged in sight of a player, after ten seconds, in no wave any more, or with the setting off.
do
  local function after(o)
    fresh()
    lose{physical=8}
    if o.off then map_rules.change('fed-adaptation',false) end
    local wave=wave_of(rep('big-biter',3))
    adaptation.leaves(wave,HERE,0)
    is(adaptation.status().waiting,o.off and 0 or 3,'who waits')
    if o.ended then registry.state().records={} end
    game.connected_players=o.player and {{character={position={x=o.player,y=0},surface=f.map}},{}} or {}
    for tick=o.tick or 6,(o.tick or 6)+3 do adaptation.work(tick) end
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
do
  fresh()
  lose{physical=8}
  local wave=wave_of(rep('big-biter',12))
  adaptation.leaves(wave,HERE,0)
  adaptation.work(6)
  adaptation.leaves(wave,HERE,6)
  map_rules.change('fed-adaptation',false)
  for tick=7,9 do adaptation.work(tick) end
  map_rules.change('fed-adaptation',true)
  is(counted(wave),'big-biter 7, big-biter-physical-90 5','turned off while they wait')
  is(adaptation.status().waiting,0,'who waits once it is off')
end
print('PASS no exchange in sight, late, out of a wave or with the setting off')

-- The wave of a base that never heard its neighbours waits with its plan until it has, but not for long.
do
  fresh()
  s.bases[2]=base_of(2,200)
  lose({physical=8},HERE,0,{base=2})
  local bases=require('field.bases')
  local links=bases.links
  bases.links=function() return {{base=2}} end
  local wave=wave_of(rep('big-biter',5))
  adaptation.leaves(wave,HERE,1)
  for tick=1,5 do adaptation.work(tick) end
  is(counted(wave),'big-biter 5','before its base heard')
  adaptation.work(6)
  is(counted(wave),'big-biter-physical-90 5','what the neighbour lost')
  bases.links=links
end
print('PASS a wave is planned by what its base heard')

-- Many waves leave together: all are adapted before ten seconds have gone, one wave is planned and at most fifteen
-- animals are exchanged in a tick, and the waves take turns.
do
  local function burst(waves,each)
    fresh()
    lose{physical=8}
    base.heard={tick=0,lessons={}}
    local list={}
    for i=1,waves do
      local wave=wave_of(rep('big-biter',each))
      wave.id,wave.group.unique_id=1000+i,1000+i
      registry.state().records[1000+i]=wave
      adaptation.leaves(wave,HERE,0)
      list[i]=wave
    end
    registry.state().records[501]=nil
    local before,most,done=#gone,0,nil
    for tick=1,700 do
      adaptation.work(tick)
      most,before=math.max(most,#gone-before),#gone
      if not done and adaptation.status().waiting==0 then done=tick end
    end
    local least=each
    for _,wave in ipairs(list) do
      local n=0
      for _,u in ipairs(wave.group.members) do if u.name:find('physical-90',1,true) then n=n+1 end end
      least=math.min(least,n)
    end
    return least,most,done
  end
  local least,most,done=burst(40,60)
  assert(least==60 and most<=15 and done<=330,'40 waves of 60: '..least..' of the worst one, '..most..' in a tick, done at '..done)
  least,most,done=burst(2,60)
  assert(least==60 and most==5 and done<=30,'two waves of 60: '..least..', '..most..' in a tick, done at '..done)
  least,most=burst(20,800)
  assert(least>300 and most==15,'more than the queue can hold: the worst wave has '..least..' of 800, '..most..' in a tick')
end
print('PASS many waves that leave together are all adapted')

-- A save goes on without what its mods had: nobody waits for a unit that may be gone, and a type of damage that is
-- gone taught nothing.
do
  fresh()
  lose{physical=4,plasma=4}
  base.heard={tick=0,lessons={plasma=3}}
  local wave=wave_of(rep('big-biter',12))
  adaptation.leaves(wave,HERE,0)
  adaptation.leaves(wave,HERE,0)
  adaptation.work(6)
  adaptation.migrate()
  is(adaptation.status().waiting,0,'who waits')
  is(plan(FAR),'physical 50: physical 100 50','what is left of the lessons')
  storage.fed_adaptation=nil
  adaptation.migrate()
  assert(not storage.fed_adaptation,'a save without the units got a queue')
end
print('PASS a save loads without a mod it had')

-- A clutch hatches adapted by what its base knows, for nothing.
do
  fresh()
  local job={remaining=4,units=rep('big-biter',6)}
  is(table.concat(adaptation.hatchlings(s,base,job,0),','),'big-biter,big-biter,big-biter,big-biter','a base without lessons')
  lose{laser=8}
  local names=adaptation.hatchlings(s,base,job,0)
  is(table.concat(names,','),table.concat(rep('fed-adapted-big-biter-laser-90',4),','),'a base that knows lasers')
  for _,name in ipairs(names) do adaptation.hatched(name) end
  adaptation.hatched('big-biter')
  is(adaptation.status().hatched.laser[90],4,'the count')
  is(#job.units,6,'the eggs')
  is(table.concat(adaptation.hatchlings(s,nil,job,0),','),table.concat(rep('big-biter',4),','),'a nest without a base')
end
print('PASS a clutch hatches adapted')

-- However many waves are beaten at once, a base climbs in its time, each step in less than the one before,
-- and falls at once. Who can build nothing else is not surprised by what was saved up meanwhile.
do
  for percent,ticks in pairs(CLIMB) do adaptation.climb[percent]=ticks end
  local function steps(from,ticks)
    local got={}
    for i,tick in ipairs(ticks) do got[i]=adaptation.plan(s,base,HERE,from+tick).step end
    return table.concat(got,' ')
  end
  fresh()
  lose({physical=8},HERE,1000)
  is(steps(1000,{0,7199,7200,12599,12600,15299,15300,17699,17700,19799,19800}),'25 25 50 50 70 70 75 75 80 80 90','the climb')
  fresh('hard')
  lose({physical=8},HERE,1000)
  is(steps(1000,{0,14399,14400,25199,25200,30599,30600,35399,35400,60000}),'25 25 50 50 70 70 75 75 80 80','the climb on Hard')
  fresh()
  lose({physical=8},HERE,0)
  is(steps(0,{0,19800,19801}),'25 50 50','a base that sends nothing meanwhile')
  for _=1,8 do deaths.learn(s,1,{laser=wave_size()},0) end
  is(adaptation.plan(s,base,FAR,19801).step,25,'another kind of defence begins below')
  fresh()
  alone={physical=true}
  lose({physical=8},HERE,0)
  is(steps(0,{0,60000}),'25 50','guns are all there is')
  alone={}
  is(steps(60000,{1,5400}),'50 70','the first laser could be built')
  adaptation.plan(s,base,nil,60000)
  deaths.forget(base.book)
  assert(not base.book.climbed and not base.book.counted,'calm leaves a step')
  -- One that goes to two places, guns alone here and lasers beside them there, keeps what it has reached.
  fresh()
  lose({physical=4},HERE,0)
  lose({laser=4},FAR,0)
  deaths.record(s,1,FAR,'physical',4*wave_size(),0)
  local reached=0
  for tick=0,19800,600 do
    adaptation.plan(s,base,HERE,tick)
    for _,row in ipairs(adaptation.plan(s,base,FAR,tick).kinds) do reached=row.kind=='physical' and row.step or reached end
  end
  is(reached,80,'two places')
end
print('PASS a base climbs one step after the other')

-- Waves leave one after the other for one place and fall there, so many parts of a hundred to each kind. What each of them
-- resists, one after another, the same ones once.
local clock
local function war(shares,waves,minutes)
  local got={}
  for _=1,waves do
    clock=clock+(minutes or 1)*3600
    local answer=adaptation.plan(s,base,HERE,clock)
    local text=answer and (answer.against or 'nothing')..' '..answer.step or 'none'
    if text~=got[#got] then got[#got+1]=text end
    -- A clutch that hatches asks for no place, and changes nothing for the others.
    adaptation.hatchlings(s,base,{remaining=1,units={'big-biter'}},clock)
    local fell={}
    for kind,part in pairs(shares) do
      fell[kind]=part/100*wave_size()
      deaths.record(s,1,HERE,kind,fell[kind],clock)
    end
    deaths.learn(s,1,fell,0)
  end
  return table.concat(got,', ')
end
local function begin(difficulty) fresh(difficulty) clock=0 end

-- However uneven the mix, both kinds are resisted, and for good.
begin()
is(war({physical=80,laser=20},40),'none, nothing 0, laser+physical 25, laser+physical 50, laser+physical 70, laser+physical 75, laser+physical 80','80 to 20')
begin('medium')
is(war({physical=80,laser=20},40),'none, nothing 0, laser+physical 25, laser+physical 50','80 to 20 on Medium')
begin()
is(war({physical=50,laser=30,fire=20},30),'none, nothing 0, all 25, all 50, all 70, all 75','three kinds')
print('PASS an uneven mix is resisted as a whole')

-- What is new works in full until it counts and is half learned; then the base catches up with it. A kind that swings round the
-- share from which it counts stays, until it does less than a tenth.
begin()
war({physical=100},10)
is(war({physical=80,laser=20},2),'physical 90','the first waves that meet lasers')
is(war({physical=80,laser=20},8),'physical 90, laser+physical 50','a few minutes later')
war({physical=80,laser=20},9)
for _=1,4 do
  is(war({physical=87,laser=13},3),'laser+physical 80','few lasers')
  is(war({physical=83,laser=17},3),'laser+physical 80','some more')
end
is(war({physical=94,laser=6},12),'laser+physical 80, physical 90','next to none')
is(war({physical=87,laser=13},9),'physical 90','few come back')
-- Each place by itself: thirteen of a hundred count where there were more before, and not where there never were.
begin()
war({physical=100},10)
war({physical=75,laser=25},12)
is(war({physical=87,laser=13},8),'laser+physical 80','the place that had more')
deaths.record(s,1,FAR,'physical',87*wave_size(),clock)
deaths.record(s,1,FAR,'laser',13*wave_size(),clock)
is(plan(FAR,clock):match('^[^:]+'),'physical 90','another place')
is(plan(HERE,clock):match('^[^:]+'),'laser+physical 80','the first one again')
-- A kind that killed none of the last waves is new again.
begin()
war({physical=100},10)
war({laser=100},30)
is(war({laser=60,physical=40},7),'laser 90, laser+physical 50','guns come back')
-- Where the highest step for one more kind is lower than that, the kind joins at once.
begin('medium')
war({physical=100},14)
is(war({physical=50,laser=50},8),'physical 50, laser+physical 50','lasers on Medium')
is(war({physical=34,laser=33,fire=33},8),'laser+physical 50, all 25','flames on Medium')
print('PASS a new weapon works in full until the base has half learned it')

-- A fourth kind does not pull the three others down.
begin()
war({physical=34,laser=33,fire=33},12)
is(war({physical=20,laser=20,fire=20,electric=40},20),'all 75','a fourth weapon')
print('PASS a fourth weapon does not undo what was learned')

-- A mod's type that a turret deals is resisted alone, though it is not among the first five. Its pairs, and a type of
-- ammunition alone, are answered by the units against all damage, under the highest step for the number of kinds.
begin()
is(war({plasma=100},10),'none, nothing 0, plasma 25, plasma 50, plasma 70, plasma 75, plasma 80, plasma 90','a sixth type')
is(war({plasma=70,physical=30},14),'plasma 90, all 50, all 70, all 75, all 80','with guns beside it')
begin('hard')
war({plasma=100},14)
is(war({plasma=70,physical=30},14),'plasma 80, all 50, all 70','the same on Hard')
begin()
is(war({odd=100},10):match('[^,]+$'),' all 90','a type that no turret deals')
-- What neither turrets nor ammunition deal is a kind of defence, but nobody resists it.
begin()
is(war({poison=100},10),'none, nothing 0','poison')
is(war({poison=70,physical=30},14):match('[^,]+$'),' physical 80','guns beside it')
print('PASS the types of mods are resisted without what the base never met')

-- Whatever a player sets and whatever the base went through: no step above the highest one for the kinds that count, and
-- none above what the base has reached.
do
  local seed=7
  local function draw(n) seed=(seed*16807)%2147483647 return seed%n+1 end
  local PERCENTS,KINDS={0,25,50,70,75,80,90},{'physical','laser','fire','electric','plasma','poison'}
  local answers=0
  for _=1,300 do
    local difficulty=({'easy','medium','hard','nightmare'})[draw(4)]
    begin(difficulty)
    local steps={PERCENTS[draw(7)],PERCENTS[draw(7)],PERCENTS[draw(7)]}
    highest{[difficulty]=steps}
    for _=1,3 do
      local shares,left={},100
      for i=1,draw(4) do
        local part=draw(left)
        shares[KINDS[draw(6)]],left=part,math.max(1,left-part)
      end
      war(shares,draw(6),draw(5))
      local answer=adaptation.plan(s,base,HERE,clock)
      if answer and answer.step>0 then
        answers=answers+1
        local counted,learned,held=#answer.kinds,true,0
        for _,row in ipairs(answer.kinds) do
          learned=learned and row.step>=50
          if units.holds(answer.against,row.kind) and row.step>=answer.step then held=held+1 end
        end
        local most=0
        for n=1,math.min(3,counted) do most=math.max(most,steps[n]) end
        if learned then most=steps[math.min(3,counted)] end
        local what=difficulty..' '..table.concat(steps,'/')..': '..answer.against..' '..answer.step
        assert(answer.step<=most,what..' is above the highest step against '..counted..' kinds')
        assert(held>=(answer.against=='all' and 1 or answer.against:find('+',1,true) and 2 or 1),what..' is not learned')
      end
    end
  end
  highest()
  assert(answers>300,'the sweep says little: '..answers)
end
print('PASS no step is above the one a player set')
return true
