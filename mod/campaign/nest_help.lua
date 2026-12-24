-- Nests help each other (update 0.33, topic E): what the nests around an attacked base do
-- beside the defense of the attacked nest itself (operation_planner).
--
-- * A call. A fight at a base (engagements.on_damage) calls for help once it has gone on for
--   120 ticks and as long as its last hit is no older: one shot in passing calls nobody, a
--   second one 120 to 600 ticks later does, which the bounds of a call answer for. What
--   counts is the base, not the nest: the units that destroy one nest after another would
--   never stay at one for long enough.
-- * Who comes. The nests of the attacked base and of the bases whose anchors lie within the
--   difficulty's radius, the nearest to the fight first, each with the units it has above its
--   garrison. A nest need not see the attacker. The units of a Director clutch stay: the bank
--   paid them for the next attack. A nest hit within 900 ticks keeps its units; one that sent
--   some sends none for 1,800 ticks, and one that had none to spare is asked again after 300,
--   when the others have had their turn. A call lasts 1,800 ticks, and its donors and units
--   are bounded in all.
--   One wave that gathers at home comes too (wave_home.defend_home).
-- * No way through guns. A nest sends nobody whose straight way to the fight enters the reach
--   of a turret that the bases around know as standing: a few units at a time would die there
--   and never reach the nest under attack. The turrets at the fight are what they come for:
--   those whose reach holds the fight, and those of the same line, whose reach meets that of
--   one of them.
-- * What it costs. No credit and no front: they are idle units, and they go home again. The
--   pace of the attacks does not change by it.
-- * No feeding. Nobody goes to a fight when the bases around have lately lost half as many as
--   would come in its sector or in one beside it, of those who came to help a nest there
--   (campaign.death_memory): what an attack lost next door says nothing about a fight at home.
--   What helpers lost is filed in its sector when they leave the fight.
-- * The party. The units of one donor are a group of their own in s.helpers, by its
--   unique_id, pledged to it while it stands. It goes all the way to the fight, though that
--   may be over by then: whoever destroys one nest is often at the next one. There it attacks
--   as long as the fight goes on or it fights itself, at most until its deadline, then walks
--   home and is
--   dissolved: its members are free units of their nest again. When that nest is dead they go
--   to the nearest one of its base. Without a nest to go to, or when the walk fails, it is
--   dissolved where it stands.
local defences=require('compat.defences')
local engagements=require('field.engagements')
local intelligence=require('field.intelligence')
local recruitment=require('field.recruitment')
local contacts=require('field.contact_map')
local bases=require('field.bases')
local arrival=require('field.arrival')
local turret_cover=require('field.turret_cover')
local deadlines=require('field.deadlines')
local retry=require('field.command_retry')
local ordered=require('field.ordered')
local funnel=require('field.funnel')
local deaths=require('campaign.death_memory')
local wave_home=require('campaign.wave_home')
local help={call_ticks=1800}

local CALL_TICKS=help.call_ticks
local SERIOUS_TICKS,HIT_TICKS=120,900
local EMPTY_TICKS=300
-- At most 8 nests are asked in one decision (each 60 ticks), whatever number of bases is
-- attacked: each question looks for the units around one nest. The fights take turns at being
-- answered first.
local LOOKS=8
-- A party that hit somebody or was hit within 120 ticks is in a fight, whether a nest is
-- hit or not.
local FOUGHT_TICKS=120

local function distance(a,b) return (a.x-b.x)^2+(a.y-b.y)^2 end

