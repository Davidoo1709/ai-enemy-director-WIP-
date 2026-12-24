-- Trail scouting: a stocked scout follows rising pollution from a polluted nest
-- in 32-tile legs, keeps clear of every turret it has seen and walks home along
-- its own leg endpoints. The scout reads pollution only at its own position and
-- at probe points 32 tiles out, inside its vision, and knows turrets only from
-- its own sightings, up to 100 tiles off (units.far_sight), and from what its base told it as it left. A defended line
-- it cannot pass is probed for weak points, and where the scout sees that it
-- ends it goes round the end and looks on from behind it; one turret alone it walks
-- past. A base remembers the
-- headings of its lost routes: a new trail avoids them, and two losses close
-- together send the next scout with an escort. Where the budget ended the walk
-- along a line, or round its end, the base remembers the place, and a later trail goes
-- on there. It also remembers its filed gaps: a new trail with no such place
-- first looks again through one near its heading. Where water blocks the way
-- the trail follows the shore for a few legs. A scout that roams looks for a factory whose
-- smoke reaches no nest: it walks straight out in a direction of the compass, and once the
-- air reads pollution it follows that like any trail.
--
-- This module starts a trip and takes its steps. The parts it is made of: the legs
-- (field.trail_legs), the walk along a line (field.perimeter), the way home
-- (field.way_home), the turrets the trip knows (field.trip_caution) and what it files about
-- lines (field.line_notes). They share the trip, op.field_notes.trail, called t:
--
-- * turrets, margin, strayed: what it keeps clear of, how far, and the walks it does not take
--   again (field.trip_caution).
-- * sent, goal, walk: the heading and end of its first leg; the point it walks to now, and what
--   kind of walk that is (leg, step, align, back or look), with what it takes back if the walk
--   is cancelled.
-- * legs, out, led, flat: the points it walked over; the legs planned, those of them that led
--   to a place, and those without a gain in a row.
-- * heading, mean, aside: its course, the sum of its headings, and the course it goes back to
--   past a single turret.
-- * roam: where a roaming scout left, and how far it goes. leaving: it left from inside a margin.
-- * tour: the places it has yet to see one after the other, the last one it saw (at), and the centre they lie around or
--   the heading of the power line it follows (field.power_line), if any.
-- * revisit, resume, claimed, round, gone: the filed gap it goes to look through, the place an
--   earlier trip stopped at, whether it took that out of the book, the place behind the end of
--   a line it goes to, and that end once it goes round it.
-- * filed, stops: what it knew of the gaps it filed, and the places a later trip goes on from.
-- * side, shores, water, failed: the side and number of its shore legs, the water that ended
--   it, and the leg ends it could not walk to.
-- * perimeter, rounded, sees, reopened, extensions, extended: the probe along a line and the one it
--   left round an end, how far its last look for turrets went, that a turret is gone and it plans
--   anew, and the look extensions with the tick of the last.
-- * ended, back, home, homing: why it turned home, the trail point it walks to, that place, and
--   how it gets on (field.way_home).
local bases=require('field.bases')
local deadlines=require('field.deadlines')
local traps=require('field.traps')
local funnel=require('field.funnel')
local contacts=require('field.contact_map')
local plane=require('field.plane')
local turret_cover=require('field.turret_cover')
local lost_routes=require('field.lost_routes')
local dead_ends=require('field.dead_ends')
local line_notes=require('field.line_notes')
local trip_caution=require('field.trip_caution')
local trail_legs=require('field.trail_legs')
local perimeter=require('field.perimeter')
local way_home=require('field.way_home')
local work=require('campaign.work_phases')
local trail={}

local point,dist2,gap,bearing,toward=plane.point,plane.dist2,plane.gap,plane.bearing,plane.toward
local margin,wide_margin=turret_cover.margin,turret_cover.wide_margin
local leg,max_legs,look_range=trail_legs.leg,trail_legs.max_legs,trail_legs.look_range
-- An escort takes up to four ordinary units.
trail.escorts=4
-- A leg that ends within 4 tiles of where it began led nowhere.
local stood=4
-- The planned route: twelve legs out and the same trail back.
trail.route=2*max_legs*leg
local reserve,return_slack,return_margin=600,1.25,300
-- A clear look walk through a filed gap that the budget would end gets more
-- ticks, on the budget and the mission deadline alike: so many times per trip,
-- so many ticks each (spec 5.7.5). Easy has no trails.
local look_extensions={medium={times=1,ticks=900},hard={times=1,ticks=1800},nightmare={times=2,ticks=1800}}
-- A new trail looks again through a filed gap within 45 degrees of its
-- heading.
local gap_angle=45

