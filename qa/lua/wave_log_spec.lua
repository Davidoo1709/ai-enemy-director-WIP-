-- The support report's wave and trail log (update 0.33, topic G): the 16 newest waves that were
-- sent with their target, why, their approach, staging point, way and end, and the 16 newest
-- trail trips. Plain data in storage, bounded, rounded to tiles.
package.path='mod/?.lua;'..package.path
storage={}
local log=require('campaign.wave_log')
local canonical=dofile('qa/lua/canonical.lua')

local function equal(v,w,label) assert(v==w,(label or '')..': expected '..tostring(w)..' got '..tostring(v)) end

-- What helpers.table_to_json writes: it refuses what a save refuses (a function, an engine
-- object, a number that is no number) and tells a list from an object.
local function json(value)
  local kind=type(value)
  if kind=='boolean' then return tostring(value) end
  if kind=='number' then
    assert(value==value and value~=math.huge and value~=-math.huge,'a number JSON has no word for')
    return string.format('%.14g',value)
  end
  if kind=='string' then return '"'..value:gsub('[%c"\\]',function(c) return string.format('\\u%04x',c:byte()) end)..'"' end
  assert(kind=='table','the log holds a '..kind)
  assert(value.valid==nil,'the log holds an engine object')
  if next(value)==nil then return '[]' end
  local rows,count={},0
  for _ in pairs(value) do count=count+1 end
  if #value==count then
    for i,child in ipairs(value) do rows[i]=json(child) end
    return '['..table.concat(rows,',')..']'
  end
  local keys={}
  for key in pairs(value) do
    assert(type(key)=='string','a key that is no string in an object')
    keys[#keys+1]=key
  end
  table.sort(keys)
  for i,key in ipairs(keys) do rows[i]=json(key)..':'..json(value[key]) end
  return '{'..table.concat(rows,',')..'}'
end

-- A wave record as the wave layer holds it: units and a group are engine objects.
local function unit(name,number) return {valid=true,unit_number=number,name=name} end
local function wave_of(id,names)
  local members,slots={},0
  for i,name in ipairs(names or {'small-biter','small-biter','medium-biter','small-spitter'}) do
    members[100*id+i]=unit(name,100*id+i)
    slots=slots+1
  end
  return {id=id,base=2,slots=slots,members=members,group={valid=true,unique_id=id,position={x=10.4,y=20.6}},
    staging={x=151.5,y=-30.5}}
end
local function turret(name,id) return {id=id,name=name,position={x=1,y=2},reach=18} end
local function target(sector)
  return {kind='sector',sector=sector or 'nauvis/6,-1',goal={x=200.4,y=-0.5},score=2.25,seen_turrets=2,deaths=0.5,loss=0.5,
    card={id=50,kind='assembling-machine',purpose_rank=3,position={x=200.4,y=-0.5}}}
end
local function corridor(kind,set,cost)
  return {kind=kind,exposure=4.4,cost=cost,set=set or {},staging={x=150,y=-30},
    path={{x=0,y=0},{x=150,y=-30},{x=200.4,y=-0.5}},estimate={killable=true,band='medium'}}
end

local function sent(wave,at,choice,candidates,corridors)
  log.sent(wave,choice or target(),candidates or {},corridors or {},{kind='suppress',corridor=(corridors or {})[1]},at or 600)
end

-- A world before the log: reading shows nothing and writes nothing.
do
  local rows=log.rows()
  assert(#rows.waves==0 and #rows.trails==0,'a fresh world has rows')
  assert(next(storage)==nil,'reading the log wrote storage')
  log.migrate()
  assert(storage.fed_wave_log and storage.fed_trail_log and #storage.fed_wave_log==0,'a migrated world has no empty lists')
  local list=storage.fed_wave_log
  list[1]={id=9}
  log.migrate()
  assert(storage.fed_wave_log==list and #list==1,'a second migrate cleared the log')
  storage={}
end
print('PASS the log is read without writing, and migrates empty')

-- One wave: the row says which target it took, why, the approach, where it staged and the way.
do
  storage={}
  local wave=wave_of(7)
  wave.restaged=2
  local c1,c2,c3=corridor('direct',{turret('gun-turret',1),turret('gun-turret',2),turret('flamethrower-turret',3)},31.6),
    corridor('left',{},nil),corridor('around',{},88)
  c1.route={cells=412,expanded=980,length=215.6,straight=170.2,entered=false,junk={1,2},handle=wave.group}
  local candidates={target('nauvis/6,-1'),target('nauvis/-4,3'),target('nauvis/9,9'),target('nauvis/1,1'),target('nauvis/2,2')}
  candidates[2].last='lured'
  candidates[2].score=3.5
  log.sent(wave,candidates[1],candidates,{c1,c2,c3},{kind='suppress',corridor=c1},900)
  local rows=log.rows().waves
  equal(#rows,1,'rows')
  local row=rows[1]
  equal(row.id,7,'id')
  equal(row.base,2,'base')
  equal(row.tick,900,'tick')
  equal(row.slots,4,'slots')
  equal(row.units['small-biter'],2,'units')
  equal(row.units['medium-biter'],1,'units')
  equal(row.target.kind,'sector','target kind')
  equal(row.target.sector,'nauvis/6,-1','target sector')
  equal(row.target.goal.x,200,'goal rounds to a tile')
  equal(row.target.goal.y,0,'goal rounds to a tile')
  equal(row.target.card_kind,'assembling-machine','card kind')
  equal(row.target.purpose_rank,3,'purpose rank')
  equal(row.target.score,2.3,'score')
  equal(row.target.seen_turrets,2,'seen turrets')
  equal(row.target.loss,0.5,'loss')
  equal(#row.candidates,3,'candidates are bounded')
  equal(row.candidates[1].chosen,true,'the chosen candidate is marked')
  equal(row.candidates[2].chosen,nil,'only the chosen candidate is marked')
  equal(row.candidates[2].last,'lured','a lured candidate says so')
  equal(row.candidates[2].sector,'nauvis/-4,3','candidate sector')
  equal(row.candidates[2].score,3.5,'candidate score')
  equal(#row.corridors,3,'corridors')
  equal(row.corridors[1].kind,'direct','corridor kind')
  equal(row.corridors[1].set,3,'corridor set size')
  equal(row.corridors[1].exposure,4,'corridor exposure rounds to a tile')
  equal(row.corridors[1].cost,32,'corridor cost')
  equal(row.corridors[1].killable,true,'corridor killable')
  equal(row.corridors[1].band,'medium','corridor band')
  equal(row.corridors[2].cost,nil,'a corridor without a cost has none')
  equal(row.corridors[3].kind,'around','a kind of another block is taken as it is')
  equal(row.plan.option,'suppress','plan option')
  equal(row.plan.corridor,'direct','plan corridor')
  equal(row.plan.staging.x,152,'staging rounds to a tile')
  equal(row.plan.staging.y,-30,'staging rounds to a tile')
  equal(row.plan.restaged,2,'the times the wave moved its staging point')
  equal(#row.plan.way,3,'plan way')
  equal(row.plan.way[3].x,200,'plan way point')
  equal(row.plan.set['gun-turret'],2,'plan set counts by name')
  equal(row.plan.set['flamethrower-turret'],1,'plan set counts by name')
  equal(row.route.cells,412,'route cells')
  equal(row.route.expanded,980,'route expanded')
  equal(row.route.length,216,'route length')
  equal(row.route.straight,170,'route straight')
  equal(row.route.entered,false,'route entered')
  equal(row.route.junk,nil,'a route field nobody listed')
  equal(row.route.handle,nil,'a route field nobody listed')
  equal(row.events,nil,'no events yet')
  equal(row.outcome,nil,'no outcome yet')
  json(row)
  -- Without a route (every corridor of today) there is none in the row.
  sent(wave_of(8),950,nil,candidates,{c2})
  equal(log.rows().waves[2].route,nil,'a corridor without a route gave one')
  -- A wave sent twice has one row.
  sent(wave,960)
  equal(#log.rows().waves,2,'one wave has two rows')
  -- A trail wave has a target kind and nothing else of a plan.
  log.sent(wave_of(9),{kind='trail'},{},nil,nil,970)
  local trail_row=log.rows().waves[3]
  equal(trail_row.target.kind,'trail','trail target')
  equal(trail_row.plan,nil,'a trail has no plan')
  equal(trail_row.corridors,nil,'a trail has no corridors')
  equal(trail_row.candidates,nil,'a trail has no candidates')
  -- A wave a breach called before it chose a target has none.
  log.sent(wave_of(10),nil,candidates,nil,nil,980)
  local called=log.rows().waves[4]
  equal(called.target,nil,'a wave without a target has one')
  equal(called.candidates[1].chosen,nil,'a candidate was chosen for a wave without a target')
end
print('PASS a sent wave is logged with its target, candidates, corridors, plan and route')

-- Every ring and every list in a row is bounded; the row carries no engine object.
do
  storage={}
  local names,set,path,corridors={}, {},{},{}
  for i=1,12 do names[i]='unit-'..string.format('%02d',i) end
  local wave=wave_of(1,names)
  for i=1,12 do path[i]={x=i*10,y=-i*10} end
  for i=1,12 do set[i]=turret('turret-'..string.format('%02d',i),i) end
  for i=1,10 do
    local c=corridor('kind-'..i,set,i)
    c.path=path
    corridors[i]=c
  end
  local candidates={}
  for i=1,6 do candidates[i]=target('nauvis/'..i..',0') end
  log.sent(wave,candidates[1],candidates,corridors,{kind='suppress',corridor=corridors[1]},100)
  local row=log.rows().waves[1]
  local function size(t) local n=0 for _ in pairs(t) do n=n+1 end return n end
  equal(size(row.units),8,'unit names')
  equal(row.units['unit-01'],1,'the unit names kept are the same on every peer')
  equal(row.units['unit-09'],nil,'the unit names kept are the same on every peer')
  -- Whatever order the units were counted in.
  for turn=1,12 do
    storage={}
    local shifted={}
    for i=1,12 do shifted[i]=names[(i+turn-2)%12+1] end
    log.sent(wave_of(turn,shifted),candidates[1],candidates,corridors,{kind='suppress',corridor=corridors[1]},100)
    local kept=log.rows().waves[1].units
    equal(size(kept),8,'unit names after a turn of '..turn)
    equal(kept['unit-08'],1,'unit names after a turn of '..turn)
    equal(kept['unit-09'],nil,'unit names after a turn of '..turn)
  end
  storage={}
  log.sent(wave,candidates[1],candidates,corridors,{kind='suppress',corridor=corridors[1]},100)
  row=log.rows().waves[1]
  equal(#row.candidates,3,'candidates')
  equal(#row.corridors,7,'corridors')
  equal(#row.plan.way,8,'way')
  equal(row.plan.way[8].x,120,'a long way keeps its goal')
  equal(row.plan.way[7].x,70,'a long way keeps its first points')
  equal(size(row.plan.set),8,'set names')
  for i=1,20 do log.event(wave,'replan',{x=i,y=i},i,100+i) end
  row=log.rows().waves[1]
  equal(#row.events,8,'events')
  equal(row.events[1].n,13,'the oldest events go first')
  equal(row.events[8].what,'replan','event kind')
  equal(row.events[8].at.x,20,'event place')
  equal(row.events[8].tick,120,'event tick')
  local dump=canonical(storage)
  assert(not dump:find('<',1,true),'an engine object in the log: '..tostring(dump:match('<[^>]*>')))
  -- The most one row can weigh.
  for i=1,6 do log.event(wave,'gave_up',{x=-1234,y=-1234},999,99999999) end
  log.ended(wave,'dissolved',999999999)
  local heaviest=#json(log.rows().waves[1])
  assert(heaviest<=2200,'a full row is '..heaviest..' bytes')
  print('INFO a full wave row is '..heaviest..' bytes')
end
print('PASS every list of a row is bounded and the row is plain data')

-- The ring keeps the 16 newest waves; a row is found by its wave's id.
do
  storage={}
  for id=1,17 do sent(wave_of(id),id*10) end
  local rows=log.rows().waves
  equal(#rows,16,'ring')
  equal(rows[1].id,2,'the 17th wave drops the first')
  equal(rows[16].id,17,'the newest wave is last')
  log.event(wave_of(1),'replan',{x=0,y=0},nil,500)
  assert(rows[1].events==nil,'an event of a wave out of the ring landed in another')
  log.event(wave_of(99),'replan',{x=0,y=0},nil,500)
  for _,row in ipairs(rows) do assert(row.events==nil,'an event of a wave never sent landed in a row') end
  log.ended(wave_of(1),'done',500)
  log.ended(wave_of(99),'done',500)
  for _,row in ipairs(rows) do assert(row.outcome==nil,'an outcome of a wave not in the ring landed in a row') end
  local rest={}
  for i=1,16 do rest[i]=wave_of(1+i,{}) end
  log.event(rest[3],'inside',{x=3.6,y=4.4},nil,600)
  equal(rows[3].events[1].what,'inside','event')
  equal(rows[3].events[1].at.x,4,'event place')
  equal(rows[3].events[1].at.y,4,'event place')
  equal(rows[3].events[1].n,nil,'event number')
end
print('PASS the log keeps the 16 newest waves and files events by wave')

-- The outcome is the wave's end: its kind, tick, slots left and place; the first end stays.
do
  storage={}
  local wave=wave_of(3)
  sent(wave,100)
  wave.slots=2
  log.ended(wave,'destroyed',777)
  local out=log.rows().waves[1].outcome
  equal(out.what,'destroyed','outcome')
  equal(out.tick,777,'outcome tick')
  equal(out.slots_left,2,'slots left')
  equal(out.at.x,10,'outcome place is where the group stands')
  equal(out.at.y,21,'outcome place is where the group stands')
  log.ended(wave,'done',900)
  equal(log.rows().waves[1].outcome.what,'destroyed','a second end replaced the first')
  -- A group that is gone leaves the place of its last order.
  local lost=wave_of(4)
  sent(lost,100)
  lost.group={valid=false}
  lost.command_point={x=55.2,y=66.7}
  log.ended(lost,'destroyed',800)
  equal(log.rows().waves[2].outcome.at.x,55,'a wave without a group ends where it was going')
  local nowhere=wave_of(5)
  sent(nowhere,100)
  nowhere.group={valid=false}
  log.ended(nowhere,'done',800)
  equal(log.rows().waves[3].outcome.at,nil,'a place nobody knows is none')
end
print('PASS a wave ends once, with its place')

-- The 16 newest trail trips.
do
  storage={}
  local function trip(base,reason,perimeter,ends)
    return {base=base,nest={valid=true,position={x=-300.4,y=80.6}},field_notes={weak_points={{},{}},cards={{},{},{}},line_ends=ends,
      trail={legs={{x=1.2,y=2.2},{x=-40.5,y=60.4}},perimeter=perimeter}}}
  end
  log.trail(trip(2,'perimeter',{steps=3,path={{},{},{}},side=-1,start_side=-1,switched=nil}),'perimeter',4000)
  local row=log.rows().trails[1]
  equal(row.base,2,'trail base')
  equal(row.nest.x,-300,'trail nest')
  equal(row.nest.y,81,'trail nest')
  equal(row.tick,4000,'trail tick')
  equal(row.legs,2,'trail legs')
  equal(row['end'],'perimeter','trail end')
  equal(row.at.x,-40,'trail last place')
  equal(row.at.y,60,'trail last place')
  equal(row.weak_points,2,'trail weak points')
  equal(row.cards,3,'trail cards')
  equal(row.steps.left,3,'steps of the first side')
  equal(row.steps.right,0,'steps of the other side')
  equal(row.line_ends,0,'line ends of a probe that found none')
  assert(row.seen_out.left==false and row.seen_out.right==false,'a side that was not seen out')
  json(row)
  -- Both sides when the probe switched; the first side's steps are its stations.
  log.trail(trip(2,'perimeter',{steps=2,path={{},{},{},{},{}},side=1,start_side=-1,switched=true}),'perimeter',4100)
  row=log.rows().trails[2]
  equal(row.steps.left,4,'steps of the first side after the switch')
  equal(row.steps.right,2,'steps of the second side')
  -- A trip that went round the end of a line keeps no probe; the row shows the one that led it there.
  local left={steps=3,path={{},{},{}},side=-1,start_side=-1,seen_out={left=true}}
  local gone_round=trip(2,'objective',nil,{{},{}})
  gone_round.field_notes.trail.rounded=left
  log.trail(gone_round,'objective',4150)
  row=table.remove(log.rows().trails)
  equal(row.line_ends,2,'trail line ends')
  assert(row.seen_out.left==true and row.seen_out.right==false,'the side seen out')
  equal(row.steps.left,3,'steps before the way round')
  json(row)
  -- A probe of another line shows itself.
  gone_round.field_notes.trail.perimeter={steps=1,path={},side=1}
  log.trail(gone_round,'perimeter',4160)
  row=table.remove(log.rows().trails)
  assert(row.steps.right==1 and row.seen_out.left==false,'the older probe hides the newer')
  -- A first side with no step, then the other.
  log.trail(trip(2,'budget',{steps=5,path={},side=1,switched=true}),'budget',4200)
  row=log.rows().trails[3]
  equal(row.steps.left,0,'a first side without a step')
  equal(row.steps.right,5,'a first side without a step')
  -- No probe, no nest, no base, no leg.
  local plain=trip(nil,'timeout')
  plain.nest={valid=false}
  plain.field_notes.trail.legs={}
  log.trail(plain,'timeout',4300)
  row=log.rows().trails[4]
  equal(row.base,nil,'trail base')
  equal(row.nest,nil,'a nest that is gone has no place')
  equal(row.at,nil,'a trail without a leg has no place')
  equal(row.steps,nil,'a trail without a probe has no steps')
  equal(row.seen_out,nil,'a trail without a probe saw no side out')
  for i=1,20 do log.trail(trip(i,'budget'),'budget',5000+i) end
  local rows=log.rows().trails
  equal(#rows,16,'trail ring')
  equal(rows[1].base,5,'the oldest trail goes first')
  equal(rows[16].base,20,'the newest trail is last')
  json(rows)
  local one=#json(rows[16])
  assert(one<=400,'a trail row is '..one..' bytes')
  print('INFO a trail row is '..one..' bytes')
end
print('PASS the log keeps the 16 newest trail trips')

-- A realistic report section: the review guessed 10 KB for sixteen waves, a row measures about 1.25 KB.
do
  storage={}
  local set={turret('gun-turret',1),turret('gun-turret',2),turret('flamethrower-turret',3)}
  local corridors={corridor('direct',set,31),corridor('left',set,40),corridor('right',{},22),corridor('weak',set,55)}
  local candidates={target('nauvis/6,-1'),target('nauvis/-4,3'),target('nauvis/9,9')}
  for id=1,16 do
    local wave=wave_of(id)
    log.sent(wave,candidates[1],candidates,corridors,{kind='suppress',corridor=corridors[1]},id*1000)
    log.event(wave,'replan',{x=100,y=-100},nil,id*1000+120)
    log.event(wave,'inside',{x=150,y=-120},nil,id*1000+400)
    log.event(wave,'further',{x=190,y=-130},nil,id*1000+600)
    log.ended(wave,'done',id*1000+900)
  end
  local waves=#json(log.rows().waves)
  assert(waves<=22000,'sixteen waves are '..waves..' bytes')
  print('INFO sixteen typical waves are '..waves..' bytes')
  for id=1,16 do
    log.trail({base=1,nest={valid=true,position={x=-300,y=80}},field_notes={weak_points={{}},cards={{},{}},
      trail={legs={{x=1,y=2},{x=-40,y=60},{x=-90,y=100}},perimeter={steps=3,path={{},{},{}},side=1}}}},'perimeter',id*1000)
  end
  local trails=#json(log.rows().trails)
  assert(trails<=4000,'sixteen trails are '..trails..' bytes')
  print('INFO sixteen typical trails are '..trails..' bytes')
end
print('PASS sixteen typical waves and trails weigh 20 KB and 2 KB at most')

-- What happens to a wave before it is sent shows in its row once it is: it carries its events
-- until then, the 8 newest, and a merged wave those of both by tick.
do
  storage={}
  local a,b=wave_of(31),wave_of(32)
  for tick=1,10 do log.event(a,'defend',{x=tick,y=0},4,tick*100) end
  equal(#a.early,8,'the events of a wave not sent are bounded')
  equal(a.early[1].tick,300,'the oldest go first')
  assert(not storage.fed_wave_log,'an event filed a row')
  log.event(b,'defend',{x=0,y=0},4,950)
  log.event(b,'defend',{x=0,y=0},4,1100)
  log.join(a,b,100)
  local ticks={}
  for i,event in ipairs(a.early) do ticks[i]=event.tick end
  equal(table.concat(ticks,' '),'500 600 700 800 900 950 1000 1100','the events of both by tick')
  equal(b.early,nil,'the other wave keeps its events')
  log.join(b,a,100)
  equal(#b.early,8,'a wave without events takes the other\'s')
  log.join(b,a,100)
  equal(#b.early,8,'joining a wave without events')
  -- A wave that was sent before shows them in its row.
  local away,late=wave_of(33),wave_of(34)
  sent(away,50)
  log.event(away,'restage',{x=1,y=0},nil,60)
  log.event(late,'defend',{x=2,y=0},4,55)
  log.join(away,late,100)
  local events=log.rows().waves[1].events
  assert(#events==2 and events[1].tick==55 and events[2].tick==60 and not away.early and not late.early,
    'the events of a wave that joined one that was sent')
  storage={}
  sent(b,1200)
  log.event(b,'further',{x=1,y=1},nil,1300)
  local row=log.rows().waves[1]
  equal(#row.events,8,'events of the row')
  equal(row.events[1].tick,600,'the first event of the row')
  equal(row.events[8].what,'further','the last event of the row')
  equal(b.early,nil,'a sent wave keeps no events')
  -- A half of a split wave has no row and gathers none.
  local half=wave_of(33)
  half.sent=true
  log.event(half,'further',{x=1,y=1},nil,1300)
  equal(half.early,nil,'a wave without a row gathers events')
end
print('PASS the events before a wave is sent are in its row')

-- What the player reads of a wave stays in its row: how many went, the name of the building, and
-- that it was called to a breach or came inside, also after eight more events.
do
  storage={}
  local wave=wave_of(7,{'a','b','c','d','e','f','g','h','i','j'})
  wave.members[701].valid=false
  local choice=target()
  choice.card.name='assembling-machine-2'
  sent(wave,600,choice)
  local row=log.rows().waves[1]
  equal(row.animals,9,'units sent, more names than a row holds')
  equal(row.target.card_name,'assembling-machine-2','name of the building')
  equal(row.called,nil,'no breach yet')
  log.event(wave,'called',{x=1,y=1},nil,610)
  equal(row.broke_in,nil,'not inside yet')
  log.event(wave,'inside',{x=1,y=1},nil,620)
  for i=1,8 do log.event(wave,'replan',{x=1,y=1},i,630+i) end
  equal(row.events[1].what,'replan','the list keeps the newest events')
  equal(row.called,true,'called')
  equal(row.broke_in,true,'broke in')
  wave.sent=true
  log.ended(wave,'destroyed',700)
  local recent=log.recent(4,function() error('an ended wave was looked up') end)
  equal(recent[1].result,'broke_in','breaking in wins over the end')
  equal(recent[1].target.kind,'breach','target of a called wave')
  -- The half a split wave sent has no row: it breaks in for the whole wave, and only that.
  local whole=wave_of(8)
  sent(whole,800)
  whole.sent=true
  local half=wave_of(9)
  half.half_of,half.sent=8,true
  log.event(half,'called',{x=1,y=1},nil,810)
  equal(log.rows().waves[2].called,nil,'the half was called, not the wave')
  equal(log.recent(1,function(id) equal(id,8,'looked up') return 'fight' end)[1].result,'fight','a wave that fights')
  log.event(half,'inside',{x=1,y=1},nil,820)
  equal(log.rows().waves[2].broke_in,true,'the half broke in')
  equal(log.rows().waves[2].events,nil,'the half wrote no event of its own')
  equal(#log.recent(1,function() end),1,'the limit')
  equal(log.recent(1,function() end)[1].animals,4,'the newest first')
  json(log.rows().waves)
end
print('PASS a row keeps what the player reads of the wave')

-- A wave that joins another ends its row as joined, and the player reads the attack once, with
-- what becomes of the wave that took it.
do
  local alive={}
  local function results(limit)
    local list={}
    for i,row in ipairs(log.recent(limit or 4,function(id) return alive[id] end)) do
      list[i]=row.tick..' '..row.animals..' '..row.result
    end
    return table.concat(list,', ')
  end
  local function away(id,tick,names)
    local wave=wave_of(id,names)
    sent(wave,tick)
    wave.sent=true
    return wave
  end
  -- The host was not sent yet: until it is, the row of the donor stands for the attack.
  storage={}
  local donor,host=away(1,100),wave_of(2,{'a','b','c'})
  log.join(host,donor,200)
  local row=log.rows().waves[1]
  equal(row.outcome.what,'joined','the donor ended')
  equal(row.outcome.into,2,'the wave it joined')
  alive[2]='coming'
  equal(results(),'100 4 coming','the donor speaks for the host')
  -- The host joins a third one before it left: the row follows.
  local third=wave_of(3,{'a','b','c','d','e','f','g'})
  log.join(third,host,250)
  equal(row.outcome.into,3,'the row follows the host')
  alive={[3]='coming'}
  sent(third,300)
  third.sent=true
  equal(results(),'300 7 coming','one attack, one row')
  alive[3]='fight'
  equal(results(),'300 7 fight','the fate of the host')
  equal(results(1),'300 7 fight','the hidden row takes no place')
  log.ended(third,'destroyed',400)
  alive={}
  equal(results(),'300 7 beaten','the end of the host')
  -- The host falls off the log before the donor: its end still stands in the donor's row.
  table.remove(log.rows().waves,2)
  equal(results(),'100 4 beaten','the end of a host without a row')
  json(log.rows().waves)
  -- A host that breaks in without a row of its own marks the donor's.
  storage={}
  donor=away(4,500)
  log.join(wave_of(5),donor,510)
  local without=wave_of(5)
  without.sent=true
  log.event(without,'inside',{x=1,y=1},nil,520)
  equal(results(),'500 4 broke_in','the host broke in')
  -- Both were sent: the animals of both went, and more that joined at home show as it leaves again.
  storage={}
  host,donor=away(6,600),away(7,610,{'a','b'})
  log.join(host,donor,620)
  alive={[6]='coming'}
  equal(results(),'600 6 coming','the animals of both')
  host.sent=false
  for i=1,5 do host.members[900+i]=unit('small-biter',900+i) end
  sent(host,700)
  equal(#log.rows().waves,2,'a second row for the same wave')
  equal(results(),'600 9 coming','those that joined at home')
  for i=1,5 do host.members[900+i].valid=false end
  sent(host,710)
  equal(results(),'600 9 coming','the dead were sent as well')
  -- A row of an older save whose wave is gone without an end joined another one.
  storage={}
  away(8,800)
  equal(results(),'','a wave that is gone was called off')
  equal(#log.recent(1,function() end),0,'nothing to read')
end
print('PASS a wave that joins another is one attack with it')

-- The row of a split wave ends with its second half, with the better end of the two.
do
  local function split(first,second,joined)
    storage={}
    local whole,half=wave_of(1),wave_of(2)
    sent(whole,100)
    half.half_of,whole.sent,half.sent=1,true,true
    storage.fed_waves={records={[1]=whole,[2]=half}}
    local order=first.id==2 and {half,whole} or {whole,half}
    local row=log.rows().waves[1]
    log.ended(order[1],first.what,200)
    equal(row.outcome,nil,'the row ended with the first half')
    equal(log.recent(4,function(id) equal(id,1,'looked up') return 'fight' end)[1].result,'fight','the other half fights')
    storage.fed_waves.records[order[1].id]=nil
    if second=='joined' then log.join(wave_of(9),order[2],300) else log.ended(order[2],second,300) end
    storage.fed_waves=nil
    json(row)
    equal(row.half_outcome,nil,'the end of a half stayed')
    return row.outcome
  end
  for _,id in ipairs{1,2} do
    equal(split({id=id,what='destroyed'},'done').what,'done','the second half came home')
    equal(split({id=id,what='done'},'destroyed').what,'done','the first half came home')
    equal(split({id=id,what='destroyed'},'dissolved').what,'dissolved','called off')
    equal(split({id=id,what='destroyed'},'destroyed').tick,300,'both beaten: the last end')
    equal(split({id=id,what='done'},'joined').into,9,'a half that joined goes on')
  end
  -- The two halves join each other: the attack goes on as one.
  for _,first in ipairs{true,false} do
    storage={}
    local whole,half=wave_of(1),wave_of(2)
    sent(whole,100)
    half.half_of,whole.sent,half.sent=1,true,true
    storage.fed_waves={records={[1]=whole,[2]=half}}
    local host,donor=first and whole or half,first and half or whole
    log.join(host,donor,200)
    storage.fed_waves.records[donor.id]=nil
    local row=log.rows().waves[1]
    equal(row.outcome,nil,'halves that met again ended the wave')
    equal(row.animals,4,'the halves counted twice')
    log.ended(host,'destroyed',300)
    equal(row.outcome.what,'destroyed','the end of the halves together')
  end
end
print('PASS a split wave ends with its second half')
