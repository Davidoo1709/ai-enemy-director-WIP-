-- The walk along a line of turrets in woods and between rocks: what stands on a station is
-- passed beside it or farther out, as on every point a scout walks to. Only ground with no
-- way by ends a side, and the base remembers the place. Water has a shore and is no
-- obstacle to step round.
local trail=require("field.trail")
local trail_legs=require("field.trail_legs")
local fixture=dofile('qa/lua/trail_fixture.lua')
local function equal(v,w,label) assert(v==w,(label or '')..' expected '..tostring(w)..' got '..tostring(v)) end
local function box(p,x,y,half) return math.abs(p.x-x)<=half and math.abs(p.y-y)<=half end

-- Guns at x=85 from y=-300 on, open past the last one: the scout walks at x=59, a station
-- every 16 tiles from y=0.
local function scene(last,obstacles)
  local f=fixture()
  f.line("gun",85,-300,last,20)
  f.blocked=obstacles
  return f,f.trip(0)
end
-- Where the scout backs out to from (67,0), and where the free ground nearest to a station
-- lies on the side of the guns, it walks round the rock on its own side.
local function shadowed(y) return function(p) return p.x>=54 and p.x<59.5 and math.abs(p.y-y)<=6 end end

-- Every place the scout is sent to is free, and those along the line keep 26 tiles from
-- the guns.
local function checked(f,places,label)
  for _,p in ipairs(places) do
    assert(not f.blocked(p),"The scout was sent into an obstacle, "..label)
    for _,gun in ipairs(f.units) do
      if p.x>35 and p.x<67 then
        assert(f.dist2(p,gun.position)>=26^2-1e-3,"The scout was sent within reach + 8 of a gun, "..label)
      end
    end
  end
end

