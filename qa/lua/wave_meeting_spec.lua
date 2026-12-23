-- Every waiting wave looks for another one of its base each second: of several it meets the
-- one with the lowest unique_id, and no look sorts the list of all waves.
package.path='mod/?.lua;'..package.path
local f=dofile('qa/lua/front_fixture.lua')()
settings={global={},startup={}}
data={extend=function(_,rows) for _,row in ipairs(rows) do settings.global[row.name]={value=row.default_value} end end}
dofile('mod/settings.lua')
storage.enemy_director={enabled=true,recruitment='free-units',surface_scope='nauvis',initialized_tick=0}
storage.fed_host_options={}
defines.group_state={gathering=0,moving=1,attacking_distraction=2,attacking_target=3,finished=4}
table_size=function(t) local n=0 for _ in pairs(t) do n=n+1 end return n end
script.register_on_object_destroyed=function(object) return object.unique_id end
f.enemy.get_evolution_factor=function() return 0 end
f.map.peaceful_mode=false
prototypes.mod_data={['fed-turret-priors']=f.priors,['fed-roles']={data={units={['small-biter']={role='biter',tier=1,slots=1,price=1,evolution=0}}}}}
storage.fed_link.roles.operation='off'

local waves=require('campaign.waves')
local wave_registry=require('campaign.wave_registry')
local ordered=require('field.ordered')
local budget=require('campaign.wave_budget')
local map_rules=require('campaign.map_rules')
local bases=require('field.bases')
local s=require('field.engagements').state()

-- So many bases, 400 tiles apart, with one wave of two units each that gathers at tick 0.
local function gathering(count)
  storage.fed_waves=nil
  s.nests,s.index,s.bases,s.base_cells,s.queues={},{},nil,nil,nil
  for i=1,count do
    local nest=f.entity('unit-spawner','biter-spawner',400*i,0,f.enemy)
    s.nests[i],s.index[nest.unit_number]={id=nest.unit_number,nest=nest},i
  end
  bases.migrate(s)
  local list={}
  for i=1,count do
    local at=s.nests[i].nest.position
    local g=f.map.create_unit_group{position=at,force=f.enemy}
    g.state=defines.group_state.moving
    for _=1,2 do g.add_member(f.guard(s.nests[i].nest,'small-biter')) end
    list[i]=wave_registry.register(g,bases.of(s,s.nests[i].nest).id,0)
    list[i].phase,list[i].gathers='gathering',0
  end
  return list
end
local function decide(tick)
  game.tick=tick
  waves.decide(tick,budget.wave_rules(nil,budget.rules(map_rules.get()),tick))
end

local keys,sorts=ordered.keys,0
ordered.keys=function(...) sorts=sorts+1 return keys(...) end
for _,count in ipairs{4,64} do
  local list=gathering(count)
  sorts=0
  decide(60)
  for _,wave in ipairs(list) do assert(wave.phase=='gathering','a wave that waits left') end
  assert(sorts==1,count..' waiting waves sorted a list '..sorts..' times')
end
ordered.keys=keys
print('PASS the looks of waiting waves sort nothing')

-- Of the waves that wait at one base each meets the lowest, in whatever order the table
-- holds them.
do
  local log=require('campaign.wave_log')
  local join,met=log.join,{}
  local list=gathering(4)
  local number={}
  for i,wave in ipairs(list) do wave.base,number[wave]=list[1].base,i end
  log.join=function(host,donor,tick) met[#met+1]=number[host]..'<'..number[donor] return join(host,donor,tick) end
  local plain=pairs
  dofile('qa/lua/descending_pairs.lua')
  decide(60)
  pairs,log.join=plain,join
  assert(table.concat(met,' ')=='1<2 1<3 1<4','who met whom: '..table.concat(met,' '))
end
print('PASS a wave meets the one with the lowest id')
