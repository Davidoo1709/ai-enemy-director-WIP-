-- The legs of a trail: where the scout goes next as it follows the pollution. A leg gains on the
-- reading, turns aside for a turret, follows a shore, or leads to a place the trail was sent
-- to: a filed gap, or the end of a line. The state is the trip (field.trail).
local plane=require('field.plane')
local exposure=require('field.walk_exposure')
local footing=require('field.footing')
local trip_caution=require('field.trip_caution')
local power_line=require('field.power_line')
local trail_legs={}

local point,dist2,dot,gap,bearing,toward=plane.point,plane.dist2,plane.dot,plane.gap,plane.bearing,plane.toward
local slack=plane.slack
-- A trail has at most twelve legs of 32 tiles that follow the pollution. A step along a line
-- is 16 tiles long, and no walk that backs out of a margin or goes to see is shorter.
trail_legs.leg,trail_legs.max_legs,trail_legs.step=32,12,16
-- The turns a walk that is blocked tries, the straight one first.
trail_legs.turns={0,-30,30,-60,60,-90,90}
-- The scout has looked at a place once it stands within 14 tiles of it,
-- as close as a completed group walk brings it: from there it sees every gun
-- turret that could cover a gap.
trail_legs.look_range=14
local leg,max_legs,step,turns,look_range=trail_legs.leg,trail_legs.max_legs,trail_legs.step,trail_legs.turns,trail_legs.look_range
local probes={-60,-30,0,30,60}
-- Along a shore a leg turns by 60, 90 or 120 degrees from the mean outbound
-- heading, for at most four legs of the trip. The ends 30 degrees beside a leg
-- of 32 tiles lie 16 tiles beside its end.
local shore_turns,max_shores,shore_width={60,90,120},4,16
-- Legs that end within 8 tiles of each other lead to the same place.
local same_end=8

-- The probe point one leg out, or the footing beside it, and its pollution.
-- A leg is 32 tiles unless the caller gives a shorter one: a prober reads
-- pollution only inside its own sight.
function trail_legs.probe(unit,heading,length)
  local p=footing.at(unit,toward(unit.position,heading,length))
  if p then return p,unit.surface.get_pollution(p) end
end

-- The scout could not walk a leg to there on this trip: across water its end is
-- an island, and from the same spot it would be chosen again.
local function failed(t,p)
  for _,q in ipairs(t.failed or {}) do
    if dist2(p,q)<=same_end^2 then return true end
  end
  return false
end

-- The mean outbound heading: the direction of the sum of the legs' headings.
local function course(t) return math.deg(math.atan2(t.mean.y,t.mean.x))%360 end

function trail_legs.steer(t,heading)
  local r=math.rad(heading)
  t.heading=heading
  t.mean.x,t.mean.y=t.mean.x+math.cos(r),t.mean.y+math.sin(r)
end

-- A planned leg: it counts for the trip and turns its course. flat is the number of
-- legs without a gain in a row, with this one.
local function depart(t,p,heading,flat)
  trail_legs.steer(t,heading)
  t.walk={kind='leg',flat=t.flat}
  t.flat,t.out,t.side=flat,t.out+1,nil
  return p
end

-- A roaming scout has come as far from where it left as its trip leads, to half a leg: a walk
-- of a group ends up to 14 tiles short of its point, so its legs tell nothing.
local function roamed(roam,position,share) return dist2(position,roam.from)>=(roam.tiles*share-leg/2)^2 end

-- Half of the trip's legs, or of the way of a roaming scout, lie behind the scout at the
-- position; a leg it is still on does not count.
function trail_legs.halfway(t,arrived,position)
  if t.roam then return roamed(t.roam,position,.5) end
  local underway=t.walk and t.walk.kind=='leg' and not arrived
  return t.out-(underway and 1 or 0)>=max_legs/2
end

