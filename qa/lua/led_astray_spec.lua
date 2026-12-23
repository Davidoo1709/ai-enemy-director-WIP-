-- The way the engine leads a scout. The mod judges the straight walk to the point it orders;
-- the engine walks the centre of the group round woods, cliffs and water, and the scout runs
-- after it. Measured on 2.1.28 (72 trips past a walled factory with woods, seeds 33 to 56):
-- 8 scouts died in the reach of a turret they knew, their group's centre ahead of them in it,
-- and 5 more stood in a wood until their time was over or lost their group there.
local fixture=dofile('qa/lua/front_fixture.lua')
-- The looks here go as far as a scout sees everything, 40 tiles, as in a place too dense for the far ones
-- (scout_sight_spec has that).
require('campaign.brood_units').far_sight={guns=40,buildings=40}
local combat=require('field.engagements')
local budget=require('campaign.wave_budget')
local missions=require('field.missions')
local intel=require('field.intelligence')
local bridge=require('inference.map_session')
local trip_caution=require('field.trip_caution')
local bases=require('field.bases')
bridge.finished=function() end
table_size=function(t) local n=0 for _ in pairs(t) do n=n+1 end return n end

local function point(x,y) return {x=x,y=y or 0} end
local function dist(a,b) return math.sqrt((a.x-b.x)^2+(a.y-b.y)^2) end
local function same(a,b) return dist(a,b)<1e-6 end
local function equal(v,w,label) assert(v==w,(label or '')..': expected '..tostring(w)..' got '..tostring(v)) end

-- A gun turret 18 tiles of reach at 160, a trail scout on open ground at 60 on its way to
-- (92, 0), and its group with it.
local function scene(kind)
  local f=fixture()
  prototypes=dofile('qa/lua/roles_fixture.lua').install{item={},get_entity_filtered=function() return {} end,
    entity={['small-biter']={collision_mask={layers={player=true}}},['fed-scout-biter-1']={collision_mask={layers={player=true}}}}}
  defines.group_state={moving=1,finished=4}
  storage.fed_compatibility=require('compat.rules').describe({})
  f.map.get_pollution=function(p) return math.max(0,p.x+50) end
  local nest=f.entity('unit-spawner','biter-spawner',0,0,f.enemy)
  combat.on_spawned{spawner=nest}
  local rules=budget.rules{difficulty='nightmare',experience=false,economy={start_credits=40,credit_cap=40,recruit_max=6}}
  rules.model_missions=true
  storage.fed_director=budget.new(0,rules)
  budget.advance(storage.fed_director,rules,120,combat.state())
  storage.fed_brood={research=4,research_tick=0,unlocked={},jobs={},scout_jobs={},stock={},stock_size=0,local_count={},
    born=0,spent=0,research_spent=0,failed=0}
  local u=f.entity('unit','fed-scout-biter-1',3,0,f.enemy)
  u.prototype={vision_distance=40,speed=.3}
  u.commandable={set_command=function(c) u.commandable.command=c end}
  storage.fed_brood.stock[u.unit_number]={unit=u,origin=nest.unit_number,home=nest}
  local s,eligible=combat.state(),intel.eligible
  intel.eligible=function() return true end
  local id=assert(missions.launch(s,{source='intel',nest=nest,kind=kind or 'trail',position=point(100),id='t',limit=1},rules,200))
  intel.eligible=eligible
  local w={f=f,s=s,rules=rules,op=s.missions[id],u=u,nest=nest}
  storage.fed_director.recon_booked[id]=1
  -- Moves scout and centre and lets a tick of the missions run.
  function w.at(tick,scout,centre)
    u.position=scout
    w.op.group.position=centre or point(scout.x,scout.y)
    missions.update(s,tick,rules)
  end
  function w.order(from,to)
    w.op.destination,w.op.command_point,w.op.walk_from=to,to,from
    w.op.group.set_command{type=defines.command.go_to_location,destination=to,radius=2}
  end
  return w
end

-- The trip knows a gun turret at the place.
local function knows(t,id,p) table.insert(t.turrets,1,{id=id,position=p,reach=18}) end

-- What counts as astray: within 4 tiles of a reach, 6 for a party that passes by, and more than a tile nearer than the walk
-- starts and ends.
do
  local t={margin=8,turrets={{id=1,position=point(100),reach=18}}}
  local function astray(place,from,to) return trip_caution.astray(t,{place},from or point(60),to or point(60,60)) end
  assert(astray(point(78.5)) and not astray(point(77.5)),'the walk is not over 4 tiles before the reach')
  t.room=6
  assert(astray(point(76.5)) and not astray(point(75.5)),'the walk of a party that passes by is not over 6 tiles before the reach')
  t.room=nil
  assert(trip_caution.astray(t,{point(60),point(100,20)},point(60),point(60,60)),'only the first place counts')
  -- A scout that leaves from the edge of a reach may go along it, and not deeper.
  assert(not astray(point(81.5),point(81)) and astray(point(82.5),point(81)),'a walk out of a margin')
  assert(not astray(point(81.5),nil,point(81)) and astray(point(82.5),nil,point(81)),'a walk to a nest inside a margin')
  -- The reach is the actual one, not what the trip counts with near its nest.
  t.turrets[1].reach,t.turrets[1].actual=5,18
  assert(astray(point(80)),'a turret near the nest shoots no less far')
