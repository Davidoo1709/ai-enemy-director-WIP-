-- The setting fed-wave-size bounds a defense or a colony mission. What the colony earns and
-- saves follows the spare animals at its nests alone, so nobody makes the enemy poorer by
-- allowing larger fronts.
package.path='mod/?.lua;'..package.path
table_size=function(t) local n=0 for _ in pairs(t) do n=n+1 end return n end
defines={command={go_to_location=1,wander=2,compound=3,stop=4},distraction={none=0,by_enemy=1}}
local budget=require('campaign.wave_budget')
local enemy={get_evolution_factor=function() return 0 end}
prototypes=dofile('qa/lua/roles_fixture.lua').install{entity={['fed-scout-biter-1']={collision_mask={layers={player=true}}}}}

-- A colony of so many nests with five free animals each, without pollution, after half an
-- hour. Its bank, its income and the size of the front it offers.
local function grow(difficulty,nests,size)
  storage={}
  game={forces={enemy=enemy},map_settings={unit_group={max_unit_group_size=200}}}
  local rules=budget.rules{difficulty=difficulty,economy={recruit_max=size,credit_cap=180,income=2}}
  local animals,surface={},{name='nauvis',index=1}
  surface.get_pollution=function() return 0 end
  surface.is_chunk_generated=function() return true end
  surface.find_entities_filtered=function(q) return animals[q.position.x] or {} end
  local registry={nests={},index={}}
  for i=1,nests do
    local nest={valid=true,active=true,name='biter-spawner',type='unit-spawner',unit_number=i,position={x=i*30,y=0},
      force=enemy,surface=surface}
    registry.nests[i],registry.index[i],animals[i*30]={id=i,nest=nest},i,{}
    for j=1,5 do
      animals[i*30][j]={valid=true,active=true,name='small-biter',force=enemy,unit_number=i*100+j,surface=surface,
        position={x=i*30,y=1},commandable={spawner=nest},ai_settings={join_attacks=true}}
    end
  end
  local state=budget.new(0,rules)
  for tick=120,108000,120 do budget.advance(state,rules,tick,registry) end
  return budget.cap(state,rules)..' '..state.last_income,assert(budget.offer(state,rules,108000,0,false)).recruit_limit
end

for _,row in ipairs{{'nightmare',24,'360 24'},{'nightmare',8,'126 13'},{'hard',24,'270 9'},{'medium',24,'180 6'}} do
  local difficulty,nests,want=table.unpack(row)
  local fronts={}
  for i,size in ipairs{30,60,120,180} do
    local wealth
    wealth,fronts[i]=grow(difficulty,nests,size)
    assert(wealth==want,difficulty..' with '..nests..' nests, setting '..size..': bank and income '..wealth..' instead of '..want)
  end
  assert(fronts[1]<fronts[2] and fronts[2]<fronts[3] and fronts[3]<fronts[4] and fronts[4]<=180,
    difficulty..': the setting does not bound a front: '..table.concat(fronts,' '))
end
print('PASS larger fronts do not make a colony poorer')
