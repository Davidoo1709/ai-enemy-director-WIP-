local fixture=dofile('qa/lua/front_fixture.lua')
local f=fixture()
local purpose=require('field.target_purpose')
local n=f.entity('unit-spawner','biter-spawner',0,0,f.enemy)
local function machine(x,product)
  local e=f.entity('assembling-machine','assembling-machine-2',x,0,f.player)
  e.status=defines.entity_status.working
  e.get_recipe=function() return {products={{name=product,type='item'}}} end
  return e
end
prototypes={item={plate={},cartridge={type='ammo'},rifle={type='gun'},sentry={place_result={type='ammo-turret'}}},
  get_entity_filtered=function(q)
    return q[1].filter=='building' and {{type='pipe',is_building=true},{type='electric-energy-interface',is_building=true},
      {type='beacon',is_building=true}} or {}
  end,entity={['small-biter']={collision_mask={layers={player=true}}}}}
local plain=machine(8,'plate')
local ammo=machine(12,'cartridge')
local gun=machine(14,'rifle')
local turret=machine(16,'sentry')
local power=f.entity('solar-panel','solar-panel',27,0,f.player)
local function rank(e) return purpose.observe(e,n) end
assert(rank(power)>rank(ammo),'energy supply should lead')
-- A fusion plant of Space Age supplies power as any other, and is a building scouts scan for.
do
  local weapons=require('compat.weapons')
  local listed={}
  for _,kind in ipairs(weapons.targets) do listed[kind]=true end
  for _,kind in ipairs{'fusion-reactor','fusion-generator'} do
    local value,evidence=rank(f.entity(kind,kind,30,0,f.player))
    assert(value==rank(power) and evidence=='power supply' and listed[kind],'a '..kind..' is no power supply')
  end
end
-- An energy interface is what it produces: a power plant, or a helper that is nothing by itself.
do
  local turbine=f.entity('electric-energy-interface','wind-turbine',32,0,f.player)
  turbine.power_production=5000
  assert(rank(turbine)==rank(power),'a wind turbine is no power supply')
  turbine.power_production=0
  assert(rank(turbine)==0,'a helper without production has rank '..rank(turbine))
end
for _,e in ipairs{ammo,gun,turret} do
  local value,evidence=rank(e)
  assert(value>rank(plain) and evidence:find(e.get_recipe().products[1].name,1,true),'observed production output missing')
end
ammo.status=17
ammo.get_recipe=function() error('reading a stopped recipe') end
assert(rank(ammo)<rank(plain),'a stopped weapon line kept its production rank')
print('PASS supply, active weapon outputs and idle alternatives')

-- What a unit sees of the plants and the helpers of mods.
do
  settings={global={['fed-difficulty']={value='medium'},['fed-experience']={value=false}}}
  local intel=require('field.intelligence')
  local engagements=require('field.engagements')
  local unit=f.entity('unit','small-biter',500,0,f.enemy)
  local function building(kind,name,x,y,fields)
    local e=f.entity(kind,name,x,y,f.player)
    e.prototype.is_building=true
    for key,value in pairs(fields or {}) do e.prototype[key]=value end
    return e
  end
  -- Forty pipes come before the plant in every scan.
  for i=0,39 do building('pipe','pipe',505+i%10,2+math.floor(i/10)) end
  local turbine=building('electric-energy-interface','wind-turbine',510,10)
  turbine.power_production=5000
  local box=function(r) return {left_top={x=-r,y=-r},right_bottom={x=r,y=r}} end
  local helpers={building('beacon','hidden-beacon',495,3,{selectable_in_game=false,selection_box=box(1)}),
    building('solar-panel','hidden-panel',495,6,{selectable_in_game=true,selection_box=box(0)})}
  local plain=building('beacon','beacon',495,-3,{selectable_in_game=true,selection_box=box(1)})
  local guard=building('ammo-turret','hidden-gun',495,-6,{selectable_in_game=false,selection_box=box(0),attack_parameters={range=18}})
  local defenses,cards=intel.wave_scan({cards={},defenses={}},unit,5,{x=0,y=0})
  local seen={}
  for _,card in ipairs(cards) do seen[card.id]=card end
  assert(seen[turbine.unit_number] and seen[turbine.unit_number].purpose_rank==5,'the wind turbine drowns among pipes')
  assert(seen[plain.unit_number],'a beacon is no card')
  for _,e in ipairs(helpers) do assert(not seen[e.unit_number],'nobody can select the '..e.name..', and it is a card') end
  assert(#defenses==1 and defenses[1].id==guard.unit_number,'a gun that nobody can select is not seen')
  -- A hit tells of no helper either.
  local s=engagements.state()
  s.nests[1]={id=n.unit_number,nest=n}
  s.index[n.unit_number]=1
  local bases=require('field.bases')
  bases.migrate(s)
  intel.impact(s,n,helpers[1],6)
  assert(#bases.book(s,n).cards==0,'a hit on a hidden helper is a card')
  intel.impact(s,n,plain,6)
  assert(#bases.book(s,n).cards==1,'a hit on a beacon is no card')
end
print('PASS a plant of a mod is seen among its pipes, and what nobody can select is no target')

local survey=require('field.industry_survey')
local book={}
local phase={daytime=.5,ticks_per_day=1000}
local function visit(id,seen,daytime,state)
  phase.daytime=daytime
  local note={id=id,name='lab',position={x=id*64,y=0},force_index=1,seen=seen,
    phase=survey.phase(phase),day=phase.ticks_per_day,state=state}
  survey.deliver_shift(book,note)
end
visit(1,100,.5,'outage')
visit(1,120,.5,'outage')
visit(1,600,0,'working')
visit(2,1050,.5,'working')
assert(not survey.shift_prediction(book,phase,1080))
visit(1,1100,.5,'outage')
assert(not survey.shift_prediction(book,phase,1120),'duplicate visit in same window')
visit(2,1600,0,'working')
assert(not survey.shift_prediction(book,phase,1605),'wrong daytime')
phase.daytime=.5
local shift=assert(survey.shift_prediction(book,phase,2100))
assert(shift.id==1,'working control inherited outages')
survey.depart_shift(book,1,2100)
assert(not survey.shift_prediction(book,phase,2110),'duplicate dispatch')
visit(1,2120,.5,'working')
assert(not survey.shift_prediction(book,phase,3100),'working counterexample ignored')
visit(1,1100,.5,'outage')
assert(not survey.shift_prediction(book,phase,3100),'late report revived a disproved window')
print('PASS repeat outages, independent recovery, clock phase, control site and counterexample')