for label,obstacles in pairs{
    ["a tree on a station of each side"]=function(p) return box(p,59,48,.6) or box(p,59,-48,.6) end,
    ["a rock on a station of each side"]=function(p) return box(p,59,48,2.5) or box(p,59,-48,2.5) end,
    ["a cliff across the way of each side"]=function(p) return math.abs(math.abs(p.y)-48)<=5 and p.x>50 and p.x<85 end,
    ["a rock where the scout settles"]=shadowed(0),
    ["a rock on the outer side of a station"]=shadowed(48),
  } do
  local f,op=scene(100,obstacles)
  local places,tick=f.run_out(op,0)
  checked(f,places,label)
  local ends=op.field_notes.line_ends or {}
  assert(#ends==1 and f.dist2(ends[1].position,f.point(85,100))<1e-6,"The end of the line was not found past "..label)
  for _,p in ipairs(places) do assert(p.y>-20,"The scout turned to the other side before "..label) end
  equal(f.run_home(op,tick).outcome,"success","the way home past "..label)
  equal(#(f.book.line_ends or {}),1,"line ends in the book past "..label)
end
print("PASS a tree, a rock or a cliff on a station does not end the walk along a line")

-- The side whose air reads more comes first, with a tree on its first station too.
do
  local f,op=scene(600,function(p) return box(p,59,16,1.5) end)
  for tick=1,3 do f.reach(op,tick) end
  assert(op.field_notes.trail.walk.kind=='step' and op.destination.y>8,"A tree turned the scout to the other side of the line")
end

-- Woods without a way by end both sides. The base keeps both places, and the next trail goes
-- on at one. Sent there and stopped by the same woods, it files the place no more.
do
  local f,op=scene(600,function(p) return math.abs(p.y)>40 and p.x>30 end)
  local _,tick=f.run_out(op,0)
  equal(op.field_notes.trail.ended,"perimeter","reason")
  f.run_home(op,tick)
  local stops=f.book.stops
  equal(#stops,2,"places in the book")
  for _,stop in ipairs(stops) do
    assert(stop.position.x==59 and math.abs(stop.position.y)>=32 and math.abs(stop.position.y)<=40
      and stop.dir.y*stop.position.y>0 and stop.seen>0 and stop.seen<=tick,"The base remembers a wrong place")
  end
  assert(stops[1].side==-stops[2].side,"The base remembers one side twice")
  local again=f.trip(1000)
  assert(again.field_notes.trail.resume,"The next trail did not go on where the woods ended the last")
  _,tick=f.run_out(again,1000)
  f.run_home(again,tick)
  equal(#f.book.stops,1,"places after a trip that came no farther")
end
-- A lake ends the sides as well, and there is nothing to go back to. It is no obstacle: the
-- scout does not step round its shore.
do
  local f=fixture()
  f.line("gun",85,-300,600,20)
  f.wet=function(p) return math.abs(p.y)>44 end
  local op=f.trip(0)
  local places=f.run_out(op,0)
  equal(op.field_notes.trail.ended,"perimeter","reason at a lake")
  for _,p in ipairs(places) do assert(math.abs(p.y)<=33,"The scout stepped onto the shore") end
  assert(not op.field_notes.trail.stops,"The trip remembers a place at a lake")
end
-- Woods on one side and the lake on the other: the one place is in the woods.
do
  local f=fixture()
  f.line("gun",85,-300,600,20)
  f.blocked=function(p) return p.y>40 and p.x>30 end
  f.wet=function(p) return p.y<-44 end
  local op=f.trip(0)
  f.run_out(op,0)
  local stops=op.field_notes.trail.stops
  assert(#stops==1 and stops[1].position.y>0,"The place in the woods is not the only one")
end
-- New rules end the walks the places belong to.
do
  local f,op=scene(600,function(p) return p.y>40 and p.x>30 end)
  local tick=0
  repeat tick=tick+1 f.reach(op,tick) until op.field_notes.trail.stops or tick>60
  equal(#(op.field_notes.trail.stops or {}),1,"places the trip carries")
  trail.forget_reaches(op.field_notes.trail)
  assert(not op.field_notes.trail.stops,"The trip carries a place judged by old reaches")
end
print("PASS ground with no way by ends a side, and the base remembers the place")

-- A leg ends beside the tree that stands on its end, and keeps its heading. A tree of the
-- first ring takes no heading from the nest.
do
  local f=fixture()
  f.blocked=function(p) return box(p,35,0,.6) or box(p,67,0,1.6) end
  local op=f.trip(0)
  equal(op.field_notes.trail.sent.heading,0,"heading of the first leg")
  assert(not f.blocked(op.destination) and f.dist2(op.destination,f.point(35))<=4,"The first leg does not end beside the tree")
  f.reach(op,1)
  equal(op.field_notes.trail.heading,0,"heading past the tree")
  assert(not f.blocked(op.destination) and f.dist2(op.destination,f.point(67))<=16,"The second leg does not end beside the rock")
end
-- A roaming scout leaves in the direction whose turn it is, a tree on its way or not.
do
  local f=fixture()
  f.air=function() return 0 end
  f.blocked=function(p) return box(p,3,32,.6) end
  local op=f.trip(0,"roam",{turn=2,tiles=192})
  equal(op.field_notes.trail.sent.heading,90,"heading of a roaming scout")
  equal(f.book.roams,3,"the next turn")
end
print("PASS a leg ends beside the tree on its end")

-- A tree in the middle of a gap: the scout looks through it from beside the tree.
do
  local f=fixture()
  f.line("gun",85,-300,0,8)
  f.line("gun",85,90,400,8)
  f.blocked=function(p) return box(p,85,43,1.5) end
  local op=f.trip(0)
  local looked
  local tick=0
  while op.field_notes.stage=='out' and tick<90 do
    tick=tick+1
    f.reach(op,tick)
    local walk=op.field_notes.trail.walk
    if walk and walk.kind=='look' then looked=f.point(op.destination.x,op.destination.y) end
  end
  assert(looked and not f.blocked(looked) and f.dist2(looked,f.point(85,43))<=16,"The scout did not look through a gap with a tree in it")
end
print("PASS a gap with a tree in its middle is one to look through")

-- A wave on a trail sees 32 tiles, no farther than its legs: it looks for footing no farther
-- out than that.
do
  local f=fixture()
  local unit={type="unit",name="small-biter",surface=f.surface,position=f.point(0),valid=true,prototype={vision_distance=32}}
  f.surface.entity_prototype_collides=function(_,p)
    assert(f.dist2(p,unit.position)<=32^2+1e-3,"The wave read beyond its sight")
    return box(p,32,0,1.5)
  end
  local notes={trail={turrets={},margin=8,legs={},flat=0,out=1,heading=0,mean=f.point(1)}}
  local p=trail_legs.plan_leg(notes,unit)
  assert(p and not box(p,32,0,1.5) and f.dist2(p,f.point(32))<=16,"The wave's leg does not end beside the tree")
end
print("PASS footing lies in the sight of the unit that walks there")
