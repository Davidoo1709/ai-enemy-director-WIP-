-- Water (spec 5.7.4): a trail that meets water follows the shore for up to four legs, keeping its
-- turret margin; with no land leading on it ends there.
local intel=require("field.intelligence")
local trail=require("field.trail")
local trail_legs=require("field.trail_legs")
local deadlines=require("field.deadlines")
local bases=require("field.bases")
local function point(x,y) return {x=x,y=y or 0} end
local function dist(a,b) return (a.x-b.x)^2+(a.y-b.y)^2 end
local function near(a,b) return dist(a,b)<1e-6 end
local function equal(v,w,label) assert(v==w,(label or '')..' expected '..tostring(w)..' got '..tostring(v)) end

-- wet(p): a water tile lies there; solid(p): no unit can stand there. Deep
-- water is both. Every read lies within the observer's sight.
local observer,units,air,wet,solid
local enemy={index=2,get_friend=function() return false end,get_cease_fire=function() return false end}
local player={index=1}
local function watched(p,radius)
  if not observer then return end
  local sight=observer.prototype.vision_distance
  assert(math.sqrt(dist(p,observer.position))+(radius or 0)<=sight+1e-9,"The unit read beyond its vision")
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
local surface={name="nauvis",index=1,is_chunk_generated=function() return true end}
surface.get_tile=function(x,y)
  equal(x,math.floor(x),"tile column")
  equal(y,math.floor(y),"tile row")
  local water=wet(point(x,y))
  return {name=water and 'water' or 'grass-1',collides_with=function(layer) return water and (layer=='player' or layer=='water_tile') end}