-- An escort leaves along its lost route or, where the first leg there is no
-- ground, the nearest heading within 60 degrees that has ground (ties: the
-- left one).
local veers={0,-30,30,-60,60}
local function escort_heading(unit,heading,length)
  for _,veer in ipairs(veers) do
    local h=(heading+veer)%360
    local p,reading=trail_legs.probe(unit,h,length)
    if p then return {heading=h,reading=reading,position=p} end
  end
end

-- A roaming scout leaves in the compass direction whose turn it is, or the next one that has
-- ground and no recent loss, or any with ground when all have one. Its row as of a probe,
-- with the turn after it.
local compass=8
local function roam_heading(unit,turn,length,recent)
  local spare
  for i=0,compass-1 do
    local h=(turn+i)%compass*360/compass
    local p,reading=trail_legs.probe(unit,h,length)
    if p then
      local row={heading=h,reading=reading,position=p,next_turn=turn+i+1}
      if not lost_routes.avoids(recent,h) then return row end
      spare=spare or row
    end
  end
  return spare
end

-- The filed gap a new trail looks through first (spec 5.7.3): within 45
-- degrees of its heading, 36,000 ticks old at most, within the trip's legs,
-- under no known turret, no trap and not toward an avoided heading. Of several the
-- nearest (ties: the lower id).
local function filed_gap(t,book,here,heading,tick,allowed)
  local best,nearest
  for _,w in ipairs(book and book.weak_points or {}) do
    local d2,way=dist2(here,w.position),bearing(here,w.position)
    if w.seen<=tick and tick-w.seen<=bases.memory_ticks and d2<=(max_legs*leg)^2
        and gap(way,heading)<=gap_angle and allowed(way) and not turret_cover.covered(t.turrets,w.position) and not traps.at(book,w.position)
        and (not best or d2<nearest or d2==nearest and w.id<best.id) then best,nearest=w,d2 end
  end
  return best
end