-- The first walk of the length, straight along the heading or turned by 30,
-- 60 or 90 degrees, that is allowed, has ground and stays clear: its end and
-- its heading. Of two sides open to the same turn it takes the one whose end
-- reads the higher pollution (tie: the left one). side (-1 left, 1 right) is the one it
-- stays on as long as a turn to it is open. With retreat a walk that
-- starts inside a margin may lead out.
function trail_legs.turned(t,unit,heading,length,allowed,retreat,side)
  local function walk(turn)
    local h=(heading+turn)%360
    local p=footing.at(unit,toward(unit.position,h,length),function(p)
      return allowed(h,p) and trip_caution.clear(t,unit.position,p,retreat)
    end)
    if p then return p,h end
  end
  local p,h=walk(0)
  if p then return p,h end
  for turn=30,side and 90 or 0,30 do
    p,h=walk(side*turn)
    if p then return p,h end
  end
  local pollution=unit.surface.get_pollution
  for turn=30,90,30 do
    local left,left_heading=walk(-turn)
    local right,right_heading=walk(turn)
    if right and not (left and pollution(left)+slack>=pollution(right)) then return right,right_heading end
    if left then return left,left_heading end
  end
end

-- A leg toward the gap: each one ends nearer to it.
function trail_legs.toward_gap(t,unit,w,length,allowed,retreat)
  local d2=dist2(unit.position,w.position)
  return trail_legs.turned(t,unit,bearing(unit.position,w.position),math.min(length,math.sqrt(d2)),function(h,p)
    return allowed(h,p) and dist2(p,w.position)<d2
  end,retreat)
end

-- A scout inside a seen turret's reach + 8 tiles backs out: along the
-- first of the turns from straight away from the turrets that cover it, to
-- the first tile outside every margin it can stand on, by a walk that never
-- comes closer to any seen turret than where it stands. The walk runs a
-- perimeter step at least (R96): the engine finishes a group's walk up to 7
-- tiles short of its point (2.1.25 and 2.0.77: a back-out walk of 6 tiles
-- completed at once and left the scout where it stood), and a walk counts as
-- arrived up to 14 tiles short. Nil when no turn leads out within a leg.
function trail_legs.back_out(t,unit)
  local here=unit.position
  local away={x=0,y=0}
  for _,turret in ipairs(t.turrets) do
    local d={x=here.x-turret.position.x,y=here.y-turret.position.y}
    local r=math.sqrt(dot(d,d))
    local over=trip_caution.kept(t,turret)-r
    if over>0 and r>0 then away.x,away.y=away.x+d.x/r*over,away.y+d.y/r*over end
  end
  if away.x==0 and away.y==0 then return end
  local heading=math.deg(math.atan2(away.y,away.x))
  for _,turn in ipairs(turns) do
    for length=1,leg do
      if not trip_caution.inside(t,toward(here,heading+turn,length)) then
        local p=toward(here,heading+turn,math.max(length,step))
        if not trip_caution.inside(t,p) and footing.ground(unit,p) and trip_caution.clear(t,here,p,true) then return p end
        break
      end
    end
  end
end

