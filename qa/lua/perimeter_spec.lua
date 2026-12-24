-- Perimeter probing: a trail scout that meets a defended line follows it at
-- reach + 8 tiles from the nearest seen turret, looks for weak points, sees
-- only as deep behind the line as its vision allows and reports what it saw.
-- A card seen through a weak point is a wave target through that weak point
-- (spec 5.2.12, R86).
-- The looks here go as far as a scout sees everything, 40 tiles, as in a place too dense for the far ones
-- (scout_sight_spec has that).
require("campaign.brood_units").far_sight={guns=40,buildings=40}
local intel=require("field.intelligence")
local trail=require("field.trail")
local line_notes=require("field.line_notes")
local trip_caution=require("field.trip_caution")
local trail_legs=require("field.trail_legs")
local perimeter=require("field.perimeter")
local way_home=require("field.way_home")
local deadlines=require("field.deadlines")
local bases=require("field.bases")
local function point(x,y) return {x=x,y=y or 0} end
local function dist(a,b) return (a.x-b.x)^2+(a.y-b.y)^2 end
local function near(a,b) return dist(a,b)<1e-6 end
local function equal(v,w,label) assert(v==w,(label or '')..' expected '..tostring(w)..' got '..tostring(v)) end
local targets=require("campaign.wave_targets")

local observer,units,air,water
local enemy={get_friend=function() return false end,get_cease_fire=function() return false end}
local player={index=1}
local function watched(p)
  if observer then
    assert(math.sqrt(dist(p,observer.position))<=40+1e-9,"Scout read beyond its vision")
  end
end
-- The nest reads the air it stands in (contacts.air_source, rulings R0, R9), at its own
-- chunk and the eight around it: that is no reading of the scout's.
do
  local contacts=require('field.contact_map')
  local nest_air=contacts.air_source
  contacts.air_source=function(n)
    local scout=observer
    observer=nil
    local source,value=nest_air(n)
    observer=scout
    return source,value
  end
end
local surface={name="nauvis",index=1,count_tiles_filtered=function() return 0 end,is_chunk_generated=function() return true end,
  get_tile=function(x,y)
    local wet=water~=nil and water(point(x,y))
    return {name=wet and 'water' or 'grass-1',collides_with=function(layer) return wet and (layer=='player' or layer=='water_tile') end}
  end}
surface.get_pollution=function(p) watched(p) return air(p) end
surface.entity_prototype_collides=function(name,p)
  watched(p)
  return water~=nil and water(p)
