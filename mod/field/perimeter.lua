-- The perimeter probe: a trail scout that met a defended line walks along it, just outside its
-- cover, files the gaps it sees, looks through one, and goes round the end of the line where
-- it ends. The state is trip.perimeter (field.trail), called probe here:
--
-- * side, dir: the side of the line the scout walks on (1 or -1) and the direction along it.
-- * steps, last_step: the steps of this side, and the one it ends at past a filed gap.
-- * anchor: the seen turret the scout was least clear of at the last step.
-- * at: the station it planned last; views: where it looked for turrets from on this side, and how far
--   (radius; one of an older save as far as the scout sees everything).
-- * path, start_dir, start_side, mark: the stations of the first side, its direction and side,
--   and the number of trail points before it.
-- * switched, back: it is on, or on its way to, the second side, and the station of the first
--   it walks back to.
-- * resumed: the place an earlier trip stopped at, for one that went on from there.
-- * started, obstructed, looked, seen_out: it has left its first station, something stands on
--   the next one, it has looked through a gap, and the sides it saw the line out on.
local plane=require('field.plane')
local footing=require('field.footing')
local turret_cover=require('field.turret_cover')
local line_notes=require('field.line_notes')
local trip_caution=require('field.trip_caution')
local trail_legs=require('field.trail_legs')
local units=require('campaign.brood_units')
local perimeter={}

local point,dist2,dot,toward,slack=plane.point,plane.dist2,plane.dot,plane.toward,plane.slack
local margin,weak_margin,cluster=turret_cover.margin,turret_cover.weak_margin,turret_cover.cluster
local span_min,weak_guard,stray=line_notes.span_min,line_notes.weak_guard,line_notes.stray
local leg,step=trail_legs.leg,trail_legs.step
-- A side of a line is walked for at most as many steps of 16 tiles as a trail has
-- tiles out, 24; the trip's budget ends most sides before that.
-- Past a gap the scout filed and has yet to look through a side goes on for two
-- steps, from where the way to the gap may be clear, and then back to it.
local steps_per_side,steps_past_gap=trail_legs.max_legs*leg/step,2
-- A scout off its station by more than 8 tiles first settles at reach + 8 from
-- the line; a station moves out by at most 16 tiles where the line bends away.
local aligned,bends=8,16
-- The way round the end of a line runs 4 tiles outside the margin: a walk that ends right
-- on the margin would cut it.
local round_room=4

-- A trail point inside a seen turret's reach + the trip's margin is no way home.
local function prune(t)
  while #t.legs>0 and trip_caution.inside(t,t.legs[#t.legs]) do t.legs[#t.legs]=nil end
  local probe=t.perimeter
  if probe and probe.mark>#t.legs then probe.mark=#t.legs end
end

-- The seen turret a point is least clear of (ties: the lower unit number), among those on
-- the side the line lies on when there are any: one the trail walked past stands behind the
-- scout and is no part of the line.
local function nearest(t,p,ahead)
  local best,room,faced
  for _,turret in ipairs(t.turrets) do
    local r=math.sqrt(dist2(p,turret.position))-turret_cover.reach_toward(turret,p,margin)
    local there=dot({x=turret.position.x-p.x,y=turret.position.y-p.y},ahead)>0
    if not best or there and not faced or there==faced and (r<room or r==room and turret.id<best.id) then
      best,room,faced=turret,r,there
    end
  end
  return best
end

-- The line at a seen turret runs to its nearest seen neighbor ahead: within
-- 60 degrees of the stepping direction and outside the anchor's own cluster
-- of 6 tiles, where paired turrets and second rows stand (ties: the lower
-- unit number). Without such a neighbor the line keeps the stepping direction.
local function course_at(t,anchor,dir)
  local best,apart
  for _,turret in ipairs(t.turrets) do
    local d={x=turret.position.x-anchor.position.x,y=turret.position.y-anchor.position.y}
    local d2=dot(d,d)
    if d2>=cluster^2 and dot(d,dir)>=0.5*math.sqrt(d2) and (not best or d2<apart or d2==apart and turret.id<best.id) then
      best,apart=turret,d2
    end
  end
  if not best then return dir end
  local length=math.sqrt(apart)
  return {x=(best.position.x-anchor.position.x)/length,y=(best.position.y-anchor.position.y)/length}
end

-- From the scout's side across to the line.
local function inward(probe) return {x=-probe.side*probe.dir.y,y=probe.side*probe.dir.x} end

