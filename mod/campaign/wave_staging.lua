-- Staging points and approach corridors (spec 5.2.5). The caller names
-- the seen turrets: what the wave counts as standing (target_order.seen). A
-- wave stages out of their reach + 12 tiles and attacks from there.
--
-- * Direct: on the straight line from the base anchor to the goal, the point
--   nearest the goal that lies outside every seen reach + 12 (to a tile) and that the walk
--   from the base comes to through as few reaches as to any such point: none, unless one
--   reaches the anchor; and at least 40 tiles from the goal, or as far as the base allows. Who
--   met guns that reach 45 tiles and more keeps their longest reach + 12 from it: there may be more of them. Not
--   every turret and no wall is known: that is what those behind the wall of a factory reach, so the wave
--   comes to such a line on its attack and not on its walk there, and sees it first. A goal far behind a defended line is such a point itself, but a wave
--   sent there to stage would walk through the line. It is
--   moved onto ground the wave's largest unit can stand on
--   (find_non_colliding_position, radius 8) in a generated chunk and still
--   outside reach + 12. Where that search finds no ground (the point lies in
--   a lake), it steps back along the line toward the base in 8-tile steps, at
--   most 16 steps and never past the base; with none there is no direct
--   staging point. A corridor search makes at most 1 + 16 + 2 position
--   searches (staging.searches).
-- * Traps (ruling T37-12): the staging point lies 12 tiles before the traps of the base
--   that the line enters, or as many as there are up to its anchor; one that reaches the
--   anchor moves none. A walk that enters one carries the slots lost there as exposure.
--   While the base knows of traps, the path to a flank leads by the direct staging point,
--   where the wave holds.
-- * Flanks: the point of the line outside every seen reach + 12 rotated 60 degrees
--   around the goal to the left and to the right of a unit facing the goal from it (map
--   y points south), made standable the same way. Where the line enters a trap, the
--   stand-off grows in 8-tile steps, at most to the direct one, up to the first outside
--   the traps from which the approach loses the fewest slots in them. Over 120 tiles
--   the steps are longer: at most 16 stand-offs are looked at on one side. So a trap far
--   before the goal does not make the way round it longer than it must be, and no
--   approach is longer than twice the straight line. A flank exists only on standable
--   ground that the walk from the base comes to through no more reaches than to the direct
--   staging point, and when its approach (anchor, flank, goal) is less exposed than the
--   direct one: it enters fewer seen turrets' reach, or as many with fewer tiles in traps;
--   or when there is no direct staging point. One that is more exposed stands beside the direct one where its
--   ground is much barer: in a wood a group is under fire eight times as long. The plan weighs them
--   (target_order).
-- * Around: the least exposed way to the goal that field/route finds, round the end of a
--   defended line, or through it at the weakest place it can come to within twice the
--   straight line. It is looked for only where the direct approach is exposed, or leads a
--   group of the wave's spread past a reach with less than 8 tiles to spare, and kept when it is
--   less exposed
--   than that. A way that takes longer than that length on open ground, or than twice the straight one through
--   the woods there, is none: a group on it stands between trees for minutes. It stages at its first corner, before the first turret it goes round: from
--   there on the wave is on its attack plan and plans again for what it sees on the way.
-- * Machines: a wave that waits at its staging point does not wait among buildings its base or
--   its own notes know of (staging.apart): the point moves back toward the base by the same steps to the
--   first that has none within 12 tiles. Where there is none it stays. What nobody saw moves nothing.
-- * The way home (ruling T37-16) goes round by a flank of the same kind: the line from
--   the base to where the wave stands, rotated around the wave, up to its whole length.
--   Seen turrets count there as traps do.
-- * A corridor is {staging=, path=, exposure=, trapped=the tiles in traps, near=the ids of
--   the seen turrets to whose reach a member of the group comes nearer than 8 tiles, limit=how
--   long a way
--   round may be, route=what its search came to, for the support report, slow=how many times
--   longer the last leg of a direct or flank corridor takes than on open ground (field.woods)}.
local bases=require('field.bases')
local defences=require('compat.defences')
local turret_cover=require('field.turret_cover')
local traps=require('field.traps')
local exposure=require('field.walk_exposure')
local route=require('field.route')
local woods=require('field.woods')
local roster=require('campaign.wave_roster')
local staging={unseen=40,stand_off=12,search=8,flank=60,step_back=8,steps=16,machines=12}
staging.searches=1+staging.steps+2

