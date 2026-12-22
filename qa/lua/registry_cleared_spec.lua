-- Cleared nests leave the registry before a living one does (INTEL-1): the entry of a nest
-- that left its base is the first to be used again, in a full registry and below its limit.
package.path='mod/?.lua;'..package.path
local fixture=dofile('qa/lua/front_fixture.lua')

local function world()
  local f=fixture()
  defines.group_state={moving=1,finished=4}
  local combat=require('field.engagements')
  local s=combat.state()
  local placed=0
  local function spawn()
    placed=placed+1
    local n=f.entity('unit-spawner','biter-spawner',100*placed,0,f.enemy)
    combat.on_spawned{entity=n}
    return n
  end
  return s,spawn,combat,require('field.bases'),require('field.nest_registry')
end

local function living(s)
  local count=0
  for _,e in ipairs(s.nests) do if e.nest.valid then count=count+1 end end
  return count
end

local function indexed(s)
  local count=0
  for id,slot in pairs(s.index) do
    count=count+1
    assert(s.nests[slot].id==id,'the index points at another entry')
  end
  assert(count==#s.nests,'the registry lost density or index entries')
end

-- Every entry stands in one queue once, forwards and backwards.
local function queued(s)
  local count=0
  for _,q in pairs(s.queues) do
    local id,older=q.oldest
    while id do
      local e=s.nests[s.index[id]]
      assert(e.older==older,'a queue is torn')
      count,older,id=count+1,id,e.newer
    end
    assert(q.newest==older,'a queue lost its end')
  end
  assert(count==#s.nests,'an entry stands in no queue')
end

-- The nest was attacked, which witnesses it, and dies.
local function clear(s,n,registry,bases,tick)
  registry.witness(s,n.unit_number,tick)
  n.valid=false
  bases.remove(s,n.unit_number)
end

-- 300 nests live all game while 400 others are founded, attacked and cleared.
do
  local s,spawn,_,bases,registry=world()
  local stay={}
  for i=1,300 do stay[i]=spawn() end
  for i=1,400 do
    game.tick=i
    clear(s,spawn(),registry,bases,i)
  end
  for _,n in ipairs(stay) do assert(s.index[n.unit_number],'a living nest was forgotten for a cleared one') end
  assert(#s.nests==301,'cleared nests kept their places: '..#s.nests)
  assert(s.next_base==701,'a living nest had to found its base again')
  indexed(s)
  queued(s)
end

-- A full registry whose witnessed nests die takes the new ones in their places, also in the
-- ticks after it refused one, and a nest reported dead twice gives its place once.
do
  local s,spawn,_,bases,registry=world()
  local nests={}
  for i=1,registry.limit do nests[i]=spawn() end
  for i=1,100 do
    clear(s,nests[i],registry,bases,i)
    bases.remove(s,nests[i].unit_number)
  end
  s.refused_until=1000
  local new={}
  for i=1,100 do new[i]=spawn() end
  assert(living(s)==registry.limit,'a full registry kept cleared nests: '..living(s))
  for i=101,registry.limit do assert(s.index[nests[i].unit_number],'a living nest was put out') end
  for _,n in ipairs(new) do assert(s.index[n.unit_number],'a new nest found no place') end
  indexed(s)
  queued(s)
end

-- A living nest that a full registry let go registers again in the place of a cleared one
-- and keeps it: it is not one of the cleared nests itself, and its base goes with it.
do
  local s,spawn,_,bases,registry=world()
  local nests={}
  for i=1,registry.limit do nests[i]=spawn() end
  spawn()
  local back=nests[1]
  assert(not s.index[back.unit_number],'the full registry let another nest go')
  clear(s,nests[2],registry,bases,1)
  registry.remember(s,back,1)
  clear(s,nests[3],registry,bases,2)
  spawn()
  spawn()
  assert(s.index[back.unit_number],'a living nest lost its place as a cleared one')
  local base=bases.of(s,back)
  assert(#base.members==1 and base.members[1]==back.unit_number)
  back.valid=false
  bases.remove(s,back.unit_number)
  assert(not s.bases[base.id],'the base of a dead nest stayed')
  indexed(s)
  queued(s)
  -- No base names a nest without an entry.
  for id,b in pairs(s.bases) do
    for _,member in ipairs(b.members) do
      local slot=s.index[member]
      assert(slot and s.nests[slot].base==id,'a base names a nest that left the registry')
    end
  end
end

-- A game of 0.33 comes with cleared nests in its registry, those that had left their base
-- and those no event reported. They give their places from the next nest on.
do
  local s,spawn,combat,bases,registry=world()
  local nests={}
  for i=1,20 do nests[i]=spawn() end
  for i=1,10 do clear(s,nests[i],registry,bases,i) end
  for i=11,12 do nests[i].valid=false end
  s.cleared=nil
  combat.migrate(s)
  combat.migrate(s)
  assert(#s.cleared==12,'a cleared nest lines up twice')
  for _=1,12 do spawn() end
  assert(#s.nests==20 and living(s)==20,'the cleared nests of a running game kept their places')
  combat.migrate(s)
  spawn()
  assert(#s.nests==21,'a second migration freed a living nest')
  local count=0
  for _ in pairs(s.bases) do count=count+1 end
  assert(count==21,'a cleared nest kept its base')
  indexed(s)
  queued(s)
end

print('PASS cleared nests give their registry entries to new ones before any living nest does')