end
surface.get_pollution=function(p) watched(p) return air(p) end
surface.entity_prototype_collides=function(_,p) watched(p) return solid(p) end
surface.find_entities_filtered=function(q)
  local kinds={}
  for _,k in ipairs(type(q.type)=="table" and q.type or {q.type}) do kinds[k]=true end
  local result={}
  for _,e in ipairs(units) do
    if q.limit and #result>=q.limit then break end
    if e.valid and (not q.type or kinds[e.type]) and dist(e.position,q.position)<=q.radius^2 then result[#result+1]=e end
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
local function gun(x,y) return building('ammo-turret','gun-turret',x,y,{is_building=true,attack_parameters={range=18}}) end
-- It makes ammunition, so it is worth the way home even when it stands alone.
local function plant(x,y)
  local e=building('assembling-machine','assembling-machine-1',x,y)
  e.get_recipe=function() return {products={{type='item',name='firearm-magazine'}}} end
  return e
end
local function sectors(water)
  local list={}
  for name in pairs(water or {}) do list[#list+1]=name end
  table.sort(list)
  return table.concat(list,' ')
end

local s
-- A scout three tiles east of the nest leaves on a trail over land and water.
local function scene(water,field)
  game={forces={enemy=enemy,player=player,neutral={}},tick=0}
  prototypes=dofile('qa/lua/roles_fixture.lua').install{entity={['small-biter']={collision_mask={layers={player=true}}}},
    item={['firearm-magazine']={type='ammo'}}}
  defines={entity_status={working=1},command={attack=1,go_to_location=2}}
  settings={global={['fed-difficulty']={value='medium'},['fed-experience']={value=false}}}
  storage={}
  table_size=function(t) local n=0 for _ in pairs(t) do n=n+1 end return n end
  units={}
  wet=water or function() return false end
  solid=wet
  air=field or function(p) return math.max(0,p.x) end
  s={nests={{id=40,nest=n}},index={[40]=1}}
  bases.migrate(s)
  return bases.book(s,n)
end
local function leave(kind,spec)
  local u={type="unit",name="fed-scout-biter-1",surface=surface,force=enemy,unit_number=60,position=point(3),
    valid=true,active=true,prototype={vision_distance=40,speed=.3},health=15}
  local v={source="intel",kind=kind or 'trail',nest=n,position=point(0),id="trail:40:test",pursuit="trail:40",limit=1}
  for k,x in pairs(spec or {}) do v[k]=x end
  local op={id=1,nest=n,spec=v,origin=n.position,started=0,cost=1,scout=u,group={valid=true,members={u}},
    deadline=deadlines.at(trail.route,deadlines.group_pace(.3),0)}
  observer=u
  local start=intel.begin(s,op,0)
  observer=nil
  op.destination=start and start.position or v.position
  return op,u
end
local function step(op,u,tick,arrived)
  observer=u
  local result=intel.step(s,op,u,tick,arrived,rules)
  observer=nil
  if result and result.position then op.destination=result.position end
  return result
end
local function reach(op,u,tick)
  u.position=point(op.destination.x,op.destination.y)
  assert(not solid(u.position),"The scout was sent into the water")
  return step(op,u,tick,true)
end
local function home(op,u,tick)
  for i=1,40 do
    local result=reach(op,u,tick+i)
    if result.outcome then return result end
  end
  error("The scout did not get home")
end
-- The walk in flight as length and heading in degrees.
local function walk(op,u)
  local dx,dy=op.destination.x-u.position.x,op.destination.y-u.position.y
  return string.format('%d@%d',math.floor(math.sqrt(dx*dx+dy*dy)+.5),math.floor(math.deg(math.atan2(dy,dx))+.5)%360)
end

-- The book holds the 32 newest sectors, whatever the order they come in.
do
  for _,order in ipairs{{1,40,1},{40,1,-1}} do
    local holder={}
    for i=order[1],order[2],order[3] do bases.note_unreachable(holder,'nauvis/'..i..',0',i) end
    equal(table.concat({(sectors(holder.unreachable):gsub('nauvis/[%d,]+','x'))}),string.rep('x ',31)..'x',"sectors kept")
    assert(holder.unreachable['nauvis/9,0'] and not holder.unreachable['nauvis/8,0'],"The newest sectors were not kept")
    bases.note_unreachable(holder,'nauvis/9,0',100)
    bases.note_unreachable(holder,'nauvis/9,0',50)
    equal(holder.unreachable['nauvis/9,0'].seen,100,"a later sighting of a sector")
    bases.note_unreachable(holder,'nauvis/41,0',41)
    assert(holder.unreachable['nauvis/9,0'] and not holder.unreachable['nauvis/10,0'],"The sector seen again was dropped as the oldest")
    bases.note_unreachable(holder,'nauvis/a',11)
    bases.note_unreachable(holder,'nauvis/0',11)
    assert(holder.unreachable['nauvis/0'] and not holder.unreachable['nauvis/a'] and not holder.unreachable['nauvis/11,0'],"Equal ticks keep another name")
  end
end
print("PASS a book holds the 32 newest sectors nobody could walk to")

-- A river across the whole way: the scout follows the shore on the side with
-- the higher pollution, always the same one, for four legs. Then it goes home
-- with the reason water.
for _,row in ipairs{{0,270},{.1,90},{-.1,270}} do
  local slope,heading=row[1],row[2]
  scene(function(p) return p.x>=110 end,function(p) return math.max(0,p.x+slope*p.y) end)
  local op,u=leave()
  local t=op.field_notes.trail
  reach(op,u,1)
  reach(op,u,2)
  equal(walk(op,u),'32@0',"the leg before the shore")
  for i=3,6 do
    reach(op,u,i)
    equal(walk(op,u),'32@'..heading,"detour leg "..(i-2).." with slope "..slope)
    equal(t.shores,i-2,"detour legs taken")
    assert(op.field_notes.stage=='out' and t.out==i+1 and t.flat==0 and t.heading==0,"A detour leg bent the trail")
  end
  reach(op,u,7)
  assert(op.field_notes.stage=='back' and t.ended=='water' and #t.legs==7,"Four detour legs did not end the trail at the water")
  local result=home(op,u,100)
  assert(result.outcome=='success' and result.reason:find('Trail of 7 legs ended (water)',1,true),"The reason: "..result.reason)
end
-- The side stays the one chosen where the detour began, though the other reads
-- higher from the next leg's start.
do
  scene(function(p) return p.x>=110 end,function(p) return math.max(0,p.x-math.abs(p.y+10)/40) end)
  local op,u=leave()
  for i=1,3 do reach(op,u,i) end
  equal(walk(op,u),'32@270',"the first detour leg")
  reach(op,u,4)
  equal(walk(op,u),'32@270',"the second detour leg")
end
-- A detour is judged by no gain: the flat leg before it is forgotten.
do
  scene(function(p) return p.x>=80 and p.y>-40 end,function() return 100 end)
  local op,u=leave()
  local taken={}
  for i=1,3 do
    reach(op,u,i)
    taken[i]=walk(op,u)
  end
  equal(table.concat(taken,' '),'32@0 32@270 32@330',"the legs past a shore without any gain")
  equal(op.field_notes.trail.flat,1,"flat legs after the detour")
end
print("PASS a trail follows the shore toward the higher pollution for four legs at most")

-- The first land of 60, 90 and 120 degrees from the mean heading is taken, on
-- the other side when the better one has none. With none at all the trail
-- ends there.
do
  local function shore(land,field)
    scene(nil,field)
    local op,u=leave()
    reach(op,u,1)
    reach(op,u,2)
    wet=function(p)
      if dist(p,point(99))<=20^2 or p.x<=80 and p.y^2<100 then return false end
      local a=math.floor(math.deg(math.atan2(p.y+.5,p.x+.5-99))/30+.5)*30
      return not land[a]
    end
    solid=wet
    reach(op,u,3)
    return op.field_notes.stage=='out' and walk(op,u) or op.field_notes.trail.ended,op,u
  end
  -- Nothing beyond the shore reads higher, so no leg is taken for its gain.
  local function crest(p) return p.x<=99.5 and math.max(0,p.x) or 50 end
  equal(shore({[60]=true,[90]=true,[120]=true},crest),'32@60',"land at 60, 90 and 120")
  equal(shore({[90]=true,[120]=true},crest),'32@90',"land at 90 and 120")
  equal(shore({[120]=true},crest),'32@120',"land at 120")
  equal(shore({[-120]=true},crest),'32@240',"land at -120")
  equal(shore({[150]=true,[-150]=true,[180]=true},crest),'water',"land only behind")
  equal(shore({[60]=true,[-120]=true},crest),'32@240',"land on both sides, more pollution at -120")
  -- Water on two of the three ways ahead is no shore: the trail turns as ever.
  equal(shore({[30]=true,[-120]=true},crest),'32@30',"land at 30")
end
print("PASS a detour takes the first land at 60, 90 or 120 degrees")

-- A lake in the way: the scout rounds it, follows the pollution again and
-- brings the plant on the far side home. Without the detour it went home at
-- the shore.
do
  local book=scene(function(p) return p.x>=105 and p.x<=150 and math.abs(p.y)<=50 end,function(p)
    return math.max(0,1000-math.sqrt((p.x-260)^2+(p.y-10)^2))
  end)
  local e=plant(260,10)
  local op,u=leave()
  local i=0
  while op.field_notes.stage=='out' do
    i=i+1
    reach(op,u,i)
  end
  local t=op.field_notes.trail
  assert(t.ended=='objective' and (t.shores or 0)>=1,"The trail ended at the lake: "..t.ended)
  home(op,u,200)
  equal(book.cards[1] and book.cards[1].id,e.unit_number,"the plant beyond the lake")
end
print("PASS a trail rounds a lake and goes on to the plant beyond it")

-- A detour keeps the trip's margin from every turret: the next turn, then the
-- other side. Land that only turrets close is a defended line, not a shore.
do
  local function guarded(guns)
    scene(function(p) return p.x>=110 end,function(p) return math.max(0,p.x+p.y/10) end)
    local op,u=leave()
    reach(op,u,1)
    reach(op,u,2)
    for _,g in ipairs(guns) do gun(g[1],g[2]) end
    reach(op,u,3)
    local t=op.field_notes.trail
    for _,turret in ipairs(t.turrets) do
      assert(dist(op.destination,turret.position)>=26^2-1e-6 or t.perimeter,"A detour leg ends inside the margin")
    end
    return op,u,t
  end
  local op,u=guarded{}
  equal(walk(op,u),'32@90',"the detour without a gun")
  op,u=guarded{{118,30}}
  equal(walk(op,u),'32@120',"the detour past a gun ahead")
  op,u=guarded{{99,35}}
  equal(walk(op,u),'32@270',"the detour with a gun on the better side")
  local _,_,t=guarded{{99,35},{99,-35}}
  assert(t.perimeter and t.ended~='water',"Guns on both sides are no water's end")
  -- A gun the scout only heard of: it goes to see.
  scene(function(p) return p.x>=110 end)
  local book=bases.book(s,n)
  for i,y in ipairs{46,-46} do
    book.defenses[i]={id=900+i,name='gun-turret',type='ammo-turret',position=point(90,y),reach=18,seen=0}
  end
  op,u=leave()
  for i=1,3 do reach(op,u,i) end
  t=op.field_notes.trail
  assert(op.field_notes.stage=='out' and not t.perimeter and t.shores==1,"A gun only heard of ended the detour")
  assert(dist(op.destination,u.position)>=16^2,"The scout did not go to see")
end
print("PASS a detour keeps its turret margin")

-- A detour leg cut short by a turret does not count; the same side goes on.
do
  scene(function(p) return p.x>=110 end,function(p) return math.max(0,p.x+p.y/10) end)
  local op,u=leave()
  for i=1,3 do reach(op,u,i) end
  local t=op.field_notes.trail
  equal(t.shores,1,"detour legs")
  u.position=point(99,22)
  gun(117,48)
  step(op,u,90,false)
  equal(t.shores,1,"detour legs after one was cut short and planned anew")
  equal(walk(op,u),'32@120',"the new detour leg")
  equal(t.out,4,"legs out")
end
-- Back on the trail, the next shore is judged anew. An ordinary leg cut short
-- leaves the count of detour legs alone.
do
  scene(function(p) return p.x>=110 and p.x<145 and p.y<20 or p.x>=170 end,function(p)
    return math.max(0,math.min(p.x,99)+(p.x<120 and p.y or -p.y)/100)
  end)
  local op,u=leave()
  local taken={}
  for i=1,5 do
    reach(op,u,i)
    taken[i]=walk(op,u)
  end
  equal(table.concat(taken,' '),'32@0 32@0 32@60 32@0 32@300',"the legs past two shores")
  equal(op.field_notes.trail.shores,2,"detour legs at two shores")
  op,u=leave()
  for i=1,4 do reach(op,u,i) end
  equal(op.field_notes.trail.walk.shores,nil,"an ordinary leg")
  u.position=point(120,28)
  gun(147,44)
  step(op,u,90,false)
  equal(walk(op,u)..' '..op.field_notes.trail.out,'32@330 5',"the leg planned anew")
  equal(op.field_notes.trail.shores,1,"detour legs after an ordinary leg was cut short")
end
print("PASS a cut detour leg does not count, and each shore is judged anew")

-- A leg the scout cannot walk is not offered again on the trip: from the same
-- spot it takes the next way, and the trail ends at the water once none is left.
-- A leg across land counts as well as a detour.
do
  -- The walk fails twice, is given up and the scout stands where it was.
  local function fail(op,u,tick)
    op.field_notes.stop=point(u.position.x,u.position.y)
    step(op,u,tick,true)
    op.field_notes.stop=nil
  end
  -- Islands at 60, 90 and -90 degrees; the far bank reads higher.
  scene(nil,function(p) return p.x<=99.5 and math.max(0,p.x) or 50 end)
  local op,u=leave()
  reach(op,u,1)
  reach(op,u,2)
  wet=function(p)
    if dist(p,point(99))<=20^2 or p.x<=80 and p.y^2<100 then return false end
    local a=math.floor(math.deg(math.atan2(p.y+.5,p.x+.5-99))/30+.5)*30
    return not ({[60]=true,[90]=true,[-90]=true})[a]
  end
  solid=wet
  reach(op,u,3)
  local taken={walk(op,u)}
  for i=1,2 do
    fail(op,u,3+i)
    taken[i+1]=walk(op,u)
  end
  equal(table.concat(taken,' '),'32@270 32@60 32@90',"the detours after each failed one")
  fail(op,u,6)
  equal(op.field_notes.trail.ended,'water',"the end once every detour failed")
  equal(#op.field_notes.trail.failed,3,"failed legs the trip remembers")
  -- Over land: the best reading first, then the next one, then a turn.
  scene(nil,function(p) return math.max(0,p.x+p.y/100) end)
  op,u=leave()
  reach(op,u,1)
  equal(walk(op,u),'32@0',"the leg over land")
  fail(op,u,2)
  equal(walk(op,u),'32@30',"the leg after it failed")
  fail(op,u,3)
  equal(walk(op,u),'32@330',"the leg after two failed")
  -- One walked to its end is none, and one that ends 8 tiles off is another.
  reach(op,u,4)
  equal(#op.field_notes.trail.failed,2,"failed legs after one that was walked")
  scene(nil,function() return 100 end)
  op,u=leave()
  local t=op.field_notes.trail
  for _,row in ipairs{{8,'32@330'},{8.1,'32@0'}} do
    t.failed={point(u.position.x+32+row[1])}
    t.flat=0
    local p=trail_legs.plan_leg(op.field_notes,u)
    op.destination=p
    equal(walk(op,u),row[2],"the leg with a failed end "..row[1].." tiles on")
    t.out,t.heading,t.mean=1,0,point(1)
  end
  -- Nor is a leg toward a filed gap.
  scene()
  bases.book(s,n).weak_points={{id='131,0',position=point(131),span=30,seen=0}}
  op,u=leave()
  assert(walk(op,u)=='32@0' and op.field_notes.trail.revisit,"The trail does not head for the gap")
  fail(op,u,1)
  assert(op.field_notes.trail.revisit and walk(op,u)=='32@330',"The leg to the gap was walked again")
  -- A leg only a heard-of turret blocks is not walked again either.
  scene(function(p) return p.x>=110 end)
  local book=bases.book(s,n)
  for i,y in ipairs{46,-46} do
    book.defenses[i]={id=900+i,name='gun-turret',type='ammo-turret',position=point(90,y),reach=18,seen=0}
  end
  op,u=leave()
  for i=1,3 do reach(op,u,i) end
  local first=op.destination
  fail(op,u,4)
  assert(op.field_notes.stage~='out' or dist(op.destination,first)>8^2,"The scout went to see again where it could not walk")
end
print("PASS a leg the scout cannot walk is not offered again on the trip")

-- Shallow water is ground, and what is solid without water is no shore.
do
  scene(function(p) return p.x>=110 end,function(p) return math.max(0,math.min(p.x,99)) end)
  solid=function() return false end
  local op,u=leave()
  for i=1,3 do reach(op,u,i) end
  assert(walk(op,u)=='32@0' and not op.field_notes.trail.shores,"Shallow water was taken for a shore")
  scene(function(p) return p.x>=110 end)
  wet=function() return false end
  op,u=leave()
  for i=1,3 do reach(op,u,i) end
  assert(walk(op,u)=='32@270' and not op.field_notes.trail.shores,"A cliff was taken for a shore")
  surface.is_chunk_generated=function(c) return c.x<3 end
  scene(function(p) return p.x>=96 end)
  op,u=leave()
  for i=1,3 do reach(op,u,i) end
  assert(not op.field_notes.trail.shores,"Ground never generated was taken for a shore")
  surface.is_chunk_generated=function() return true end
end
print("PASS shallow water, cliffs and ungenerated ground are no shore")

-- A tree in water that units wade through is stepped beside like one on land: there is no shore to follow.
do
  local footing=require('field.footing')
  local tree=point(10,.5)
  scene(function(p) return p.x>=20 end)
  local get_tile=surface.get_tile
  surface.get_tile=function(x,y)
    return x>=20 and get_tile(x,y) or {name='water-shallow',collides_with=function(layer) return layer=='water_tile' end}
  end
  solid=function(p) return p.x>=20 or near(p,tree) end
  local u={name='fed-scout-biter-1',surface=surface,position=point(3),prototype={vision_distance=40}}
  observer=u
  local beside=footing.at(u,tree)
  assert(not footing.water(u,tree) and beside and dist(beside,tree)==1,'a tree in shallow water is a shore')
  assert(footing.water(u,point(25)) and not footing.at(u,point(25)),'deep water is no shore')
  observer=nil
  surface.get_tile=get_tile
end
print("PASS a tree in shallow water is no shore")
