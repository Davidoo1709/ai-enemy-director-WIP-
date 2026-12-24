-- A flamethrower turret fires into an arc, not all around (update 0.35): the units witness which way
-- it faces, and what a wave asks of its reach counts the arc alone.
package.path='mod/?.lua;'..package.path
local f=dofile('qa/lua/front_fixture.lua')()
storage={}
local weapons=require('compat.weapons')
local cover=require('field.turret_cover')
local exposure=require('field.walk_exposure')
local route=require('field.route')
local intel=require('field.intelligence')
local order=require('campaign.target_order')

local function near(a,b,what) assert(math.abs(a-b)<1e-6,what..': '..tostring(a)..' for '..tostring(b)) end
local function at(x,y) return {x=x,y=y} end
-- The flamethrower turret of the base game: 120 degrees, 30 tiles.
local FLAME={range=30,min_range=0,turn_range=1/3,class='flame'}
local function flame(x,y,direction,reach)
  return {id=1,name='flamethrower-turret',type='fluid-turret',position=at(x,y),reach=reach or 30,seen=0,
    arc=weapons.edges(FLAME,direction)}
end
local function plain(t) return {id=t.id,name=t.name,type=t.type,position=t.position,reach=t.reach,seen=0} end

-- The two edges give the arc that the fire is known to have, whatever way the turret faces.
for direction=0,15 do
  local t=flame(3,-2,direction)
  for x=-40,40,3 do
    for y=-40,40,3 do
      local p=at(x+.3,y+.1)
      assert(cover.fires_at(t,p)==weapons.arc(FLAME,t.position,direction,p),
        'facing '..direction..' it fires at '..x..','..y..': '..tostring(cover.fires_at(t,p)))
    end
  end
end
for _,turn in ipairs{1,0.6} do
  assert(weapons.edges({turn_range=turn},4)==nil,'a turret that turns '..turn..' has an arc of two edges')
end
print('PASS a turret fires into the arc it faces')