-- A leg that only turrets the scout has not seen itself block is walked as
-- far as it stays clear, a perimeter step at least: from its end the scout
-- sees whether they still stand.
local function hearsay_leg(t,unit,heading,length)
  local here,seen=unit.position,{}
  for _,turret in ipairs(t.turrets) do
    if not turret.seeded then seen[#seen+1]=turret end
  end
  local to=toward(here,heading,length)
  if not trip_caution.clear({turrets=seen,margin=t.margin},here,to) then return end
  local p=trip_caution.stand_off(t,here,to)
  if dist2(here,p)>=step^2 and footing.ground(unit,p) and not failed(t,p) then return p end
end

-- The leg along the heading and the ones 30 degrees beside it end in water.
local function at_shore(unit,heading,length)
  for turn=-30,30,30 do
    if not footing.water(unit,toward(unit.position,heading+turn,length)) then return false end
  end
  return true
end

-- A detour leg (spec 5.7.4): the first of 60, 90 and 120 degrees from the mean
-- heading that has ground and stays clear, on the side whose ground reads the
-- higher pollution (tie: the left one), then on the other. The side is chosen
-- where the detour begins: the scout would turn back and forth otherwise. A
-- leg only heard-of turrets block goes to see, as any other. Without a leg the
-- way is blocked when there was ground, else it ends at the water.
local function shore_leg(t,unit,length)
  if (t.shores or 0)>=max_shores then return nil,'water' end
  local legs,best,reading={[-1]={},[1]={}}
  for _,side in ipairs{-1,1} do
    for _,turn in ipairs(shore_turns) do
      local heading=(course(t)+side*turn)%360
      local p,value=trail_legs.probe(unit,heading,length)
      if p and not failed(t,p) then
        table.insert(legs[side],{position=p,heading=heading})
        if not best or value>reading then best,reading=side,value end
      end
    end
  end
  if not best then return nil,'water' end
  local first=t.side or best
  for _,way in ipairs{function(row) return trip_caution.clear(t,unit.position,row.position) and row.position end,
      function(row) return hearsay_leg(t,unit,row.heading,length) end} do
    for _,side in ipairs{first,-first} do
      for _,row in ipairs(legs[side]) do
        local p=way(row)
        if p then return p,side end
      end
    end
  end
  return nil,'blocked'
end

-- The straight way from one point to the other meets the water that ended the
-- trail.
function trail_legs.meets_water(t,from,to)
  return exposure.dist2(t.water.position,from,to)<=shore_width^2
end

-- A leg to a place the trail is led to: where an earlier walk along a line stopped, or
-- behind the end of one. Each ends nearer to it. The leg leaves the course as it is and
-- does not count toward the twelve that follow the pollution; the trip's budget bounds it.
function trail_legs.led_leg(t,unit,place,length)
  local p=trail_legs.toward_gap(t,unit,place,length,function(_,p) return not failed(t,p) end)
  if not p then return end
  t.walk={kind='leg',flat=t.flat,led=t.led or 0}
  t.flat,t.out,t.led,t.side=0,t.out+1,(t.led or 0)+1,nil
  return p
end

-- The place of a tour that goes round a centre, moved out from it until it lies outside what the trip keeps from every
-- turret it knows, and some room more; nil when that leads too far off.
local tour_room,tour_bends=4,128
local function outside(t,place)
  local centre=t.tour.centre
  if not centre then return place end
  local from=math.sqrt(dist2(centre,place))
  if from==0 then return end
  local out={x=(place.x-centre.x)/from,y=(place.y-centre.y)/from}
  local far,moved=from,true
  while moved do
    moved=false
    for _,turret in ipairs(t.turrets) do
      local d={x=turret.position.x-centre.x,y=turret.position.y-centre.y}
      local along,across=dot(d,out),d.x*out.y-d.y*out.x
      local kept=trip_caution.kept(t,turret)+tour_room
      local half=math.sqrt(math.max(0,kept*kept-across*across))
      if far>along-half and far<along+half-slack then far,moved=along+half,true end
    end
  end
  if far<=from+tour_bends then return {x=centre.x+out.x*far,y=centre.y+out.y*far} end
end

-- The next leg of a tour (t.tour): a trip with places to see one after the other, whatever the air reads. Each is
-- seen once the scout stands near it. One no leg leads nearer to is left out, so a line in the way ends no tour and
-- starts no walk along it. A tour along a power line goes on from pole to pole. Nil at the end of the tour.
local function tour_leg(notes,unit,length)
  local t=notes.trail
  local tour,places=t.tour,t.tour.places
  while places[1] do
    local place=outside(t,places[1])
    local p=place and dist2(unit.position,place)>look_range^2 and trail_legs.led_leg(t,unit,{position=place},length)
    if p then return p end
    tour.at=table.remove(places,1)
    if tour.line and not places[1] then places[1]=power_line.onward(tour,notes.cards) end
  end
end

-- The trail goes round the end of a line (side_over). Its course is now the one that leads
-- on from behind it: inward and back along the line.
function trail_legs.go_round(t,stop)
  local r=math.rad(stop.round.heading)
  t.round,t.gone,t.aside=stop.round,stop,nil
  t.heading,t.mean=stop.round.heading,{x=math.cos(r),y=math.sin(r)}
end

-- The next leg from the scout's position. The highest probe within 90 degrees
-- of the mean outbound heading sets the heading when it gains on the reading
-- here (ties: the smaller turn, then the left one); two legs without a gain
-- end the trip. A leg that comes too close to a seen turret turns by 30, 60
-- or 90 degrees; when none is acceptable the trip has met a defended line, and
-- one it only heard of it first goes to see.
-- Only a planned leg counts as a leg and as one without a gain. length, 32
-- tiles by default, is the probe distance and the leg length. A trail on its
-- way to a filed gap walks there first; with no leg that leads nearer it
-- follows the pollution from where it stands; a trail on its way round the end
-- of a line, or to the place where the walk along one stopped, does the same.
-- With probing, which the caller gives when it can follow a line, a leg that turrets turn
-- aside by 60 degrees or more is a detour: it leaves the course as it is, and from its end
-- the trail goes on past a turret that stood alone. One of a long reach takes more than one such leg, all
-- to the same side: the air would lead the scout to and fro before it. Does another turret close the way there,
-- or is no turn open at all, it is a line: the trail is blocked, whatever the air reads, and the
-- probe looks for gaps and for the end. Without a gain, where the leg would end in water,
-- the trail follows the shore: a detour leg is judged by
-- no gain and leaves the heading as it is, so the trail goes on as before once
-- land leads on. A leg the scout could not walk is not offered again on the
-- trip. A tour has its own legs (tour_leg). A scout that roams (t.roam, from where and how far) goes on without a gain, until
-- the first one makes its trip a trail like any other, whose legs count from there; the
-- trip's budget bounds both. At its end the third result is the water ahead.
function trail_legs.plan_leg(notes,unit,length,probing)
  length=length or leg
  local t=notes.trail
  if t.tour then
    local p=tour_leg(notes,unit,length)
    if p then return p end
    return nil,'toured'
  end
  local side
  if t.aside then
    t.heading,t.mean=t.aside.heading,t.aside.mean
    side=(t.aside.way-t.aside.heading)%360<180 and 1 or -1
  end
  local mean=course(t)
  local function ahead(heading,p) return gap(heading,mean)<=90 and not failed(t,p) end
  if t.round then
    local p=dist2(unit.position,t.round.position)>look_range^2 and trail_legs.led_leg(t,unit,t.round,length)
    if p then return p end
    t.round=nil
  end
  if t.resume then
    if #t.turrets>0 and dist2(unit.position,t.resume.position)<=look_range^2 then
      if not t.resume.round then return nil,'blocked' end
      trail_legs.go_round(t,t.resume)
      t.resume=nil
      return trail_legs.plan_leg(notes,unit,length,probing)
    end
    local p=trail_legs.led_leg(t,unit,t.resume,length)
    if p then return p end
    t.resume=nil
  end
  if t.roam and roamed(t.roam,unit.position,1) or not t.roam and t.out-(t.led or 0)>=max_legs then return nil,'budget' end
  if t.revisit then
    local p,heading=trail_legs.toward_gap(t,unit,t.revisit,length,ahead)
    if p then return depart(t,p,heading,0) end
    t.revisit=nil
  end
  local here=unit.surface.get_pollution(unit.position)
  local best
  for _,angle in ipairs(probes) do
    local heading=(t.heading+angle)%360
    if gap(heading,mean)<=90 then
      local p,reading=trail_legs.probe(unit,heading,length)
      if p and not failed(t,p) and (not best or reading>best.reading or reading==best.reading and math.abs(angle)<math.abs(best.angle)) then
        best={heading=heading,angle=angle,reading=reading}
      end
    end
  end
  local heading,flat=t.heading,0
  local gain=here+math.max(0.5,0.01*here)
  if best and best.reading>=gain then
    heading=best.heading
    if t.roam then t.roam,t.led=nil,t.out end
  elseif at_shore(unit,t.heading,length) then
    local p,way=shore_leg(t,unit,length)
    if not p then return nil,way,way=='water' and toward(unit.position,t.heading,length) or nil end
    t.walk={kind='leg',flat=t.flat,shores=t.shores or 0}
    t.flat,t.out,t.side,t.shores=0,t.out+1,way,(t.shores or 0)+1
    return p
  else
    flat=t.flat+1
  end
  local p,h=trail_legs.turned(t,unit,heading,length,ahead,nil,side)
  local straight=toward(unit.position,heading,length)
  local closed=probing and not t.leaving and not (p and gap(h,heading)<=45) and not trip_caution.keeps_off(t,unit.position,straight)
  if flat>=2 and not (closed or t.roam) then return nil,'no_gain' end
  local aside
  if closed then
    local past,line=trip_caution.closing(t,unit.position,straight)
    if t.aside and line then p,aside=nil,t.aside
    elseif p then aside={heading=heading,mean=point(t.mean),way=h,past=point(past)} end
  end
  if not p then p,h=hearsay_leg(t,unit,heading,length),heading end
  if not p then return nil,'blocked' end
  t.aside=aside
  return depart(t,p,h,flat)
end

return trail_legs