-- The place where an earlier trip ended its walk along a line (line_notes.file_stops) and a
-- first leg leads nearer to: the trip goes on there (claim). The
-- nearest goes first (tie: the older one), so a side that was followed far leaves the next
-- trip to the other. Not one farther than the trip's legs, or toward an avoided heading.
local function take_stop(t,book,unit,tick,length,allowed,retreat)
  local here,list=unit.position,book and book.stops or {}
  local open={}
  for i,stop in ipairs(list) do
    local d2=dist2(here,stop.position)
    if tick-stop.seen<=bases.memory_ticks and d2<=(max_legs*leg)^2 and allowed(bearing(here,stop.position)) then
      open[#open+1]={index=i,d2=d2}
    end
  end
  table.sort(open,function(a,b) return a.d2<b.d2 or a.d2==b.d2 and a.index<b.index end)
  for _,row in ipairs(open) do
    local p,heading=trail_legs.toward_gap(t,unit,list[row.index],length,allowed,retreat)
    if p then return list[row.index],p,heading end
  end
end

-- On its first step the trip takes the place it goes on at out of the book, so a trip that
-- was refused before it left leaves it there. One that another trip took is gone.
local function claim(t,book)
  t.claimed=true
  local list=book and book.stops or {}
  for i,stop in ipairs(list) do
    if dist2(stop.position,t.resume.position)==0 then
      table.remove(list,i)
      return
    end
  end
  t.resume=nil
end

-- The first leg leaves toward the most polluted of twelve probes around the
-- scout, every 30 degrees from east (ties: the first), avoiding headings
-- within 45 degrees of a recent lost route of the base. Only headings with
-- ground count: when every one of them has a recent loss none is avoided,
-- and the trip keeps reach + 16 tiles from seen turrets. An escort leaves
-- along its lost route; with no ground near it, it chooses like a trail.
-- length, 32 tiles by default, is the probe distance and the leg length.
--
-- The base's book, when given, tells the trip its turrets and its filed gaps.
-- The trip also knows the turrets the scout sees as it leaves, the scan seen,
-- when given: its first leg could lead into their reach. A trail whose base remembers
-- where the walk along a line stopped heads for that place instead, and one with a filed
-- gap near its heading heads there. The place comes first: it is used up, while a gap is
-- filed anew with every look. Either way the first leg turns as
-- later ones do to keep clear of the known turrets. With no such leg a scout
-- in the reach of one it sees stays at home, one inside a margin leads away
-- from the turrets, and any other walks as far toward the pollution as stays
-- clear and judges the line from there. A scout that leaves from inside a margin
-- may walk out of it, over several legs if need be, until it is outside every
-- one. A turret whose margin covers the nest or the scout's place would leave no
-- clear way home: the trip keeps as far off it as the nearer of the two lies, but
-- never less than its actual reach. Where no probe with ground reads any
-- pollution but the nest's air does, the probes fell in chunks whose spawners
-- absorb the plume: the trip leaves on the open heading nearest the centre of
-- the chunk that air comes from (an escort keeps its own heading). Where the
-- nest's air is clean too there is nothing to follow: the trip ends at once as
-- no_gain, as it would after two flat legs, instead of leaving on the first heading. A
-- scout on a tour (spec.tour) leaves toward its first place, whatever the air reads and whatever its base knows of
-- lines. A scout that roams (kind roam, spec.turn and spec.tiles) follows pollution that a probe
-- reads, and where none does it leaves in the direction whose turn it is. Where earlier trails came
-- to nothing (field.dead_ends) a trail leaves on the heading none of them has taken, or the one tried longest
-- ago, the farthest from the others, and roams as far as its legs lead.
function trail.begin(op,routes,tick,length,book,seen)
  length=length or leg
  local unit=op.scout
  local recent=lost_routes.recent(routes,tick)
  local headings,open,scent={},false,false
  for i=0,11 do
    local heading=i*30
    local p,reading=trail_legs.probe(unit,heading,length)
    if p then
      headings[#headings+1]={heading=heading,reading=reading,position=p}
      open=open or not lost_routes.avoids(recent,heading)
      scent=scent or reading>0
    end
  end
  local escort,tour=op.spec.kind=='escort',op.spec.tour
  local best=escort and escort_heading(unit,op.spec.heading,length)
    or tour and {heading=bearing(unit.position,tour.places[1]),position=tour.places[1]}
  local dead=not (escort or tour) and dead_ends.recent(book,tick) or {}
  if not best then
    local least,farthest
    for _,row in ipairs(headings) do
      if not (open and lost_routes.avoids(recent,row.heading)) then
        local tried,off=dead_ends.tried(dead,row.heading)
        if not best or tried<least or tried==least and (off>farthest or off==farthest and row.reading>best.reading) then
          best,least,farthest=row,tried,off
        end
      end
    end
  end
  if not best then return {outcome='failure',reason='No ground around the nest to follow a trail'} end
  local roam=op.spec.kind=='roam' and not scent and roam_heading(unit,op.spec.turn,length,recent)
  if roam then best=roam
  elseif not (scent or tour) then
    local source,air
    if op.nest and op.nest.valid then source,air=contacts.air_source(op.nest) end
    if not (air and air>0) then return {outcome='no_gain',reason='No pollution around the nest to follow a trail'} end
    if not (escort or dead[1]) then
      local source_heading,nearest=bearing(unit.position,source)
      for _,row in ipairs(headings) do
        local off=gap(row.heading,source_heading)
        if not (open and lost_routes.avoids(recent,row.heading)) and (not nearest or off<nearest) then best,nearest=row,off end
      end
    end
  end
  local here=unit.position
  local home=op.nest and op.nest.position or here
  local t={legs={},flat=0,out=1,walk={kind='leg',flat=0},mean={x=0,y=0},margin=open and margin or wide_margin,
    roam=roam and {from=point(here),tiles=op.spec.tiles} or nil}
  local in_view=seen and seen.standing or {}
  trip_caution.told(t,book)
  t.turrets=trip_caution.known(book,tick,unit,t.margin,seen)
  local told={}
  for _,turret in ipairs(t.turrets) do told[turret.id]=true end
  for _,d in ipairs(seen and trip_caution.avoidable(t,op.field_notes,seen) or {}) do
    if not told[d.id] then t.turrets[#t.turrets+1]={id=d.id,position=point(d.position),reach=d.reach,arc=turret_cover.scout_arc(d)} end
  end
  local function allowed(heading) return escort or not (open and lost_routes.avoids(recent,heading)) end
  local retreat=trip_caution.inside(t,here)
  local stop,w,p,heading
  if tour then
    t.tour={places={},centre=tour.centre,line=tour.line}
    for i,place in ipairs(tour.places) do t.tour.places[i]=place end
    p,heading=trail_legs.toward_gap(t,unit,{position=tour.places[1]},length,allowed,retreat)
  end
  if not (escort or tour) then stop,p,heading=take_stop(t,book,unit,tick,length,allowed,retreat) end
  if not (stop or escort or tour) then w=filed_gap(t,book,here,best.heading,tick,allowed) end
  if w then p,heading=trail_legs.toward_gap(t,unit,w,length,allowed,retreat) end
  if stop then t.resume=stop
  elseif w and p then
    -- Cards seen beyond the gap are tied to it: beyond is the far side its
    -- scout filed, or, for a gap of an older save, the way the trail comes.
    local d=math.sqrt(dist2(here,w.position))
    local far=w.far or {x=(w.position.x-here.x)/d,y=(w.position.y-here.y)/d}
    t.revisit={id=w.id,position=point(w.position),span=w.span,seen=w.seen,far=point(far)}
    t.filed={[w.id]={ground=true,far=point(far)}}
  elseif not p then
    p,heading=trail_legs.turned(t,unit,best.heading,length,allowed,retreat)
    if dead[1] then t.roam=t.roam or {from=point(here),tiles=max_legs*leg} end
  end
  if not p then
    for _,turret in ipairs(t.turrets) do
      if in_view[turret.id] and turret_cover.covers({turret},here,0) then
        return {outcome='failure',reason='Standing turrets leave no way out of the nest'}
      end
    end
    p=retreat and trail_legs.back_out(t,unit)
    if p then heading=bearing(here,p) else p,heading=trip_caution.stand_off(t,here,best.position),best.heading end
  end
  for _,turret in ipairs(t.turrets) do
    local off=math.sqrt(math.min(dist2(turret.position,home),dist2(turret.position,here)))
    trip_caution.cut_reach(turret,off-t.margin)
  end
  t.turrets=trip_caution.along(t.turrets,here,toward(here,heading,max_legs*leg),unit)
  -- The trip remembers where it was sent: the heading and the first leg's end.
  t.goal,t.sent=p,{heading=heading,position=point(p)}
  t.leaving=retreat or nil
  trail_legs.steer(t,heading)
  op.field_notes.trail=t
  return {position=point(p),next_turn=roam and roam.next_turn or nil}
end

-- The rules changed under the trip: no turret it knows and nothing it judged by
-- one holds any more. A trail with a leg behind it is on that leg still; a
-- perimeter or look walk belongs to a line it no longer knows and ends as a
-- plain walk. From there the trip plans its way anew, by what it sees.
function trail.forget_reaches(t)
  t.turrets,t.reaches,t.reopened,t.strayed={},nil,true,nil
  t.perimeter,t.revisit,t.round,t.gone,t.resume,t.aside,t.filed,t.stops=nil,nil,nil,nil,nil,nil,nil,nil
  if t.walk and t.walk.kind~='leg' then t.walk=nil end
end

-- What a turret scan with room left shows of the gap the trail looks at again
-- (spec 5.7.3): a turret that covers it closes it, and the base forgets it
-- with that sighting; seen open from close by it is filed anew. Either way
-- the trail follows the pollution from there. From the place behind the end of a line it
-- shows whether the line ends there: only then does the trip file the end.
function trail.recheck(notes,unit,tick)
  local t=notes.trail
  if t.round and dist2(unit.position,t.round.position)<=look_range^2 then line_notes.file_end(notes,t.round.line_end,tick) end
  local w=t.revisit
  if not w then return end
  if turret_cover.covered(t.turrets,w.position) then t.revisit,t.filed[w.id]=nil,nil
  elseif dist2(unit.position,w.position)<=look_range^2 then
    notes.weak_points=notes.weak_points or {}
    line_notes.file_weak_point(notes.weak_points,{id=w.id,position=w.position,span=w.span,seen=tick,far=w.far},line_notes.weak_guard)
    t.revisit,t.filed[w.id].looked=nil,true
  end
end

-- The walk in flight ends. An arrival completes it: a station of the first
-- side joins the way back, and back where the probe began the scout's trail
-- forgets the first side, so the return does not walk it again; the other
-- side starts from where the scout stands. A walk that reached its point
-- leaves its station as the start of the next one. A leg that was given up
-- leaves its end among the failed ones, at most one per leg of the trip. So does one that
-- the engine called done while the scout still stood where it began: a group ends its walk up to 10
-- tiles short of its point, and the same leg would be given again until the trip is over. A walk
-- cancelled by the re-check counts for nothing.
local function settle(t,arrived,position,reached)
  local walk,probe=t.walk,t.perimeter
  t.walk=nil
  if not walk then return end
  if probe then probe.at=reached and point(t.goal) or nil end
  if arrived then
    local start=t.legs[#t.legs]
    if walk.kind=='leg' and (not reached or start and dist2(start,position)<=stood^2) then
      t.failed=t.failed or {}
      t.failed[#t.failed+1]=point(t.goal)
    elseif walk.kind=='look' then probe.looked=true
    elseif walk.kind=='step' and not probe.switched then probe.path[#probe.path+1]=point(probe.at or position)
    elseif walk.kind=='back' then
      probe.back=walk.index
      if walk.index==1 then
        for i=#t.legs,probe.mark+1,-1 do t.legs[i]=nil end
        probe.back,probe.dir,probe.at=nil,{x=-probe.start_dir.x,y=-probe.start_dir.y},nil
      end
    end
  elseif walk.kind=='leg' then t.flat,t.out,t.shores,t.led=walk.flat,t.out-1,walk.shores or t.shores,walk.led or t.led
  elseif walk.kind=='step' then probe.steps,probe.dir=probe.steps-1,walk.dir
  elseif walk.kind=='align' and walk.counted then probe.steps=probe.steps-1 end
end

-- The walk home along the trail would end the mission budget: the deadline
-- less a 600-tick reserve. The party walks at its group pace.
local function spent(op,t,unit,tick)
  local path={unit.position}
  for i=#t.legs,1,-1 do path[#path+1]=t.legs[i] end
  path[#path+1]=op.origin
  return tick+deadlines.length(path)/deadlines.pace(op.group.members)*return_slack+return_margin>=op.deadline-reserve
end

-- One step of a trail scout, after intelligence has filed what it sees. Out
-- and home it judges its walk from where it stands at every update (R95):
-- the engine walks a group up to 12 tiles off the straight way a check
-- approved and a unit up to 10 tiles off its group (2.1.25 megabase), so a
-- walk approved at its start is no guarantee. A walk no longer acceptable,
-- or on the way out a spent budget (judged every 60 ticks), ends where the
-- scout stands. A defended line turns the trail into a perimeter probe; once
-- a turret of it turned out to be gone, the trail goes on if it now can, and
-- with none left the probe is over. Where the line ends the probe ends in a leg
-- round it. The first damage turns it home at once.
function trail.step(s,op,unit,tick,arrived,rules)
  local notes=op.field_notes
  local t=notes.trail
  if notes.stage=='back' then
    if arrived or not way_home.home_clear(t,unit,t.home or t.legs[t.back]) then
      way_home.progress(s,op,unit)
      return way_home.homeward(s,op,unit)
    end
    return
  end
  t.leaving=t.leaving and trip_caution.inside(t,unit.position) or nil
  if t.resume and not t.claimed then claim(t,bases.book(s,op.nest)) end
  if notes.hit then return way_home.return_home(s,op,unit,'hit') end
  if not arrived then
    if (work.phase(tick)~=2 or not spent(op,t,unit,tick)) and trip_caution.clear(t,unit.position,t.goal,t.perimeter~=nil) then return end
  end
  settle(t,arrived,unit.position,arrived and not notes.stop)
  t.legs[#t.legs+1]=point(unit.position)
  -- A spent budget turns the scout home, but a perimeter probe first checks
  -- for a look walk the trip may extend its budget for.
  local over=spent(op,t,unit,tick)
  if #t.turrets==0 then t.perimeter=nil end
  if over and not t.perimeter then
    perimeter.keep_stops(t,unit,tick)
    return way_home.return_home(s,op,unit,'budget')
  end
  local p,reason,ahead
  if not t.perimeter or t.reopened and not over then
    p,reason,ahead=trail_legs.plan_leg(notes,unit,nil,true)
    if p then t.perimeter=nil end
    if ahead then t.water={position=ahead,seen=tick} end
  end
  t.reopened=nil
  local look=look_extensions[rules.difficulty]
  if not p and (t.perimeter or reason=='blocked') then
    p,reason=perimeter.step(notes,unit,tick,over,look and look.times or 0)
  end
  if not p then
    if reason=='budget' then perimeter.keep_stops(t,unit,tick) end
    return way_home.return_home(s,op,unit,reason)
  end
  if reason=='look_extension' then
    op.deadline=op.deadline+look.ticks
    funnel.count('look_extensions',1,op.spec.kind)
  end
  t.goal=p
  return {position=point(p)}
end

return trail
