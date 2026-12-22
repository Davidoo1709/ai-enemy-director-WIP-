-- Units, groups and nests go without a word, as when another mod destroys them: no event names
-- them, and the next slot finds them gone. Two bases play the wave scene, and before the slots a
-- unit of each kind the Director keeps in its books goes in turn, now and then a whole group, and
-- one nest. Every read of a dead object raises, so a slot that forgot to look first ends the spec.
module_dir,qa_dir='mod','qa/lua'
function loads() return 0 end
local ordered=dofile('mod/field/ordered.lua')
local gone={}
local function goes(kind,object)
  gone[kind]=(gone[kind] or 0)+1
  object.valid=false
end
local function unit_goes(kind,u)
  local g=u.commandable.parent_group
  if g and g.valid then
    for i,e in ipairs(g.members) do if e==u then table.remove(g.members,i) break end end
  end
  goes(kind,u)
end
local function first(rows,fits)
  for _,id in ipairs(ordered.keys(rows or {})) do
    local found=fits(rows[id])
    if found and found.valid then return found end
  end
end
local function brood_unit(fits)
  return first(storage.fed_brood and storage.fed_brood.stock,function(r) return r.unit.valid and fits(r) and r.unit end)
end
-- One unit of each book, the first by its id.
local KINDS={
  {'stocked',function() return brood_unit(function(r) return not r.homing end) end},
  {'scout',function() return first(storage.fed_combat.missions,function(t) return t.scout end) end},
  {'counted',function()
    for _,entry in ipairs(storage.fed_combat.nests) do
      for _,u in ipairs(entry.census and entry.census.units or {}) do if u.valid then return u end end
    end
  end},
  {'member',function() return first(storage.fed_waves.records,function(w) return w.group.valid and w.group.members[1] end) end},
}
local turn=0
function before_slot(nests)
  local tick=game.tick
  if tick%240==45 then
    turn=turn%#KINDS+1
    local kind=KINDS[turn]
    local u=kind[2]()
    if u then unit_goes(kind[1],u) end
  end
  if tick%600==150 then
    local u=brood_unit(function(r) return r.homing end)
    if u then unit_goes('homing',u) end
  end
  -- A stocked unit that a fight led away walks home, until it goes.
  local strayed=tick%600==0 and brood_unit(function(r) return not r.homing and not r.unit.commandable.parent_group end)
  if strayed then
    strayed.position,strayed.commandable.command={x=strayed.position.x-120,y=strayed.position.y},nil
  end
  if tick%600==300 then
    local wave=first(storage.fed_waves.records,function(w) return w.group end)
    if wave then
      for _,u in ipairs(wave.members) do u.commandable.parent_group=nil end
      goes('group',wave)
    end
  end
  if tick==9000 then goes('nest',nests[2]) end
end
dofile('qa/lua/wave_scene.lua')
for _,kind in ipairs{'homing','stocked','scout','counted','member','group','nest'} do
  assert(gone[kind],'no '..kind..' went: the scene does not test it')
end
print('PASS units, groups and nests that go without an event raise in no slot')