-- The registry entries of the nests that may be asked now, the nearest to the fight first
-- (ties to the lower unit number). Those that were asked since the call began come after all
-- others, the longest ago first, so that many nests nearby that are empty or behind guns do
-- not hide a full one.
local function donors(s,around,at,call,tick)
  local rows={}
  for _,base in ipairs(around) do
    for _,e in ipairs(bases.members(s,base)) do
      local n=e.nest
      if contacts.is_nest(n) and n.active and not (e.alarmed and tick-e.alarmed<=HIT_TICKS)
          and not (e.helps_from and tick<e.helps_from) then
        rows[#rows+1]={entry=e,d=distance(n.position,at),asked=e.asked and e.asked>=call.from and e.asked or -1}
      end
    end
  end
  table.sort(rows,function(a,b)
    if a.asked~=b.asked then return a.asked<b.asked end
    if a.d~=b.d then return a.d<b.d end
    return a.entry.id<b.entry.id
  end)
  return rows
end

-- The order of a party: around the fight while it helps, else to its home tile. On the way
-- home it turns on what shoots at it.
local function command(party)
  party.walk_completed=nil
  local out=party.phase=='help'
  party.group.set_command{type=out and defines.command.attack_area or defines.command.go_to_location,
    destination=party.command_point,radius=out and engagements.help_radius or 3,
    distraction=out and defines.distraction.by_enemy or defines.distraction.by_damage}
  party.group.start_moving()
end

local function again(party)
  if not recruitment.owned(party) then return false end
  command(party)
  return true
end

-- Up to limit units of the nest above its garrison leave for the fight. Their number.
local function send(s,nest,limit,garrison,base,fight,tick)
  local group,first,count=recruitment.recruit(nest,limit,garrison,nil,true)
  if not group then return 0 end
  local party={id=group.unique_id,group=group,scout=first,nest=nest,home=bases.of(s,nest).id,base=base.id,
    sector=fight.sector,phase='help',command_point={x=fight.at.x,y=fight.at.y},started=tick,recruits={},deaths=0}
  party.deadline=deadlines.at(deadlines.length{group.position,fight.at},deadlines.pace(group.members),tick)+CALL_TICKS
  for _,unit in ipairs(group.members) do party.recruits[unit.unit_number]=true end
  s.helpers=s.helpers or {}
  s.helpers[party.id]=party
  command(party)
  return count
end

-- The call of the fight: a new one after 1,800 ticks.
local function call_of(fight,tick)
  local call=fight.call
  if call and tick-call.from<CALL_TICKS then return call end
  funnel.count('help_calls')
  fight.call={from=tick,donors=0,units=0}
  return fight.call
end

-- The most helpers that died in one of the nine sectors around the fight as the bases around
-- it know: a fight that moves on by one nest has not left the killing ground.
local function lost(s,around,at,tick)
  local most=0
  for dx=-32,32,32 do
    for dy=-32,32,32 do
      local sector=contacts.sector{x=at.x+dx,y=at.y+dy}
      for _,base in ipairs(around) do most=math.max(most,deaths.count_help(s,base.id,sector,tick)) end
    end
  end
  return most
end

-- The turrets the bases around know as standing, by the latest that any of them heard, but for those
-- nobody can keep out of.
local function standing(around)
  local rows,by_id={},{}
  for _,base in ipairs(around) do
    for _,d in ipairs(defences.felt(base.book.defenses or {},base.book.reaches)) do
      local row=by_id[d.id]
      if not row then
        row={heard=-1}
        rows[#rows+1],by_id[d.id]=row,row
      end
      local heard=math.max(d.seen,d.destroyed or 0,d.unconfirmed or 0)
      if heard>row.heard or heard==row.heard and not bases.standing(d) then row.heard,row.turret=heard,d end
    end
  end
  local list={}
  for _,row in ipairs(rows) do
    if bases.standing(row.turret) then list[#list+1]=row.turret end
  end
  return defences.avoidable(list,defences.wave_reach)
end

-- Whether the straight way from a place to the fight is free of guns, as a function that joins
-- the books of the bases around at its first question: most decisions ask none.
local function ways(around,at)
  local turrets
  local holding,there={},{}
  -- The turret stands at the fight: it reaches it, or its reach meets that of one that does.
  local function at_fight(t)
    if there[t.id]==nil then
      there[t.id]=false
      for _,h in ipairs(holding) do
        if distance(h.position,t.position)<(h.reach+t.reach)^2 then
          there[t.id]=true
          break
        end
      end
    end
    return there[t.id]
  end
  return function(from)
    if not turrets then
      turrets=standing(around)
      for _,t in ipairs(turrets) do
        if turret_cover.fires_at(t,at) then holding[#holding+1]=t end
      end
    end
    for _,t in ipairs(turret_cover.near_walk(turrets,{from,at},0)) do
      if not at_fight(t) then return false end
    end
    return true
  end
end

-- Too many died there for so many to come.
local function refused(call,dead,units)
  if 2*dead<units then return false end
  if not call.refused then
    call.refused=true
    funnel.count('help_refused')
  end
  return true
end

-- Who comes to the fight now. Returns the looks that are left.
local function answer(s,base,fight,looks,tick,rules,commanding)
  local limit,call=rules.help,call_of(fight,tick)
  local around=bases.near(s,base,limit.radius)
  local dead=lost(s,around,fight.at,tick)
  if commanding and not call.wave and wave_home.defend_home(base,around,fight,dead,tick) then
    call.wave=true
    funnel.count('help_waves')
  end
  local open=limit.units-call.units
  if open<1 or call.donors>=limit.donors or refused(call,dead,open) then return looks end
  local going,spare,free={},0,ways(around,fight.at)
  for _,row in ipairs(donors(s,around,fight.at,call,tick)) do
    if looks<1 or spare>=open or call.donors+#going>=limit.donors then break end
    looks=looks-1
    local nest=row.entry.nest
    local garrison=rules.reserve and 3 or 2
    local units=recruitment.capacity(nest,open-spare,garrison,nil,true)
    row.entry.asked=tick
    if units<1 then row.entry.helps_from=tick+EMPTY_TICKS
    -- Behind guns only its turn in this call is over: its way to another fight may be free.
    elseif free(nest.position) then
      row.entry.helps_from=tick+EMPTY_TICKS
      going[#going+1]={entry=row.entry,units=units,garrison=garrison}
      spare=spare+units
    end
  end
  if spare<1 or refused(call,dead,spare) then return looks end
  for _,row in ipairs(going) do
    local count=send(s,row.entry.nest,row.units,row.garrison,base,fight,tick)
    if count>0 then
      row.entry.helps_from=tick+CALL_TICKS
      call.donors,call.units=call.donors+1,call.units+count
      funnel.count('help_donors')
      funnel.count('helpers_sent',count)
    end
  end
  return looks
end

-- The ids of the bases with a fight, ascending from the one after that which came first in the
-- last decision: whoever takes all the looks of a decision is not first in the next.
local function in_turn(s)
  local ids,list=ordered.keys(s.fights),{}
  local first=1
  for i,id in ipairs(ids) do
    if id>(s.help_turn or 0) then first=i break end
  end
  for i=1,#ids do list[i]=ids[(first+i-2)%#ids+1] end
  s.help_turn=list[1]
  return list
end

-- Every 60 ticks: the fights that call are answered in the order of their bases' ids, in each
-- decision another one first (s.help_turn). A fight that is over is forgotten with its last
-- call, and so are the guns that fell silent. commanding: the Director commands waves.
function help.update(tick,rules,commanding)
  local s=engagements.state()
  intelligence.forget_shooters(s,tick)
  local looks=LOOKS
  for _,id in ipairs(in_turn(s)) do
    local fight,base=s.fights[id],bases.get(s,id)
    if not base or not engagements.fight(id,tick) and not (fight.call and tick-fight.call.from<CALL_TICKS) then s.fights[id]=nil
    elseif rules.help and rules.model_missions and fight.last-fight.from>=SERIOUS_TICKS and tick-fight.last<=SERIOUS_TICKS then
      looks=answer(s,base,fight,looks,tick,rules,commanding)
    end
  end
end

-- The party has left the fight: the attacked base learns whom it cost.
local function file_deaths(s,party,tick)
  if party.phase~='help' or party.deaths<1 then return end
  deaths.record(s,party.base,party.sector,nil,party.deaths,tick)
  deaths.record_help(s,party.base,party.sector,party.deaths,tick)
end

local function finish(s,party,tick)
  file_deaths(s,party,tick)
  s.helpers[party.id]=nil
  if recruitment.owned(party) then party.group.destroy() end
end

local function go_home(s,party,tick)
  local unit=party.group.members[1]
  if not (contacts.is_nest(party.nest) and party.nest.active) then party.nest=bases.home(s,bases.get(s,party.home),unit) end
  if not party.nest then return finish(s,party,tick) end
  file_deaths(s,party,tick)
  local tile=arrival.home_point(party.nest,unit)
  party.phase,party.command_point,party.deadline='home',{x=tile.x,y=tile.y},deadlines.recall(party.group,tile,tick)
  retry.forget(party)
  command(party)
end

-- Every 15 ticks: each party keeps on at its fight, turns home or is dissolved.
function help.tend(tick)
  local s=storage.fed_combat
  for _,id in ipairs(ordered.keys(s and s.helpers)) do
    local party=s.helpers[id]
    local surface=recruitment.owned(party) and party.group.surface
    if not surface or #party.group.members==0 or surface.peaceful_mode or surface.no_enemies_mode then finish(s,party,tick)
    else
      local over=retry.update(party,tick,again)=='exhausted' or tick>=party.deadline
      if party.phase=='home' then
        if over or party.walk_completed then finish(s,party,tick) end
      else
        local fight=engagements.fight(party.base,tick)
        -- There once it ended a round of its attack or met somebody on the way.
        party.arrived=party.arrived or party.walk_completed or party.fought~=nil
        if over or party.arrived and not (fight or party.fought and tick-party.fought<=FOUGHT_TICKS) then go_home(s,party,tick)
        elseif party.walk_completed then
          -- The engine ends an attack on an area after one round of it.
          if fight then party.command_point={x=fight.at.x,y=fight.at.y} end
          command(party)
        end
      end
    end
  end
end

-- The helpers are dissolved where they stand.
function help.suspend()
  local s=storage.fed_combat
  for _,id in ipairs(ordered.keys(s and s.helpers)) do finish(s,s.helpers[id],game.tick) end
end

return help
