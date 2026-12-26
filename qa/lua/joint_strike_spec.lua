-- Who takes part in a joint strike (wave_cycle.strike_together): the bases with a ready
-- clutch that know a target, those that waited longest, as many as the fronts allow. One that
-- cannot go takes no place from the others. wave_cycle_spec covers when each of them leaves.
package.path='mod/?.lua;'..package.path
local f=dofile('qa/lua/front_fixture.lua')()
f.enemy.get_evolution_factor=function() return .5 end
f.map.peaceful_mode=false

-- Bases by id, 100 tiles apart, each with one unit at its nests. fighting ones have none free.
local blind,fighting
local units={}
local function unit(id)
  units[id]=units[id] or f.guard({position={x=-100*id,y=0}},'small-biter')
  return units[id]
end
package.loaded['field.bases']={get=function(_,id) return {id=id} end}
package.loaded['field.breach']={open_near=function() end}
package.loaded['campaign.wave_decisions']={}
local events={}
package.loaded['campaign.wave_log']={event=function(wave,what,_,n) events[#events+1]=wave.id..' '..what..' '..n end}
package.loaded['campaign.composition']={}
-- The slots of each unit: two of them are a quarter of the target size, unless a case says otherwise.
local weight=100
-- The first target of each base: {x, y, way or nil}. One place for all, if none is given.
local places={}
-- In an update one base works out a way, for the time it takes or as its clutch leaves alone.
local worked
local function work(what)
  assert(worked~=game.tick,what..' is not the first in the update at '..game.tick)
  worked=game.tick
end
package.loaded['campaign.wave_targets']={known=function(_,id) return not blind[id] and {id=id,position={x=0,y=0}} or nil end,
  candidates=function(_,id,_,slots)
    work('the way of base '..id)
    assert(slots==weight,'a base looks for a place for '..slots..' slots')
    local c=places[id] or {0,0}
    return {{goal={x=c[1],y=c[2]},way=c.way},{goal={x=0,y=9000}}}
  end}
local function free(id) return fighting[id] and {} or {unit(id)} end
-- The tick at which the clutch of a base has hatched, and whether a wave of a blow stands at its staging point.
local hatches,stands={},nil
package.loaded['campaign.brood']={
  assault_eggs=function(id) return hatches[id] and game.tick<hatches[id] and 1 or 0 end,
  hatched_by=function(id) return hatches[id] end,
  clutch=function() return 1,false end,
  free=function(id) return free(id),{} end,
  take=function(id) return free(id) end}
local cycle=require('campaign.wave_cycle')
local started={}
cycle.bind{stands=function(blow) return stands~=nil and blow==1 and game.tick>=stands end,waiting=function() end,host=function() end,slots_of=function() return weight end,register=function(_,id) return {id=id} end,
  start=function(wave,tick) work('the wave of base '..wave.id) started[wave.id]={wave=wave,tick=tick} end}
-- Woods on the way: each tile between y=500 and y=600 takes as long as three.
f.map.count_entities_filtered=function(q)
  local a=q.area
  return a[1][2]>=490 and a[2][2]<=610 and .1*(a[2][1]-a[1][1])*(a[2][2]-a[1][2]) or 0
end

-- The bases that leave together when the wait of base 1 is over. since: the tick from which
-- the clutch of each base waits.
local function party(since,fronts,without,busy)
  blind,fighting={},{}
  for _,id in ipairs(without) do blind[id]=true end
  for _,id in ipairs(busy or {}) do fighting[id]=true end
  local rows={}
  for id,tick in ipairs(since) do rows[id]={clutch={preset='nests',bought=0,ready=tick}} end
  storage.fed_cycle={bases=rows,bought=0,alone=0,ended={},outcomes={}}
  storage.fed_director,worked={},nil
  local rules={difficulty='nightmare',joint_strikes=fronts,alone_ticks=1200,own_cycle=false}
  for tick=1800,1980,60 do
    game.tick=tick
    cycle.update({},tick,rules)
    if not rows[1].clutch or rows[1].clutch.leaves then break end
  end
  local going={}
  for id,row in ipairs(rows) do if not row.clutch or row.clutch.leaves then going[#going+1]=id end end
  return table.concat(going,' ')..(storage.fed_director.blow and ' together' or '')
end
local function expect(label,want,...)
  local got=party(...)
  assert(got==want,label..': '..got..' instead of '..want)
end

expect('three fronts, all know a target','1 2 3 together',{600,0,0,1140},3,{})
expect('three fronts, those that waited longest know none','1 4 together',{600,0,0,1140},3,{2,3})
expect('one of them knows a target','1 3 4 together',{600,0,0,1140},3,{2})
expect('two fronts, the one that waited longest knows none','1 3 together',{600,0,1140},2,{2})
expect('two fronts, the longest wait first','1 3 together',{600,740,650},2,{})
expect('the units of the one that waited longest fight','1 3 together',{600,0,1140},2,{},{2})
expect('nobody else knows a target','1',{600,700,800},3,{2,3})
expect('one front','1',{600,700,800},1,{})
-- The target size is 70 at this evolution, a quarter 17.5: the members are weighed together.
game.map_settings.unit_group.max_unit_group_size=200
weight=9
expect('each below a quarter, together above it','1 2 together',{600,0},3,{})
weight=8
expect('below a quarter together, each by itself','1 2',{600,0},3,{})
weight=100
print('PASS a base that cannot go takes no place in a joint strike')

-- Both bases are ready when the wait of base 1 is over. Small biters walk 0.1 tiles a tick, and each
-- base stands 100 tiles west of the last one.
local function strike(o)
  blind,fighting,places,started,events={},{},o.places,{},{}
  local rows={}
  for id in ipairs(places) do rows[id]={clutch={preset='nests',bought=0,ready=id==1 and 0 or 1140}} end
  storage.fed_cycle={bases=rows,bought=0,alone=0,ended={},outcomes={}}
  storage.fed_director,worked={},nil
  for tick=1200,o.till or 4800,60 do
    game.tick=tick
    cycle.update({},tick,{difficulty='nightmare',joint_strikes=3,alone_ticks=1200,own_cycle=false,defense_only=o.pause==tick})
    if o.each then o.each(tick) end
  end
  return rows
end
-- The times are those of the way round the guns, through woods: 3,000 ticks for that of base 1, whose
-- goal lies 1,000 ticks away, 2,000 for base 2. All of a blow know when it ends. Two updates work out
-- the ways first.
do
  local round={{-100,0},{-100,150},{0,150},{0,100}}
  for i,p in ipairs(round) do round[i]={x=p[1],y=p[2]} end
  local gathers={}
  strike{places={{0,100,way=round},{0,0}},each=function(tick) gathers[tick]=cycle.gathers_for(1) end}
  assert(started[1].tick==1320 and started[2].tick==2340,'they left at '..started[1].tick..' and '..started[2].tick)
  local a,b=started[1].wave.blow,started[2].wave.blow
  assert(a.id==1 and b.id==1 and a.ends==1320+3000+1800 and b.ends==a.ends,'the blow ends at '..a.ends)
  assert(table.concat(events,', ')=='1 blow 1, 2 blow 1','the log tells: '..table.concat(events,', '))
  assert(gathers[1320] and gathers[2280] and not gathers[2340],'a clutch of the blow that has not left is not awaited')
  -- The first of them stands at its staging point long before its time: the other one leaves then.
  stands=1600
  strike{places={{0,100,way=round},{0,0}}}
  assert(started[1].tick==1320 and started[2].tick==1620,'a clutch keeps the one that stands waiting till '..started[2].tick)
  stands=nil
  -- 100 tiles of wood are 300.
  strike{places={{-100,500,way={{x=-100,y=500},{x=-100,y=600}}},{0,0}}}
  assert(started[1].tick==1320 and started[2].tick==2340,'the wood took no time: '..started[2].tick)
end
-- One base alone strikes no blow, and a pause ends one that has not left. After it the ways are worked out anew.
do
  strike{places={{0,0}}}
  assert(started[1].tick==1200 and not started[1].wave.blow and #events==0 and not storage.fed_director.blow)
  local rows=strike{places={{0,0},{0,600}},till=1380,pause=1380}
  assert(started[2].tick==1320 and rows[1].clutch and not rows[1].clutch.blow and not rows[1].clutch.walk and not cycle.gathers_for(1),'the blow outlives a pause')
end
print('PASS the bases of a joint strike leave by the ways they walk')

-- The clutch of base 1 has waited its time at 1200, that of base 2 still hatches. It waits for one that will be there
-- 3,600 ticks after it was ready itself and whose base knows a target, and for no other.
for _,row in ipairs{{2400,{},2580,true},{3660,{},1200},{2400,{[2]=true},1200}} do
  local due,without,left,together=table.unpack(row)
  hatches={[2]=due}
  blind,fighting,places,started,events=without,{},{{0,0},{-150,0}},{},{}
  local rows={{clutch={preset='nests',bought=0,ready=0}},{clutch={preset='nests',bought=0}}}
  storage.fed_cycle={bases=rows,bought=0,alone=0,ended={},outcomes={}}
  storage.fed_director,worked={},nil
  for tick=1200,3000,60 do
    game.tick=tick
    cycle.update({},tick,{difficulty='nightmare',joint_strikes=3,alone_ticks=1200,own_cycle=false})
  end
  assert(started[1] and started[1].tick==left and (started[1].wave.blow~=nil)==(together or false),
    'hatched at '..due..': base 1 left at '..tostring(started[1] and started[1].tick))
end
print('PASS a ready clutch waits only for one that comes along')
