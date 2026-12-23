-- What a scout makes of what it sees: which building behind a gun is open, and what a shot tells it.
local field=dofile("qa/lua/trail_fixture.lua")
local missions=require("field.missions")
local perimeter=require("field.perimeter")

local function equal(v,w,label) assert(v==w,(label or '')..' expected '..tostring(w)..' got '..tostring(v)) end

-- A solar panel that no gun covers, with a gun on the straight way to it: the trail goes on.
-- With the gun beside that way it turns home.
do
  local function outcome(gun_y,kind,known)
    local f=field()
    local op=f.trip(0,kind,{position=f.point(200)})
    op.scout.position=f.point(25,-11)
    if known then op.field_notes.caution.turrets[1]=known end
    if gun_y then f.turret('gun',40,gun_y) end
    f.building('solar-panel','solar-panel',55,11)
    f.step(op,30,false)
    assert(#op.field_notes.cards==1 and op.field_notes.cards[1].guns==0,'the scout did not see an unguarded panel')
    return op.field_notes.stage
  end
  equal(outcome(0),'out','a panel behind a gun')
  equal(outcome(-30),'home','a panel beside a gun')
  equal(outcome(),'home','a panel in the open')
  equal(outcome(0,'scout'),'out','a panel behind a gun, seen by a short scout')
  equal(outcome(nil,'scout'),'home','a panel in the open, seen by a short scout')
  -- A gun that only an earlier look showed fires on the way too.
  equal(outcome(nil,'scout',{id=7,position={x=60,y=-26},reach=36}),'out','a panel behind a gun the short scout knows')

  -- The reach a trip counts with for a gun near its nest is shorter than its fire.
  local cover=require('field.turret_cover')
  assert(not cover.free_way({{position={x=5,y=10},reach=2,actual=18}},{x=0,y=0},{x=10,y=0}),'a cut reach opened the way')
end
print("PASS a building behind a gun turns no scout home, one with an open way does")

-- The same rule for the gaps of a line: such a building is no weak point.
do
  local f=field()
  local op=f.trip(0)
  op.scout.position=f.point(25,-11)
  local function points(x,y)
    local t={turrets={{id=1,position=f.point(40),reach=18}},legs={},margin=8,heading=0,mean={x=1,y=0},flat=0,out=1}
    local notes={stage='out',trail=t,cards={{id=5,position=f.point(x,y),seen=1}}}
    perimeter.step(notes,op.scout,1,false,0)
    return #notes.weak_points
  end
  equal(points(55,11),0,'weak points behind the gun')
  equal(points(30,-30),1,'weak points beside the gun')
end
print("PASS a building behind a gun is no weak point")

-- A shot shows where the gun stands, however far off. A party on its way out stops short of it; one that
-- nobody can keep out of turns it home, but not a messenger; a trail files it and turns home as at any hit.
do
  local function shot(kind,range,spec)
    local f=field()
    local gun
    local op=f.trip(0,kind,spec)
    op.group.unique_id=op.id
    op.scout.commandable={parent_group=op.group}
    f.s.missions={[op.id]=op}
    gun=f.building('ammo-turret','far-gun-'..range,90,0,{is_building=true,attack_parameters={range=range}})
    prototypes.entity[gun.name]=gun.prototype
    op.scout.position=f.point(30)
    missions.wounded(f.s,{entity=op.scout,cause=gun,damage_type={name='physical'},tick=14})
    equal(op.field_notes.defenses[1] and op.field_notes.defenses[1].id,gun.unit_number,'the gun filed by '..kind)
    equal(op.field_notes.defenses[1].reach,range,'its reach')
    local result=f.step(op,15,false)
    return op,result,f
  end
  local op,result=shot('search',50,{position={x=200,y=0},contact_id=9})
  equal(op.field_notes.stage,'out','a search shot at by a gun it can keep out of')
  assert(op.field_notes.standoff and result.position.x<=90-58+.6,'the search did not stop short of the gun')
  op=shot('search',224,{position={x=200,y=0},contact_id=9})
  equal(op.field_notes.stage,'home','a search under a gun nobody can keep out of')
  local receiver=field().nest
  op=shot('relay',224,{position={x=200,y=0},receiver=receiver})
  equal(op.field_notes.stage,'out','a messenger under a gun nobody can keep out of')
  equal(#op.field_notes.caution.turrets,0,'the guns a messenger plans by')
  op=shot('trail',50)
  equal(op.field_notes.stage,'home','a trail that was hit')
  equal(#op.field_notes.trail.turrets,1,'the guns its trip knows')
end
print("PASS a shot files the gun it came from and turns the party aside or home")

-- A double wall hides nothing: with 150 pieces of it in view a scout and a wave still see the three drills
-- beside them, and the chest among forty belts. What a front key says stays: such a look is not
-- complete, and one that shows less than 48 walls and machines together is.
do
  local intel=require("field.intelligence")
  local function look(walls,machines,belts,sight)
    local f=field()
    prototypes.get_entity_filtered=function() return {{type='container',is_building=true},{type='transport-belt',is_building=true},{type='splitter',is_building=true}} end
    local u=f.trip(0).scout
    u.position=f.point(100)
    if sight then u.name,u.prototype='small-biter',{vision_distance=sight} end
    for i=0,walls-1 do f.building('wall','stone-wall',110+i%2,-math.floor(i/2)/3) end
    local wanted={}
    for i=1,machines do wanted[#wanted+1]=f.building('mining-drill','electric-mining-drill',112+i%3,i/8) end
    for i=1,belts do f.building(i%2==0 and 'transport-belt' or 'splitter','belt',90,-20+i) end
    wanted[#wanted+1]=f.building('container','steel-chest',95)
    local notes={cards={},defenses={}}
    local scan,cards=intel.wave_scan(notes,u,1,f.nest.position)
    local shown={}
    for _,card in ipairs(cards) do shown[card.id]=card end
    for _,e in ipairs(wanted) do assert(shown[e.unit_number],'a look past '..walls..' walls does not show the '..e.name) end
    local front=shown[wanted[1].unit_number].front
    assert(walls==0 or front:find('W1',1,true),'the look lost the wall beside a drill: '..front)
    return scan.crowded,front:sub(-1)=='+'
  end
  local function complete(v,...)
    local crowded,partial=look(...)
    assert((crowded or false)==not v and partial==not v,'the look with '..table.concat({...},', ')..' is not judged as it was')
  end
  complete(false,150,3,40)
  complete(false,150,3,40,30)
  complete(false,44,4,0)
  complete(true,44,2,0)
  complete(false,0,2,12)
  local f=field()
  local u=f.trip(0).scout
  for i=1,5 do f.building('transport-belt','belt',10,i) end
  for i=1,12 do f.building('container','steel-chest',12,i) end
  for _,e in ipairs(require("field.contact_map").infrastructure(u,40)) do assert(e.type=='container','a belt took a place') end
end
print("PASS walls and belts do not hide the machines beside them")

local intel=require("field.intelligence")
local units=require("campaign.brood_units")

-- The far look: a scout sees a turret 100 tiles away, once in 30 ticks and at the end of a walk, and dates one
-- it holds anew. What it cannot see from there it does not know, and an escort's biters see no farther than ever.
do
  local f=field(100)
  local op=f.trip(0)
  local u,notes=op.scout,op.field_notes
  u.position=f.point(20)
  local near,far=f.turret('gun',119,0),f.turret('gun',121,0)
  f.step(op,15,false)
  equal(#notes.defenses,0,'turrets at an update between two far looks')
  f.step(op,60,false)
  equal(#notes.defenses,1,'turrets of a far look')
  equal(notes.defenses[1].id,near.unit_number,'the turret within 100 tiles')
  equal(#notes.trail.turrets,1,'turrets the trip knows')
  f.step(op,90,false)
  equal(notes.defenses[1].seen,90,'the date of a turret seen again')
  u.position=f.point(22)
  f.reach(op,97)
  equal(#notes.defenses,2,'turrets at the end of a walk')
  u.name='small-biter'
  equal(units.gun_sight(u),36,'how far an ordinary unit sees a turret')
  assert(far.valid)
end
print("PASS a scout sees turrets 100 tiles away, once in 30 ticks and at the end of a walk")

-- A dense place. 200 turrets in view: the trip keeps and brings home 128, those with the least room to the
-- scout, and goes on. 256: the far look is full, so the scout reads the 40 tiles in view every 15 ticks, and
-- only that read, full in its turn, is blind and turns it home.
do
  local function dense(count,close)
    local f=field(100)
    local op=f.trip(0)
    op.scout.position=f.point(20)
    for i=0,count-1 do f.turret('gun',85+i%20,-40+4*math.floor(i/20)) end
    local mine=f.turret('gun',20,-32)
    for i=1,close or 0 do f.turret('gun',20+i%8,-32-math.floor(i/8)/2) end
    return f,op,mine
  end
  local f,op,mine=dense(200)
  f.step(op,60,false)
  local notes=op.field_notes
  local t=notes.trail
  equal(notes.stage,'out','the trip among 201 turrets')
  equal(#t.turrets,128,'turrets the trip keeps')
  equal(#notes.defenses,128,'turrets it brings home')
  local kept,least={},math.huge
  for _,turret in ipairs(t.turrets) do kept[turret.id]=f.dist2(op.scout.position,turret.position) end
  assert(kept[mine.unit_number] and t.turrets[1].id==mine.unit_number,'the trip forgot the turret beside the scout')
  local farthest=0
  for _,off in pairs(kept) do farthest=math.max(farthest,off) end
  for _,e in ipairs(f.units) do
    if not kept[e.unit_number] then least=math.min(least,f.dist2(op.scout.position,e.position)) end
  end
  assert(farthest<=least,'the trip kept a farther turret for a nearer one')
  local home=false
  for _,d in ipairs(notes.defenses) do home=home or d.id==mine.unit_number end
  assert(home,'the turret beside the scout does not go home with it')
  f.step(op,120,false)
  equal(#t.turrets,128,'turrets after the next far look')

  f,op,mine=dense(256)
  f.step(op,60,false)
  notes=op.field_notes
  equal(notes.stage,'out','the trip after a full far look')
  equal(#notes.trail.turrets,1,'turrets in the 40 tiles in view')
  local late=f.turret('gun',20,30)
  f.step(op,75,false)
  equal(#notes.trail.turrets,2,'turrets at the next update, 15 ticks later')
  equal(notes.trail.turrets[1].id,late.unit_number,'the last turret of the look, which leads the list')
  for i=1,100 do f.units[i].valid=false end
  f.step(op,120,false)
  assert(not notes.dense,'a far look with room left is still full')
  late.valid=false
  f.turret('gun',20,31)
  f.step(op,135,false)
  equal(#notes.trail.turrets,128,'turrets once the far look has room')

  f,op=dense(256,64)
  f.step(op,60,false)
  assert(op.field_notes.stage~='out' and op.field_notes.trail.ended=='blind','a full view did not turn the scout home')
end
print("PASS a dense place: the nearest 128 turrets stay, and a full far look gives way to the look of 40 tiles")

-- What the base knows is told and checked as far as the scout looks: a turret of 36 tiles counts from afar, one that
-- is gone from its spot 90 tiles off is unconfirmed. One that reaches 88 tiles lets nobody pass, so it closes nothing.
do
  local function told(guns)
    local f=field(guns)
    local stands=f.turret('rocket',95,60)
    local row=f.sighting('rocket',stands.unit_number,95,60,0)
    local gone,out=f.sighting('gun',901,60,60,0),f.sighting('rocket',902,95,-90,0)
    -- A gun of 88 tiles that the base knows closes nothing.
    local long=f.sighting('gun',903,3,140,0)
    long.name,long.reach='long-gun',88
    prototypes.entity['long-gun']={attack_parameters={range=88}}
    f.book.defenses={row,gone,out,long}
    local op=f.trip(10)
    local ids={}
    for _,turret in ipairs(op.field_notes.trail.turrets) do ids[#ids+1]=turret.id==stands.unit_number and 'stands' or turret.id==902 and 'out' or 'gone' end
    table.sort(ids)
    return table.concat(ids,' '),gone.unconfirmed
  end
  local ids,unconfirmed=told(100)
  equal(ids,'out stands','turrets a trip starts with')
  equal(unconfirmed,10,'a turret gone from its spot')
  ids,unconfirmed=told(40)
  equal(ids,'gone','turrets a trip starts with that sees 40 tiles')
  equal(unconfirmed,nil,'a turret out of 40 tiles')

  local f=field(100)
  f.book.defenses={f.sighting('gun',905,120,60,0)}
  local op=f.trip(0)
  equal(#op.field_notes.trail.turrets,1,'a told turret 131 tiles away')
  op.scout.position=f.point(45)
  f.step(op,30,false)
  equal(#op.field_notes.trail.turrets,0,'the same once the scout has looked at its spot')

  f=field(100)
  op=f.trip(0)
  local gun=f.building('ammo-turret','long-gun',120,0,{is_building=true,attack_parameters={range=88}})
  prototypes.entity[gun.name]=gun.prototype
  op.scout.position=f.point(21)
  f.step(op,60,false)
  equal(op.field_notes.defenses[1].reach,88,'the reach of the long gun')
  equal(#op.field_notes.trail.turrets,0,'turrets that close the way')
  op.scout.position=f.point(85)
  f.step(op,90,false)
  equal(#op.field_notes.trail.turrets,0,'turrets that close the way from near')
end
print("PASS turrets are told and missed as far as the scout looks")

-- The end of a line and a gap in it are found sooner, and a view of an older save counts for the 40 tiles it
-- was. The scout sees the line out from in front of it: it walks on until it is past the end, and then goes
-- round.
do
  local function walks(guns,gap,old)
    local f=field(guns)
    f.line('gun',85,-200,60,20)
    if gap then f.line('gun',85,142,300,20) end
    local op=f.trip(0)
    local notes=op.field_notes
    local viewed=perimeter.viewed
    if old then perimeter.viewed=function(n,u) return viewed(n,u) end end
    for tick=1,20 do
      f.reach(op,tick)
      if gap and (notes.weak_points or {})[1] or notes.trail.rounded then
        perimeter.viewed=viewed
        return tick
      end
      equal(notes.stage,'out','the trip before it found the place')
    end
    error('the scout did not find the place')
  end
  equal(walks(40),11,'walks to an end with a look of 40 tiles')
  equal(walks(100),6,'walks to an end with a look of 100 tiles')
  equal(walks(100,false,true),8,'walks to an end with the views of an older save')
  equal(walks(40,true),10,'walks to a gap with a look of 40 tiles')
  equal(walks(100,true),7,'walks to a gap with a look of 100 tiles')
end
print("PASS the end of a line and a gap are seen from farther off")

-- From in front of rocket turrets, 44 tiles out, the middle of a gap is never in the 40 tiles in view.
do
  local f=field(100)
  f.line('rocket',95,-200,60,20)
  f.line('rocket',95,180,300,20)
  local op=f.trip(0)
  f.run_out(op,0)
  local gap
  for _,w in ipairs(op.field_notes.weak_points or {}) do gap=gap or w.span>=24 and w end
  assert(gap and gap.position.x==95 and gap.position.y==120,'the gap between the rocket turrets was not filed')
end
print("PASS a gap of long guns is found by the look for turrets")

-- A party on its way out judges its walk anew for a turret that is new to it, and for no other.
do
  local f=field(100)
  local gun=f.turret('gun',150,0)
  local op=f.trip(0,'search',{position=f.point(250),contact_id=9})
  op.scout.position=f.point(60)
  local result=f.step(op,30,false)
  assert(result and math.abs(result.position.x-124)<1,'the party does not stop short of the turret')
  op.scout.position=f.point(150,-40)
  equal(f.step(op,60,false),nil,'the order for a turret it knew')
  assert(gun.valid)
end
print("PASS a known turret gives a party no new order")
