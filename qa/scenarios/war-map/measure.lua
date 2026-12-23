-- What the enemy does to the player's buildings, read from engine events alone,
-- so the same code measures the base game and every arm with the mod. Buildings
-- the scripted player puts up or takes away are not counted, only those that
-- the enemy force destroyed.
local area=require('area')
local idle=require('idle')
local worth=require('worth')
local razed=require('razed')
local stalled=require('stalled')
local aims=require('aims')
local turn=require('kit.turn')
local measure={}

-- The mod, and what a measuring package of it tells beside that (qa/measuring_package.py).
local DIRECTOR,TOLD='factorio-enemy-director','factorio-enemy-director-qa'
-- When the bases are asked what they know.
local KNOWN_AT=20000

local function count(counts,key,n) counts[key]=(counts[key] or 0)+(n or 1) end

-- The side of a place, with the ground in front of it.
local FRONT=32
local function zone(q,position)
  for _,place in ipairs(q.places) do
    local dx,dy=position.x-q.origin.x-place.x,position.y-q.origin.y-place.y
    if area.depth(place,dx,dy)>-FRONT then return place,area.side(place,dx,dy) end
  end
end

local function nest_of(q,position)
  local best,near
  for i,nest in ipairs(q.nests) do
    local far=math.sqrt((position.x-q.origin.x-nest.x)^2+(position.y-q.origin.y-nest.y)^2)
    if not near or far<near then best,near=i,far end
  end
  return best,near
end

-- The place whose line an enemy unit has behind it: it stands deeper than the
-- last row of turrets, or `line` tiles deep where the place says so. Within the
-- wall is every building of a place.
local LINE=9
local function within(q,position,line)
  for _,place in ipairs(q.places) do
    local dx,dy=position.x-q.origin.x-place.x,position.y-q.origin.y-place.y
    if area.depth(place,dx,dy)>(line and (place.line or LINE) or 0) then return place end
  end
end

local function where(q,position)
  local place,side=zone(q,position)
  if place then return place.name..'-'..side end
  local _,near=nest_of(q,position)
  return near<48 and 'nest' or 'field'
end

function measure.new(s,q,tick,ticks)
  local kinds={}
  for _,place in ipairs(q.places) do
    for _,side in ipairs(turn.ORDER) do kinds[place.name..'-'..side]=place.kinds[side] end
  end
  return {seed=s.map_gen_settings.seed,start=tick,ticks=ticks,mods=script.active_mods,sides=kinds,
    places=q.places,nests=q.nests,
    destroyed={total=0,class={},name={},place={}},value={total=0,class={}},other_deaths={},
    inside={units=0,places={},buildings=0,value=0,class={},
      main={buildings=0,value=0,class={}},outposts={buildings=0,value=0,class={}}},
    hits={damage=0},aliens={lost=0,health=0,name={},by={},where={},nests=0,worms=0},
    groups={},member={},behind={},losses={},samples={},idle=idle.new(),
    razed=razed.new(s,q),stalled=stalled.new(),aims=remote.interfaces[DIRECTOR] and aims.new() or nil}
end

local function working(s)
  local n=0
  for _,e in ipairs(s.find_entities_filtered{force='player',type={'mining-drill','furnace','assembling-machine'}}) do
    if e.status==defines.entity_status.working then n=n+1 end
  end
  return n
end

-- The mod's own account of itself, nil without it.
local function director() return remote.interfaces[DIRECTOR] and remote.call(DIRECTOR,'status') or nil end

-- What the Director holds and has sent so far.
local function bank(d)
  return {credits=d.credits,cap=d.credit_cap,income=d.last_income,pollution=d.local_pollution,
    sent=d.funnel.waves_dispatched,cards=d.funnel.cards_delivered,bought=d.waves.cycle.bought,alone=d.waves.cycle.alone,pacing=d.pacing}
end

-- One row every 600 ticks. Nothing is added up here that an event did not count.
function measure.sample(q,s,tick)
  local r=q.record
  if r.finished then return end
  razed.look(r.razed,s,q)
  local d=director()
  if d then aims.read(r.aims,d.wave_log.waves,r.start) end
  r.samples[#r.samples+1]={tick=tick-r.start,destroyed=r.destroyed.total,value=r.value.total,aliens=r.aliens.lost,
    units=s.count_entities_filtered{force='enemy',type='unit'},
    nests=s.count_entities_filtered{force='enemy',type='unit-spawner'},
    turrets=s.count_entities_filtered{force='player',type={'ammo-turret','electric-turret'}},
    working=working(s),evolution=game.forces.enemy.get_evolution_factor(s),pollution=s.get_total_pollution(),director=d and bank(d)}
end