local UNSEEN,STAND_OFF,SEARCH,FLANK,STEP_BACK,STEPS=staging.unseen,staging.stand_off,staging.search,staging.flank,staging.step_back,staging.steps
local MACHINES=staging.machines
-- The stand-offs looked at for a flank on one side, at most.
local STAND_OFFS=16
-- How much the woods slow a group on barer ground at most, of what they do on the direct way.
local BARER=3/4
-- A direct way through a wood that slows a group so many times is worth flanks up to 24 tiles farther out than its
-- own staging point: the corner of a square line leaves no room at the same distance.
local WOODED,WIDER=1.5,24

local function dist2(a,b) return (a.x-b.x)^2+(a.y-b.y)^2 end

-- Asked for every tile of a line and every turret, so the distance is worked out in place.
local function clear(seen,p)
  local x,y=p.x,p.y
  for _,t in ipairs(seen) do
    local at=t.position
    if (at.x-x)^2+(at.y-y)^2<(t.reach+STAND_OFF)^2 and turret_cover.aims(t,p,STAND_OFF) then return false end
  end
  return true
end

local function generated(surface,p)
  return surface.is_chunk_generated{x=math.floor(p.x/32),y=math.floor(p.y/32)}
end

-- A standable, generated, clear position within 8 tiles of p, or nil.
local function standable(unit_name,p,seen)
  local surface=game.surfaces.nauvis
  local q=surface.find_non_colliding_position(unit_name,p,SEARCH,1)
  if q and generated(surface,q) and clear(seen,q) then return {x=q.x,y=q.y} end
end

-- The line from the goal back to the anchor: its length and the point d
-- tiles from the goal.
local function line(anchor,goal)
  local dx,dy=anchor.x-goal.x,anchor.y-goal.y
  local length=math.sqrt(dx*dx+dy*dy)
  return length,function(d)
    if length==0 then return {x=goal.x,y=goal.y} end
    return {x=goal.x+dx*d/length,y=goal.y+dy*d/length}
  end
end

