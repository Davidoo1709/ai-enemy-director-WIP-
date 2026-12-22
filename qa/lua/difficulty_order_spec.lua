-- The bank and the income of a colony by difficulty (wave_budget.cap and advance): what a
-- colony owns is measured the same way everywhere, so whatever its size a harder difficulty
-- is never the poorer one. While a nest lives the bank has room for a clutch of its own.
package.path='mod/?.lua;'..package.path
table_size=function(t) local n=0 for _ in pairs(t) do n=n+1 end return n end
defines={command={go_to_location=1,wander=2,compound=3,stop=4},distraction={none=0,by_enemy=1}}
local budget=require('campaign.wave_budget')
prototypes=dofile('qa/lua/roles_fixture.lua').install{entity={['fed-scout-biter-1']={collision_mask={layers={player=true}}}}}
local LEVELS={'easy','medium','hard','nightmare'}
local evolution=0
local enemy={get_evolution_factor=function() return evolution end}

-- A colony of so many nests with so many free animals each, without pollution.
local function colony(count,free)
  storage={}
  game={forces={enemy=enemy},map_settings={unit_group={max_unit_group_size=200},enemy_expansion={enabled=true}},tick=0}
  local animals,surface={},{name='nauvis',index=1}
  surface.get_pollution=function() return 0 end
  surface.is_chunk_generated=function() return true end
  surface.find_entities_filtered=function(q) return animals[q.position.x] or {} end
  local registry={nests={},index={}}
  for i=1,count do
    local nest={valid=true,active=true,name='biter-spawner',type='unit-spawner',unit_number=i,position={x=i*30,y=0},
      force=enemy,surface=surface}
    registry.nests[i],registry.index[i],animals[i*30]={id=i,nest=nest},i,{}
    for j=1,free do
      animals[i*30][j]={valid=true,active=true,name='small-biter',force=enemy,unit_number=i*100+j,surface=surface,
        position={x=i*30,y=1},commandable={spawner=nest},ai_settings={join_attacks=true}}
    end
  end
  return registry
end
local function wealth(rules,registry,state,from,till)
  for tick=from,till,120 do budget.advance(state,rules,tick,registry) end
  return budget.cap(state,rules),state.last_income
end
local function rules_of(level,economy) return budget.rules{difficulty=level,economy=economy or {}} end
local function deposit(rules) return math.ceil(budget.target_slots(rules,evolution)*rules.clutch_deposit) end

for _,now in ipairs{0,.3,.7,1} do
  evolution=now
  for _,free in ipairs{2,4,5} do
    for _,count in ipairs{1,4,8,12,16,24,40} do
      local before
      for _,level in ipairs(LEVELS) do
        local rules=rules_of(level)
        local bank,income=wealth(rules,colony(count,free),budget.new(0,rules),120,54000)
        local label=level..' with '..count..' nests of '..free..' at evolution '..now..': '
        assert(bank>=deposit(rules),label..'a bank of '..bank..' has no room for a clutch of '..deposit(rules))
        assert(bank<=rules.credit_cap,label..'a bank of '..bank)
        if before then
          assert(bank>=before.bank and income>=before.income,
            label..'bank and income '..bank..' '..income..' after '..before.bank..' '..before.income)
          -- Easy and Medium have one economy. Two free animals stay at each nest, and the bank
          -- of a few nests holds one clutch.
          if level~='medium' and free>2 and count>=4 then assert(bank>before.bank and income>before.income,label..'no richer than the easier one') end
        end
        before={bank=bank,income=income}
      end
    end
  end
end
print('PASS a harder difficulty has the richer colony at every number of nests')

-- The setting of the bank stays the limit, and the room goes with the last nest.
do
  evolution=1
  local small=rules_of('nightmare',{credit_cap=20})
  assert(wealth(small,colony(1,0),budget.new(0,small),120,3600)==40,'the room of a clutch breaks the limit of the map')
  local rules=rules_of('nightmare')
  local registry,state=colony(3,0),budget.new(0,rules)
  assert(wealth(rules,registry,state,120,3600)==deposit(rules),'three poor nests cannot save for a wave')
  registry.nests[1].nest.valid=false
  registry.nests[2].nest.valid=false
  assert(wealth(rules,registry,state,3720,5400)==deposit(rules),'the last nest cannot save for a wave')
  registry.nests[3].nest.valid=false
  assert(wealth(rules,registry,state,5520,7200)==12 and state.credits<=12,'a colony without nests keeps its bank')
end
print('PASS the bank of a small colony has room for a wave')

-- A daughter nest that got no supply yet counts like any other nest.
do
  evolution=.3
  local rules=rules_of('hard')
  local function banked(daughters)
    local registry=colony(12,5)
    storage.fed_colonies={sites={}}
    for i=1,daughters do storage.fed_colonies.sites[i]={id=i,nest=registry.nests[i].nest,parent=12,supplied=false} end
    assert(require('campaign.colonies').raid_allowed(registry.nests[1].nest,0,rules)==(daughters==0),'the daughters are supplied')
    return wealth(rules,registry,budget.new(0,rules),120,54000)
  end
  assert(banked(0)==banked(6),'daughters without supply make the colony poorer: '..banked(6)..' after '..banked(0))
end
print('PASS daughters without supply count')