end
surface.find_entities_filtered=function(q)
  if observer then
    assert(q.position and q.radius and math.sqrt(dist(q.position,observer.position))+q.radius<=40,
      "Scout queried beyond its vision")
  end
  local kinds={}
  for _,k in ipairs(type(q.type)=="table" and q.type or {q.type}) do kinds[k]=true end
  local result={}
  for _,e in ipairs(units) do
    if e.valid and kinds[e.type] and dist(e.position,q.position)<=q.radius^2 then result[#result+1]=e end
  end
  return result
end
local n={name="biter-spawner",type="unit-spawner",unit_number=40,surface=surface,valid=true,active=true,
  force=enemy,position=point(0),prototype={vision_distance=36}}
local rules={difficulty="medium",alternate_route=true,experience=false}
local next_id=100
local function building(kind,name,x,y,prototype)
  next_id=next_id+1
  local e={type=kind,name=name,surface=surface,force=player,unit_number=next_id,position=point(x,y),valid=true,
    active=true,destructible=true,health=300,max_health=300,status=1,prototype=prototype or {is_building=true}}
  units[#units+1]=e
  return e
end
-- Turret types with the ranges of their base prototypes.
local weapons={gun={'ammo-turret','gun-turret',18},laser={'electric-turret','laser-turret',24},
  flame={'fluid-turret','flamethrower-turret',30},rocket={'ammo-turret','rocket-turret',36}}
local function turret(kind,x,y)
  local w=weapons[kind]
  return building(w[1],w[2],x,y,{is_building=true,attack_parameters={range=w[3]}})
end
-- It makes ammunition, so it is worth the way home even when it stands alone.
local function assembler(x,y)
  local e=building('assembling-machine','assembling-machine-1',x,y)
  e.get_recipe=function() return {products={{type='item',name='firearm-magazine'}}} end
  return e
end

-- A scout waits three tiles east of the nest; pollution rises toward +x unless a scene says otherwise.
-- The base's recent lost routes, when given, are filed before the trip begins.
local function trip(s,tick)
  local u={type="unit",name="fed-scout-biter-1",surface=surface,force=enemy,unit_number=60,position=point(3),
    valid=true,active=true,prototype={vision_distance=40,speed=.3},health=15}
  local spec={source="intel",kind="trail",nest=n,position=point(0),id="trail:40:scent",pursuit="trail:40",limit=1}
  local op={id=1,nest=n,spec=spec,origin=n.position,started=tick,cost=1,scout=u,group={valid=true,members={u}},
    deadline=deadlines.at(trail.route,deadlines.group_pace(.3),tick)}
  observer=u
  local start=intel.begin(s,op,tick)
  observer=nil
  op.destination=start.position
  return u,op
end
local function fixture(field,routes)
  game={surfaces={nauvis=surface},forces={enemy=enemy,player=player,neutral={}}}
  prototypes=dofile('qa/lua/roles_fixture.lua').install{entity={['small-biter']={collision_mask={layers={player=true}}}},
    item={['firearm-magazine']={type='ammo'}}}
  defines={entity_status={working=1},command={attack=1,go_to_location=2}}
  storage={}
  units={}
  air=field or function(p) return math.max(0,p.x) end
  water=nil
  local s={nests={{id=40,nest=n}},index={[40]=1}}
  bases.migrate(s)
  if routes then bases.book(s,n).lost_routes=routes end
  local u,op=trip(s,0)
  return s,u,op
end
local function step(s,op,u,tick,arrived)
  observer=u
  local result=intel.step(s,op,u,tick,arrived,rules)
  observer=nil
  if result and result.position then op.destination=result.position end
  return result
end
-- Walk to the destination and arrive there.
local function reach(s,op,u,tick)
  u.position=point(op.destination.x,op.destination.y)
  return step(s,op,u,tick,true)
end
-- A line of turrets of one kind along x=85, one every `spacing` tiles for y
-- in [from, to].
local line_x=85
local function line(kind,from,to,spacing)
  for y=from,to,spacing do turret(kind,line_x,y) end
end
-- The scout finishes its first leg at x=35, out of sight of the line, and
-- heads east. Mid-leg it stands `gap` tiles from the line, inside the
-- turrets' reach + 8: the re-check sees the line and the trail, blocked on
-- every heading, turns into a perimeter probe that first backs out.
local function meet(s,op,u,gap)
  reach(s,op,u,1)
  u.position=point(line_x-gap)
  return step(s,op,u,150,false)
end

-- Squared distance from q to the segment a-b.
local function segment(a,b,q)
  local dx,dy=b.x-a.x,b.y-a.y
  local f=math.max(0,math.min(1,((q.x-a.x)*dx+(q.y-a.y)*dy)/(dx*dx+dy*dy)))
  return (a.x+f*dx-q.x)^2+(a.y+f*dy-q.y)^2
end
-- A straight walk keeps reach + 8 tiles from every seen turret.
local function walk_clear(t,from,to)
  for _,turret in ipairs(t.turrets) do
    if segment(from,to,turret.position)<(turret.reach+8)^2-1e-6 then return false end
  end
  return true
end
-- Walk home and deliver. Every walk on the way home keeps clear of every
-- seen turret's reach + 8 tiles.
local function home(s,op,u,tick)
  local t=op.field_notes.trail
  local result
  for i=1,80 do
    result=reach(s,op,u,tick+i)
    if not result.position then return result end
    assert(walk_clear(t,u.position,result.position),"The way home passes within a seen turret's reach + 8")
  end
  error("The scout did not get home")
end

-- Part 1: the fixes to trail legs a perimeter probe depends on.
-- A blocked plan leaves the count of legs without a gain alone.
do
  local s,u,op=fixture(function() return 10 end)
  local t=op.field_notes.trail
  u.position=point(35)
  trip_caution.sight(op.field_notes,{sight=40,{id=1,name='gun-turret',position=point(45),reach=18},{id=2,name='gun-turret',position=point(35,-12),reach=18},
    {id=3,name='gun-turret',position=point(35,12),reach=18}})
  observer=u
  local p,reason=trail_legs.plan_leg(op.field_notes,u)
  observer=nil
  assert(not p and reason=="blocked","The scout was not blocked")
  assert(t.flat==0 and t.out==1,"A blocked plan counted a leg")
end
print("PASS a blocked plan counts no leg and no leg without a gain")

-- A leg cancelled by the 60-tick re-check counts neither as a leg nor as a
-- leg without a gain: the flat trail re-plans instead of turning home.
do
  local s,u,op=fixture(function() return 10 end)
  local t=op.field_notes.trail
  reach(s,op,u,1)
  assert(t.flat==1 and t.out==2,"The first flat leg was not counted")
  u.position=point(50)
  turret("gun",80,0)
  local result=step(s,op,u,150,false)
  assert(op.field_notes.stage=="out" and result and result.position,"The cancelled leg turned the scout home")
  assert(t.flat==1 and t.out==2 and t.heading==270,"The cancelled leg was counted")
end
print("PASS a cancelled leg counts neither as a leg nor as one without a gain")

-- A turret seen after the scout passed puts a trail point inside its reach
-- + 8 tiles and the straight walk to the next point within it: the way home
-- passes both and walks to the first trail point it reaches clear.
do
  local s,u,op=fixture()
  local t=op.field_notes.trail
  for leg=1,3 do reach(s,op,u,leg) end
  t.legs={point(40,-60),point(40,30),point(75,0),point(99,0)}
  trip_caution.sight(op.field_notes,{sight=40,{id=1,name='gun-turret',position=point(70,10),reach=18}})
  op.field_notes.hit=true
  local result=step(s,op,u,77,false)
  assert(op.field_notes.stage=="back" and near(result.position,point(40,-60)),"The way home did not pass the covered walk")
  assert(walk_clear(t,u.position,result.position),"The way home passes within reach + 8")
  result=home(s,op,u,80)
  assert(result.outcome=="success","The scout did not get home")
end
print("PASS the way home passes trail points and walks within a seen turret's reach + 8")

-- Part 2: following the line.
-- Turrets every 20 tiles; the two either side of the gap stand 82 tiles
-- apart, so 30 tiles of the line lie beyond every turret's reach + 8.
-- Pollution is higher to the south: the scout follows the line south first,
-- walks on past the last turret until it sees the far one, finds the gap
-- within eight steps, looks through it and sees the assembler behind the line.
-- Its cancel point inside the first turret's reach + 8 is no way home.
do
  local s,u,op=fixture(function(p) return math.max(0,p.x)+0.01*p.y end)
  local t=op.field_notes.trail
  line("gun",-200,60,20)
  line("gun",142,300,20)
  local behind=assembler(112,100)
  local result=meet(s,op,u,20)
  assert(t.perimeter and op.field_notes.stage=="out","The defended line did not start a perimeter probe")
  equal(t.perimeter.side,-1,"first side")
  assert(near(result.position,point(59,0)),"The scout did not back out to reach + 8")
  local tick=200
  -- Arriving at step k-1, the scout plans step k; until it sees the turret
  -- beyond the gap from step 7 it reports no weak point.
  for k=1,7 do
    result=reach(s,op,u,tick+k)
    assert(near(result.position,point(59,16*k)),"Step "..k.." does not follow the line south at reach + 8")
    equal(#op.field_notes.weak_points,0,"weak points before step "..k)
  end
  result=reach(s,op,u,tick+8)
  local w=op.field_notes.weak_points[1]
  assert(w and w.span>=24 and w.seen==tick+8,"The gap was not recorded at step 7 as a weak point")
  assert(math.abs(w.position.x-line_x)<1e-6 and math.abs(w.position.y-101)<1e-6 and math.abs(w.span-30)<1e-6,
    "The weak point is not the open 30 tiles of the gap")
  for _,turret in ipairs(t.turrets) do
    assert(dist(w.position,turret.position)>=(turret.reach+8)^2,"A seen turret covers the weak point")
  end
  assert(near(result.position,w.position),"The scout did not walk to the weak point to look through it")
  result=reach(s,op,u,tick+9)
  local card=op.field_notes.cards[1]
  assert(card and card.id==behind.unit_number,"The scout did not see the assembler behind the gap")
  assert(op.field_notes.stage=="back" and t.ended=="objective","The unguarded assembler did not turn the scout home")
  for _,p in ipairs(t.legs) do
    for _,turret in ipairs(t.turrets) do
      assert(dist(p,turret.position)>=(turret.reach+8)^2,"A trail point lies within reach + 8")
    end
  end
  result=home(s,op,u,tick+10)
  assert(result.outcome=="success","The scout did not deliver its probe")
  local book=bases.book(s,n)
  assert(book.weak_points[1] and book.weak_points[1].span>=24,"The weak point did not reach the notebook")
  assert(near(book.weak_points[1].far,point(1)),"The weak point does not say which side lies beyond it")
  assert(book.cards[1].id==behind.unit_number and book.cards[1].weak_point and near(book.cards[1].weak_point.position,w.position),
    "The assembler behind the gap was not delivered as seen through the weak point")

  -- The card is a wave target through the weak point; no lead marches to it.
  local target
  for _,t in ipairs(targets.candidates(s,bases.of(s,n).id,250)) do if t.card.id==behind.unit_number then target=t end end
  assert(target and line_notes.find_weak_point(book.weak_points,target.card.weak_point)==book.weak_points[1]
    and target.score==target.seen_turrets-targets.weak_point,"The wave target does not go through the weak point")
  for _,v in ipairs(intel.propose(s,n,250,rules)) do assert(v.kind~="lead","A lead was offered") end
end
print("PASS the scout follows the line toward higher pollution, finds the gap and its card is a wave target through it")

-- Ruling R7: the book keeps its best 12 current cards. A delivery never drops the card it
-- ties to a gap it files: here twelve better cards are current, and the cap drops one of
-- them instead of the assembler behind the gap.
do
  local s,u,op=fixture(function(p) return math.max(0,p.x)+0.01*p.y end)
  line("gun",-200,60,20)
  line("gun",142,300,20)
  local behind=assembler(112,100)
  meet(s,op,u,20)
  for k=1,9 do reach(s,op,u,200+k) end
  assert(op.field_notes.cards[1].id==behind.unit_number and op.field_notes.weak_points[1],"The scene did not find the gap")
  local book=bases.book(s,n)
  for i=1,12 do
    book.cards[#book.cards+1]={id=9000+i,name='lab',kind='lab',position=point(-20,i),seen=205,delivered=205,
      risk=0,purpose_rank=9,origin=n.unit_number,hops=0,trail={n.unit_number}}
  end
  assert(home(s,op,u,210).outcome=="success","The scout did not deliver its probe")
  equal(#book.cards,12,"cards kept")
  local tied
  for _,card in ipairs(book.cards) do if card.id==behind.unit_number then tied=card end end
  assert(tied and tied.weak_point and line_notes.find_weak_point(book.weak_points,tied.weak_point)==book.weak_points[1],
    "The full book dropped the card tied to the gap the trip filed")
  for _,card in ipairs(book.cards) do assert(card.id~=9012,"The cap did not drop the worst other card") end
end
print("PASS a full book keeps the card tied to the gap a delivery files")

-- The gap scene of part 2 up to the look walk: the scout files the gap at
-- step 7 and walks toward its middle.
local function gap_scene()
  local s,u,op=fixture(function(p) return math.max(0,p.x)+0.01*p.y end)
  line("gun",-200,60,20)
  line("gun",142,300,20)
  meet(s,op,u,20)
  local result
  for k=1,8 do result=reach(s,op,u,200+k) end
  local w=op.field_notes.weak_points[1]
  assert(w and w.span>=24 and near(result.position,w.position),"The scout did not walk to the gap to look through it")
  return s,u,op,w
end
-- The base's wave target for the card, when it goes through the base's gap.
local function through_gap(s,id,tick)
  local book=bases.book(s,n)
  for _,t in ipairs(targets.candidates(s,bases.of(s,n).id,tick)) do
    if t.card.id==id and line_notes.find_weak_point(book.weak_points,t.card.weak_point)==book.weak_points[1] then return t end
  end
end

-- Lagging as a group walk leaves it, the scout sees the assembler behind the
-- gap 8 tiles before it reaches the gap and turns home at once. The card is
-- tied to the gap at delivery all the same, and its wave target goes through it.
do
  local s,u,op,w=gap_scene()
  local behind=assembler(112,100)
  local from=point(59,112)
  local dx,dy=w.position.x-from.x,w.position.y-from.y
  local length=math.sqrt(dx*dx+dy*dy)
  u.position=point(w.position.x-8*dx/length,w.position.y-8*dy/length)
  step(s,op,u,270,false)
  local t=op.field_notes.trail
  assert(op.field_notes.stage=="back" and t.ended=="objective","The assembler seen short of the gap did not turn the scout home")
  local result=home(s,op,u,271)
  assert(result.outcome=="success","The scout did not deliver its probe")
  local book=bases.book(s,n)
  local card
  for _,c in ipairs(book.cards) do if c.id==behind.unit_number then card=c end end
  assert(card and card.weak_point and card.weak_point.id==book.weak_points[1].id,
    "The assembler seen 8 tiles short of the gap was not tied to the gap")
  assert(through_gap(s,behind.unit_number,300),"The wave target of the tied card does not go through the gap")
end
print("PASS a card seen before the scout reaches the gap is tied to the gap at delivery")

-- A look walk that was given up still was the look: the probe ends with what the
-- scout saw from where it stands, and no leg of the trail has failed.
do
  local s,u,op=gap_scene()
  op.field_notes.stop=point(u.position.x,u.position.y)
  step(s,op,u,209,true)
  local t=op.field_notes.trail
  assert(t.perimeter.looked and t.ended=="weak_point" and not t.failed,"A look walk that was given up did not end the probe")
end
print("PASS a look walk that was given up ends the probe")

-- Seen from the gap: a pole on the scout's own side of the line and a pole
-- beyond it whose straight way from the gap passes within a turret's reach +
-- 8 stay untied; the assembler behind the gap is tied.
do
  local s,u,op,w=gap_scene()
  local behind=assembler(112,100)
  local own=building("electric-pole","small-electric-pole",70,101)
  local flank=building("electric-pole","small-electric-pole",100,78)
  local result=reach(s,op,u,209)
  local seen={}
  for _,c in ipairs(op.field_notes.cards) do seen[c.id]=true end
  assert(seen[own.unit_number] and seen[flank.unit_number] and seen[behind.unit_number],"The scout did not see the three from the gap")
  result=home(s,op,u,210)
  assert(result.outcome=="success","The scout did not deliver its probe")
  local cards={}
  for _,c in ipairs(bases.book(s,n).cards) do cards[c.id]=c end
  assert(cards[behind.unit_number] and cards[behind.unit_number].weak_point,"The assembler behind the gap was not tied")
  assert(cards[own.unit_number] and not cards[own.unit_number].weak_point,"A card on the scout's own side was tied to the gap")
  assert(cards[flank.unit_number] and not cards[flank.unit_number].weak_point,
    "A card whose way from the gap passes within a turret's reach + 8 was tied to the gap")
end
print("PASS own-side cards and cards behind a turret's reach + 8 from the gap stay untied")

-- Lagging as in the engine, the scout files a gap it cannot look through yet
-- and loses it from sight. Guns end at y=14 and resume at y=104: the gap's
-- middle lies at (85,59). The scout arrives at each station the given tiles
-- short, so it first sees the gun at y=104 from the station at y=96, 10 tiles
-- short, and files the gap there. The walks from that station and the next
-- two to the gap cut the gun's reach + 8. On the walk back it arrives at the
-- station at y=80 12 tiles short, 42 tiles from the gap's middle, where the
-- way to the gap is clear.
local function lagging_gap()
  local s,u,op=fixture(function(p) return math.max(0,p.x)+0.01*p.y end)
  line("gun",-186,14,20)
  line("gun",104,300,20)
  local behind=assembler(112,59)
  meet(s,op,u,20)
  local clock={tick=200}
  local function arrive(y,short)
    clock.tick=clock.tick+1
    assert(near(op.destination,point(59,y)),"The scout was not sent to the station at y="..y)
    u.position=point(59,y+short)
    return step(s,op,u,clock.tick,true)
  end
  for _,y in ipairs{0,16,32,48} do arrive(y,0) end
  arrive(64,-8)
  arrive(80,-23)
  equal(#op.field_notes.weak_points,0,"weak points before the gun past the gap is seen")
  local result=arrive(96,-10)
  local w=op.field_notes.weak_points[1]
  assert(w and w.span>=24 and near(w.position,point(85,59)),"The lagging scout did not file the gap")
  assert(near(result.position,point(59,112)),"The scout did not step on past the gap it cannot walk to")
  return s,u,op,w,behind,arrive,clock
end
-- The walk back from the end of the side to the station at y=80.
local function walk_back_to_80(arrive)
  arrive(112,-10)
  local result=arrive(128,-10)
  assert(near(result.position,point(59,112)),"The scout did not walk back at the end of its side")
  result=arrive(112,0)
  assert(near(result.position,point(59,96)),"The scout looked through the gap on a walk that cuts a gun's reach + 8")
  result=arrive(96,10)
  assert(near(result.position,point(59,80)),"The scout looked through the gap on a walk that cuts a gun's reach + 8")
end
local function delivered_card(s,id)
  for _,c in ipairs(bases.book(s,n).cards) do if c.id==id then return c end end
end

-- There it walks to the gap, sees the assembler behind it, and the card is
-- tied to the gap.
do
  local s,u,op,w,behind,arrive,clock=lagging_gap()
  local t=op.field_notes.trail
  walk_back_to_80(arrive)
  local result=arrive(80,12)
  assert(dist(u.position,w.position)>40^2,"The scout still sees the gap")
  assert(near(result.position,w.position),"The scout did not walk to the gap it filed out of sight")
  for _,turret in ipairs(t.turrets) do
    local r=(turret.reach+8)^2
    assert(segment(point(59,80),w.position,turret.position)>=r-1e-6,"The look walk from the station comes within reach + 8")
    assert(segment(u.position,w.position,turret.position)>=math.min(r,dist(u.position,turret.position))-1e-6,
      "The look walk from the scout comes within reach + 8")
  end
  reach(s,op,u,clock.tick+1)
  assert(op.field_notes.stage=="back" and t.ended=="objective","The assembler behind the gap did not turn the scout home")
  result=home(s,op,u,clock.tick+2)
  assert(result.outcome=="success","The scout did not deliver its probe")
  local book=bases.book(s,n)
  local card=delivered_card(s,behind.unit_number)
  assert(card and card.weak_point and card.weak_point.id==book.weak_points[1].id,"The assembler behind the gap was not tied to it")
  assert(through_gap(s,behind.unit_number,clock.tick+60),"The wave target of the tied card does not go through the gap")
end
print("PASS a gap filed by a lagging scout is looked through once a clear walk leads there, out of sight")

-- A gap the probe filed on its first side is one to look through from the
-- other side too: the probe has walked back past its start and turned to the
-- other side when the scout stands where the way to the gap is clear.
do
  local s,u,op,w=lagging_gap()
  local t=op.field_notes.trail
  local probe=t.perimeter
  probe.switched,probe.back,probe.at,probe.steps=true,nil,nil,0
  probe.side,probe.dir=-probe.side,{x=-probe.dir.x,y=-probe.dir.y}
  u.position=point(59,92)
  observer=u
  local p=perimeter.step(op.field_notes,u,400)
  observer=nil
  assert(p and near(p,w.position) and t.walk.kind=="look","A gap filed on the first side was not looked through from the other side")
end
print("PASS a gap filed on one side of the probe is looked through from the other side")

-- R59: a budget that ends just when a clear look walk opens is extended once
-- by 900 ticks on Medium, on the budget and the mission deadline alike.
local funnel=require("field.funnel")
local function extensions()
  local row=funnel.status().by_kind.look_extensions
  return funnel.status().look_extensions,row and row.trail or 0
end
-- The return estimate of the trail budget from where the scout stands.
local function return_ticks(op,u)
  local t=op.field_notes.trail
  local path={u.position}
  for i=#t.legs,1,-1 do path[#path+1]=t.legs[i] end
  path[#path+1]=op.origin
  return deadlines.length(path)/deadlines.group_pace(.3)*1.25+300
end
-- A deadline the budget check at the given tick finds spent.
local function spent_at(op,u,tick) op.deadline=tick+math.floor(return_ticks(op,u))+600 end
-- Storage as a save holds it: plain tables, copied.
local function reloaded(v)
  if type(v)~="table" then return v end
  local copy={}
  for key,value in pairs(v) do copy[key]=reloaded(value) end
  return copy
end

-- The budget would end at the station at y=80, where the look walk opens:
-- the trip gets its one extension, walks to the gap and ties the card.
do
  local s,u,op,w,behind,arrive,clock=lagging_gap()
  local t=op.field_notes.trail
  walk_back_to_80(arrive)
  u.position=point(59,92)
  spent_at(op,u,clock.tick+1)
  local before=op.deadline
  local result=arrive(80,12)
  assert(near(result.position,w.position),"The spent budget turned the scout home instead of extending it for the look walk")
  equal(t.extended,clock.tick,"tick of the extension")
  equal(op.deadline,before+900,"deadline after the extension")
  local total,trails=extensions()
  assert(total==1 and trails==1,"The extension was not counted for the trail")
  reach(s,op,u,clock.tick+1)
  assert(op.field_notes.stage=="back" and t.ended=="objective","The assembler behind the gap did not turn the scout home")
  result=home(s,op,u,clock.tick+2)
  assert(result.outcome=="success","The scout did not deliver its probe")
  local card=delivered_card(s,behind.unit_number)
  assert(card and card.weak_point and card.weak_point.id==bases.book(s,n).weak_points[1].id,
    "The card seen on the extended look walk was not tied to the gap")
end
print("PASS a budget ending at a clear look walk is extended once and the card is tied")

-- The extension is used once per trip and kept across a save: when the
-- budget is spent again on the extended look walk, the scout turns home
-- although the way to the gap is still clear.
do
  local s,u,op,w,behind,arrive,clock=lagging_gap()
  walk_back_to_80(arrive)
  u.position=point(59,92)
  spent_at(op,u,clock.tick+1)
  local result=arrive(80,12)
  assert(near(result.position,w.position),"The trip got no extension for its look walk")
  local extended=op.deadline
  op.field_notes=reloaded(op.field_notes)
  local t=op.field_notes.trail
  assert(t.extended==clock.tick,"The save lost the used extension")
  u.position=point(60.5,90)
  local tick=extended-extended%60+90
  result=step(s,op,u,tick,false)
  assert(op.field_notes.stage=="back" and t.ended=="budget","A spent extended budget did not turn the scout home")
  equal(op.deadline,extended,"deadline after a second spent budget")
  equal(t.extended,clock.tick,"tick of the one extension")
  assert(extensions()==1,"A second extension was counted")
end
print("PASS a trip gets one extension only, also after a save")

-- No clear look walk, no extension: the budget spent at the station at
-- y=112, from where the walk to the gap cuts a gun's reach + 8, turns the
-- scout home.
do
  local s,u,op,w,behind,arrive,clock=lagging_gap()
  local t=op.field_notes.trail
  arrive(112,-10)
  arrive(128,-10)
  u.position=point(59,112)
  spent_at(op,u,clock.tick+1)
  local before=op.deadline
  arrive(112,0)
  assert(op.field_notes.stage=="back" and t.ended=="budget","A spent budget without a clear look walk did not turn the scout home")
  assert(t.extended==nil and op.deadline==before and extensions()==0,"A trip without a clear look walk got an extension")
end
print("PASS a spent budget without a clear look walk gets no extension")

-- Ten uncovered poles behind the same gap, seen only from the weak point: each
-- is an uncovered objective in sight and the walk ends with a weak point, but
-- none pushes the gap out of the trip's list, the notebook keeps only the
-- gap, and a wave target at a pole still goes through it.
do
  local s,u,op=fixture(function(p) return math.max(0,p.x)+0.01*p.y end)
  local t=op.field_notes.trail
  line("gun",-200,60,20)
  line("gun",142,300,20)
  local poles={}
  for y=92,110,2 do poles[#poles+1]=building("electric-pole","small-electric-pole",118,y) end
  meet(s,op,u,20)
  local tick=200
  for k=1,8 do reach(s,op,u,tick+k) end
  local w=op.field_notes.weak_points[1]
  assert(w and w.span>=24,"The gap was not recorded")
  reach(s,op,u,tick+9)
  assert(op.field_notes.stage=="back" and t.ended=="weak_point","The uncovered poles did not end the walk with a weak point")
  local gaps=0
  for _,row in ipairs(op.field_notes.weak_points) do if row.span>0 then gaps=gaps+1 end end
  assert(gaps==1 and #op.field_notes.weak_points==8,"Uncovered poles pushed the gap out of the trip's weak points")
  local result=home(s,op,u,tick+10)
  assert(result.outcome=="success","The scout did not deliver its probe")
  local book=bases.book(s,n)
  assert(#book.weak_points==1 and book.weak_points[1].span>0,"The notebook kept a row that is no gap")
  local pole
  for _,t in ipairs(targets.candidates(s,bases.of(s,n).id,250)) do
    if line_notes.find_weak_point(book.weak_points,t.card.weak_point)==book.weak_points[1] then pole=t end
  end
  assert(pole,"The pole target lost its gap")
end
print("PASS uncovered objectives never push a gap out and the notebook keeps gaps only")

-- Depth hidden: a scout keeps reach + 8 tiles from every turret and sees 40
-- tiles, so it sees 40 - (reach + 8) tiles behind a turret on its line of
-- sight: 14 behind gun turrets, 8 behind lasers, 2 behind flamethrowers and
-- nothing behind rocket turrets.
do
  local cases={{"gun",20,18,15,13},{"laser",28,24,9,7},{"flame",34,30,3,1},{"rocket",38,36,1}}
  for _,case in ipairs(cases) do
    local kind,gap,range,hidden,seen=case[1],case[2],case[3],case[4],case[5]
    local s,u,op=fixture()
    local t=op.field_notes.trail
    line(kind,-192,192,16)
    local deep=assembler(line_x+hidden,-48)
    local shallow=seen and assembler(line_x+seen,-80)
    local result=meet(s,op,u,gap)
    assert(t.perimeter and t.perimeter.side==1,"The "..kind.." line was not probed clockwise on a tie")
    equal(t.turrets[1].reach,range,kind.." reach")
    local across=line_x-(range+8)
    assert(near(result.position,point(across)),"The scout did not back out to reach + 8 from the "..kind.." line")
    -- Arriving at step k, the scout plans step k + 1. From reach + 8 = 44
    -- tiles of a rocket line it sees no turret and none of the line, so its
    -- views cover none of it and it steps on like along the other lines.
    for k=0,6 do
      result=reach(s,op,u,200+k)
      assert(near(u.position,point(across,-16*k)),"The scout left the "..kind.." perimeter at step "..k)
      assert(result.position and near(result.position,point(across,-16*(k+1))),"The scout did not plan its "..kind.." walk after step "..k)
    end
    local found={}
    for _,card in ipairs(op.field_notes.cards) do found[card.id]=true end
    assert(not found[deep.unit_number],"The scout saw "..hidden.." tiles behind the "..kind.." line")
    if shallow then assert(found[shallow.unit_number],"The scout missed "..seen.." tiles behind the "..kind.." line") end
    if kind=="rocket" then equal(#t.turrets,1,"rocket turrets seen from reach + 8") end
    equal(#op.field_notes.weak_points,0,kind.." weak points")
  end
end
print("PASS a defended line hides what lies behind it in proportion to its reach")

-- A long line without a weak point: a side is walked for 24 steps at most, then the scout
-- walks back toward its entry. The budget ends that walk, and the base hears where the other
-- side begins. The two turrets 66 tiles apart leave 14 open tiles, too few for a weak point.
do
  local s,u,op=fixture()
  local t=op.field_notes.trail
  line("gun",-80,600,20)
  line("gun",-646,-146,20)
  local result=meet(s,op,u,20)
  local visited={result.position}
  local tick=200
  repeat
    tick=tick+1
    result=reach(s,op,u,tick)
    visited[#visited+1]=result.position
  until op.field_notes.stage~="out" or tick>260
  equal(t.ended,"budget","reason")
  for k=1,24 do assert(near(visited[1+k],point(59,-16*k)),"Clockwise step "..k.." is off the line") end
  for k=26,#visited-1 do assert(near(visited[k],point(59,-16*(24-(k-25)))),"The walk back left the line") end
  assert(#visited>27,"The scout did not walk back")
  home(s,op,u,tick)
  local stops=bases.book(s,n).stops
  assert(#stops==1 and near(stops[1].position,point(59,0)) and stops[1].side==-1 and near(stops[1].dir,point(0,1)),
    "The base did not hear where the other side begins")
end
print("PASS a side is walked for 24 steps at most, and the base remembers where the other one begins")

-- Paired turrets and a second row: a turret within a few tiles of the
-- anchor stands in its cluster and is no next turret along the line. The
-- scout follows the line at reach + 8, never goes behind it and ends each
-- side within its cap.
do
  local layouts={
    {"paired",function() for y=-600,600,20 do turret("gun",line_x,y) turret("gun",line_x+2,y) end end},
    {"second row",function() line("gun",-600,600,20) for y=-590,590,20 do turret("gun",line_x+4,y) end end},
    {"staggered pair",function() for y=-600,600,20 do turret("gun",line_x,y) turret("gun",line_x+3,y-3) end end}}
  for _,layout in ipairs(layouts) do
    local s,u,op=fixture()
    local t=op.field_notes.trail
    layout[2]()
    meet(s,op,u,20)
    local tick,walks,kinds=200,0,{}
    repeat
      tick=tick+1
      reach(s,op,u,tick)
      local kind=t.walk and t.walk.kind
      if kind then kinds[kind]=(kinds[kind] or 0)+1 end
      walks=walks+1
      assert(u.position.x<=line_x-24 and u.position.x>=line_x-26-8-1e-6,
        "The scout left the "..layout[1].." line: "..u.position.x..","..u.position.y)
      for _,turret in ipairs(t.turrets) do
        assert(dist(u.position,turret.position)>=(turret.reach+8)^2-1e-6,"A station lies within reach + 8")
      end
    until op.field_notes.stage~="out" or tick>300
    equal(t.ended,"budget",layout[1].." reason")
    equal(#op.field_notes.weak_points,0,layout[1].." weak points")
    assert((kinds.step or 0)+(kinds.align or 0)<=2*24 and walks<=1+24+24+24+1,"The "..layout[1].." probe walked past its step cap")
    home(s,op,u,tick)
  end
end
print("PASS paired turrets and a second row: the scout follows the line and ends each side within its cap")

-- A second row straight behind the line, 6, 10 or 14 tiles back: the row
-- runs along the line, so the probe follows the line on the scout's side, 24
-- steps before it turns.
do
  for _,depth in ipairs{6,10,14} do
    local s,u,op=fixture()
    local t=op.field_notes.trail
    line("gun",-600,600,20)
    for y=-600,600,20 do turret("gun",line_x+depth,y) end
    meet(s,op,u,20)
    local tick,steps=200,0
    repeat
      tick=tick+1
      reach(s,op,u,tick)
      if t.walk and t.walk.kind=="step" then steps=steps+1 end
      assert(math.abs(u.position.x-(line_x-26))<1e-6,"The scout left the near side of the line ("..depth..")")
    until op.field_notes.stage~="out" or tick>300
    equal(t.ended,"budget","reason with a row "..depth.." behind")
    equal(steps,24,"steps with a row "..depth.." behind")
    home(s,op,u,tick)
  end
end
print("PASS a second row behind the line: the probe follows the line on the near side")

-- The first side is blocked at once by water: the other side still probes
-- its full 24 steps.
do
  local s,u,op=fixture(function(p) return math.max(0,p.x)+0.01*p.y end)
  local t=op.field_notes.trail
  line("gun",-600,200,20)
  meet(s,op,u,20)
  equal(t.perimeter.side,-1,"first side")
  water=function(p) return p.y>8 end
  local tick,steps=200,0
  repeat
    tick=tick+1
    reach(s,op,u,tick)
    if t.walk and t.walk.kind=="step" then steps=steps+1 end
  until op.field_notes.stage~="out" or tick>300
  equal(t.ended,"perimeter","reason with the first side blocked")
  equal(steps,24,"steps on the second side")
  assert(near(u.position,point(59,-384)),"The second side did not probe to its cap")
end
print("PASS a side blocked at once leaves the other side its full step budget")

-- A scout that keeps arriving 10 tiles off its station settles again after
-- every walk; each settling counts as a step, so the probe still ends.
do
  local s,u,op=fixture()
  local t=op.field_notes.trail
  line("gun",-600,600,20)
  meet(s,op,u,20)
  local tick,walks=200,0
  repeat
    tick=tick+1
    u.position=point(op.destination.x-10,op.destination.y)
    step(s,op,u,tick,true)
    walks=walks+1
  until op.field_notes.stage~="out" or tick>300
  equal(t.ended,"budget","reason off station")
  assert(walks<=1+24+24+24+1,"Settling walks were not counted: "..walks)
end
print("PASS settling walks count against the step cap")

-- A small ring of turrets: the line turns less than 90 degrees from where
-- each side began, so the scout never walks round to the far side.
do
  local s,u,op=fixture()
  local t=op.field_notes.trail
  local centre=point(line_x+24,0)
  for a=0,330,30 do
    local r=math.rad(a)
    turret("gun",centre.x+24*math.cos(r),centre.y+24*math.sin(r))
  end
  meet(s,op,u,20)
  local tick=200
  repeat
    tick=tick+1
    reach(s,op,u,tick)
    assert(u.position.x<centre.x,"The scout walked round to the far side: "..u.position.x..","..u.position.y)
  until op.field_notes.stage~="out" or tick>300
  equal(t.ended,"perimeter","reason at the ring")
  home(s,op,u,tick)
end
print("PASS a ring of turrets: the scout never walks round to the far side")

-- An L-shaped line: turrets every 20 tiles north to a corner, then every 10
-- or 40 tiles east. A turn of 90 degrees is no line ahead: the scout walks on
-- past the corner until the line is out of view, never behind the line, and
-- reports no weak point at the corner. With 40 tiles between the turrets it sees
-- no turret past the corner and goes round it, where it sees them. Up to there every
-- demand is the same.
do
  for _,spacing in ipairs{10,40} do
    local s,u,op=fixture(function(p) return math.max(0,p.x)-0.01*p.y end)
    local t=op.field_notes.trail
    line("gun",-80,600,20)
    for x=line_x+spacing,line_x+200,spacing do turret("gun",x,-80) end
    local result=meet(s,op,u,20)
    local tick,north=200,0
    repeat
      tick=tick+1
      result=reach(s,op,u,tick)
      if not t.rounded then north=math.min(north,u.position.y) end
      equal(#op.field_notes.weak_points,0,"weak points at the corner ("..spacing..")")
      assert(t.rounded or u.position.x<line_x-8,"The scout went behind the line ("..spacing..")")
      -- Teleported round the corner it can arrive beside a turret it sees only from there.
      for _,turret in ipairs(t.turrets) do
        assert(t.rounded or dist(u.position,turret.position)>=(turret.reach+8)^2-1e-6,"A station lies within reach + 8")
      end
    until op.field_notes.stage~="out" or tick>300
    if spacing==10 then assert(t.perimeter.switched,"The scout did not turn to the other side at the corner") end
    equal(t.rounded~=nil,spacing==40,"way round the corner ("..spacing..")")
    for _,e in ipairs(op.field_notes.line_ends or {}) do
      assert(near(e.position,point(line_x+200,-80)),"The corner was filed as a line end ("..spacing..")")
    end
    assert(north<-80 and north>=-80-64-16,"The scout did not end its side past the corner ("..spacing..")")
    home(s,op,u,tick)
  end
end
print("PASS an L-shaped line: the scout ends the side past the corner, never behind it or reporting the corner")

-- A curved line: gun turrets every 12 degrees on a circle of radius 100. The
-- scout follows the curve at reach + 8 from the nearest seen turret, within
-- 6 tiles more where the next turret is still out of view, on both sides,
-- and reports no weak point.
do
  local s,u,op=fixture()
  local t=op.field_notes.trail
  local centre=point(line_x+100,0)
  for a=60,300,12 do
    local r=math.rad(a)
    turret("gun",centre.x+100*math.cos(r),centre.y+100*math.sin(r))
  end
  meet(s,op,u,20)
  local tick=200
  local steps=0
  repeat
    tick=tick+1
    reach(s,op,u,tick)
    equal(#op.field_notes.weak_points,0,"weak points on the curve")
    local closest=math.huge
    for _,turret in ipairs(t.turrets) do closest=math.min(closest,math.sqrt(dist(u.position,turret.position))-turret.reach) end
    assert(closest>=8-1e-6 and closest<=8+6,"Station "..tick.." is not at reach + 8 from the curve: "..closest)
    if t.walk and t.walk.kind=="step" then steps=steps+1 end
  until op.field_notes.stage~="out" or tick>300
  assert(steps>=16,"The scout did not follow the curve on both sides")
  equal(t.ended,"perimeter","reason on the curve")
  home(s,op,u,tick)
end
print("PASS a curved line: the scout follows it at reach + 8 without reporting a weak point")

-- The engine scenario 6b: a gun line at y=-160 meets the trail, then four
-- flamethrowers, four lasers, a 30-tile gap and guns again. Every walk the
-- scout plans, perimeter walks included, keeps reach + 8 tiles from every
-- turret it has seen at that moment, also on its straight way there (a walk
-- that starts closer only leads away). Teleported to each target, the scout
-- finds the gap. Only turrets it has not seen yet can lie near a target.
do
  local s,u,op=fixture(function(p) return math.max(5,200-math.sqrt((p.x-127)^2+(p.y+200)^2)*0.6) end)
  local function row(kind,from,to) for x=from,to,8 do turret(kind,x,-160) end end
  row("gun",-224,16)
  row("flame",24,48)
  row("laser",56,80)
  row("gun",168,288)
  for x=0,104,16 do building("electric-pole","substation",x,-168) end
  local t=op.field_notes.trail
  local result
  for i=1,60 do
    local from=point(u.position.x,u.position.y)
    local seen={}
    for k,turret in ipairs(t.turrets) do seen[k]=turret end
    if i>1 then
      for _,turret in ipairs(seen) do
        local limit=math.min((turret.reach+t.margin)^2,dist(from,turret.position))
        assert(segment(from,op.destination,turret.position)>=limit-1e-6,
          "Walk "..i.." comes within reach + 8 of a turret seen when it was planned")
      end
    end
    result=reach(s,op,u,10+i)
    if not result.position then break end
  end
  assert(result.outcome=="success" and t.ended=="weak_point","The probe of the scenario line did not end at its gap")
  local gap=bases.book(s,n).weak_points[1]
  assert(gap and gap.position.x>=112 and gap.position.x<=142 and gap.span>=24,"The 30-tile gap was not reported")
end
print("PASS the scenario line: every planned walk keeps reach + 8 from the turrets seen so far")

-- Walking as the engine walks: the mission update runs every 15 ticks and the
-- scout covers 0.30 tiles per tick, 4.5 tiles per update, from where it stands
-- toward its destination. The scout never stands inside the reach of any
-- turret, seen or not. Full inspections run only at walk ends and every 60
-- ticks; in between the scout reads the turrets in view alone.
local turret_types=require("compat.weapons").turrets
local function walk_trip(s,op,u,tick,pace)
  pace=pace or 4.5
  local find,now,log=surface.find_entities_filtered,tick,{full={},turrets={},arrivals={}}
  surface.find_entities_filtered=function(q)
    -- The look for walls has its own clock (field/wall_notes).
    if observer and not (type(q.type)=='table' and q.type[1]=='wall') then
      if q.type==turret_types then log.turrets[now]=true else log.full[now]=true end
    end
    return find(q)
  end
  local result
  repeat
    now=now+15
    local d=op.destination
    local dx,dy=d.x-u.position.x,d.y-u.position.y
    local length=math.sqrt(dx*dx+dy*dy)
    local arrived=length<=pace
    u.position=arrived and point(d.x,d.y) or point(u.position.x+pace*dx/length,u.position.y+pace*dy/length)
    for _,e in ipairs(units) do
      local p=e.prototype.attack_parameters
      assert(not p or dist(u.position,e.position)>=p.range^2,string.format(
        "The scout stood %.2f tiles from a %s (reach %d) at tick %d",math.sqrt(dist(u.position,e.position)),e.name,p and p.range or 0,now))
    end
    log.arrivals[now]=arrived or nil
    result=step(s,op,u,now,arrived)
  until result and result.outcome or now>=op.deadline
  surface.find_entities_filtered=find
  for at in pairs(log.full) do
    assert(at%60==30 or log.arrivals[at],"A full inspection ran between two 60-tick re-checks at tick "..at)
  end
  return result,now,log
end

-- The engine geometry of item 6b, one turret: a leg east from x=35 ends 2.4
-- tiles inside the reach of a laser (24) or a flamethrower (30) that the scout
-- cannot see when it plans the leg. The turret comes into view mid-leg; the
-- next 15-tick read sees it, within 4.5 tiles of the edge of the view, and the
-- leg it makes unacceptable stops there and is planned again. Each leg starts
-- so that a 60-tick re-check falls just before the turret comes into view:
-- that cadence alone let the scout finish the leg inside the turret's reach.
for _,case in ipairs{{"laser",45},{"flame",90}} do
  local kind,start=case[1],case[2]
  local s,u,op=fixture()
  local t=op.field_notes.trail
  reach(s,op,u,1)
  local reach_of=weapons[kind][3]
  local e=turret(kind,67+reach_of-2.4,0)
  assert(near(op.destination,point(67)),"The second leg does not end at x=67 ("..kind..")")
  local first
  local find=surface.find_entities_filtered
  surface.find_entities_filtered=function(q)
    local found=find(q)
    for _,f in ipairs(found) do
      if f==e and observer and not first then first=math.sqrt(dist(observer.position,e.position)) end
    end
    return found
  end
  local _,_,log=walk_trip(s,op,u,start)
  surface.find_entities_filtered=find
  assert(first and first>40-4.5-1e-6,"The "..kind.." was first seen "..tostring(first).." tiles away")
  assert(t.turrets[#t.turrets].id==e.unit_number or t.turrets[1].id==e.unit_number,"The "..kind.." did not join the caution list")
  for _,p in ipairs(t.legs) do
    assert(math.abs(p.x-67)>1e-6 or math.abs(p.y)>1e-6,"The scout finished the leg into the "..kind.."'s reach")
  end
  local between=false
  for at in pairs(log.turrets) do between=between or at%60~=30 and not log.full[at] end
  assert(between,"No turret read ran between two 60-tick re-checks ("..kind..")")
end
print("PASS a laser and a flamethrower seen mid-leg: the walk stops and is planned again outside their reach")

-- The scenario line of item 6b, walked: a turret that comes into view during
-- a walk ends it outside its reach, and the scout gets home alive. Planned
-- again from where the lasers came into view, the trail finds the gap itself
-- and walks through it as legs.
do
  local s,u,op=fixture(function(p) return math.max(5,200-math.sqrt((p.x-127)^2+(p.y+200)^2)*0.6) end)
  local function row(kind,from,to) for x=from,to,8 do turret(kind,x,-160) end end
  row("gun",-224,16)
  row("flame",24,48)
  row("laser",56,80)
  row("gun",168,288)
  for x=0,104,16 do building("electric-pole","substation",x,-168) end
  local result=walk_trip(s,op,u,0)
  local t=op.field_notes.trail
  assert(result.outcome=="success","The walked trail did not get home: "..tostring(result.reason))
  local through=false
  for _,p in ipairs(t.legs) do through=through or p.y<-160 and p.x>80 and p.x<168 end
  assert(through,"The walked trail did not pass the line through its gap")
end
print("PASS the scenario line walked at 15-tick updates: never inside reach, through the gap and home")

-- On the way home the 15-tick read re-plans too: a gun the scout could not see
-- when it turned home lies within reach + 8 of the trail point it walks to.
-- The read sees it mid-walk, and the walk turns at once. The straight walk to
-- the next trail point (35) would pass 24 tiles from the gun, so the scout
-- goes around keeping reach + 8 (R95), and gets home.
do
  local s,u,op=fixture()
  local t=op.field_notes.trail
  for leg=1,3 do reach(s,op,u,leg) end
  op.destination=way_home.return_home(s,op,u,'budget').position
  assert(near(op.destination,point(67)),"The way home does not start toward x=67")
  local gun=turret("gun",62,24)
  local tick,result=15
  repeat
    tick=tick+15
    u.position=point(u.position.x-4.5)
    result=step(s,op,u,tick,false)
  until result or u.position.x<=67
  assert(result and result.position and u.position.x>67,
    "The walk home to a trail point near a newly seen gun was not planned again")
  assert(walk_clear(t,u.position,result.position),"The walk planned again passes within the gun's reach + 8")
  assert(t.turrets[1].id==gun.unit_number and dist(u.position,gun.position)>18^2,"The gun was not seen outside its reach")
  result=walk_trip(s,op,u,tick)
  equal(result.outcome,"success","outcome of the re-planned way home")
end
print("PASS a gun seen on the way home: the walk to the trail point near it is planned again at once")

-- A 15-tick turret read that fills its limit on the way out is blind like a
-- full scan: the scout turns home at once and plans no leg or step from it.
do
  local s,u,op=fixture()
  local t=op.field_notes.trail
  reach(s,op,u,1)
  local find=surface.find_entities_filtered
  surface.find_entities_filtered=function(q)
    local found=find(q)
    if q.limit and #found>q.limit then
      local cut={}
      for i=1,q.limit do cut[i]=found[i] end
      return cut
    end
    return found
  end
  -- 68 guns 38 to 40 tiles from x=44.5, all more than 40 tiles from x=40.
  for y=-10,10,0.625 do turret("gun",82.5,y) turret("gun",83,y) end
  u.position=point(40)
  assert(not step(s,op,u,90,false) and #t.turrets==0,"The scout saw the guns from x=40")
  u.position=point(44.5)
  local result=step(s,op,u,105,false)
  local legs=#t.legs
  local again=step(s,op,u,120,false)
  surface.find_entities_filtered=find
  assert(not again and #t.legs==legs,"A blind read on the way home turned the scout again")
  assert(op.field_notes.stage=="back" and t.ended=="blind","A blind 15-tick read did not turn the scout home")
  assert(result and result.position and not t.perimeter and #(op.field_notes.weak_points or {})==0,
    "A blind 15-tick read planned a walk out")
end
print("PASS a blind 15-tick turret read on the way out turns the scout home")

-- A turret first seen by a 15-tick read becomes a dated defense sighting
-- with its reach, on the way out and on the way home, as from a full scan.
do
  local s,u,op=fixture()
  local notes=op.field_notes
  reach(s,op,u,1)
  local gun=turret("gun",83.5,0)
  u.position=point(40)
  step(s,op,u,90,false)
  assert(#notes.defenses==0,"The scout saw the gun from x=40")
  u.position=point(44.5)
  step(s,op,u,105,false)
  local row=notes.defenses[1]
  assert(#notes.defenses==1 and row.id==gun.unit_number and row.seen==105 and row.reach==18,
    "A turret seen by a 15-tick read was not filed as a dated defense sighting")
  assert(notes.bearer==u.unit_number,"The scout does not carry its defense sightings")
  way_home.return_home(s,op,u,'budget')
  local other=turret("laser",44.5,39)
  step(s,op,u,120,false)
  local filed
  for _,d in ipairs(notes.defenses) do if d.id==other.unit_number then filed=d end end
  assert(filed and filed.seen==120 and filed.reach==24,"A turret read on the way home was not filed")
end
print("PASS turrets seen by 15-tick reads become dated defense sightings")

-- Walking as a group walks: in the engine a lone scout's walk ends with the
-- scout 9 to 14 tiles short of its point. The probe plans each station from
-- the station it planned last, so the stations still run 16 tiles apart at
-- reach + 8 and the scout reaches the gap within its eight steps. No station
-- and no planned walk, from the last station or from where the scout lags,
-- comes within reach + 8 of a seen turret, and the scout never stands inside
-- a turret's reach.
do
  local s,u,op=fixture(function(p) return math.max(0,p.x)+0.01*p.y end)
  local t=op.field_notes.trail
  line("gun",-200,60,20)
  line("gun",142,300,20)
  assembler(112,100)
  local result=meet(s,op,u,20)
  assert(near(result.position,point(59,0)),"The scout did not back out to reach + 8")
  local lags={9,12,14,11,10,13}
  local planned_from=point(u.position.x,u.position.y)
  local function check(p,from)
    for _,turret in ipairs(t.turrets) do
      local r=(turret.reach+8)^2
      assert(dist(p,turret.position)>=r-1e-6,"A planned point lies within reach + 8")
      assert(segment(from,p,turret.position)>=math.min(r,dist(from,turret.position))-1e-6,
        "A walk planned from the last station comes within reach + 8")
      assert(segment(u.position,p,turret.position)>=math.min(r,dist(u.position,turret.position))-1e-6,
        "A walk planned from where the scout stands comes within reach + 8")
    end
  end
  local stations,k={},0
  repeat
    k=k+1
    local d=op.destination
    local dx,dy=d.x-u.position.x,d.y-u.position.y
    local length=math.sqrt(dx*dx+dy*dy)
    local lag=math.min(lags[(k-1)%#lags+1],length)
    u.position=point(d.x-lag*dx/length,d.y-lag*dy/length)
    for _,turret in ipairs(t.turrets) do
      assert(dist(u.position,turret.position)>=turret.reach^2,"The lagging scout stood inside a turret's reach")
    end
    planned_from=point(d.x,d.y)
    result=step(s,op,u,200+k,true)
    if result.position and op.field_notes.stage=="out" then
      check(result.position,planned_from)
      stations[#stations+1]=result.position
    end
  until op.field_notes.stage~="out" or k>40
  -- The walk of 8 tiles to the first station left the scout at the edge of a reach. From there
  -- it goes a whole step away first, then to its station.
  assert(near(stations[1],point(49,0)) and near(stations[2],point(59,0)),"The scout walks along the edge of a reach")
  -- Where the walk from the lagging scout would cut a turret's reach + 8,
  -- the station moves out from the line; it still lies 16 tiles on.
  for i=1,7 do
    local p=stations[i+2]
    assert(math.abs(p.y-16*i)<1e-6 and p.x<=59+1e-6,"Station "..i.." is not 16 tiles on from the last station")
  end
  local w=op.field_notes.weak_points[1]
  assert(w and w.span>=24 and math.abs(w.position.y-101)<1e-6,"The lagging scout did not find the gap")
  assert(#stations<=11 and t.perimeter.steps<=10,"The gap took more than eight steps after the scout had left the reach")
end
print("PASS a scout lagging 9 to 14 tiles behind each station still reaches the gap within eight steps")

-- A station the scout did not reach is no start for the next walk: after a
-- walk stopped by a failed command, and after the re-check cancelled one for
-- a newly seen turret, the next station is planned from where the scout
-- stands.
do
  local s,u,op=fixture(function(p) return math.max(0,p.x)+0.01*p.y end)
  local t=op.field_notes.trail
  line("gun",-200,60,20)
  line("gun",142,300,20)
  meet(s,op,u,20)
  reach(s,op,u,201)
  local station=op.destination
  assert(near(station,point(59,16)),"The first step is not on the line")
  -- The engine gave up the walk 6 tiles short: the scout observes where it stands.
  u.position=point(59,10)
  op.field_notes.stop=point(59,10)
  local result=step(s,op,u,202,true)
  op.field_notes.stop=nil
  assert(t.perimeter.at==nil and near(result.position,point(59,26)),"A stopped walk was planned on from its station")
  -- A gun ahead comes into view mid-walk and makes the step unacceptable.
  u.position=point(59,14)
  turret("gun",76,40)
  result=step(s,op,u,270,false)
  assert(t.perimeter.at==nil and result.position,"The re-check did not plan the cancelled step again")
  for _,turret in ipairs(t.turrets) do
    assert(segment(u.position,result.position,turret.position)>=math.min((turret.reach+8)^2,dist(u.position,turret.position))-1e-6,
      "The step planned again from the scout comes within reach + 8")
  end
end
print("PASS a station the scout did not reach is no start for the next walk")

-- A side ends from what the scout saw, not from where its next station lies.
-- The scout walks as a group walks, ending each walk 9 to 14 tiles short and
-- reading turrets every 4.5 tiles on the way. Past the end of a laser or
-- flamethrower segment a 30-tile gap opens before guns resume, as in the
-- engine scene 6b: the scout steps on until it sees the gun past the gap and
-- files the gap. A line that really ends ends
-- the side once the scout's views cover reach + 8 + 64 tiles past its last
-- turret. No station and no walk comes within reach + 8 of a seen turret.
local lags={9,12,14,11,10,13}
local function lagging(s,op,u,last_tick)
  local t=op.field_notes.trail
  local k,tick,result,views,filed=0,200
  local covered=-math.huge
  repeat
    k=k+1
    local d=op.destination
    local dx,dy=d.x-u.position.x,d.y-u.position.y
    local length=math.sqrt(dx*dx+dy*dy)
    local lag=math.min(lags[(k-1)%#lags+1],length)
    local stop=point(d.x-lag*dx/length,d.y-lag*dy/length)
    local planned_from=point(d.x,d.y)
    while true do
      local ex,ey=stop.x-u.position.x,stop.y-u.position.y
      local l=math.sqrt(ex*ex+ey*ey)
      if l<=4.5 then u.position=stop break end
      u.position=point(u.position.x+4.5*ex/l,u.position.y+4.5*ey/l)
      for _,e in ipairs(units) do
        local p=e.prototype.attack_parameters
        assert(not p or dist(u.position,e.position)>=p.range^2,"The lagging scout stood inside a turret's reach")
      end
      tick=tick+15
      step(s,op,u,tick,false)
    end
    tick=tick+15
    local probe=t.perimeter
    local side=probe and {switched=probe.switched,steps=probe.steps}
    result=step(s,op,u,tick,true)
    if not filed and side and #(op.field_notes.weak_points or {})>0 then filed=side end
    if result.position and op.field_notes.stage=="out" then
      for _,turret in ipairs(t.turrets) do
        local r=(turret.reach+8)^2
        assert(dist(result.position,turret.position)>=r-1e-6,"A station lies within reach + 8")
        assert(segment(planned_from,result.position,turret.position)>=math.min(r,dist(planned_from,turret.position))-1e-6,
          "A walk planned from the last station comes within reach + 8")
        assert(segment(u.position,result.position,turret.position)>=math.min(r,dist(u.position,turret.position))-1e-6,
          "A walk planned from where the scout stands comes within reach + 8")
      end
    end
  until op.field_notes.stage~="out" or tick>=last_tick
  return filed
end
for _,case in ipairs{{"laser",24},{"flame",30}} do
  local kind,range=case[1],case[2]
  local s,u,op=fixture(function(p) return math.max(0,p.x)+0.01*p.y end)
  local t=op.field_notes.trail
  line(kind,-200,0,8)
  local gap_from=range+8
  local resume=gap_from+30+18+8
  line("gun",resume,300,8)
  meet(s,op,u,range+4)
  local filed=lagging(s,op,u,6000)
  local w
  for _,row in ipairs(bases.book(s,n).weak_points or op.field_notes.weak_points) do
    if row.span>=24 and row.position.y>=gap_from-4 and row.position.y<=gap_from+34 then w=row end
  end
  assert(w,"The lagging scout did not file the gap past the "..kind.." segment")
  -- Past flamethrowers the scout stands 38 tiles out and has the gap's middle out of sight
  -- again once it sees the gun beyond: it files what it passed.
  assert(filed and not filed.switched,"The "..kind.." gap was not filed as the scout passed it")
  if kind=="laser" then assert(filed.steps<=8,"The laser gap was not filed within eight steps: "..filed.steps) end
end
do
  local s,u,op=fixture(function(p) return math.max(0,p.x)+0.01*p.y end)
  local t=op.field_notes.trail
  line("laser",-200,0,8)
  meet(s,op,u,28)
  -- The laser line ends at y=0; the scout's first-side views must cover it
  -- to y=96 (24 + 8 + 64) before the side ends, short of the step cap.
  local probe=t.perimeter
  local ended
  local plan=perimeter.step
  perimeter.step=function(notes,unit,tick,...)
    local before=probe.switched
    local p,reason=plan(notes,unit,tick,...)
    if not before and (probe.switched or t.rounded) and not ended then
      ended={steps=#probe.path-1,at=point(unit.position.x,unit.position.y)}
    end
    return p,reason
  end
  lagging(s,op,u,6000)
  perimeter.step=plan
  assert(ended,"The side of a line that ends never ended")
  assert(ended.steps<8,"The side of a line that ends ran to its step cap")
  assert(ended.at.y+math.sqrt(40^2-(85-ended.at.x)^2)>=96-1e-6,"The side ended before the scout saw 64 tiles past the line's end")
  equal(#op.field_notes.weak_points,0,"weak points of a line that ends")
end
print("PASS a side ends from what the lagging scout saw: past a gap it steps on to the far turret, a line that ends ends it")

-- Every heading has a recent loss, so the trip keeps reach + 16 tiles until it meets the
-- line. Along it reach + 8 will do: 46 tiles out from flamethrowers the scout would see
-- none of them, walk each side to its cap of 24 steps and learn nothing.
do
  local losses={}
  for heading=0,270,90 do losses[#losses+1]={heading=heading,seen=0} end
  local s,u,op=fixture(function(p) return math.max(0,p.x)+0.01*p.y end,losses)
  local t=op.field_notes.trail
  equal(t.margin,16,"margin with every heading lost")
  line("flame",-200,0,8)
  meet(s,op,u,40)
  equal(t.margin,8,"margin along the line")
  lagging(s,op,u,6000)
  local filed=op.field_notes.line_ends or {}
  assert(#filed==1 and near(filed[1].position,point(line_x,0)),"The end of a line met with the wide margin was not found")
end
print("PASS a trip with the wide margin walks along a line at reach + 8 and finds its end")

-- R95: the engine walks a group off the straight way a check approved, and a
-- unit off its group (2.1.25 megabase: 5 and 10 tiles, two trail scouts lost
-- on their way home). Every update judges the walk from where the scout
-- actually stands, out and home, with no new sighting needed.
-- A straight walk keeps reach + 8 from every seen turret, or, from a point
-- inside that margin, never comes closer than where it starts.
local function keeps_margin(t,from,to)
  for _,turret in ipairs(t.turrets) do
    local limit=math.min((turret.reach+8)^2,dist(from,turret.position))
    if segment(from,to,turret.position)<limit-1e-6 then return false end
  end
  return true
end
-- Home: walking from x=99 to the trail point at 67 past a gun at (67, 30),
-- seen on the way out, the scout drifts to (85, 14), inside the gun's reach +
-- 8. Its straight way on comes closer to the gun: the walk is planned again
-- at once, by a walk that never comes closer to the gun.
do
  local s,u,op=fixture()
  local t=op.field_notes.trail
  turret("gun",67,30)
  for leg=1,3 do reach(s,op,u,leg) end
  equal(#t.turrets,1,"the gun seen on the way out")
  op.destination=way_home.return_home(s,op,u,'budget').position
  assert(near(op.destination,point(67)),"The way home does not start toward x=67")
  u.position=point(85,14)
  local result=step(s,op,u,101,false)
  assert(result and result.position,"A drift toward a seen gun on the way home was not judged")
  assert(keeps_margin(t,u.position,result.position),"The walk planned after a drift comes closer to a seen turret")
end
print("PASS a scout that drifts toward a seen gun on its way home is walked again at once, never closer to it")

-- Home, the fallback: from x=99 every trail point lies inside a gun's reach +
-- 8 (a gun at (50, 8)) and the walk to the nest crosses its reach. The scout
-- no longer walks into reach: it goes around, keeping reach + 8.
do
  local s,u,op=fixture()
  local t=op.field_notes.trail
  for leg=1,3 do reach(s,op,u,leg) end
  t.turrets[#t.turrets+1]={id=999,name="gun-turret",position=point(50,8),reach=18}
  local result=way_home.return_home(s,op,u,'budget')
  assert(result and result.position and not near(result.position,u.position),"The scout has no way home")
  assert(walk_clear(t,u.position,result.position),"The way home crosses a seen turret's reach + 8")
end
print("PASS a scout with no clear way home goes around instead of walking into a seen turret's reach")

-- Home, the go-around's heading (db608c1, M-1): a trail that went east, north
-- and east again, legs at (32, 0), (32, -32) and (64, -32); a gun at (48, -10),
-- seen on the way, blocks every straight walk home from (64, -32), where the
-- scout stands outside its reach + 8. The go-around turns from the heading to
-- the next point home, (32, -32), never from the heading to the nest and
-- never from the trail point the scout stands on.
local function bent_trail()
  local s,u,op=fixture()
  local t=op.field_notes.trail
  t.legs={point(32),point(32,-32),point(64,-32)}
  t.turrets={{id=999,name="gun-turret",position=point(48,-10),reach=18}}
  u.position=point(64,-32)
  return s,u,op,t
end
-- The angle between the walk from the scout and the heading to the point.
local function off_heading(u,p,goal)
  local a=math.atan2(p.y-u.position.y,p.x-u.position.x)
  local b=math.atan2(goal.y-u.position.y,goal.x-u.position.x)
  return math.abs((math.deg(a-b)+180)%360-180)
end
do
  -- Walking home from (64, -32) toward (32, -32).
  local s,u,op,t=bent_trail()
  op.field_notes.stage,t.ended,t.back='back','budget',3
  local result=step(s,op,u,100,true)
  assert(result and result.position and not near(result.position,u.position),"The scout has no way home")
  assert(walk_clear(t,u.position,result.position),"The go-around crosses a seen turret's reach + 8")
  assert(off_heading(u,result.position,t.legs[2])<=30+1e-6,
    "The go-around does not turn from the heading to the next point home: "..off_heading(u,result.position,t.legs[2]))
  -- Turning home where it stands on its newest trail point.
  s,u,op,t=bent_trail()
  result=way_home.return_home(s,op,u,'budget')
  assert(result and result.position and not near(result.position,u.position),"The scout has no way home")
  assert(off_heading(u,result.position,t.legs[2])<=30+1e-6,
    "The go-around after turning home does not head for the next point home: "..off_heading(u,result.position,t.legs[2]))
end
print("PASS a scout that goes around heads for its next point home, also right after it turns home")

-- Home, the last walk: from the trail point at 35 to the nest past a gun at
-- (30, 27), seen on the way out. The scout drifts to (40, 10), inside the
-- gun's reach + 8, and its straight way on comes closer: the walk to the nest
-- is judged too, and planned again at once.
do
  local s,u,op=fixture()
  local t=op.field_notes.trail
  turret("gun",30,27)
  reach(s,op,u,1)
  equal(#t.turrets,1,"the gun seen on the way out")
  op.destination=way_home.return_home(s,op,u,'budget').position
  equal(op.field_notes.stage,"home","stage of the walk to the nest")
  u.position=point(40,10)
  local result=step(s,op,u,101,false)
  assert(result and result.position,"A drift toward a seen gun on the walk to the nest was not judged")
  assert(keeps_margin(t,u.position,result.position),"The walk planned after the drift comes closer to a seen turret")
end
print("PASS the walk to the nest is judged from where the scout stands")

-- Out: on its second leg from 35 to 67 past a gun at (51, 30), the scout
-- drifts to (45, 8), inside the gun's reach + 8, at tick 75, between two
-- 60-tick checks. The leg ends at once.
do
  local s,u,op=fixture()
  local t=op.field_notes.trail
  turret("gun",51,30)
  reach(s,op,u,1)
  equal(#t.turrets,1,"the gun seen at the first leg's end")
  assert(near(op.destination,point(67)),"The second leg does not head for x=67")
  u.position=point(45,8)
  local result=step(s,op,u,75,false)
  assert(result,"A drift into a seen gun's reach + 8 between two checks was not judged")
  -- The leg ends where the scout stands, and the next walk is planned from
  -- there; that spot lies inside the margin, so it is no trail point home.
  assert(result.position and t.goal and near(t.goal,result.position),"No walk was planned where the leg ended")
  assert(keeps_margin(t,u.position,result.position),"The walk planned where the leg ended comes closer to a seen turret")
  for _,p in ipairs(t.legs) do assert(not near(p,point(45,8)),"A spot inside the margin became a trail point home") end
end
print("PASS a scout that drifts into a seen gun's reach + 8 on its way out is judged at once")

-- The end of a line (finding of 2026-12-06: a wall ended and the factory behind it stood
-- open, and the scout turned home there). Where a side is seen out and the line turns no
-- corner, the scout goes round the last turret, sees what lies behind the line and brings
-- it home.
-- Runs the trip out, every walk checked: it keeps reach + 8 from every turret seen when it
-- was planned. Returns the walks and the places the scout was sent to while it was out.
local function run_out(s,op,u,limit)
  local t=op.field_notes.trail
  local tick,places=200,{}
  repeat
    tick=tick+1
    local d=op.destination
    reach(s,op,u,tick)
    places[#places+1]=point(d.x,d.y)
    if op.field_notes.stage=="out" then
      assert(keeps_margin(t,u.position,op.destination),"A walk comes within reach + 8 of a seen turret")
    end
  until op.field_notes.stage~="out" or #places>=(limit or 60)
  assert(op.field_notes.stage~="out","The trip did not turn home within "..#places.." walks")
  return places,tick
end
local function ends(op) return op.field_notes.line_ends or {} end
-- The scout passed round the end at y=0 on its far side.
local function went_round(places)
  for _,p in ipairs(places) do if p.x>line_x and p.y>0 then return true end end
  return false
end

-- The end lies on the side the scout follows first, or on the other one, after a lake that
-- ends nothing. The building behind the line lies out of sight from in front of it.
for _,case in ipairs{{"gun",20,.01},{"laser",28,.01},{"flame",34,.01},{"gun",20,-.01}} do
  local kind,gap,south=case[1],case[2],case[3]
  local s,u,op=fixture(function(p) return math.max(0,p.x)+south*p.y end)
  local t=op.field_notes.trail
  line(kind,-400,0,8)
  if south<0 then water=function(p) return p.y<-60 end end
  local behind=assembler(line_x+45,-10)
  meet(s,op,u,gap)
  local places,tick=run_out(s,op,u)
  local label=kind..(south<0 and " (other side)" or "")
  assert(went_round(places),"The scout did not go round the end of the line: "..label)
  equal(#ends(op),1,"line ends, "..label)
  local row=ends(op)[1]
  assert(near(row.position,point(line_x,0)) and math.abs(row.heading-90)<1e-6 and row.seen>200 and row.seen<=tick,"The wrong end was filed: "..label)
  equal(t.ended,"objective","reason, "..label)
  assert(home(s,op,u,tick).outcome=="success","The scout did not get home round the end: "..label)
  local card=delivered_card(s,behind.unit_number)
  assert(card and card.delivered,"The building behind the open end was not delivered: "..label)
  local found
  for _,v in ipairs(targets.candidates(s,bases.of(s,n).id,tick+50)) do found=found or v.card.id==behind.unit_number end
  assert(found,"The building behind the open end is no wave target: "..label)
  local book=bases.book(s,n)
  assert(#book.line_ends==1 and near(book.line_ends[1].position,point(line_x,0)),"The line end did not reach the book: "..label)
  local logged=storage.fed_trail_log[#storage.fed_trail_log]
  local first,other=south>0 and "left" or "right",south>0 and "right" or "left"
  assert(logged.line_ends==1 and logged.seen_out.left==true and logged.seen_out.right==false and logged.steps.left>0,
    "The log does not show the side that was seen out: "..label)
  equal(logged.steps.right,south<0 and 3 or 0,"steps along the other side, "..label)
end
print("PASS a line that ends: the scout goes round the end and brings home what stands behind it")

-- A side whose last step shows the end is seen out too; one whose steps are used up short
-- of it is not, and the scout goes round neither side of it.
do
  for last,count in pairs{[320]=1,[340]=0} do
    local s,u,op=fixture(function(p) return math.max(0,p.x)+0.01*p.y end)
    local t=op.field_notes.trail
    line("gun",-400,last,20)
    meet(s,op,u,20)
    for k=0,24 do reach(s,op,u,200+k) end
    equal(t.rounded~=nil,count==1,"way round a line that ends at "..last)
    equal(t.rounded and t.rounded.seen_out.left or false,count==1,"side seen out of a line that ends at "..last)
    if count==0 then
      run_out(s,op,u)
      equal(t.ended,"budget","reason")
      equal(#ends(op),0,"line ends after both sides")
    end
  end
end
print("PASS a side that only used up its steps is no end of the line")

-- A corner is no end. Where the next turret stands in the scout's view it stays in front of
-- the line; where it stands too far off, the scout sees it on its way round and the trip
-- forgets the end. A second row behind the line is no corner.
do
  for _,spacing in ipairs{10,40} do
    local s,u,op=fixture(function(p) return math.max(0,p.x)+0.01*p.y end)
    local t=op.field_notes.trail
    line("gun",-400,0,20)
    for x=line_x+spacing,line_x+900,spacing do turret("gun",x,0) end
    meet(s,op,u,20)
    local _,tick=run_out(s,op,u)
    equal(#ends(op),0,"line ends at a corner ("..spacing..")")
    equal(t.rounded~=nil,spacing==40,"way round a corner ("..spacing..")")
    home(s,op,u,tick)
    equal(#(bases.book(s,n).line_ends or {}),0,"line ends in the book at a corner ("..spacing..")")
  end
  for _,depth in ipairs{4,10} do
    local s,u,op=fixture(function(p) return math.max(0,p.x)+0.01*p.y end)
    line("gun",-400,0,20)
    for y=-400,0,20 do turret("gun",line_x+depth,y) end
    meet(s,op,u,20)
    local places=run_out(s,op,u)
    assert(went_round(places) and #ends(op)==1,"A row "..depth.." behind the line was taken for a corner")
  end
end
print("PASS a line that turns a corner is no end, a second row is no corner")

-- The probe follows the side its detour led along, whatever the air reads, but not where that
-- way is closed: in a corner (engine scene line-end, 2.1.25) it would follow the corner round
-- with its back to the line.
for _,case in ipairs{{false,-1},{true,1}} do
  local s,u,op=fixture(function(p) return 100-p.y end)
  line("gun",-400,400,16)
  if case[1] then for x=29,77,16 do turret("gun",x,40) end end
  local t=op.field_notes.trail
  u.position=point(59,0)
  for _,e in ipairs(units) do t.turrets[#t.turrets+1]={id=e.unit_number,position=e.position,reach=18} end
  t.aside={heading=0,mean=point(1),way=90,past=point(line_x,0)}
  observer=u
  perimeter.step(op.field_notes,u,200,false,0)
  observer=nil
  assert(not t.perimeter.switched,"The probe began along a closed side")
  equal(t.perimeter.side,case[2],"side after a detour into "..(case[1] and "a corner" or "open ground"))
end
print("PASS the probe follows the side of its detour, but not into a closed corner")

-- A small closed base with corners too wide to see across: the trip goes round one after the
-- other, files no end and gets home in time.
do
  local s,u,op=fixture(function(p) return 200-math.sqrt((p.x-line_x-60)^2+p.y^2) end)
  local t=op.field_notes.trail
  for i=-60,60,40 do
    turret("gun",line_x,i) turret("gun",line_x+120,i)
    if math.abs(i)<60 then turret("gun",line_x+60+i,-60) turret("gun",line_x+60+i,60) end
  end
  local result,now=walk_trip(s,op,u,0,1.8)
  assert(result and result.outcome=="success" and now<op.deadline and t.rounded,"The scout did not go round the closed base and home")
  equal(#ends(op),0,"line ends of a closed base")
end
print("PASS a closed base: the scout goes round its corners, files no end and gets home in time")

-- The scout at the end of the line, about to go round it.
local function at_end()
  local s,u,op=fixture(function(p) return math.max(0,p.x)+0.01*p.y end)
  line("gun",-400,0,8)
  meet(s,op,u,20)
  local tick=200
  while not near(op.destination,point(59,64)) do
    tick=tick+1
    reach(s,op,u,tick)
    assert(tick<220,"The scout did not walk to the end of the line")
  end
  return s,u,op,tick
end
-- A scout that has seen the end but fell behind into the margin of the last turret does not
-- go round from there.
do
  local s,u,op,tick=at_end()
  local t=op.field_notes.trail
  t.perimeter.views[#t.perimeter.views+1]=point(59,64)
  u.position=point(75,22)
  step(s,op,u,tick+1,true)
  assert(not t.rounded and not t.round,"The scout went round from inside a margin")
end
-- A gap the probe filed and cannot reach yet comes before the end: the scout walks back
-- along the line for it.
do
  local s,u,op,tick=at_end()
  local notes=op.field_notes
  notes.weak_points={{id="85,-460",position=point(line_x,-460),span=30,seen=tick,far=point(1)}}
  notes.trail.filed={["85,-460"]={ground=true,far=point(1)}}
  reach(s,op,u,tick+1)
  assert(not notes.trail.rounded and notes.trail.walk.kind=="back","The scout left a gap it filed for the end of the line")
end
-- Turrets the base only told of end no line.
do
  local s,u,op,tick=at_end()
  for _,turret in ipairs(op.field_notes.trail.turrets) do turret.seeded=true end
  reach(s,op,u,tick+1)
  assert(not op.field_notes.trail.rounded,"The scout went round the end of a line it never saw")
end
-- The end is filed from behind it, not from in front of it. An end seen again is the same
-- one, with its new date.
do
  local s,u,op,tick=at_end()
  op.field_notes.line_ends={{id="85,0",position=point(line_x,0),heading=90,open=90,seen=1}}
  local t=op.field_notes.trail
  local round
  repeat
    tick=tick+1
    reach(s,op,u,tick)
    round=t.round or round
    if t.round then equal(ends(op)[1].seen,1,"date of an end the scout has not been behind") end
  until not t.round
  assert(dist(u.position,round.position)<=14^2,"The scout did not get behind the end")
  equal(#ends(op),1,"rows of one end")
  local row=ends(op)[1]
  assert(row.seen==tick and row.id=="85,0" and near(row.position,point(line_x,0)) and row.heading==90 and row.open==90,
    "The end seen again kept its old date or is another")
end
-- On its way round the scout sees an unguarded building and turns home: one behind the line,
-- with an open way to it, shows the way in and files the end. One in front of the line shows
-- nothing of it, and neither does one behind a turret's reach + 8.
-- A turret round the corner that came into view shows the line going on.
for _,case in ipairs{{point(line_x+30,40),nil,1},{point(40,45),nil,0},{point(line_x+30,40),point(line_x+28,62),0},
    {point(line_x+30,60),point(line_x+40,0),0}} do
  local s,u,op,tick=at_end()
  reach(s,op,u,tick+1)
  local t=op.field_notes.trail
  local goal=t.round.position
  u.position=point(line_x-10,50)
  op.field_notes.cards={{id=9,position=case[1],seen=tick+1}}
  if case[2] then table.insert(t.turrets,1,{id=9999,position=case[2],reach=18}) end
  way_home.return_home(s,op,u,"objective")
  assert(near(t.round.position,goal),"The way round changed")
  equal(#ends(op),case[3],"line ends with a building at "..case[1].x..","..case[1].y)
end
-- A group walk stops up to 14 tiles short: so near, the way round is done, and the trail
-- goes on by the pollution.
do
  local s,u,op,tick=at_end()
  reach(s,op,u,tick+1)
  local t=op.field_notes.trail
  local p=t.round.position
  u.position=point(p.x-2,p.y+10)
  step(s,op,u,tick+2,true)
  assert(not t.round and op.destination.x>p.x+14,"The scout went on to a place it already looked from")
end
-- The same for a gap whose middle it has not judged yet.
do
  local s,u,op,tick=at_end()
  local notes=op.field_notes
  notes.weak_points={{id="85,-460",position=point(line_x,-460),span=30,seen=tick,far=point(1)}}
  notes.trail.filed={["85,-460"]={far=point(1)}}
  reach(s,op,u,tick+1)
  assert(not notes.trail.rounded and notes.trail.walk.kind=="back","The scout left a gap it has yet to judge")
end
-- The way round does not count to the twelve legs that follow the pollution: a trip that has
-- walked them all still looks behind the end, and turns home there.
do
  local s,u,op,tick=at_end()
  local t=op.field_notes.trail
  t.out=12
  repeat
    tick=tick+1
    reach(s,op,u,tick)
  until not t.round
  equal(#ends(op),1,"line ends of a trip without a leg left")
  assert(op.field_notes.stage=="back" and t.ended=="budget","A trip without a leg left went on behind the end")
end
-- What carries the line on is a turret no scout gets past: one 45 tiles abreast of the end
-- does, one 60 tiles off leaves a way.
for _,case in ipairs{{45,false},{60,true}} do
  local s,u,op,tick=at_end()
  table.insert(op.field_notes.trail.turrets,1,{id=9999,position=point(line_x+case[1],0),reach=18})
  reach(s,op,u,tick+1)
  equal(op.field_notes.trail.rounded~=nil,case[2],"way round an end with a turret "..case[1].." tiles abreast of it")
end
-- A leg of the way round that is cancelled counts for nothing, and neither does one planned
-- in its place.
do
  local s,u,op,tick=at_end()
  local t=op.field_notes.trail
  local counted=t.out-(t.led or 0)
  reach(s,op,u,tick+1)
  equal(t.led,1,"legs of the way round")
  turret("gun",op.destination.x+10,op.destination.y+5)
  u.position=point(u.position.x+1,u.position.y-1)
  step(s,op,u,150*math.ceil(tick/150)+150,false)
  assert(op.field_notes.stage=="out","The cancelled leg turned the scout home")
  equal(t.out-t.led,counted+(t.walk.kind=="leg" and not t.round and 1 or 0),"legs that follow the pollution")
end
-- A walk round the end that stopped short is planned again toward the same place, also
-- after a save; the trip goes round no second time.
do
  local s,u,op,tick=at_end()
  reach(s,op,u,tick+1)
  local t=op.field_notes.trail
  local goal=t.round
  assert(goal and t.rounded and t.walk.kind=="leg" and not t.perimeter,"The scout did not set out round the end")
  assert(near(goal.position,point(line_x+30,0)),"The way round does not lead behind the last turret")
  local out=t.out
  op.field_notes=reloaded(op.field_notes)
  t=op.field_notes.trail
  local d=op.destination
  u.position=point((u.position.x+d.x)/2,(u.position.y+d.y)/2)
  op.field_notes.stop=point(u.position.x,u.position.y)
  local before=math.sqrt(dist(u.position,goal.position))
  step(s,op,u,tick+2,true)
  op.field_notes.stop=nil
  equal(t.out,out+1,"legs")
  assert(t.round and math.sqrt(dist(op.destination,goal.position))<before,"A stopped walk round the end was not planned again")
  for i=3,8 do if t.round then reach(s,op,u,tick+i) end end
  assert(not t.round and u.position.x>line_x,"The way round the end never ended")
end
print("PASS the way round an end: never from inside a margin, within the trip's legs, planned again after a stop and a save")

-- Walked as the engine walks, at 15-tick updates, toward a factory whose plume lies behind
-- the line: never inside a turret's reach, and home before the deadline with the news.
do
  local s,u,op=fixture(function(p) return math.max(0,200-math.sqrt((p.x-150)^2+(p.y-10)^2)) end)
  line("gun",-400,0,8)
  for y=-50,10,20 do assembler(150,y) end
  local deadline=op.deadline
  meet(s,op,u,20)
  local result=walk_trip(s,op,u,150)
  equal(result.outcome,"success","outcome of the walked trip")
  assert(op.field_notes.trail.rounded and op.deadline==deadline,"The walked scout did not go round the end")
  assert(#bases.book(s,n).cards>0 and #bases.book(s,n).line_ends==1,"The walked scout brought home nothing from behind the line")
end
print("PASS a trip walked round the end of a line stays out of reach and gets home in time")

-- Found by the operator: the wall ended 3 to 5 chunks beside the place where his enemies met
-- it. The line here ends 160 tiles to the one side of it and goes on for 600 tiles to the
-- other, and the pollution tells the sides apart by nothing. The scouts walk 0.12 tiles per
-- tick, the pace of whole trips in the engine with their stops (field/deadlines.lua). The
-- base's first trail ends its walk for want of time where the long side still goes on; the
-- next one goes on where the base remembers, and the open side is found within three trips,
-- each of them home before its deadline.
for _,case in ipairs{{1,85},{-1,85},{1,185},{-1,185}} do
  local side,x=case[1],case[2]
  local s,u,op=fixture()
  for i=-160,600,8 do turret("gun",x,-side*i) end
  local behind=assembler(x+45,side*150)
  local tick,trips=0,0
  local label=(side>0 and "right" or "left").." at "..x
  repeat
    trips=trips+1
    if trips>1 then u,op=trip(s,tick) end
    local result,now=walk_trip(s,op,u,tick,1.8)
    assert(result and result.outcome=="success" and now<op.deadline,"A scout was late on trip "..trips..", "..label)
    print("INFO trip "..trips..", end 160 tiles to the "..label..": "..op.field_notes.trail.ended..", "..op.deadline-now.." ticks left")
    tick=now+600
  until delivered_card(s,behind.unit_number) or trips==3
  assert(delivered_card(s,behind.unit_number),"The building behind the end 160 tiles to the "..label.." was not found in "..trips.." trips")
  local ended=bases.book(s,n).line_ends[1]
  assert(near(ended.position,point(x,side*160)),"The end 160 tiles to the "..label.." was not filed")
  assert(not bases.book(s,n).stops,"The base still looks for the end of a line it has seen behind")
end
print("PASS an end 160 tiles to either side is found within three trips")

-- The same in the air the engine gives: one value per chunk, highest inside the factory. The
-- layouts come from the grids of the review of 0.33 (wall ends 3 to 5 chunks to either side,
-- walls 70 to 210 tiles from the nest, single turrets, inner turrets). Trips follow each
-- other until one sees a building beyond x=line. Every trip is home in time, and every end
-- it files is one a scout gets past. Returns the trips it took, or nil.
local function plume(x,y,top)
  return function(p)
    local cx,cy=math.floor(p.x/32)*32+16,math.floor(p.y/32)*32+16
    return math.max(0,top-math.sqrt((cx-x)^2+(cy-y)^2))
  end
end
local function trips_until(label,field,build,x,most)
  local s,u,op=fixture(field)
  local known=build(s)
  if known then bases.book(s,n).defenses={{id=known.unit_number,name=known.name,type=known.type,position=known.position,reach=18,seen=0}} end
  local tick=0
  for k=1,most do
    if k>1 then u,op=trip(s,tick) end
    local result,now=walk_trip(s,op,u,tick,1.8)
    assert(result and result.outcome=="success" and now<op.deadline,"A scout was late on trip "..k..", "..label)
    local book=bases.book(s,n)
    for _,e in ipairs(book.line_ends or {}) do
      local r=math.rad(e.heading)
      for _,turret in ipairs(units) do
        local dx,dy=turret.position.x-e.position.x,turret.position.y-e.position.y
        local range=turret.prototype.attack_parameters
        if range and dx*math.cos(r)+dy*math.sin(r)>6 then
          assert(dx*dx+dy*dy>=(e.open-64+range.range+8)^2,"A filed end is closed by a turret ahead, "..label)
        end
      end
    end
    for _,card in ipairs(book.cards) do if card.position.x>x then return k,op.field_notes.trail end end
    tick=now+600
  end
end
local function factory(x,from,to,side)
  for i=x,x+115,20 do for y=from,to,30 do assembler(i,side*y) end end
end
-- The wall ends E tiles to one side of the factory's middle and goes on for 600 to the other.
for _,case in ipairs{{"gun",70,160,-1,0,2},{"gun",110,128,1,13,2},{"gun",130,96,1,0,2},{"laser",170,160,1,0,4},
    {"gun",190,160,-1,0,5},{"laser",210,96,-1,0,4}} do
  local kind,x,last,side,shift,most=case[1],case[2],case[3],case[4],case[5],case[6]
  local label=string.format("%s wall at %d, end %d",kind,x,side*last)
  assert(trips_until(label,plume(x+90,shift+side*(last-120),x+250),function()
    for i=-last,600,16 do turret(kind,x,shift-side*i) turret(kind,x+3,shift-side*i) end
    for i=x+35,x+150,20 do for y=-120,last-30,30 do assembler(i,shift+side*y) end end
  end,x,most),"The open side was not found in "..most.." trips: "..label)
end
print("PASS ends 3 to 5 chunks to either side are found from 70 to 210 tiles in the air of the engine")
-- One turret before an open factory: the first trip walks past it, as in 0.32, without the
-- probe of a line that is none.
for _,kind in ipairs{"gun","laser","flame"} do
  for _,at in ipairs{point(95,-6),point(80,0),point(130,-12),point(110,8)} do
    local label=string.format("%s at %d,%d",kind,at.x,at.y)
    local k,t=trips_until(label,plume(260,8,420),function() turret(kind,at.x,at.y) factory(205,-120,98,1) end,170,1)
    assert(k and not t.rounded and not t.perimeter,"The first trip did not walk past one turret: "..label)
  end
end
-- Two turrets side by side are one, also where one detour is too short to pass them.
do
  local k,t=trips_until("a pair",plume(260,8,420),function() turret("laser",110,8) turret("laser",113,8) factory(205,-120,98,1) end,170,1)
  assert(k and not t.rounded and not t.perimeter,"The first trip did not walk past a pair of turrets")
end
print("PASS one turret before an open factory stops no trail")
-- A wall that ends, with one more turret: before the wall, or inside, near the end.
for _,case in ipairs{{70,4,1,false,3},{110,4,1,false,3},{110,-6,-1,false,3},{215,128,1,true,2},{235,150,-1,false,2},{190,190,1,true,2}} do
  local x,y,side,told,most=case[1],case[2],case[3],case[4],case[5]
  local label=string.format("gun at %d,%d, side %d",x,y,side)
  assert(trips_until(label,plume(260,side*8,420),function()
    for i=-600,128,16 do turret("gun",170,side*i) turret("gun",173,side*i) end
    factory(205,-120,98,side)
    local e=turret("gun",x,x<170 and y or side*y)
    return told and e or nil
  end,170,most),"The open side was not found in "..most.." trips: "..label)
end
-- Behind the end the course leads back along the line, not on over the way the scout came:
-- here the air leads east for ever and an inner turret stands in that way.
assert(trips_until("inner gun abreast of the end",nil,function()
  for y=-600,160,8 do turret("gun",line_x,-y) end
  turret("gun",145,-160)
  assembler(125,-120)
end,line_x,2),"The scout left the end of the line by the way it came")
print("PASS a turret before the wall or inside near its end does not hide the open side")

-- The places the base remembers: the trail goes on at the nearest one and takes it out of the
-- book with its first step, not one that is too old, too far, toward a recent loss or behind turrets no first leg clears.
do
  local function stop(x,y,seen) return {position=point(x,y),dir=point(0,1),side=-1,seen=seen or 100} end
  local function taken(tick,list,losses,guns)
    local s=fixture(nil,losses)
    for _,g in ipairs(guns or {}) do turret("gun",g.x,g.y) end
    bases.book(s,n).stops=list
    local count=#list
    local u,op=trip(s,tick)
    equal(#list,count,"places in the book before the scout left")
    local resume=op.field_notes.trail.resume
    step(s,op,u,tick+15,false)
    return resume and resume.position,bases.book(s,n).stops
  end
  local p,rest=taken(200,{stop(0,200),stop(0,-150)})
  assert(near(p,point(0,-150)) and #rest==1 and near(rest[1].position,point(0,200)),"The trail did not take the nearest place out of the book")
  p=taken(200,{stop(0,150),stop(6,-150)})
  assert(near(p,point(0,150)),"The trail did not take the older of two places as near")
  p,rest=taken(101+bases.memory_ticks,{stop(0,200)})
  assert(not p and #rest==1,"The trail went to a place too old")
  assert(not taken(200,{stop(0,400)}),"The trail went to a place beyond its legs")
  assert(not taken(200,{stop(0,200)},{{heading=90,seen=150}}),"The trail went toward a lost route")
  p=taken(200,{stop(0,150),stop(0,-200)},nil,{point(3,29)})
  assert(near(p,point(0,-200)),"A place no leg leads to kept the trail from the other one")
end
-- Two scouts sent at once to the one place: the second follows the pollution. The place goes
-- before a filed gap, which every look files anew.
do
  local s=fixture()
  local book=bases.book(s,n)
  book.stops={{position=point(0,200),dir=point(0,1),side=-1,seen=0}}
  book.weak_points={{id="90,0",position=point(90),span=30,seen=0,far=point(1)}}
  local u,op=trip(s,10)
  local u2,op2=trip(s,10)
  assert(op.field_notes.trail.resume and not op.field_notes.trail.revisit,"The filed gap went before the place")
  step(s,op,u,15,false)
  step(s,op2,u2,15,false)
  assert(op.field_notes.trail.resume and not op2.field_notes.trail.resume,"Two trips went on at the same place")
  op=select(2,trip(s,30))
  assert(op.field_notes.trail.revisit,"The gap was forgotten")
end
-- On its way there the trail keeps its place over a save. The line gone, it follows the
-- pollution; the line there, it goes on along the side it was told, and on no other.
for _,there in ipairs{true,false} do
  local s=fixture()
  if there then line("gun",-400,600,20) end
  bases.book(s,n).stops={{position=point(59,64),dir=point(0,1),side=-1,seen=0}}
  local u,op=trip(s,10)
  op.field_notes=reloaded(op.field_notes)
  local t=op.field_notes.trail
  for i=1,3 do reach(s,op,u,10+i) end
  if there then
    assert(t.perimeter and t.perimeter.resumed and t.perimeter.side==-1 and near(op.destination,point(59,80)),
      "The trail did not go on along the line where the base remembers")
    t.perimeter.steps=24
    reach(s,op,u,20)
    equal(t.ended,"perimeter","reason where the side is over")
    home(s,op,u,21)
    equal(#bases.book(s,n).stops,0,"places left in the book")
  else assert(not t.perimeter and not t.resume and t.walk.kind=="leg" and op.field_notes.stage=="out","A line that is gone ended the trail") end
end
-- A trip that came no farther than the place it was sent to files it no more; one that did
-- files the new place.
for _,case in ipairs{{70,0},{80,1}} do
  local s=fixture()
  line("gun",-400,600,20)
  bases.book(s,n).stops={{position=point(59,64),dir=point(0,1),side=-1,seen=0}}
  local u,op=trip(s,10)
  local tick=10
  repeat tick=tick+1 reach(s,op,u,tick) until near(op.destination,point(59,80))
  op.deadline=tick
  u.position=point(59,case[1])
  op.field_notes.stop=point(59,case[1])
  step(s,op,u,tick+1,true)
  op.field_notes.stop=nil
  equal(op.field_notes.trail.ended,"budget","reason")
  home(s,op,u,tick+2)
  local list=bases.book(s,n).stops
  equal(#list,case[2],"places filed at y="..case[1])
  if list[1] then assert(near(list[1].position,point(59,80)),"The wrong place was filed") end
end
-- The place stays with the base while the scout has not been there: a trip turned home before
-- brings it back, unless its budget ended the way there.
for _,case in ipairs{{"hit",1},{"blind",1},{"budget",0}} do
  local s=fixture()
  bases.book(s,n).stops={{position=point(0,200),dir=point(0,1),side=-1,seen=0}}
  local u,op=trip(s,10)
  reach(s,op,u,11)
  equal(#bases.book(s,n).stops,0,"places in the book while the scout is out")
  op.destination=way_home.return_home(s,op,u,case[1]).position
  home(s,op,u,12)
  equal(#bases.book(s,n).stops,case[2],"places after a trip that ended "..case[1])
end
-- On its way round the end the scout came too near to a turret and left that way for a walk along the line. Behind
-- the line it has been round all the same, before it nobody knows.
for _,case in ipairs{{60,1},{-60,0}} do
  local s,u,op,tick=at_end()
  reach(s,op,u,tick+1)
  local notes=op.field_notes
  assert(notes.trail.round,"The scout is not on its way round the end")
  notes.trail.round=nil
  u.position=point(line_x+case[1],60)
  notes.cards={{id=77,name="lab",kind="lab",position=point(line_x+60,90),seen=tick}}
  way_home.return_home(s,op,u,"objective")
  equal(#ends(op),case[2],"ends of a trip that turned home "..case[1].." tiles beside the line")
end
-- The way round an end the budget ended, before or after the scout got behind it: the next
-- trail walks to the place beside the end, without following the line, and goes round. Sent
-- there itself and ended by the budget again, it files the place no more.
for _,behind in ipairs{false,true} do
  local s,u,op,tick=at_end()
  reach(s,op,u,tick+1)
  local t=op.field_notes.trail
  local round=t.round.position
  while behind and t.round do tick=tick+1 reach(s,op,u,tick+1) end
  op.deadline=tick
  reach(s,op,u,tick+2)
  equal(t.ended,"budget","reason")
  home(s,op,u,tick+3)
  local list=bases.book(s,n).stops
  assert(#list==1 and near(list[1].position,point(line_x-15,30)) and near(list[1].round.position,round),
    "The base does not remember the way round the end")
  equal(#(bases.book(s,n).line_ends or {}),behind and 1 or 0,"ends in the book")
  u,op=trip(s,600)
  t=op.field_notes.trail
  tick=600
  repeat
    tick=tick+1
    reach(s,op,u,tick)
    assert(not t.perimeter,"The trail followed the line to an end the base knows")
  until t.round or tick>620
  assert(t.round and near(t.round.position,round),"The trail did not go round the end")
  op.deadline=tick
  reach(s,op,u,tick+1)
  equal(t.ended,"budget","reason")
  home(s,op,u,tick+2)
  equal(#bases.book(s,n).stops,0,"places after a second trip")
end
-- The book keeps two, the newest, and forgets them with age and once a trip has been behind
-- an end and had time to look there. One that found a corner forgets nothing.
do
  local function stop(y) return {position=point(0,y),dir=point(0,1),side=1,seen=100} end
  local function file(book,ended,stops,line_ends) line_notes.file_stops(book,{line_ends=line_ends,trail={ended=ended,stops=stops}}) end
  local book={stops={stop(1),stop(2)}}
  file(book,"budget",{stop(3)})
  assert(#book.stops==2 and book.stops[1].position.y==2 and book.stops[2].position.y==3,"The book does not keep the two newest places")
  file(book,"budget",{stop(4)},{{}})
  equal(book.stops[2].position.y,4,"the place of a way round the budget ended")
  file(book,"perimeter",nil,{})
  equal(#book.stops,2,"places after a corner")
  line_notes.expire_gaps(book,101+bases.memory_ticks)
  equal(#book.stops,0,"places past the age limit")
  book.stops={stop(1)}
  file(book,"no_gain",nil,{{}})
  assert(not book.stops,"The base still looks along a line it has seen behind")
end
print("PASS the next trail goes on where the walk along a line stopped")

-- New rules end the way round with everything else judged by the old reaches.
do
  local s,u,op,tick=at_end()
  reach(s,op,u,tick+1)
  local t=op.field_notes.trail
  t.resume={position=point(59,64),dir=point(0,1),side=-1,seen=tick}
  trail.forget_reaches(t)
  assert(not t.round and not t.resume,"The way round or along a line outlived the reaches it was laid by")
end

-- The book: a turret seen later that carries the line on drops the end, an end is forgotten
-- with age, and the book keeps 16.
do
  local function row(i,seen) return {id="e"..i,position=point(i*500),heading=90,open=74,seen=seen} end
  local book={line_ends={row(1,100),row(2,100)},defenses={{id=1,name='gun-turret',position=point(500,30),reach=18,seen=90},
    {id=2,name='gun-turret',position=point(1000,30),reach=18,seen=101},{id=3,name='gun-turret',position=point(1000,-20),reach=18,seen=90}}}
  line_notes.close_ends(book)
  assert(#book.line_ends==1 and book.line_ends[1].id=="e1","The book kept an end at which the line goes on, or dropped the other")
  book.defenses[1].seen,book.defenses[1].destroyed=101,102
  line_notes.close_ends(book)
  equal(#book.line_ends,1,"ends beside a turret that is gone")
  line_notes.expire_gaps(book,100+bases.memory_ticks)
  equal(#book.line_ends,1,"ends at the age limit")
  line_notes.expire_gaps(book,101+bases.memory_ticks)
  equal(#book.line_ends,0,"ends past the age limit")
  local s,u,op=fixture()
  reach(s,op,u,1)
  bases.book(s,n).line_ends={}
  for i=1,16 do bases.book(s,n).line_ends[i]=row(i,0) end
  op.field_notes.line_ends={row(99,1)}
  way_home.return_home(s,op,u,"budget")
  op.destination=n.position
  home(s,op,u,10)
  local list=bases.book(s,n).line_ends
  assert(#list==16 and list[1].id=="e99","The book does not keep the 16 newest line ends")
end
-- A delivery, of a trip or a wave, drops an end at which its turrets carry the line on.
for _,by in ipairs{"trip","wave"} do
  local s,u,op=fixture()
  local gun=turret("gun",60,20)
  local book=bases.book(s,n)
  book.line_ends={{id="60,-10",position=point(60,-10),heading=90,open=74,seen=0}}
  reach(s,op,u,1)
  equal(op.field_notes.defenses[1].id,gun.unit_number,"the gun seen on the trip")
  if by=="trip" then
    op.destination=way_home.return_home(s,op,u,"budget").position
    home(s,op,u,10)
  else intel.file_sightings(s,n,{},op.field_notes.defenses,10) end
  equal(#book.line_ends,0,"ends the line grew past, told by a "..by)
end
print("PASS the book drops a line end the line grew past and keeps 16 newest")

-- A scout that drifted a hair toward the line at the end of a side still walks back along
-- it: the station moves out until the walk is clear (engine scene perimeter-gap, 2.0.77).
do
  local s,u,op=fixture()
  line("gun",-600,600,8)
  meet(s,op,u,20)
  local t=op.field_notes.trail
  for k=0,3 do reach(s,op,u,200+k) end
  t.perimeter.steps=24
  u.position=point(op.destination.x+1.5,op.destination.y+3)
  step(s,op,u,210,true)
  assert(op.field_notes.stage=="out" and t.walk.kind=="back" and op.destination.x<59,"A scout that drifted toward the line did not walk back along it")
  assert(keeps_margin(t,u.position,op.destination),"The walk back comes closer to a seen turret")
end
print("PASS a scout that drifted toward the line walks back along it farther out")
