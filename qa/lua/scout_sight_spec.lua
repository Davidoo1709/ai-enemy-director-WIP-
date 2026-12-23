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
