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
package.loaded['campaign.wave_log']={}
package.loaded['campaign.composition']={}
package.loaded['campaign.wave_targets']={known=function(_,id) return not blind[id] and {id=id,position={x=0,y=0}} or nil end}
local function free(id) return fighting[id] and {} or {unit(id)} end
package.loaded['campaign.brood']={
  assault_eggs=function() return 0 end,
  clutch=function() return 1,false end,
  free=function(id) return free(id),{} end,
  take=function(id) return free(id) end}
local cycle=require('campaign.wave_cycle')
cycle.bind{waiting=function() end,host=function() end,start=function() end,register=function(_,id) return {id=id} end}

-- The bases that leave together when the wait of base 1 is over. since: the tick from which
-- the clutch of each base waits.
local function party(since,fronts,without,busy)
  blind,fighting={},{}
  for _,id in ipairs(without) do blind[id]=true end
  for _,id in ipairs(busy or {}) do fighting[id]=true end
  local rows={}
  for id,tick in ipairs(since) do rows[id]={clutch={preset='nests',bought=0,ready=tick}} end
  storage.fed_cycle={bases=rows,bought=0,alone=0,ended={},outcomes={}}
  storage.fed_director={}
  local rules={joint_strikes=fronts,alone_ticks=1200,own_cycle=false}
  cycle.update({},1800,rules)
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
expect('two fronts, the longest wait first','1 3 together',{600,700,650},2,{})
expect('the units of the one that waited longest fight','1 3 together',{600,0,1140},2,{},{2})
expect('nobody else knows a target','1',{600,700,800},3,{2,3})
expect('one front','1',{600,700,800},1,{})
print('PASS a base that cannot go takes no place in a joint strike')