-- The attacks, a wave that a script divided counted once: those sent, those that
-- hurt a building, and those that got behind the line.
local function attacks(r)
  local sent,hit,inside={},{},{}
  for id,g in pairs(r.groups) do
    local whole=g.part_of or id
    sent[whole]=g.sent and true or sent[whole]
    hit[whole]=g.damage and true or hit[whole]
    inside[whole]=g.inside and true or inside[whole]
  end
  return {sent=table_size(sent),hit=table_size(hit),inside=table_size(inside)}
end

-- The mod's own count of its scouts, and of the trips by their kind.
local function scouts(d)
  local f=d.funnel
  return {hatched=f.scouts_hatched_auto,out=d.active_recon,sent=f.recon_launched,home=f.recon_returned,late=f.recon_timeout,lost=f.recon_lost,failed=f.recon_failed,
    kinds=f.by_kind.recon_launched or {}}
end

-- How many bases with a living nest know a target that stands open (aims.lua), and how many of
-- them have it from another base. Only a measuring package tells it.
local function known(tick)
  local result={tick=tick,bases=0,open=0,told=0}
  for _,base in ipairs(remote.call(TOLD,'bases')) do
    result.bases=result.bases+1
    if base.open>0 then result.open=result.open+1 end
    if base.open>0 and base.told==base.open then result.told=result.told+1 end
  end
  return result
end

-- Every second.
function measure.watch(q,s,tick)
  local r=q.record
  if r.finished then return end
  idle.sample(r.idle,s,tick)
  stalled.look(r.stalled,r.groups,q.origin,tick-r.start)
  if tick-r.start>=KNOWN_AT and not r.known and remote.interfaces[TOLD] then r.known=known(tick-r.start) end
end

-- The trace of a measuring package. Of a wave that the mod calls inside it names where every member
-- stands: told is how many of them have the line of no place behind them yet.
local function trace(q)
  local rows=remote.call(TOLD,'trace')
  for _,row in ipairs(rows) do
    if row.what=='inside' then
      row.units,row.outside=#row.members,0
      for _,p in ipairs(row.members) do
        if not within(q,p,true) then row.outside=row.outside+1 end
      end
      row.members=nil
    end
  end
  return rows
end