-- A place and a walk before it, beside it and behind it. It stands at 0,0 and faces north.
do
  local t=flame(0,0,0)
  local whole=plain(t)
  for _,case in ipairs{{0,-20,true},{0,20,false},{25,0,false},{20,-20,true},{20,-5,false},{0,-31,false}} do
    local p=at(case[1],case[2])
    assert(cover.in_reach({t},p)==case[3],'in reach at '..p.x..','..p.y)
    assert(cover.in_reach({whole},p)==(p.x^2+p.y^2<900),'an old sighting covers the whole circle')
    -- A scout keeps away from the whole circle, and so does a weak point.
    assert(cover.covers({t},p,0)==cover.covers({whole},p,0) and cover.covered({t},p)==cover.covered({whole},p))
  end
  near(cover.off(t,at(0,-40)),10,'before it')
  near(cover.off(t,at(0,-20)),-10,'in its fire')
  near(cover.off(t,at(0,12)),12*math.cos(math.rad(30)),'behind it')
  near(cover.off(whole,at(0,12)),-18,'an old sighting')
  assert(cover.aims(t,at(20,0),10.1) and not cover.aims(t,at(20,0),9.9),'the margin beside the arc')

  local walks={{'across before it',{at(-50,-20),at(50,-20)}},{'past behind it',{at(-50,10),at(50,10)}},
    {'close behind it',{at(-50,5),at(50,5)}},
    {'over it from behind',{at(0,40),at(0,-40)}},{'along the edge',{at(-50,-1),at(50,-1)}},
    {'by a corner',{at(-40,30),at(-35,-30),at(40,-12)}},{'no length',{at(0,-10),at(0,-10)}}}
  for _,walk in ipairs(walks) do
    local name,path=walk[1],walk[2]
    -- The same walk in steps of a hundredth of a tile.
    local length,first,walked,enters=0,nil,0,false
    local close={[0]=false,[8]=false}
    for i=1,#path-1 do
      local a,b=path[i],path[i+1]
      local d=math.sqrt((a.x-b.x)^2+(a.y-b.y)^2)
      local n=math.max(1,math.floor(d*100+.5))
      for k=0,n-1 do
        local p=at(a.x+(b.x-a.x)*(k+.5)/n,a.y+(b.y-a.y)*(k+.5)/n)
        local fires=weapons.arc(FLAME,t.position,0,p)
        if fires then length,first,enters=length+d/n,first or walked+d*k/n,true end
        for margin in pairs(close) do
          if p.x^2+p.y^2<(30+margin)^2 and cover.aims(t,p,margin) then close[margin]=true end
        end
      end
      walked=walked+d
    end
    assert(math.abs(exposure.length({t},path)-length)<.05 and math.abs(exposure.within(t,path)-length)<.05,
      name..': '..exposure.length({t},path)..' tiles under fire, not '..length)
    local entry=exposure.entry(t,path)
    if length>0 then assert(entry and math.abs(entry-first)<.05,name..': it enters the fire after '..tostring(entry)..', not '..first) end
    if name~='no length' then
      assert((entry~=nil)==enters and (exposure.rest({t},path)~=nil)==enters,name..': the entry')
    end
    assert(cover.exposure({t},path)==(enters and 1 or 0),name..': the turrets that fire on it')
    for margin,comes in pairs(close) do
      assert(#cover.near_walk({t},path,margin)==(comes and 1 or 0),name..': within '..margin..' tiles of its fire')
    end
  end
  assert(#cover.near_walk({t,whole,t},walks[2][2],0)==1,'beside a flamethrower the others count')
  -- One that fires over half of the circle, and a walk along its edge.
  local half=flame(0,0,0)
  half.arc=weapons.edges({turn_range=0.5},0)
  assert(cover.exposure({half},{at(-50,10),at(50,10)})==0 and cover.exposure({half},{at(-50,-10),at(50,-10)})==1,'the half circle')
  assert(cover.near_walk({t,t},walks[1][2],0,1)==nil and #cover.near_walk({t,t},walks[1][2],0,2)==2,'the limit')
end
print('PASS only what lies in the arc is under fire')

-- Too near to it a turret cannot fire (0.40). The rocket turret of Krastorio 2 (2.1.5) reaches 80 tiles and
-- none within 35, in an arc of a seventh; the same without the arc stands beside it.
do
  local ROCKET={range=80,min_range=35,turn_range=1/7,class='ammo-emplacement'}
  local arc={id=1,name='kr-rocket-turret',position=at(0,0),reach=80,dead=35,arc=weapons.edges(ROCKET,0),seen=0}
  local round=plain(arc)
  round.dead=35
  for _,case in ipairs{{at(0,-36),true},{at(0,-34),false},{at(0,-81),false},{at(0,0),false}} do
    for _,t in ipairs{arc,round} do
      assert(cover.fires_at(t,case[1])==case[2] and cover.in_reach({t},case[1])==case[2],'fire at '..case[1].y)
    end
    -- A scout keeps out of it all: its way in leads through the fire.
    assert(cover.covers({round},case[1],0)==(case[1].y>-80))
  end
  local walks={{at(-100,-20),at(100,-20)},{at(0,-100),at(0,100)},{at(0,-100),at(0,-20)},{at(0,-20),at(0,-100)},{at(-10,-20),at(10,-20)},
    {at(-100,-50),at(100,-50)},{at(-90,-60),at(-20,-30),at(5,-45),at(0,0)},{at(0,-50),at(0,-60)}}
  for i,path in ipairs(walks) do
    for _,t in ipairs{arc,round} do
      local length,first,walked=0,nil,0
      for k=1,#path-1 do
        local a,b=path[k],path[k+1]
        local d=math.sqrt((a.x-b.x)^2+(a.y-b.y)^2)
        local n=math.floor(d*100+.5)
        for j=0,n-1 do
          if cover.fires_at(t,at(a.x+(b.x-a.x)*(j+.5)/n,a.y+(b.y-a.y)*(j+.5)/n)) then length,first=length+d/n,first or walked+d*j/n end
        end
        walked=walked+d
      end
      assert(math.abs(exposure.within(t,path)-length)<.05 and math.abs(exposure.length({t},path)-length)<.05,
        'walk '..i..': '..exposure.within(t,path)..' tiles under fire, not '..length)
      local entry=exposure.entry(t,path)
      assert(first==nil and entry==nil or math.abs(entry-first)<.05,'walk '..i..' enters the fire after '..tostring(entry))
    end
  end
  -- Another turret fires where the first cannot.
  local gun={id=2,name='gun-turret',position=at(0,0),reach=18,seen=0}
  near(exposure.length({round,gun},{at(0,-100),at(0,0)}),45+18,'the walk in under both')
end
print('PASS too near to a turret nothing is under its fire')

-- A way round: behind a row of flamethrowers a wave is safe, before it not, and beside its end it
-- needs no more room than from any fire.
do
  f.map.get_tile=function() return {name='grass-1',collides_with=function() return false end} end
  local row,old={},{}
  for i=1,5 do
    row[i]=flame(200,-96+32*i,4)
    old[i]=plain(row[i])
  end
  -- They face east, the wave passes in their back.
  local from,goal=at(180,-250),at(180,250)
  local function fired(way,list) return cover.exposure(list,way) end
  local found=route.find(from,goal,row,5)
  local round=route.find(from,goal,old,5)
  for _,p in ipairs(found.way) do assert(p.x>160,'it goes round behind the turrets by '..p.x) end
  local least=math.huge
  for _,p in ipairs(round.way) do least=math.min(least,p.x) end
  assert(least<150,'the whole circles are no obstacle: '..least)
  -- Before them it is under fire as ever.
  from,goal=at(215,-250),at(215,250)
  found=route.find(from,goal,row,5)
  assert(fired(found.way,row)==0 and found.length>505,'the way leads through the fire')
  -- Both ends lie before a turret. Where the land leaves only a strip in its back and one farther west, the way
  -- takes the first: far enough back the ground costs nothing, and beside the arc as little as beside any fire.
  local function west(turret,left,right)
    f.map.get_tile=function(x,y)
      local land=math.abs(y)>150 or x>=180 and x<=188 or x>=left and x<=right
      return {name=land and 'grass-1' or 'water',collides_with=function(layer) return not land and layer=='player' end}
    end
    local least=math.huge
    for _,p in ipairs(route.find(at(230,-200),at(230,200),{turret},0).way) do least=math.min(least,p.x) end
    return least
  end
  assert(west(flame(208,0,4),100,125)>160,'the way keeps from the back of a turret')
  assert(west(plain(flame(208,0,4)),100,125)<130,'the strip lies in no circle')
  assert(west(flame(192,0,4),60,75)>160,'ground beside the arc costs as much as ground under fire')
  f.map.get_tile=function() return {name='grass-1',collides_with=function() return false end} end
  -- The corners are cut in the back of a turret as well.
  local straight=route.find(at(170,-250),at(170,250),{flame(208,0,4),flame(208,40,4)},0)
  assert(#straight.way==2,'the straight way behind the turrets has '..#straight.way..' points')
  -- The kept ways are those of the same arcs.
  local goals={at(120,0)}
  local first=route.field(at(0,0),goals,row,0)
  assert(route.field(at(0,0),goals,row,0)==first,'the same turrets are looked for twice')
  assert(route.field(at(0,0),goals,old,0)~=first,'the ways past the arcs serve for the circles')
  local turned={}
  for i,t in ipairs(row) do turned[i]=flame(t.position.x,t.position.y,12) end
  assert(route.field(at(0,0),goals,turned,0)~=first,'the ways serve for turrets that face the other way')
end
print('PASS a way round keeps from the fire, not from the back of a turret')

-- The plan of a wave: what it must kill, and how far its strike may reach.
do
  local corridor={path={at(0,-90),at(0,-60),at(0,20)}}
  local toward,away=flame(5,20,0),flame(-20,-30,12)
  local set=order.suppression_set({toward,away},corridor)
  assert(#set==1 and set[1]==toward,'a turret that faces away is in the set: '..#set)
  assert(#order.suppression_set({toward,plain(away)},corridor)==2,'an old sighting is out of the set')
  local function strike(y,t) return order.through_radius(at(0,y),{t}) end
  assert(strike(10,flame(0,0,0))==8 and strike(20,flame(0,0,0))==16,'behind a flamethrower the strike is '..strike(10,flame(0,0,0)))
  assert(strike(10,plain(flame(0,0,0)))==1,'an old sighting lets a strike into its circle')
end
print('PASS a wave plans for the fire that can reach it')

-- The units see which way it faces. A gun turret has no arc.
do
  local function build(name,kind,x,attack,direction)
    local e=f.entity(kind,name,x,0,f.player)
    e.direction,e.prototype.attack_parameters=direction,attack
    return e
  end
  local fire=build('flamethrower-turret','fluid-turret',10,{range=30,min_range=6,turn_range=1/3},12)
  local gun=build('gun-turret','ammo-turret',12,{range=18,turn_range=1},12)
  local unit=f.entity('unit','small-biter',0,0,f.enemy)
  local seen={}
  for _,d in ipairs((intel.wave_scan({cards={},defenses={}},unit,5,at(0,0)))) do seen[d.id]=d end
  local sighting=seen[fire.unit_number]
  assert(sighting and sighting.arc and #sighting.arc==2,'nobody saw which way it faces')
  assert(cover.fires_at(sighting,at(-10,0)) and not cover.fires_at(sighting,at(30,0)),'it was seen to face the other way')
  assert(seen[gun.unit_number] and seen[gun.unit_number].arc==nil,'a gun turret has an arc')
  -- The few tiles at the foot of a flamethrower are not worth knowing; the 15 of the rocket turret of
  -- Space Age are.
  local rocket=build('rocket-turret','ammo-turret',14,{range=36,min_range=15,turn_range=1},0)
  for _,d in ipairs((intel.wave_scan({cards={},defenses={}},unit,6,at(0,0)))) do seen[d.id]=d end
  assert(seen[rocket.unit_number].dead==15 and not seen[fire.unit_number].dead and not seen[gun.unit_number].dead,'the dead zones seen')
end
print('PASS a sighting holds the arc')
