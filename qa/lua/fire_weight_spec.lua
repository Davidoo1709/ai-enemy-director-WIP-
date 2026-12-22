-- A sector is as strong as the fire on the way there (update 0.34): each turret counts by its
-- damage a second in gun turrets, observed or prior, not as one of so many.
package.path='mod/?.lua;'..package.path
local f=dofile('qa/lua/front_fixture.lua')()
settings={global={}}
data={extend=function(_,rows) for _,row in ipairs(rows) do settings.global[row.name]={value=row.default_value} end end}
dofile('mod/settings.lua')
storage.enemy_director={enabled=true,recruitment='free-units',surface_scope='nauvis',initialized_tick=0}
f.enemy.name,f.player.name='enemy','player'
f.enemy.get_evolution_factor=function() return 0 end
table_size=function(t) local n=0 for _ in pairs(t) do n=n+1 end return n end
script.register_on_object_destroyed=function(object) return object.unique_id end

-- The turrets of the base game: the prior of the first two comes from the data stage, that of a
-- gun turret from the first magazine, 50 a second.
prototypes.mod_data={['fed-turret-priors']={data={turrets={
  ['flamethrower-turret']={hits={{amount=17.7,type='fire'}},cooldown=4,category='flamethrower'},
  ['laser-turret']={hits={{amount=20,type='laser'}},cooldown=40,category='laser'},
  ['odd-turret']={hits={{amount=500,type='laser'}},cooldown=40,uncertain=true}}}}}
prototypes.item={['firearm-magazine']={ammo_category={name='bullet'},get_ammo_type=function()
  return {action={{type='direct',action_delivery={{type='instant',target_effects={{type='damage',damage={amount=5,type='physical'}}}}}}},
    range_modifier=1}
end}}
prototypes.get_item_filtered=function() return prototypes.item end
for name,kind in pairs{['gun-turret']='ammo-turret',['flamethrower-turret']='fluid-turret',['laser-turret']='electric-turret',
    ['odd-turret']='electric-turret'} do
  prototypes.entity[name]={name=name,type=kind,
    attack_parameters={cooldown=6,damage_modifier=1,ammo_categories={kind=='ammo-turret' and 'bullet' or 'none'},range=18}}
end

local targets=require('campaign.wave_targets')
local route=require('field.route')
local fire=require('campaign.turret_fire')
local weapons=require('compat.weapons')
local engagements=require('field.engagements')
local bases=require('field.bases')
local s=engagements.state()
local home=f.entity('unit-spawner','biter-spawner',0,0,f.enemy)
s.nests[1]={id=home.unit_number,nest=home}
s.index[home.unit_number]=1
bases.migrate(s)
local base=bases.of(s,home)

local book=base.book
-- No way leads round the few turrets.
route.to=function() end
local function line(list,name,count,x)
  for i=1,count do
    list[#list+1]={id=1000+#list,name=name,type='ammo-turret',position={x=x,y=4*i-10},reach=18,seen=0}
  end
  return list
end
local function card(id,x) return {id=id,name='solar-panel',kind='solar-panel',position={x=x,y=0},seen=0,purpose_rank=5,guns=1} end
local function class(name) return weapons.profile(prototypes.entity[name],name,prototypes.entity[name].type).class end
local function rows(tick)
  local by,list={},targets.candidates(s,base.id,tick or 0,100)
  for _,c in ipairs(list) do by[c.card.id]=c end
  return by,list
end

do
  local east,west=card(1,300),card(2,-300)
  book.cards,book.defenses={east,west},line(line({},'flamethrower-turret',3,200),'gun-turret',4,-200)
  local by,list=rows()
  assert(list[1].card==west,'three flamethrower turrets go before four gun turrets')
  assert(by[1].seen_turrets==3 and by[2].seen_turrets==4,'the count of the turrets is not the plain one')
  assert(by[1].score==12 and by[2].score==4,'the scores are '..by[1].score..' and '..by[2].score)
  -- Four laser turrets fire less than three gun turrets.
  book.defenses=line(line({},'laser-turret',4,200),'gun-turret',3,-200)
  by,list=rows()
  assert(list[1].card==east and by[1].score==2.5,'four laser turrets give '..by[1].score)
  -- What the base observed replaces the prior on both sides, while it is not too old.
  book.fire={[class('laser-turret')]={rate=100,tick=0}}
  assert(rows()[1].score==8,'the observed rate gives '..rows()[1].score)
  book.fire[class('gun-turret')]={rate=200,tick=0}
  by=rows()
  assert(by[1].score==2 and by[2].score==3,'against observed gun turrets '..by[1].score..' and '..by[2].score)
  east.seen,west.seen=36001,36001
  assert(rows(36001)[1].score==2.5,'an old rate still counts')
  book.fire=nil
end
print('PASS a sector is as strong as the fire of its turrets')

-- A turret whose fire nobody knows counts as a gun turret, and so does every one where no gun
-- turret is there to measure by.
do
  local function weight(name) return fire.weight(book,name,0) end
  assert(weight('gun-turret')==1 and weight('odd-turret')==1 and weight('gone-turret')==1,'an unknown turret is no gun turret')
  assert(weight('flamethrower-turret')==4 and weight('laser-turret')==0.625,weight('laser-turret'))
  book.fire={[class('gun-turret')]={rate=0,tick=0}}
  assert(weight('laser-turret')==1,'a gun turret without fire is a measure')
  book.fire={[class('laser-turret')]={rate=1,tick=0}}
  assert(weight('laser-turret')==0.5,'a turret counts less than half a gun turret')
  book.fire=nil
  local gun=prototypes.entity['gun-turret']
  prototypes.entity['gun-turret']=nil
  assert(weight('flamethrower-turret')==1)
  prototypes.entity['gun-turret']=gun
end
-- The way round goes before the straight one where less fire falls on it, not where fewer stand.
do
  route.to=function() return {way={{x=0,y=0},{x=0,y=300},{x=300,y=300},{x=300,y=0}}} end
  book.cards={card(1,300)}
  for _,case in ipairs{{'flamethrower-turret',true},{'laser-turret',false}} do
    book.defenses=line({},case[1],2,150)
    for i=1,3 do
      book.defenses[2+i]={id=1100+i,name='gun-turret',type='ammo-turret',position={x=150,y=290+5*i},reach=18,seen=0}
    end
    local row=rows()[1]
    assert((row.way~=nil)==case[2] and row.seen_turrets==(case[2] and 3 or 2),case[1]..': '..row.seen_turrets..' turrets')
  end
end
print('PASS the way with less fire is the one that counts')
