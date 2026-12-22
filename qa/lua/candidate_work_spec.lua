-- The candidates of a base with a full book (update 0.34): the list counts the turrets that
-- fire on a walk in one pass over them, and comes to the same rows in the same order as with
-- the count of turret_cover.exposure.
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
local turret_cover=require('field.turret_cover')
local engagements=require('field.engagements')
local bases=require('field.bases')
local s=engagements.state()
local home=f.entity('unit-spawner','biter-spawner',0,0,f.enemy)
s.nests[1]={id=home.unit_number,nest=home}
s.index[home.unit_number]=1
bases.migrate(s)
local base=bases.of(s,home)

-- The same numbers in every run: a linear congruence.
local seed=1
local function draw(n)
  seed=(seed*16807)%2147483647
  return seed%n
end
-- A closed or an open line at a distance to one side, and single turrets all over.
local function factory(count,step)
  local guns,cards={},{}
  local x,from=150+draw(100),-200+draw(200)
  for i=1,count do
    local line=i<=count*3/4
    guns[i]={id=1000+i,name='gun-turret',type='ammo-turret',reach=({18,24,30})[1+draw(3)],seen=0,
      position=line and {x=x+4*(i%2),y=from+i*step} or {x=draw(800)-400,y=draw(800)-400}}
  end
  for i=1,12 do
    cards[i]={id=i,name='radar',kind='radar',seen=0,purpose_rank=draw(4),guns=0,
      position={x=draw(900)/2+100,y=draw(1600)/2-400}}
  end
  return cards,guns
end
local function described(list)
  local rows={}
  for i,c in ipairs(list) do
    rows[i]=string.format('%d:%d:%.17g:%s',c.card.id,c.seen_turrets,c.score,c.way and #c.way or 'straight')
  end
  return table.concat(rows,' ')
end

do
  local near,layouts,round=turret_cover.near_walk,0,0
  for _,count in ipairs{8,40,128,256} do
    for _=1,25 do
      base.book.cards,base.book.defenses=factory(count,4+draw(4))
      local list=targets.candidates(s,base.id,0,100)
      turret_cover.near_walk=function(turrets,path,margin)
        assert(margin==0,'a turret counts that does not reach the walk')
        local fired={}
        for _,t in ipairs(turrets) do
          if turret_cover.exposure({t},path)==1 then fired[#fired+1]=t end
        end
        return fired
      end
      local slow=targets.candidates(s,base.id,0,100)
      turret_cover.near_walk=near
      assert(described(list)==described(slow),count..' turrets: '..described(list)..' instead of '..described(slow))
      for _,c in ipairs(list) do
        layouts=layouts+(c.seen_turrets>0 and 1 or 0)
        round=round+(c.way and 1 or 0)
      end
    end
  end
  assert(layouts>200 and round>200,'the layouts hold too few guarded cards or ways round: '..layouts..' '..round)
end
-- A walk that only touches a reach is not fired on.
do
  local card={id=1,name='radar',kind='radar',seen=0,purpose_rank=1,guns=0,position={x=300,y=0}}
  base.book.cards={card}
  for _,case in ipairs{{18,0},{17.999,1}} do
    base.book.defenses={{id=1001,name='gun-turret',type='ammo-turret',position={x=150,y=case[1]},reach=18,seen=0}}
    local row=targets.candidates(s,base.id,0,100)[1]
    assert((row.seen_turrets>0 or row.way~=nil)==(case[2]==1),'a turret '..case[1]..' tiles beside the walk')
  end
end
print('PASS the candidates of a full book are those of the plain count')