end
-- The walk is not taken again from there, one from elsewhere or to elsewhere is, and only the
-- 16 newest are remembered.
do
  local t={margin=8,turrets={}}
  trip_caution.stray(t,point(0),point(50))
  assert(not trip_caution.clear(t,point(7),point(50,7)) and trip_caution.keeps_off(t,point(7),point(50,7)),'the same walk')
  assert(trip_caution.clear(t,point(9),point(50)) and trip_caution.clear(t,point(0),point(50,9)),'another walk')
  for i=1,16 do trip_caution.stray(t,point(0,100*i),point(50,100*i)) end
  assert(#t.strayed==16 and trip_caution.clear(t,point(0),point(50)),'the list of walks grows')
end
print('PASS a walk of a scout is over 4 tiles before a reach it knows')

-- On the way out the group re-forms around its scout, the trip goes elsewhere, and its
-- booking follows.
do
  local w=scene()
  local op,t=w.op,w.op.field_notes.trail
  knows(t,900,point(100,-40))
  local old,goal=op.group,point(92)
  t.goal=goal
  w.order(point(60),goal)
  w.at(300,point(62),point(80,-28))
  assert(op.group==old and same(op.destination,goal),'a walk 5 tiles off the reach ended')
  w.at(315,point(64),point(84,-28))
  assert(not old.valid and op.group.valid and w.u.commandable.parent_group==op.group,'the group did not re-form')
  assert(same(op.group.position,w.u.position),'the new group does not start at its scout')
  assert(w.s.missions[op.id]==op and storage.fed_director.recon_booked[op.id]==1,'the booking stayed with the old group')
  assert(op.field_notes.stage=='out' and dist(op.destination,goal)>8 and op.group.command.destination.x==op.destination.x,
    'the scout was sent the same way again')
  assert(#t.strayed==1 and same(t.strayed[1].from,point(64)) and same(t.strayed[1].to,goal),'the walk is not remembered')
end
-- On the way back it leaves out the trail point. Where all ways lead astray it tries them anew.
do
  local w=scene()
  local op,t=w.op,w.op.field_notes.trail
  knows(t,900,point(100,-40))
  t.legs={point(20,30),point(70,30)}
  op.field_notes.stage,t.ended,t.back,t.home='back','budget',2,point(70,30)
  w.order(point(130),point(70,30))
  w.at(315,point(125),point(112,-24))
  assert(op.field_notes.stage=='back' and dist(op.destination,point(70,30))>8 and w.u.commandable.parent_group==op.group,
    'the scout was sent to the same trail point again')
  -- Every way it may choose is one the engine led it astray on.
  local clear=trip_caution.clear
  trip_caution.clear=function(state,...) return (state.strayed==nil or #state.strayed==0) and clear(state,...) end
  w.at(330,point(125))
  assert(not t.strayed,'a scout without a way keeps the walks it does not take')
  trip_caution.clear=clear
  w.at(345,point(125))
  assert(dist(op.destination,point(125))>8,'a scout without a way stands for good')
end
-- A turret comes into sight while the centre stands in its reach: the next walk starts at the
-- scout.
do
  local w=scene()
  local op,t=w.op,w.op.field_notes.trail
  local old=op.group
  t.goal=point(92)
  w.order(point(60),point(92))
  w.f.entity('ammo-turret','gun-turret',98,0,w.f.player).prototype={is_building=true,attack_parameters={range=18}}
  w.at(315,point(62),point(82))
  assert(t.turrets[1] and not old.valid and same(op.group.position,point(62)),'the next walk starts in the reach')
end
-- With no turret known a leg it was led astray on is no defended line: the trail turns aside.
-- New rules, under which it knows no turret any more, end the memory of those walks too.
do
  local w=scene()
  local op,t=w.op,w.op.field_notes.trail
  w.u.position=point(60)
  for _,turn in ipairs{0,-30,30} do trip_caution.stray(t,point(60),require('field.plane').toward(point(60),turn,32)) end
  t.walk,t.turrets=nil,{}
  local p=require('field.trail_legs').plan_leg(op.field_notes,w.u,32,true)
  assert(p and dist(p,point(92))>20 and not t.aside,'a leg that led astray was taken for a line')
  require('field.trail').forget_reaches(t)
  assert(not t.strayed,'the walks led astray outlive the rules they were judged by')
end
print('PASS a group the engine leads toward a known turret re-forms around its scout, which goes another way')

-- The scout is held by a tree while the centre goes ahead. After 240 ticks the group comes back
-- to it and gets the same order.
do
  local w=scene('scout')
  local op=w.op
  w.order(point(30),point(148))
  local old=op.group
  w.at(300,point(30),point(41))
  w.at(525,point(32),point(41))
  assert(op.group==old,'the group came back before 240 ticks')
  w.at(540,point(32),point(41))
  assert(op.group~=old and same(op.group.position,point(32)) and op.group.command and same(op.group.command.destination,point(148)),'the scout is left behind')
  assert(not op.retry and w.s.missions[op.id]==op,'the walk counts as a failed one')
  -- One that stands together with its centre waits for its way, and one that gets on needs no help.
  old=op.group
  for tick=555,1125,15 do w.at(tick,point(32),point(34)) end
  assert(op.group==old,'a group that waits for its way re-formed')
  w=scene('scout')
  op=w.op
  w.order(point(3),point(48))
  old=op.group
  for tick=300,1200,15 do w.at(tick,point(3+(tick-300)/40),point(20+(tick-300)/40)) end
  assert(op.group==old,'a slow scout was taken for one that is held')
end
print('PASS a scout that a wood holds back gets its group back after 240 ticks')
