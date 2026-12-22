-- What a full book of turret sightings lets go (INTEL-3, TARGET-10): first the turrets that
-- no longer stand, then those beside every way to a building the base knows, the oldest of
-- each first. A guarded place does not look open because newer reports came in.
package.path='mod/?.lua;'..package.path
local fixture=dofile('qa/lua/front_fixture.lua')
local LIMIT=256

local function world()
  local f=fixture()
  local bases=require('field.bases')
  local s={nests={},index={}}
  local n=f.entity('unit-spawner','biter-spawner',0,0,f.enemy)
  s.nests[1]={id=n.unit_number,nest=n}
  s.index[n.unit_number]=1
  bases.migrate(s)
  storage.fed_combat=s
  return s,n,bases.book(s,n)
end

local intel=require('field.intelligence')
local targets=require('campaign.wave_targets')
local traps=require('field.traps')

local function turret(id,x,y,seen) return {id=id,name='gun-turret',type='ammo-turret',position={x=x,y=y},reach=18,seen=seen} end
-- A block of turrets, ten to a row, two tiles apart.
local function block(first,count,x,y,seen)
  local list={}
  for i=1,count do list[i]=turret(first+i,x+(i-1)%10*2,y+math.floor((i-1)/10)*2,seen) end
  return list
end
local function card(id,x,y,seen)
  return {id=id,name='lab',kind='lab',position={x=x,y=y},seen=seen,risk=1,guns=1,purpose_rank=3,hops=0,trail={1}}
end
local function held(book,first,count)
  local have=0
  for _,d in ipairs(book.defenses) do if d.id>first and d.id<=first+count then have=have+1 end end
  return have
end
-- As a wave or a scout brings them, 64 a time.
local function file(s,n,cards,list,tick)
  for i=1,math.max(#list,1),64 do
    local part={}
    for j=i,math.min(i+63,#list) do part[#part+1]=list[j] end
    intel.file_sightings(s,n,cards,part,tick)
  end
end

-- Four well guarded places reported one after the other: the first keeps its guns.
do
  local s,n,book=world()
  for k=1,4 do file(s,n,{card(k*1000,300*k+10,306,1000+100*k)},block(k*1000,60,300*k,300,1000+100*k),1000+100*k) end
  for _,t in ipairs(targets.candidates(s,1,1500,20)) do assert(t.score>=10,'a guarded place looks open: '..t.score) end
  assert(#book.defenses==240)
end

-- Fallen turrets leave before standing ones, the oldest first, and only as many as must.
do
  local s,n,book=world()
  file(s,n,{card(1,0,306,900)},block(1000,100,-10,290,900),900)
  local fallen=block(2000,60,-10,320,1000)
  for i,d in ipairs(fallen) do
    if i%2==0 then d.destroyed=1001 else d.unconfirmed=1001 end
  end
  file(s,n,{},fallen,1000)
  file(s,n,{},block(3000,120,-10,330,1100),1100)
  assert(#book.defenses==LIMIT,'the book holds '..#book.defenses)
  assert(held(book,1000,100)==100 and held(book,3000,120)==120 and held(book,2000,60)==36,'a fallen turret pushed out a standing one')
end

-- Then those that fire near no way to a card go, though they are newer than those that do.
do
  local s,n,book=world()
  file(s,n,{card(1,0,-306,900)},block(1000,60,-10,-300,900),900)
  file(s,n,{},block(2000,256,-10,300,1000),1000)
  assert(#book.defenses==LIMIT and held(book,1000,60)==60,'two reports from the south took the guns of the north')
  assert(held(book,2000,64)==4 and held(book,2064,192)==192,'the oldest of the idle ones did not go first')
  -- With every turret on a way the oldest goes.
  file(s,n,{card(2,0,330,1100)},block(3000,10,-10,298,1100),1100)
  assert(#book.defenses==LIMIT and held(book,1000,60)==50,'a full book did not let the oldest go')
end

-- The turrets beside a way count as on it: a way round the line leads past them.
do
  local s,n,book=world()
  file(s,n,{card(1,0,-306,900)},block(1000,1,35,-200,900),900)
  file(s,n,{},block(2000,256,-10,300,1000),1000)
  assert(held(book,1000,1)==1,'a turret beside the way was forgotten')
end

-- A fallen turret that leaves the book still ends the trap it covered.
do
  local s,n,book=world()
  traps.file(book,{x=0,y=300},20,500)
  local fallen=turret(1,0,302,600)
  fallen.destroyed=700
  intel.file_sightings(s,n,{card(1,0,-306,900)},{fallen},700)
  file(s,n,{},block(2000,256,400,300,1000),1000)
  assert(held(book,0,1)==0 and #book.traps==0,'the trap outlived the turret that proved it gone')
end

print('PASS a full book of turrets lets the fallen go first, then those on no way to a card')
