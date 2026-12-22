-- What a scout's looks tell its base of what the base knows: a turret whose spot is empty is
-- gone, however long ago it was seen and however far it reached, and a trap without a turret
-- ends (spec 5.2.7, 5.7.2).
local bases=require("field.bases")
local traps=require("field.traps")
local line_notes=require("field.line_notes")
local fixture=dofile('qa/lua/trail_fixture.lua')
local function equal(v,w,label) assert(v==w,(label or '')..' expected '..tostring(w)..' got '..tostring(v)) end
local NOW=100005

-- A trip from the book as given, out along the x axis and home. Returns the fixture.
local function trip(fill)
  local f=fixture()
  f.air=function(p) return math.max(0,p.x) end
  fill(f)
  local op=f.trip(NOW)
  local _,tick=f.run_out(op,NOW)
  equal(f.run_home(op,tick).outcome,"success","the way home")
  return f,op
end
local function standing(f,id)
  for _,d in ipairs(f.book.defenses) do if d.id==id then return bases.standing(d) end end
end

-- Seen 37,000 ticks ago, or of a reach the trip can keep no margin from in its own sight.
for _,case in ipairs{{"gun",30000},{"gun",37000},{"laser",37000},{"rocket",30000}} do
  local label=case[1]..", seen "..case[2].." ticks ago"
  local f=trip(function(f)
    f.book.defenses={f.sighting(case[1],7,130,10,NOW-case[2])}
    traps.file(f.book,f.point(130),9,NOW-case[2])
  end)
  equal(standing(f,7),false,"a turret that is gone still stands in the book: "..label)
  equal(#f.book.traps,0,"traps where its turret is gone, "..label)
end
-- One that stands does, and so does one the scout never came near.
do
  local id
  local f=trip(function(f)
    id=f.turret("gun",130,45).unit_number
    f.book.defenses={f.sighting("gun",id,130,45,NOW-37000),f.sighting("gun",8,130,400,NOW-37000)}
  end)
  equal(standing(f,id),true,"a turret that stands")
  equal(standing(f,8),true,"a turret nobody looked at")
end
-- Every turret of a long line is reported, and each once.
do
  local f,op=trip(function(f)
    f.book.defenses={}
    for i=1,200 do f.book.defenses[i]=f.sighting("gun",i,60+i,10,NOW-37000) end
  end)
  equal(#op.field_notes.gone,200,"turrets reported gone")
  for i=1,200 do equal(standing(f,i),false,"turret "..i) end
end
-- A full scan shows no spot empty and no trap open.
do
  local f=fixture()
  for i=0,69 do f.turret("gun",100+i%10,-20+5*math.floor(i/10)) end
  f.book.defenses={f.sighting("gun",7,62,30,NOW-37000)}
  traps.file(f.book,f.point(62),9,NOW-37000)
  local op=f.trip(NOW)
  op.scout.position=f.point(76)
  f.step(op,NOW+15,false)
  equal(op.field_notes.trail.ended,"blind","reason")
  assert(not op.field_notes.gone and not op.field_notes.open_traps,"A full scan reported a spot empty")
end
print("PASS a scout that sees an empty spot tells its base, however old the sighting")

-- A search looks at its goal once it is there, and tells the same.
do
  local f=fixture()
  f.book.defenses={f.sighting("gun",7,100,35,NOW-37000)}
  traps.file(f.book,f.point(100,-5),9,NOW-100)
  local op=f.trip(NOW,"search",{position=f.point(100),contact_id=99,seen=NOW-50})
  op.scout.position=f.point(100)
  f.step(op,NOW+301,true)
  assert(op.field_notes.gone and op.field_notes.gone[1].id==7 and op.field_notes.open_traps,"The search missed what is gone at its goal")
end

-- The trap where a tank or a player killed the waves: the base never knew a turret there. A
-- look that takes in its whole circle ends it, one from farther off does not.
local function trap(y,seen) return function(f) traps.file(f.book,f.point(130,y),56,seen or NOW-20000) end end
equal(#trip(trap(5)).book.traps,0,"traps the scout walked through")
equal(#trip(trap(30)).book.traps,1,"traps the scout saw a part of")
-- With a turret on it the trap stays, whether the base knew of it or the scout sees it first.
for _,known in ipairs{false,true} do
  local f=trip(function(f)
    trap(5)(f)
    local id=f.turret("gun",130,28).unit_number
    if known then f.book.defenses={f.sighting("gun",id,130,28,NOW-20000)} end
  end)
  equal(#f.book.traps,1,"traps with a turret, "..(known and "known" or "new"))
end
-- One beyond the scout's sight that the base knows: the look says nothing.
do
  local f=fixture()
  trap(5)(f)
  f.book.defenses={f.sighting("laser",70,161,5,NOW-100)}
  local op=f.trip(NOW)
  op.scout.position=f.point(120)
  f.step(op,NOW+15,false)
  assert(not op.field_notes.open_traps,"A look past a known turret was taken for an open trap")
end
-- A turret that came into view after the look, and one the base heard of in the meantime.
do
  local f=fixture()
  trap(5)(f)
  local op=f.trip(NOW)
  op.scout.position=f.point(130)
  f.step(op,NOW+15,false)
  assert(op.field_notes.open_traps,"The scout did not look at the trap")
  local saved=op.field_notes.open_traps
  op.scout.position=f.point(130,-30)
  f.step(op,NOW+30,false)
  equal(next(op.field_notes.open_traps),next(saved),"the look after the scout walked on")
  f.turret("gun",130,28)
  op.scout.position=f.point(130)
  f.step(op,NOW+45,false)
  assert(not op.field_notes.open_traps,"A turret on the trap did not take the look back")
end
do
  local f=fixture()
  trap(5)(f)
  local op=f.trip(NOW)
  local _,tick=f.run_out(op,NOW)
  f.book.defenses={f.sighting("gun",70,130,28,NOW+5)}
  f.run_home(op,tick)
  equal(#f.book.traps,1,"traps with a turret the base heard of since")
end
-- A wave that died there after the look proves the trap anew.
do
  local f=fixture()
  trap(5)(f)
  local op=f.trip(NOW)
  local _,tick=f.run_out(op,NOW)
  traps.file(f.book,f.point(130,5),20,tick+1)
  f.run_home(op,tick+1)
  equal(#f.book.traps,1,"traps proven after the look")
end
-- What nobody looked at stays, whatever the age of its proof. The engine scene of a trap dates
-- it back past the start of the map.
do
  local f=fixture()
  trap(5,-200000)(f)
  line_notes.open_traps(f.book)
  line_notes.open_traps(f.book,function() end)
  equal(#f.book.traps,1,"traps nobody looked at")
  line_notes.open_traps(f.book,function() return NOW end)
  equal(#f.book.traps,0,"old traps seen without a turret")
end
print("PASS a trap without a turret ends once a scout has seen the whole of it")
