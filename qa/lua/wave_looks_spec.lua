-- A wave that sees the whole of a trap without a turret on it tells its base, as a scout does
-- (spec 5.2.7), also when another wave takes its units.
function table_size(t) local n=0 for _ in pairs(t) do n=n+1 end return n end
local bases=require("field.bases")
local traps=require("field.traps")
local notes=require("campaign.wave_notes")
local fixture=dofile('qa/lua/trail_fixture.lua')
local function equal(v,w,label) assert(v==w,(label or '')..' expected '..tostring(w)..' got '..tostring(v)) end

local function wave(f,id)
  local u={type='unit',name='small-biter',surface=f.surface,force=f.nest.force,unit_number=id,position=f.point(20),valid=true,
    active=true,prototype={vision_distance=30,speed=.2},health=15}
  return {base=bases.of(f.s,f.nest).id,phase='home',group={position=u.position,members={u}},members={[id]=true}},u
end
for _,case in ipairs{{'alone',false,0},{'merged',false,0},{'alone',true,1}} do
  local f=fixture()
  settings={global={['fed-difficulty']={value='medium'},['fed-experience']={value=false}}}
  traps.file(f.book,f.point(100),56,50)
  if case[2] then f.turret('gun',100,20) end
  local w,u=wave(f,70)
  u.position=f.point(97)
  notes.observe(f.s,w,100)
  if case[1]=='merged' then
    local other=wave(f,71)
    notes.absorb(f.s,other,w)
    w=other
  end
  w.group.position=f.point(20)
  assert(notes.deliver(f.s,w,150),"The wave had nothing to tell")
  equal(#f.book.traps,case[3],"traps after a wave "..case[1]..(case[2] and " saw a turret" or ""))
end
print("PASS a wave's look ends a trap without a turret")
