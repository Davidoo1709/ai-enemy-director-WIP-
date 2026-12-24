-- How a wave that is in the factory (order.within) goes on once nothing is left around it (wave_orders.further found nothing within 64 tiles).
--
-- A gap in a wall is rare and dear, and a wave used to walk home through it with most of its units past drills that it
-- did not see. So while it has 8 slots and a quarter of what it left with:
-- * It goes for what it or its base knows up to 160 tiles away, the nearest first, where no turret it knows fires on the straight
--   way there, as wide as the wave walks (wave_orders.places_to). What another wave is on its way to, or lies within 16 tiles of that, comes after everything else.
-- * Without that it looks: 32 tiles toward the farthest belt, pipe or pole that it saw, for a factory lies where they lead,
--   else on inward, away from the hole it came through, or from the last corner of its way; 45 or 90 degrees aside where a known turret fires on the walk or nobody can
--   stand. At the end of the walk it looks around like after any order (wave_steps). After three
--   such looks in a row that showed nothing it walks home.
-- A wave that razed an outpost goes home as before.
--
-- wave.searched counts the looks in a row, nil after a find.
local bases=require('field.bases')
local route=require('field.route')
local turret_cover=require('field.turret_cover')
local orders=require('campaign.wave_orders')
local order=require('campaign.target_order')
local wave_cards=require('campaign.wave_cards')
local roster=require('campaign.wave_roster')
local wave_registry=require('campaign.wave_registry')
local wave_search={far=160,leg=32,looks=3,slots=8}

local FAR,LEG,LOOKS,SLOTS,TOGETHER=wave_search.far,wave_search.leg,wave_search.looks,wave_search.slots,wave_cards.together
local GROUND=8
local LINES={['transport-belt']=true,['underground-belt']=true,splitter=true,pipe=true,['pipe-to-ground']=true,['electric-pole']=true}
-- The turns that are tried, in degrees.
local TURNS={0,45,-45,90,-90}

local function dist(a,b) return math.sqrt((a.x-b.x)^2+(a.y-b.y)^2) end

local function fit(s,wave,tick)
  return wave.slots>=math.max(SLOTS,(wave.dispatch_slots or wave.slots)/4) and order.within(s,wave,tick)
end

-- Whether no turret fires on any member on the straight walk to a place: the wave walks as wide as it stands, and none may
-- come within 8 tiles of a reach. Of a turret nearer than that it must only not come nearer still.
local function safe(s,wave)
  local from,margin,rows=wave.group.position,roster.spread(wave)+route.edge,{}
  for i,t in ipairs(order.seen(s,wave)) do rows[i]={turret={t},margin=math.min(margin,turret_cover.off(t,from)-1)} end
  return function(p)
    for _,row in ipairs(rows) do
      if #turret_cover.near_walk(row.turret,{from,p},row.margin)>0 then return false end
    end
    return true
  end
end

-- Another wave that is out goes for something within 16 tiles of the place.
local function claimed(wave,p)
  for _,other in pairs(wave_registry.state().records) do
    local goal=other~=wave and wave_registry.sent_phases[other.phase] and other.target and other.target.goal
    if goal and dist(goal,p)<=TOGETHER then return true end
  end
  return false
end

-- The plan option for the target it goes to next, nil without one.
function wave_search.option(s,wave,tick)
  if not fit(s,wave,tick) then return end
  local from,open,rows=wave.group.position,safe(s,wave),{}
  for _,card in ipairs((wave_cards.known(s,wave))) do
    local d=dist(card.position,from)
    if d<=FAR and card.seen<=tick and tick-card.seen<=bases.memory_ticks
        and open(card.position) then
      rows[#rows+1]={card=card,d=d,claimed=claimed(wave,card.position)}
    end
  end
  table.sort(rows,function(a,b)
    if a.claimed~=b.claimed then return b.claimed end
    if a.d~=b.d then return a.d<b.d end
    return a.card.id<b.card.id
  end)
  local next_one=rows[1]
  local option=next_one and orders.toward(s,wave,{{card=next_one.card,target=orders.onward_to(next_one.card)}},tick)
  if option and next_one.d>orders.raze_near then
    -- An attack over the whole way would let everything beside it draw them off: a march first, to 32 tiles before it.
    local p,k=next_one.card.position,LEG/next_one.d
    table.insert(option.steps,1,orders.leg(wave,{x=p.x+(from.x-p.x)*k,y=p.y+(from.y-p.y)*k},orders.walk_distraction(wave)))
  end
  return option
end

-- Where it looks next, as a unit vector.
local function heading(wave)
  local p,best,most=wave.group.position
  for _,card in ipairs(wave.notes and wave.notes.cards or {}) do
    local d=LINES[card.kind] and dist(card.position,p)
    if d and d>GROUND and (not most or d>most or d==most and card.id<best.id) then best,most=card,d end
  end
  local from,to=p,best and best.position
  if not to then
    local path=wave.corridor and wave.corridor.path
    local entry=wave.inside and wave.inside.position or path and path[#path-1] or p
    from,to=entry,p
    -- It stands there still.
    if dist(from,to)<LEG/2 then from,to=wave.staging or wave.origin,entry end
  end
  local length=dist(from,to)
  if length<1 then return {x=1,y=0} end
  return {x=(to.x-from.x)/length,y=(to.y-from.y)/length}
end

-- The walk to where it looks next, nil once it has looked three times for nothing or has nowhere to go.
function wave_search.leg(s,wave,tick)
  if not fit(s,wave,tick) or (wave.searched or 0)>=LOOKS then return end
  local surface,name=game.surfaces.nauvis,roster.largest(wave)
  local from,open,u=wave.group.position,safe(s,wave),heading(wave)
  for _,degrees in ipairs(TURNS) do
    local r=math.rad(degrees)
    local p={x=from.x+(u.x*math.cos(r)-u.y*math.sin(r))*LEG,y=from.y+(u.x*math.sin(r)+u.y*math.cos(r))*LEG}
    local q=name and surface.is_chunk_generated{x=math.floor(p.x/32),y=math.floor(p.y/32)}
      and surface.find_non_colliding_position(name,p,GROUND,1)
    if q and open(q) then
      wave.searched=(wave.searched or 0)+1
      return orders.leg(wave,q,'by_damage')
    end
  end
end

return wave_search