-- The frame where the scout stands, laid anew at every step: anchored on the
-- seen turret it is least clear of, 'along' the line there in the stepping
-- direction, 'across' out to the scout's side, which the side keeps fixed.
local function local_frame(t,probe,p)
  local anchor=nearest(t,p,inward(probe))
  local axis=course_at(t,anchor,probe.dir)
  return {anchor=anchor,origin=anchor.position,axis=axis,
    normal={x=probe.side*axis.y,y=-probe.side*axis.x},base=turret_cover.reach_toward(anchor,p,t.margin)+t.margin}
end

local function frame(f,p)
  local d={x=p.x-f.origin.x,y=p.y-f.origin.y}
  return dot(d,f.axis),dot(d,f.normal)
end

local function place(f,along,across)
  return {x=f.origin.x+along*f.axis.x+across*f.normal.x,y=f.origin.y+along*f.axis.y+across*f.normal.y}
end

-- The perimeter point at one position along the frame: reach + the trip's
-- margin out from the anchor's line, farther out where a seen turret needs it. One whose
-- cover lies beyond the point, on the scout's own side, does not.
local function station(t,f,along)
  local across=f.base
  for _,turret in ipairs(t.turrets) do
    local u,w=frame(f,turret.position)
    local r=turret_cover.reach_toward(turret,place(f,along,across),t.margin)+t.margin
    if math.abs(along-u)<r then
      local half=math.sqrt(r*r-(along-u)^2)
      if across>w-half then across=math.max(across,w+half) end
    end
  end
  return place(f,along,across)
end