function measure.finish(q,s)
  local r=q.record
  r.finished=true
  r.attacks=attacks(r)
  r.idle=idle.result(r.idle)
  r.razed=razed.result(r.razed)
  r.failed,r.stalled=r.stalled.failed,stalled.result(r.stalled)
  r.aliens.before_first=r.aliens.before_first or r.aliens.lost
  r.member,r.behind=nil,nil
  r.values={}
  for name in pairs(r.destroyed.name) do r.values[name]=worth.raw(prototypes.entity[name].items_to_place_this[1].name) end
  local groups={}
  for id,g in pairs(r.groups) do
    if g.sent or g.destroyed or g.damage or g.inside then
      g.id=id
      groups[#groups+1]=g
    end
  end
  table.sort(groups,function(a,b) return a.id<b.id end)
  r.groups=groups
  r.added=storage.war.player.placed
  r.director=director()
  if r.director then
    r.scouts=scouts(r.director)
    aims.read(r.aims,r.director.wave_log.waves,r.start)
    r.aims=aims.result(r.aims)
  end
  if remote.interfaces[TOLD] then r.origin,r.trace=q.origin,trace(q) end
  helpers.write_file('war.json',helpers.table_to_json(r),false,0)
  log('WAR-RUN-FINISHED '..r.start+r.ticks)
end

-- The group an enemy unit marched in last, also after the engine dissolved it.
local function group_of(r,unit)
  local id=unit and unit.valid and unit.unit_number and r.member[unit.unit_number]
  return id and r.groups[id],id
end

-- An enemy unit that bites or dies behind the line has broken through. A wave
-- that a script divided counts as the one group it was.
local function broken(q,r,unit,tick)
  if not unit or not unit.valid or unit.type~='unit' or unit.force.name~='enemy' then return end
  local place=within(q,unit.position,true)
  local last=r.behind[unit.unit_number]
  if not place or last==place.name then return end
  r.behind[unit.unit_number]=place.name
  local inside,name=r.inside,place.name
  if not last then inside.units=inside.units+1 end
  inside.places[name]=inside.places[name] or tick-r.start
  local g=group_of(r,unit)
  g=g and (r.groups[g.part_of] or g)
  if g then
    g.inside=g.inside or {}
    g.inside[name]=g.inside[name] or tick-r.start
  end
end

local function damaged(q,r,event,attacked)
  local target=event.entity
  if target.force.name~='player' or not target.prototype.is_building then return end
  if not event.force or event.force.name~='enemy' or event.final_damage_amount<=0 then return end
  r.hits.damage=r.hits.damage+event.final_damage_amount
  r.hits.first=r.hits.first or event.tick-r.start
  if event.cause and event.cause.valid and event.cause.type=='unit' then idle.fights(r.idle,event.cause,event.tick) end
  broken(q,r,event.cause,event.tick)
  local g=group_of(r,event.cause)
  local place,side=zone(q,target.position)
  if g then
    g.damage=(g.damage or 0)+event.final_damage_amount
    g.hit=g.hit or {tick=event.tick-r.start,at=where(q,target.position)}
  end
  if place then attacked(q,event.tick,place,side,target.position) end
end

local function building_died(q,r,event,target)
  if not event.force or event.force.name~='enemy' then return count(r.other_deaths,target.name) end
  local class,value,at=worth.class(target),worth.of(target),where(q,target.position)
  r.destroyed.total=r.destroyed.total+1
  r.destroyed.first=r.destroyed.first or event.tick-r.start
  r.aliens.before_first=r.aliens.before_first or r.aliens.lost
  count(r.destroyed.class,class)
  count(r.destroyed.name,target.name)
  count(r.destroyed.place,at)
  r.value.total=r.value.total+value
  count(r.value.class,class,value)
  local place=worth.works(target) and within(q,target.position)
  if place then
    razed.lost(r.razed,target.surface,q,place,target,event.tick-r.start)
    -- The same loss, in the total of all places and in that of its own kind of place.
    for _,inside in ipairs{r.inside,place.name=='main' and r.inside.main or r.inside.outposts} do
      inside.buildings=inside.buildings+1
      inside.value=inside.value+value
      count(inside.class,class,value)
    end
  end
  local g,id=group_of(r,event.cause)
  if g then
    g.destroyed=(g.destroyed or 0)+1
    g.value=(g.value or 0)+value
  end
  r.losses[#r.losses+1]={event.tick-r.start,target.name,math.floor(target.position.x-q.origin.x),
    math.floor(target.position.y-q.origin.y),id or 0}
end

local function alien_died(q,r,event,target)
  if target.type=='unit-spawner' then r.aliens.nests=r.aliens.nests+1 return end
  if target.type=='turret' then r.aliens.worms=r.aliens.worms+1 return end
  if target.type~='unit' then return end
  r.aliens.lost=r.aliens.lost+1
  r.aliens.health=r.aliens.health+target.max_health
  count(r.aliens.name,target.name)
  count(r.aliens.by,event.cause and event.cause.name or event.force and event.force.name or 'none')
  local at=where(q,target.position)
  count(r.aliens.where,at)
  broken(q,r,target,event.tick)
  local g=group_of(r,target)
  if g then
    g.dead=g.dead or {}
    count(g.dead,at)
    g.last=event.tick-r.start
  end
  r.member[target.unit_number]=nil
end

-- run gives the state of the scene, whose record is nil until the run begins;
-- attacked hears of every hit on a building of a place.
function measure.listen(run,attacked)
  local function on(id,handle,filters)
    script.on_event(defines.events[id],function(event)
      local q=run()
      local r=q and q.record
      if r and not r.finished then handle(q,r,event) end
    end,filters)
  end
  on('on_unit_group_created',function(q,r,event)
    r.groups[event.group.unique_id]={made=event.tick-r.start,script=event.group.is_script_driven,
      nest=(nest_of(q,event.group.position))}
    stalled.watch(r.stalled,event.group.unique_id,event.group)
  end)
  on('on_unit_added_to_group',function(_,r,event)
    local id,unit=event.group.unique_id,event.unit.unit_number
    local before=r.member[unit]
    r.member[unit]=id
    local g=r.groups[id]
    if g and g.script and not g.filled and before and before~=id and r.groups[before] then
      g.part_of=r.groups[before].part_of or before
      stalled.follow(r.stalled,id,before)
    end
    if g then g.filled=true end
    if g and g.sent then g.joined=(g.joined or 0)+1 end
  end)
  on('on_unit_group_finished_gathering',function(_,r,event)
    local g=event.group.valid and r.groups[event.group.unique_id]
    if not g or g.sent then return end
    g.sent,g.kinds=event.tick-r.start,{}
    for _,unit in ipairs(event.group.members) do count(g.kinds,unit.name) end
  end)
  on('on_ai_command_completed',function(_,r,event) stalled.completed(r.stalled,event.unit_number,event.result) end)
  on('on_entity_damaged',function(q,r,event) damaged(q,r,event,attacked) end,{{filter='type',type='unit',invert=true}})
  on('on_entity_died',function(q,r,event)
    local target=event.entity
    if target.force.name=='enemy' then alien_died(q,r,event,target)
    elseif target.force.name=='player' and target.prototype.is_building then building_died(q,r,event,target) end
  end)
end

return measure