-- The traps of the base that do not reach its anchor, each with the 12 tiles a wave
-- stages before it, or as many as the line's last tile before the anchor is away.
local function ahead(base)
  local list={}
  for _,c in ipairs(traps.circles(base.book)) do
    local d=math.sqrt(dist2(c.position,base.anchor))-1
    if d>c.reach then
      c.reach=math.min(d,c.reach+STAND_OFF)
      list[#list+1]=c
    end
  end
  return list
end

-- How far from the goal a point of the line lies at least that the walk from the anchor
-- comes to through as few of the reaches as to the point at the distance.
local function before(seen,anchor,goal,length,far)
  local open=0
  for _,t in ipairs(seen) do
    local entry=exposure.entry(t,{anchor,goal})
    local d=entry and length-entry
    if d and d<=far then open=math.max(open,d) end
  end
  return open
end

-- The direct staging point (or nil) and the distances from the goal of the line's clear
-- point, before every trap and every reach, and of its point outside every seen reach + 12
-- alone, both checked a tile apart. From the clear point it steps back toward the base until
-- a search finds ground. The point lies at least 40 tiles before the goal, or as far as given.
local function direct(base,goal,unit_name,seen,off)
  local anchor,shut=base.anchor,ahead(base)
  local length,at=line(anchor,goal)
  local last,far=math.floor(length)
  for d=last,0,-1 do
    if clear(seen,at(d)) then far=d break end
  end
  if not far then return end
  local open,near=before(seen,anchor,goal,length,far)
  local longest=defences.longest(seen)
  for d=math.min(off or math.max(UNSEEN,longest>0 and longest+STAND_OFF or 0),far),far do
    local p=at(d)
    if clear(seen,p) then
      near=near or d
      if d>=open and exposure.length(shut,{anchor,p})==0 then
        for step=0,STEPS do
          if d+step*STEP_BACK>length then break end
          local q=standable(unit_name,at(d+step*STEP_BACK),seen)
          if q then return q,d,near end
        end
        return nil,d,near
      end
    end
  end
end

local function rotate(goal,p,degrees)
  local r=math.rad(degrees)
  local x,y=p.x-goal.x,p.y-goal.y
  return {x=goal.x+x*math.cos(r)-y*math.sin(r),y=goal.y+x*math.sin(r)+y*math.cos(r)}
end

-- The path from the base by the point to the goal, or on from where the wave holds.
local function way(base,holds,p,goal)
  return holds and {base.anchor,holds,p,goal} or {base.anchor,p,goal}
end

-- The point beside the goal, the degrees round it, for at most 16 stand-offs from the
-- nearer to the farther, with the fewest slots lost in traps and, given the turrets that
-- fire on the way, the fewest of those; then with the fewest tiles in traps.
local function beside(base,goal,degrees,near,far,seen,holds,fire)
  local _,at=line(base.anchor,goal)
  local best,least,fewest
  local last=math.min(STAND_OFFS-1,math.floor((far-near)/STEP_BACK))
  local step=last<STAND_OFFS-1 and STEP_BACK or (far-near)/last
  for i=0,last do
    local p=rotate(goal,at(near+i*step),degrees)
    if clear(seen,p) then
      local path=way(base,holds,p,goal)
      local lost,trapped=traps.exposure(base.book,path)
      local firing=(not best or lost<=least) and turret_cover.near_walk(fire or {},path,0,best and least-lost)
      if firing then
        lost=lost+#firing
        if not best or lost<least or trapped<fewest then best,least,fewest=p,lost,trapped end
        if lost==0 and trapped==0 then break end
      end
    end
  end
  return best or rotate(goal,at(far),degrees)
end

-- The exposure of the walk along the path, and its tiles in traps of the base. Without a
-- base nobody knows of a trap.
function staging.exposure(base,path,seen)
  local lost,trapped=0,0
  if base then lost,trapped=traps.exposure(base.book,path) end
  return turret_cover.exposure(seen,path)+lost,trapped
end

-- The ids of the seen turrets to whose reach a member of a group of the spread comes nearer than 8 tiles on the path.
function staging.near(seen,path,spread)
  local near={}
  for i,t in ipairs(turret_cover.near_walk(seen,path,spread+route.edge)) do near[i]=t.id end
  return near
end

-- The corridor along the path for a group of the spread, which stages at its second point.
function staging.corridor(base,path,seen,spread)
  local exposed,trapped=staging.exposure(base,path,seen)
  return {staging=path[2],path=path,exposure=exposed,trapped=trapped,near=staging.near(seen,path,spread)}
end

-- True when the one corridor is less exposed than the other.
function staging.safer(a,b)
  if a.exposure~=b.exposure then return a.exposure<b.exposure end
  return a.trapped<b.trapped
end

-- True when the one is safer, or as safe and comes near the reach of fewer turrets.
function staging.clearer(a,b)
  return staging.safer(a,b) or not staging.safer(b,a) and #a.near<#b.near
end

-- The direct staging point toward the goal, or nil; with off at least that far before it, not 40.
function staging.point(s,base_id,goal,unit_name,seen,off)
  local base=bases.get(s,base_id)
  return base and (direct(base,goal,unit_name,seen,off))
end

-- The way round for a group of the spread from the place to the goal, at most as long as the
-- limit, as {place, corner.., goal}, its corners on ground the unit can stand on where there
-- is any within 4 tiles; nil when there is none or it has no corner. Second what the
-- search found (route.find).
function staging.round(base,from,goal,unit_name,seen,spread,limit)
  local circles={}
  for i,t in ipairs(seen) do circles[i]=t end
  for _,c in ipairs(base and traps.circles(base.book) or {}) do circles[#circles+1]=c end
  local found=route.find(from,goal,circles,spread,limit)
  if not found or #found.way<3 then return end
  local way=found.way
  local surface=game.surfaces.nauvis
  for i=2,#way-1 do
    local q=surface.find_non_colliding_position(unit_name,way[i],roster.ground_search,1)
    if q and generated(surface,q) then way[i]={x=q.x,y=q.y} end
  end
  return way,found
end

-- How many times longer than on open ground the way from the staging point to the goal takes, where turrets are
-- known on it from the first reach on.
local function last_leg(seen,from,goal)
  local leg={from,goal}
  return woods.slowness(exposure.rest(seen,leg) or leg)
end

-- True when the woods slow a group on the last leg of the one direct or flank corridor at most three quarters as
-- much as on that of the other.
function staging.barer(a,b) return a.slow<=BARER*b.slow end

-- How wooded the last leg of a direct or flank corridor is, in whole steps of that size. A corridor that is barer than
-- another lies at least one step below it, and by steps any number of them has one order.
function staging.wooded(corridor)
  local slow,steps=corridor.slow*BARER,0
  while slow>=1 do slow,steps=slow*BARER,steps+1 end
  return steps
end

-- The corridor round to the goal from the base's anchor, or from where the wave stands with
-- what its way may still be long; nil when there is none, or no unit can stand at its first
-- corner.
function staging.way_round(base,from,goal,unit_name,seen,spread,limit)
  from,limit=from or base.anchor,limit or route.detour*math.sqrt(dist2(base.anchor,goal))
  local path,found=staging.round(base,{x=from.x,y=from.y},{x=goal.x,y=goal.y},unit_name,seen,spread,limit)
  -- A way that starts inside a reach has its first corners there.
  while path and path[4] and not clear(seen,path[2]) do table.remove(path,2) end
  if not path or woods.length(path)>math.max(limit,route.detour*woods.length{path[1],goal}) then return end
  local first=standable(unit_name,path[2],seen)
  if not first then return end
  path[2]=first
  local c=staging.corridor(base,path,seen,spread)
  c.limit=limit
  c.route={cells=found.cells,expanded=found.expanded,length=found.length,straight=found.straight,
    entered=turret_cover.exposure(seen,path)}
  return c
end

-- The direct, left, right and around corridors that exist for a group of the spread.
function staging.corridors(s,base_id,goal,unit_name,seen,spread)
  local base=bases.get(s,base_id)
  local result={}
  if not base then return result end
  spread=spread or 0
  local point,far,near=direct(base,goal,unit_name,seen)
  local function walked(p) return turret_cover.exposure(seen,{base.anchor,p}) end
  if point then
    result.direct=staging.corridor(base,way(base,nil,point,goal),seen,spread)
    result.direct.slow=last_leg(seen,point,goal)
  end
  local holds=(base.book.traps or {})[1] and point
  local least=walked(point or goal)
  local wide=far
  if point and result.direct.slow>=WOODED then wide=math.max(far,math.min(far+WIDER,math.sqrt(dist2(base.anchor,goal)))) end
  for _,side in ipairs(far and {{'left',FLANK},{'right',-FLANK}} or {}) do
    local q=standable(unit_name,beside(base,goal,side[2],near,wide,seen,holds),seen)
    if q and walked(q)<=least then
      local c=staging.corridor(base,way(base,holds,q,goal),seen,spread)
      c.staging,c.slow=q,last_leg(seen,q,goal)
      if not result.direct or staging.safer(c,result.direct) or staging.barer(c,result.direct) then result[side[1]]=c end
    end
  end
  local own=result.direct
  if not own or own.exposure>0 or own.trapped>0 or own.near[1] then
    local c=staging.way_round(base,nil,goal,unit_name,seen,spread)
    if c and (not own or staging.clearer(c,own)) then result.around=c end
  end
  return result
end

-- True when one of the buildings stands within 12 tiles of the place.
local function among(cards,p)
  for _,card in ipairs(cards) do
    if dist2(card.position,p)<=MACHINES^2 then return true end
  end
  return false
end

-- Where a wave that knows of the buildings waits on the corridor: at its staging point, or, where that lies among them,
-- at the first place back toward the base that does not, that a unit can stand on, and that lies out of every
-- reach and trap. 16 position searches at most, none where the point is free.
function staging.apart(base,corridor,cards,unit_name,seen)
  local own=corridor.staging
  if not among(cards,own) then return own end
  local shut={}
  for _,list in ipairs{seen,traps.circles(base.book)} do
    for _,row in ipairs(list) do shut[#shut+1]=row end
  end
  local length,at=line(base.anchor,own)
  for step=1,math.min(STEPS,math.floor(length/STEP_BACK)) do
    local q=standable(unit_name,at(step*STEP_BACK),shut)
    if q and not among(cards,q) then return q end
  end
  return own
end

-- The corridor on which a wave at the point gets home round what lies on the straight
-- way, the less exposed of the two flanks (ties to the left), or nil: the straight way is
-- free, or no flank is less exposed. Two position searches at most.
function staging.around(base,from,unit_name,seen)
  local best={exposure=(staging.exposure(base,{base.anchor,from},seen))}
  if best.exposure==0 then return end
  local length=line(base.anchor,from)
  for _,degrees in ipairs{FLANK,-FLANK} do
    local p=beside(base,from,degrees,STEP_BACK,length,seen,nil,seen)
    local q=standable(unit_name,p,seen)
    local c=q and staging.corridor(base,{base.anchor,q,from},seen,0)
    if c and c.exposure<best.exposure then best=c end
  end
  return best.staging and best
end

return staging
