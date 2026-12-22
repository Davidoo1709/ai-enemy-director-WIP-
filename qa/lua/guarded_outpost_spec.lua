-- An outpost goes before every other target only while nothing fires on the way there (update
-- 0.34): a building deep inside a factory lies far from all other knowledge as well.
package.path='mod/?.lua;'..package.path
local f=dofile('qa/lua/front_fixture.lua')()
table_size=function(t) local n=0 for _ in pairs(t) do n=n+1 end return n end
settings={global={}}
data={extend=function(_,rows) for _,row in ipairs(rows) do settings.global[row.name]={value=row.default_value} end end}
dofile('mod/settings.lua')
f.enemy.get_evolution_factor=function() return 0 end
local engagements=require('field.engagements')
local bases=require('field.bases')
local targets=require('campaign.wave_targets')
local s=engagements.state()
local home=f.entity('unit-spawner','biter-spawner',0,0,f.enemy)
s.nests[1]={id=home.unit_number,nest=home}
s.index[home.unit_number]=1
bases.migrate(s)
local base=bases.of(s,home)
local book=base.book
local function card(id,x,y,rank)
  return {id=id,name='lab',kind='lab',position={x=x,y=y},seen=1,purpose_rank=rank,guns=0}
end
local function gun(id,x,y) return {id=id,name='gun-turret',type='ammo-turret',position={x=x,y=y},reach=18,seen=1} end
local function order()
  local list={}
  for i,c in ipairs(targets.candidates(s,base.id,1,112)) do list[i]=c.card.id..':'..c.seen_turrets end
  return table.concat(list,' ')
end

-- 66 tiles behind a closed line, and a power plant that one gun covers.
local inner,plant=card(1,316,0,1),card(2,0,300,5)
local function line(from,to)
  local guns={gun(900,0,290)}
  for y=from,to,6 do guns[#guns+1]=gun(1000+y,250,y) end
  return guns
end
book.cards,book.defenses={inner,plant},line(-420,420)
assert(targets.outpost(book,inner,1),'the case needs a building that lies like an outpost')
assert(order():find('^2:1 1:%d+$') and not order():find('1:0'),'a building behind a closed line goes first: '..order())
-- The line ends: the way round it is open, and so is the outpost.
book.defenses=line(-420,12)
assert(order()=='1:0 2:1','an outpost with an open way round the line does not go first: '..order())
-- Seen destroyed, the line guards nothing.
book.defenses=line(-420,420)
for _,d in ipairs(book.defenses) do if d.id~=900 then d.destroyed=1 end end
assert(order()=='1:0 2:1','a destroyed line still guards the outpost: '..order())
-- A card that came without its turrets still says how many guns cover the building; one such
-- building guards the whole outpost.
do
  local side=card(3,330,0,1)
  book.cards,book.defenses={inner,side,plant},{gun(900,0,290)}
  assert(order():find('^1:0'),'the case needs an outpost of two buildings: '..order())
  side.guns=8
  assert(not targets.outpost(book,inner,1) and not targets.outpost(book,side,1),'a building seen under guns is an outpost')
  side.guns=nil
  assert(targets.outpost(book,inner,1),'a card that knows of no guns is guarded')
end
print('PASS an outpost behind a line of turrets does not go before the other targets')

-- Cheap buildings set down again where a wave found no more than those come last; four of them
-- are a place to go to.
do
  local guns={gun(900,0,290)}
  local chests={}
  for i=1,4 do chests[i]=card(10+i,-200-2*i,0,0) end
  book.defenses,book.lures=guns,{{position={x=-203,y=0},seen=1}}
  book.cards={plant,chests[1],chests[2]}
  assert(order():find('^2:1 '),'two chests near a lure go before a guarded power plant: '..order())
  book.cards={plant,chests[1],chests[2],chests[3],chests[4]}
  assert(order():find(' 2:1$'),'four chests near a lure count as decoys: '..order())
  book.lures=nil
end
print('PASS a few new buildings near a lure come after every other target')
