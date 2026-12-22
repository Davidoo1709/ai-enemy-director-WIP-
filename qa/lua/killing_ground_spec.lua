-- The dead behind one line count at every sector behind it (update 0.34): a lost wave sends the
-- next one to another side, not one square further along at the same guns.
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

local targets=require('campaign.wave_targets')
local contacts=require('field.contact_map')
local deaths=require('campaign.death_memory')
local engagements=require('field.engagements')
local bases=require('field.bases')
local s=engagements.state()
local home=f.entity('unit-spawner','biter-spawner',0,0,f.enemy)
s.nests[1]={id=home.unit_number,nest=home}
s.index[home.unit_number]=1
bases.migrate(s)
local base=bases.of(s,home)

local function gun(id,x,y) return {id=id,name='gun-turret',type='ammo-turret',position={x=x,y=y},reach=18,seen=0} end
local function card(id,x,y) return {id=id,name='solar-panel',kind='solar-panel',position={x=x,y=y},seen=0,purpose_rank=5,guns=1} end
-- A line at x (reach 18), guns the step apart.
local function wall(list,from,x,step)
  for y=-420,420,step do list[#list+1]=gun(from+#list,x,y) end
  return list
end
local function lost(at,slots) deaths.record(s,base.id,contacts.sector(at.position),nil,slots,0) end
local function rows()
  local by={}
  local list=targets.candidates(s,base.id,0,112)
  for _,c in ipairs(list) do by[c.card.id]=c end
  return by,list
end

-- Three cards behind a line in the east, one behind a thicker line in the west.
local a,b,c,other=card(1,300,-10),card(2,300,10),card(3,300,300),card(4,-300,0)
do
  base.book.cards,base.book.defenses,base.book.deaths={a,b,c,other},wall(wall({},500,250,10),500,-250,8),{}
  local by,list=rows()
  assert(contacts.sector(a.position)~=contacts.sector(b.position)
    and by[4].seen_turrets>by[1].seen_turrets and list[1].card~=other,'the case needs a thicker line in the west')
  lost(a,112)
  by,list=rows()
  assert(by[1].loss==112 and by[1].deaths==112,'the dead of a sector do not count there')
  -- The walks to a and b share some of their guns, those to a and c none.
  assert(by[2].deaths==0 and by[2].loss>0 and by[2].loss<=112,'the guns behind which a wave died count nothing one sector on: '..by[2].loss)
  assert(by[3].loss==0 and by[4].loss==0,'the dead count behind other guns')
  assert(list[1].card~=b and list[1].card~=a,'the next wave goes at the same guns')
  assert(by[2].score==by[2].seen_turrets+.5*by[2].loss,'the score leaves the loss out')
end
print('PASS the dead of a sector count behind the same turrets')

-- From here on no way leads round the few guns.
require('field.route').to=function() end
-- The share is that of the turrets on the walk of the row that counts it, and the most of
-- several, never their sum.
do
  base.book.cards,base.book.deaths={a,b},{}
  a.position,b.position={x=300,y=0},{x=300,y=50}
  base.book.defenses={gun(1,250,0),gun(2,250,10),gun(3,250,45),gun(4,250,52),gun(5,100,8),gun(6,250,33)}
  local by=rows()
  assert(by[1].seen_turrets==3 and by[2].seen_turrets==4,by[1].seen_turrets..' and '..by[2].seen_turrets..' turrets')
  lost(a,60)
  assert(rows()[2].loss==15,'one of four shared turrets gives '..rows()[2].loss)
  base.book.deaths={}
  lost(b,60)
  assert(rows()[1].loss==20,'one of three shared turrets gives '..rows()[1].loss)
  -- A third sector shares another of them.
  base.book.cards[3]=card(3,300,-36)
  table.insert(base.book.defenses,gun(7,250,-20))
  lost(base.book.cards[3],40)
  assert(rows()[1].seen_turrets==3 and rows()[1].loss==20,'without a shared turret the third sector counts')
  base.book.defenses[7].position.y=-17
  by=rows()
  assert(by[1].seen_turrets==4 and by[3].seen_turrets==1 and by[1].loss==15,'the losses add up: '..by[1].loss)
  lost(a,30)
  assert(rows()[1].loss==30,'its own dead are more: '..rows()[1].loss)
end
-- Behind no turret nothing is shared: an open outpost stays open.
do
  base.book.cards,base.book.defenses,base.book.deaths={a,other},{gun(1,250,0)},{}
  lost(a,112)
  local by,list=rows()
  assert(by[4].loss==0 and by[4].seen_turrets==0 and list[1].card==other)
end
print('PASS the share is that of the turrets on the walk, and losses never add up')