-- The line is met at the seen turret the scout is least clear of on its course. It runs
-- toward that turret's nearest seen neighbor along the line: outside its
-- cluster and at least 60 degrees off the bearing to the scout, so a row
-- behind or in front of the line is not taken for it (ties: the lower unit
-- number). Without such a neighbor the line runs across the bearing. The
-- scout first follows the side whose next perimeter point reads the higher
-- pollution (tie: clockwise around the defended side), or the one its detour led along
-- while the way goes on there: in a corner it does not. A trip that came to go
-- on where an earlier one stopped follows that side, and no other.
local function enter(t,unit)
  local here=unit.position
  local function ray(heading) return {x=math.cos(math.rad(heading)),y=math.sin(math.rad(heading))} end
  local first=nearest(t,here,ray((t.aside or t).heading))
  if not first then return end
  local stop=t.resume
  t.resume=nil
  if stop then return {side=stop.side,dir=stop.dir,steps=0,path={},mark=#t.legs,resumed=stop.position} end
  local out={x=here.x-first.position.x,y=here.y-first.position.y}
  local away=math.sqrt(dot(out,out))
  if away==0 then return end
  local second,apart
  for _,turret in ipairs(t.turrets) do
    local d={x=turret.position.x-first.position.x,y=turret.position.y-first.position.y}
    local d2=dot(d,d)
    if d2>=cluster^2 and math.abs(dot(d,out))<=0.5*math.sqrt(d2)*away
        and (not second or d2<apart or d2==apart and turret.id<second.id) then second,apart=turret,d2 end
  end
  local normal
  if second then
    local length=math.sqrt(apart)
    normal={x=(first.position.y-second.position.y)/length,y=(second.position.x-first.position.x)/length}
    if dot(normal,out)<0 then normal={x=-normal.x,y=-normal.y} end
  else
    normal={x=out.x/away,y=out.y/away}
  end
  local axis={x=-normal.y,y=normal.x}
  local probe={steps=0,path={},mark=#t.legs}
  local function turn(side) probe.side,probe.dir=side,{x=side*axis.x,y=side*axis.y} end
  local function reading(side)
    turn(side)
    local f=local_frame(t,probe,here)
    local p=station(t,f,(frame(f,here))+step)
    p=footing.at(unit,p)
    return p and unit.surface.get_pollution(p) or -math.huge
  end
  if t.aside and trip_caution.clear(t,here,toward(here,t.aside.way,leg),true) then
    turn(dot(axis,ray(t.aside.way))<0 and -1 or 1)
    return probe
  end
  local clockwise,counter=reading(1),reading(-1)
  turn(counter>clockwise and -1 or 1)
  return probe
end

-- When the scout's anchor moves on to another seen turret, the line between
-- the two is checked. A stretch of it at least 24 tiles long where no seen
-- turret's reach comes within 8 tiles, between the two turrets' cover and
-- with its middle in sight, from here or from where the scout stood on this
-- side before, is a weak point. Open ground past the last seen turret is no
-- evidence of one. The trip remembers what the scout knew of each stretch it
-- filed: whether it could stand at the middle, left open while the middle is
-- out of sight, and the far side of the line across from where it stood.
local function sweep(notes,probe,anchor,unit,tick)
  local t=notes.trail
  local last=probe.anchor
  probe.anchor={id=anchor.id,position=point(anchor.position),reach=anchor.reach}
  if not last or last.id==anchor.id then return end
  local a,b=last.position,anchor.position
  local length=math.sqrt(dist2(a,b))
  local e={x=(b.x-a.x)/length,y=(b.y-a.y)/length}
  local far={x=-e.y,y=e.x}
  if dot({x=unit.position.x-a.x,y=unit.position.y-a.y},far)>0 then far={x=e.y,y=-e.x} end
  local cover={}
  for _,turret in ipairs(t.turrets) do
    local d={x=turret.position.x-a.x,y=turret.position.y-a.y}
    local u,w=dot(d,e),d.x*e.y-d.y*e.x
    local r=turret_cover.radius(turret,weak_margin)
    if w*w<r*r then
      local h=math.sqrt(r*r-w*w)
      cover[#cover+1]={lo=u-h,hi=u+h}
    end
  end
  table.sort(cover,function(p,q) return p.lo<q.lo or p.lo==q.lo and p.hi<q.hi end)
  -- The stretch starts where the earlier anchor's cover ends; it may have
  -- left the trip's caution list since.
  local from=turret_cover.radius(last,weak_margin)
  for _,c in ipairs(cover) do
    if c.lo>=length then break end
    if c.hi>from then
      local mid={x=a.x+e.x*(from+c.lo)/2,y=a.y+e.y*(from+c.lo)/2}
      local seen=dist2(unit.position,mid)<=units.sight(unit)^2
      local passed_by=seen
      for _,v in ipairs(probe.views or {}) do passed_by=passed_by or dist2(v,mid)<=(v.radius or units.sight(unit))^2 end
      if c.lo-from>=span_min and passed_by then
        local row=line_notes.weak_point(mid,c.lo-from,tick)
        row.far=point(far)
        if line_notes.file_weak_point(notes.weak_points,row,weak_guard) then
          t.filed=t.filed or {}
          local stands
          if seen then stands=footing.at(unit,mid)~=nil end
          t.filed[row.id]={ground=stands,far=far}
          if stands~=false then probe.last_step=probe.last_step or probe.steps+steps_past_gap end
        end
      end
      from=math.max(from,c.hi)
    end
  end
end

-- The trip's weak points as the scout knows them now: those no seen turret
-- has come to cover, and every objective in sight that no seen turret covers, neither it nor the
-- straight way to it: what stands behind a line is open to nobody.
local function survey(notes,unit)
  local t=notes.trail
  local list={}
  for _,row in ipairs(notes.weak_points) do
    if not turret_cover.covers(t.turrets,row.position,row.span>0 and weak_margin or 0) then list[#list+1]=row end
  end
  local sight=units.sight(unit)
  for _,card in ipairs(notes.cards) do
    if dist2(unit.position,card.position)<=sight^2 and not turret_cover.covers(t.turrets,card.position,0)
        and turret_cover.free_way(t.turrets,unit.position,card.position) then
      line_notes.file_weak_point(list,line_notes.weak_point(card.position,0,card.seen),weak_guard)
    end
  end
  notes.weak_points=list
end

-- The line has turned 90 degrees or more from where the probe began: from
-- the line's direction at the first step, reversed for the other side than
-- the one that took it.
local function line_turned(probe,axis)
  if not probe.start_dir then return false end
  local sense=probe.side==probe.start_side and 1 or -1
  return dot(axis,probe.start_dir)*sense<=slack
end

-- A station stays on the scout's side of the line. It is placed out across
-- the line where the scout stands; the line where it lies has also turned
-- less than 90 degrees from where the side began, so the scout never walks
-- round to the far side.
local function near_side(t,probe,p)
  return not line_turned(probe,local_frame(t,probe,p).axis)
end

-- A group walk leaves a lone scout 9 to 14 tiles short of its point. The
-- probe plans each walk from the station it planned last, so the shortfall
-- does not add up from step to step. The first station of a side, and the
-- walk after one that ended short of its station (cancelled by the re-check,
-- or stopped by a failed command), are planned from where the scout stands.
local function origin(probe,unit)
  return probe.at or unit.position
end

-- A perimeter walk keeps reach + 8 on its straight way from the planned start
-- and never comes closer to a seen turret than the scout stands now.
local function walkable(t,from,unit,p)
  return trip_caution.clear(t,from,p,true) and trip_caution.clear(t,unit.position,p,true)
end

-- Where the line bends away, or the scout drifted toward it, the straight walk to a
-- station cuts too near, and trees, rocks, cliffs or a pond can cover it: the station moves
-- out from the line a tile at a time until there is footing and the walk keeps reach + 8.
-- With outside the place itself lies out of every margin too.
local function moved_out(t,from,unit,goal,normal,outside)
  local function fits(p) return walkable(t,from,unit,p) and not (outside and trip_caution.inside(t,p)) end
  for out=0,bends do
    local p=footing.at(unit,{x=goal.x+out*normal.x,y=goal.y+out*normal.y},fits)
    if p then return p end
  end
end

-- Something other than water stands on a point in the scout's sight.
local function obstructed(unit,p) return footing.in_sight(unit,p) and not footing.ground(unit,p) and not footing.water(unit,p) end

-- The scout's views of the current side: where it stood at each full
-- inspection and turret read since the side began. A trip holds how far its last one went (sees).
local function view(t,probe,p)
  probe.views=probe.views or {}
  probe.views[#probe.views+1]={x=p.x,y=p.y,radius=t.sees}
end

function perimeter.viewed(notes,unit,radius)
  local t=notes.trail
  local probe=t and t.perimeter
  if t then t.sees=radius end
  if probe and notes.stage=='out' then view(t,probe,unit.position) end
end

-- The last turret of the line along the side's direction. Turrets the scout only heard of
-- count while it has seen none itself: one of another line would keep it walking.
local function last_seen(t,probe)
  local d,last=probe.dir
  for _,turret in ipairs(t.turrets) do
    local u,heard=dot(turret.position,d),turret.seeded or false
    if not last or last.heard and not heard or last.heard==heard and (u>last.u or u==last.u and turret.id<last.turret.id) then
      last={u=u,turret=turret,heard=heard}
    end
  end
  return last and last.turret
end

-- The line ahead is seen out once the scout's own views have covered reach +
-- 8 + 64 tiles past the last seen turret along the side's direction, with no
-- further turret in them: the line has ended or turned out of view. A view
-- covers the line as far ahead as its radius reaches it across; a view
-- so far or farther across from the line saw none of it and covers nothing.
local function seen_out(t,probe,unit)
  local d,last=probe.dir,last_seen(t,probe)
  if not last then return true end
  local covered=-math.huge
  local a=last.position
  for _,v in ipairs(probe.views or {}) do
    local sight=v.radius or units.sight(unit)
    local x,y=v.x-a.x,v.y-a.y
    local across=x*d.y-y*d.x
    if across*across<sight*sight then covered=math.max(covered,x*d.x+y*d.y+math.sqrt(sight*sight-across*across)) end
  end
  return covered>=last.reach+t.margin+stray
end

-- The planned start lies past the cover of the last turret of the line: a scout that looks far has seen the
-- line out long before, but from in front of it no leg leads round its end.
local function past_end(t,probe,from)
  local last=last_seen(t,probe)
  return not last or dot(from,probe.dir)-dot(last.position,probe.dir)>=last.reach+t.margin
end

-- The next station 16 tiles along the line, until the scout has seen the
-- line out and stands past its end. Three steps past the last cover let the scout see the far side
-- of a 24-tile gap in a gun or laser line.
local function next_step(t,probe,unit)
  local from=origin(probe,unit)
  if probe.steps>=(probe.last_step or steps_per_side) or seen_out(t,probe,unit) and past_end(t,probe,from) then return end
  local f=local_frame(t,probe,from)
  local goal=station(t,f,(frame(f,from))+step)
  local p=moved_out(t,from,unit,goal,f.normal)
  probe.obstructed=not p and obstructed(unit,goal)
  if not p then return end
  if not near_side(t,probe,p) then return end
  if #probe.path==0 then probe.path[1],probe.start_dir,probe.start_side=point(from),f.axis,probe.side end
  probe.started=true
  t.walk={kind='step',dir=probe.dir}
  probe.steps,probe.dir=probe.steps+1,f.axis
  return p
end

-- The scout settles at its own station: out of every seen turret's reach + 8
-- and within 8 tiles of reach + 8 from the line, judged where the next walk
-- starts. Every such walk after the first back-out counts as one of the
-- side's steps. False when the scout must move but cannot; one outside the margins whose
-- station is covered goes on from where it stands.
local function align(t,probe,unit)
  local from=origin(probe,unit)
  local f=local_frame(t,probe,from)
  local own=station(t,f,(frame(f,from)))
  local counted=probe.started
  local close=counted and trip_caution.close_by(t,unit.position)
  if not close and not trip_caution.inside(t,from) and dist2(from,own)<=aligned^2 then return end
  if counted and probe.steps>=(probe.last_step or steps_per_side) then return false end
  -- The engine calls a walk of a few tiles done where the scout stands. One that was led close
  -- to a reach goes a whole step away from it: else every walk would start nearer.
  local p=close and trail_legs.back_out(t,unit)
  if not p then
    if obstructed(unit,own) then
      if not trip_caution.inside(t,from) then return end
      p=moved_out(t,from,unit,own,f.normal,true)
      probe.obstructed=not p
    elseif footing.standing(unit,own) and walkable(t,from,unit,own) then p=own end
    if not (p and near_side(t,probe,p)) then return false end
  end
  if counted then probe.steps=probe.steps+1 end
  probe.started=true
  t.walk={kind='align',counted=counted}
  return p
end

-- Back along the first side's stations to where the probe began.
local function walk_back(t,probe,unit)
  local from=origin(probe,unit)
  local p=moved_out(t,from,unit,probe.path[probe.back-1],local_frame(t,probe,from).normal)
  if p then
    t.walk={kind='back',index=probe.back-1}
    return point(p)
  end
end

-- A stretch the probe filed on either side, with ground at its middle, is
-- one to look through: the scout saw it when it filed it, and may have
-- fallen behind it or walked on to the other side since. One the trail looked
-- through on its way is none. One whose middle was out of sight is still to be
-- judged (unjudged): the scout walks back to it, but not into it.
local function lookable(t,w,unjudged)
  local filed=w.span>0 and t.filed and t.filed[w.id]
  return filed and (filed.ground or unjudged and filed.ground==nil) and not filed.looked
end

-- Where a later trip goes on along the side: the scout's station, or the one level with
-- the last turret once the scout is past it. From there the next scout sees that turret
-- itself, and what it only heard of ends no line. Nil for a trip that was sent to go on
-- there and came no farther.
local function side_stop(t,probe,unit,tick)
  local from,d,last=origin(probe,unit),probe.dir,last_seen(t,probe)
  local past=last and math.max(0,dot(from,d)-dot(last.position,d)) or 0
  local p={x=from.x-past*d.x,y=from.y-past*d.y}
  if probe.resumed and dist2(probe.resumed,p)<step^2 then return end
  return {position=p,dir={x=d.x,y=d.y},side=probe.side,seen=tick}
end

-- A side is over. Where the scout has seen the line out past a turret it saw itself, and no
-- other turret carries the line on, the trail takes over from the probe and goes round the
-- end to the place behind the last turret, as far from the line as the scout walked before
-- it. From in front of the line the scout cannot see a turret round the corner: the trip
-- files the end once it has been there (trail.recheck). A gap the probe filed and has yet to
-- look through comes first. Nil when the probe goes on. A side that ended for any other
-- reason, its steps, water or a walk too near a turret, says nothing about the line. For a
-- budget that ends the way round, or what follows, the trip keeps the place beside the end
-- from which a later one goes round it (stops).
local function side_over(notes,probe,unit)
  local t=notes.trail
  local last=last_seen(t,probe)
  if not last or last.seeded or not seen_out(t,probe,unit) then return end
  probe.seen_out=probe.seen_out or {}
  probe.seen_out[probe.side<0 and 'left' or 'right']=true
  local p,d,normal=last.position,probe.dir,inward(probe)
  local line_end={id=string.format('%d,%d',math.floor(p.x+.5),math.floor(p.y+.5)),position=point(p),
    heading=math.deg(math.atan2(d.y,d.x))%360,open=last.reach+t.margin+stray}
  if line_notes.goes_on(t.turrets,line_end) then return end
  for _,w in ipairs(notes.weak_points) do
    if lookable(t,w,true) then return end
  end
  local f={origin=p,axis=d,normal=normal,base=last.reach+t.margin+round_room}
  local round={position=station(t,f,0),heading=math.deg(math.atan2(normal.y-d.y,normal.x-d.x))%360,line_end=line_end}
  local goal=trail_legs.led_leg(t,unit,round,leg)
  if not goal then return end
  trail_legs.go_round(t,{position=place(f,f.base,-f.base/2),round=round})
  t.rounded,t.perimeter=probe,nil
  return goal
end

-- The walk on along the line: settling at the station first, then the next
-- step; when a side is over, round the end of the line if it ends there, else
-- back past the probe's start to the other side. Where trees, rocks or cliffs ended the
-- side the trip keeps the place: a later one may find a way by.
local function advance(notes,probe,unit,tick)
  local t=notes.trail
  if probe.back then return walk_back(t,probe,unit) end
  local p=align(t,probe,unit)
  if p==nil then p=next_step(t,probe,unit) end
  p=p or side_over(notes,probe,unit)
  if p then return p end
  local stop=probe.obstructed and side_stop(t,probe,unit,tick)
  if stop then t.stops=t.stops or {} t.stops[#t.stops+1]=stop end
  if probe.switched or probe.resumed then return end
  probe.switched,probe.side,probe.steps,probe.dir=true,-probe.side,0,{x=-probe.dir.x,y=-probe.dir.y}
  probe.views,probe.last_step,probe.obstructed={},nil,nil
  view(t,probe,unit.position)
  if #probe.path>1 then
    probe.back=#probe.path
    return walk_back(t,probe,unit)
  end
  probe.at=nil
  return advance(notes,probe,unit,tick)
end

-- Where the scout looks through the first filed stretch it can walk to from
-- outside every seen turret's reach + 8, keeping it on the straight way from the
-- planned start and from where it stands: the stretch's middle, or the footing beside it.
local function look_target(notes,t,unit,from)
  if trip_caution.inside(t,from) then return end
  local function clear_walk(p) return trip_caution.clear(t,from,p) and trip_caution.clear(t,unit.position,p,true) end
  for _,w in ipairs(notes.weak_points) do
    local p=lookable(t,w) and (footing.at(unit,w.position,clear_walk) or clear_walk(w.position) and w.position)
    if p then return point(p) end
  end
end

-- The next perimeter point. The scout backs out of a seen turret's reach + 8,
-- looks through the first open stretch it can reach, or walks on along the
-- line: at most 24 walks to a side, and two past a gap it filed, then round the
-- end of the line where it ends there, else back past its start to the other
-- side. Nil when the probe is over; the reason says whether it found a weak
-- point. With the budget spent the probe is over, unless a look walk is open
-- and the trip has had fewer than its extensions: the reason is then
-- 'look_extension', and the trip notes record how many were granted and the
-- tick of the last. A trip of a 0.20 save holds the tick of its only one.
function perimeter.step(notes,unit,tick,over,extensions)
  local t=notes.trail
  t.margin=math.min(t.margin,margin)
  prune(t)
  local probe=t.perimeter
  if not probe then
    probe=enter(t,unit)
    if not probe then return nil,'blocked' end
    view(t,probe,unit.position)
    t.perimeter=probe
  end
  notes.weak_points=notes.weak_points or {}
  local from=origin(probe,unit)
  local f=local_frame(t,probe,from)
  if not probe.looked then sweep(notes,probe,f.anchor,unit,tick) end
  survey(notes,unit)
  local result=#notes.weak_points>0 and 'weak_point' or 'perimeter'
  if probe.looked then return nil,over and 'budget' or result end
  local look=look_target(notes,t,unit,from)
  local granted=t.extensions or t.extended and 1 or 0
  if over and (not look or granted>=extensions) then return nil,'budget' end
  if look then
    t.walk={kind='look'}
    if not over then return look,result end
    t.extensions,t.extended=granted+1,tick
    return look,'look_extension'
  end
  return advance(notes,probe,unit,tick),result
end

-- Where the budget ends a walk along a line, the trip keeps the places from which its
-- sides go on: the side the scout has not followed yet first, then the one it was on
-- (side_stop). On the way round an end, or on the trail behind it, that is the
-- place beside the end, unless the trip was sent there itself: it would come no farther
-- again.
function perimeter.keep_stops(t,unit,tick)
  local list=t.stops or {}
  t.stops=list
  local probe=t.perimeter
  if not probe then
    if t.gone and not t.gone.seen then
      t.gone.seen=tick
      list[#list+1]=t.gone
    end
    return
  end
  if not probe.resumed and (probe.back or not probe.switched) then
    local start=probe.start_dir or probe.dir
    list[#list+1]={position=point(probe.path[1] or unit.position),dir={x=-start.x,y=-start.y},
      side=probe.back and probe.side or -probe.side,seen=tick}
  end
  if not probe.back then list[#list+1]=side_stop(t,probe,unit,tick) end
end

return perimeter
