-- The enemy adapts to the damage that kills it. The data stage made units that resist a set of damage
-- types in steps: each type alone, each pair, and all of them (adapted_prototypes). This module says
-- which set and step a wave gets, and puts these units in the place of their parents: every animal of
-- a wave resists the same. Map setting fed-adaptation.
--
-- * Learning: what a type of damage killed goes into the lessons of the base (death_memory), in
--   beaten waves, as survivors tell it. Of a wave nobody came back from, the base knows how many it
--   lost and shares them out by the fire of the turrets it knows on its way there (suspects). The
--   last waves count, whatever their size and however long ago. Those of the bases that a messenger
--   reaches count as well. One base after another hears them (hear), as that takes time.
-- * Step: by beaten waves (STEPS). Each further step takes fewer of them than the one before, so that
--   a defence fails faster and faster. The highest step of Nightmare takes seven, half of it three, whatever
--   killed them. Every difficulty has every step, as the player may set any as its highest.
-- * Kinds of defence: the types that kill at the target. One counts from COUNTS of the dead on and until it
--   falls below LEAVES, so that none comes and goes with every wave. Until enough died there the lessons
--   fill in for it. How large its share is matters for nothing else.
-- * Climb: the base climbs against each kind on its own, one step at a time (CLIMB), from 25 percent when the
--   kind first counts. So a weapon that is new works in full until it counts, and who sees them resist
--   can still build something else. A base forgets a kind that killed none of its last waves.
-- * Answer: a wave resists all kinds that count, at the lowest of their steps and at most at the highest
--   step for their number, which a player can set (map_rules.resistances): guns alone are answered to
--   the full, a mixed line holds. A kind joins the others at the step JOINS, or at that highest step where
--   it is lower. Until then the wave goes as if it were not there, or two lasers would undo what was
--   learned against guns.
-- * Three kinds and more: the units that resist all damage, at the step that three of the kinds have
--   reached, so a fourth one does not pull it down. They resist it from the start, though the base never met it.
--   They also stand in for a single kind or a pair that has no units of its own.
-- * Who is alive is never weakened: an animal that by what it resists already stops as much of the damage
--   there keeps it, also when the player sets a lower step.
-- * Fairness: more than FAIR percent only while every hostile force can build a turret that deals
--   another type (brood_technology). Small animals have no higher step at all.
-- * Who: all of a wave. A bought clutch hatches so already.
--   The rest is exchanged as the wave sets out, with its place, health, group and place in the stock;
--   not where a player could watch it, nor so late that the wave is far away. In each tick one wave
--   is planned and as many animals are exchanged as it takes for all to be done in DONE_TICKS, within
--   PER_TICK. The waves take turns.
--
-- storage.fed_adaptation = {leaving={{tick=, wave=, sector=}}, queue={{tick=, rows={{unit=, name=}}}},
-- asked={the ids of bases that want to hear their neighbours}, exchanged={[set]={[step]=n}},
-- hatched={[set]={[step]=n}}}, a set by its name, as "physical", "laser+physical" or "all"
-- base.heard = {tick=, lessons={[type]=waves}}: what its neighbours told it last.
-- book.climbed = {[type]={step=percent, tick=}}: the step the base has reached, and since when it climbs on.
-- counted = {[type]=true}: the kinds that count, in the row of book.deaths of a sector, and in the book for all
-- places where nobody died yet.
local map_rules=require('campaign.map_rules')
local budget=require('campaign.wave_budget')
local units=require('campaign.brood_units')
local technology=require('campaign.brood_technology')
local deaths=require('campaign.death_memory')
local turret_cover=require('field.turret_cover')
local turret_fire=require('campaign.turret_fire')
local roster=require('campaign.wave_roster')
local wave_log=require('campaign.wave_log')
local bases=require('field.bases')
local ordered=require('field.ordered')
local adaptation={}

-- Percent, and the beaten waves from which on it is reached.
local PERCENT={25,50,70,75,80,90}
local HEAVY={1.6,3,4.2,5.1,5.9,6.5}
local STEPS={easy={5.5,6.4,7,7.4,7.7,7.9},medium={2.8,5.5,6.5,7.1,7.5,7.8},hard=HEAVY,nightmare=HEAVY}
-- The ticks a base stays on the step before it climbs to that of the percent: ever fewer. On Nightmare
-- about a third of them.
local CLIMB={[25]=0,[50]=14400,[70]=10800,[75]=5400,[80]=4800,[90]=4200}
local HASTE={nightmare=.35}
adaptation.climb=CLIMB
local COUNTS,LEAVES,JOINS,FAIR=0.15,0.10,50,50
-- The lessons weigh as much in the mix at a target as the deaths of this part of a wave.
local PRIOR=0.25
-- The turrets so near to its target count for the end of a wave.
local SUSPECT_TILES=96
-- At least and at most so many exchanges in a tick, and when all of a wave should be done.
local PER_TICK,DONE_TICKS={least=5,most=15},300
local LATE_TICKS,VIEW_TILES=600,64
-- One base hears its neighbours every so many ticks, and again after so long. A wave that leaves waits
-- so long for the first time its base hears them.
local HEAR_EVERY,HEARD_TICKS,HEAR_WAIT=6,1800,120

local function state()
  local s=storage.fed_adaptation
  if not s then
    s={leaving={},queue={},asked={},exchanged={},hatched={}}
    storage.fed_adaptation=s
  end
  return s
end

local function distance(a,b) return (a.x-b.x)^2+(a.y-b.y)^2 end

-- The standing turrets of the book whose ground the way to the place enters. Where it knows none there, or
-- no way, those around the place.
local function in_the_way(book,path,place)
  local standing,near={},{}
  for _,d in ipairs(book.defenses) do
    if bases.standing(d) then standing[#standing+1]=d end
  end
  local met=path and turret_cover.near_walk(standing,path,0) or {}
  if met[1] then return met end
  for _,d in ipairs(standing) do
    if distance(d.position,place)<=SUSPECT_TILES^2 then near[#near+1]=d end
  end
  return near
end

-- The shares of the damage types that the turrets fire which the base knows on the way to the place, or none
-- where it knows no turret.
function adaptation.suspects(book,path,place,tick)
  local shots,sums,total={},{},0
  for _,d in ipairs(place and in_the_way(book,path,place) or {}) do
    local proto=prototypes.entity[d.name]
    if proto then
      local shot=shots[d.name] or turret_fire.of(book,d.name,proto,tick)
      shots[d.name]=shot
      for _,hit in ipairs(shot.raw>0 and shot.hits or {}) do
        local dealt=shot.per_second*hit.amount/shot.raw
        sums[hit.type],total=(sums[hit.type] or 0)+dealt,total+dealt
      end
    end
  end
  for kind,dealt in pairs(sums) do sums[kind]=total>0 and dealt/total or nil end
  return sums
end

local function add(sums,more)
  for kind,waves in pairs(more) do sums[kind]=(sums[kind] or 0)+waves end
end

-- The base will need the lessons of those that a messenger of it reaches: it hears them soon, unless it
-- did a short while ago. Asked when it buys a clutch, when a wave gathers and when one leaves.
function adaptation.ask(base,tick)
  local options=map_rules.get()
  if not (base and options and options.adaptation and budget.rules(options).relay_radius) then return end
  if base.heard and tick-base.heard.tick<HEARD_TICKS then return end
  local asked=state().asked
  for _,id in ipairs(asked) do
    if id==base.id then return end
  end
  asked[#asked+1]=base.id
end

-- The next base that asked hears its neighbours. On a large map finding them takes some milliseconds.
local function hear(asked,radius,tick)
  if tick%HEAR_EVERY~=0 or not asked[1] then return end
  local s=storage.fed_combat
  local base=bases.get(s,table.remove(asked,1))
  if not (base and radius) then return end
  local sums={}
  for _,link in ipairs(bases.links(s,base,radius,tick)) do add(sums,deaths.lessons(bases.get(s,link.base).book)) end
  base.heard={tick=tick,lessons=sums}
end

-- How many beaten waves of the base, and of those it heard, each type killed.
local function lessons(base,rules)
  local sums=deaths.lessons(base.book)
  if rules.relay_radius and base.heard then add(sums,base.heard.lessons) end
  return sums
end

local function sum(list)
  local total=0
  for _,kind in ipairs(ordered.keys(list)) do total=total+list[kind] end
  return total
end

-- The highest step of the beaten waves; 0 below the first.
local function step_of(steps,waves)
  local percent=0
  for i,from in ipairs(steps) do
    if waves>=from then percent=PERCENT[i] end
  end
  return percent
end

-- The step the base has reached against the type, on its way to the given one. It climbs one at a time, however
-- long nobody asked.
local function climb(book,kind,step,rules,tick)
  local at=book.climbed[kind] or {step=0,tick=tick}
  if step<at.step then at={step=step} end
  for _,percent in ipairs(PERCENT) do
    if percent>at.step and percent<=step then
      if tick-at.tick<math.floor(CLIMB[percent]*(HASTE[rules.difficulty] or 1)+.5) then break end
      at={step=percent,tick=tick}
    end
  end
  -- Its time runs only while there is a higher step to climb to.
  if at.step==step then at.tick=tick end
  book.climbed[kind]=at
  return at.step
end

-- The defence at the target's sector, or that of all the base fought without one:
-- {kind=, share= of the damage there, step=the percent the base has reached against it} for each kind that
-- counts, the highest step first, then the largest share. Nil while it learned nothing.
local function defence(s,base,sector,rules,tick)
  local book=base.book
  local learned=lessons(base,rules)
  local known=sum(learned)
  book.climbed=book.climbed or {}
  for _,kind in ipairs(ordered.keys(book.climbed)) do
    if not learned[kind] then book.climbed[kind]=nil end
  end
  if known<=0 then return end
  local wave=budget.target_slots(rules,game.forces.enemy.get_evolution_factor(game.surfaces.nauvis))
  local here=sector and deaths.by_type(s,base.id,sector,tick) or {}
  local prior=PRIOR*wave/known
  local dead=sum(here)+PRIOR*wave
  local reach=step_of(STEPS[rules.difficulty],known)
  local place=book.deaths and book.deaths[sector] or book
  local before,found=place.counted or {},{}
  place.counted={}
  for _,kind in ipairs(ordered.keys(learned)) do
    local share=((here[kind] or 0)+prior*learned[kind])/dead
    if share>=(before[kind] and LEAVES or COUNTS) then
      place.counted[kind]=true
      local most=reach>FAIR and not technology.has_answer(kind) and FAIR or reach
      found[#found+1]={kind=kind,share=share,step=climb(book,kind,most,rules,tick)}
    end
  end
  table.sort(found,function(a,b)
    if a.step~=b.step then return a.step>b.step end
    if a.share~=b.share then return a.share>b.share end
    return a.kind<b.kind
  end)
  return found
end

-- The highest step a player lets so many kinds have.
local function cap(highest,kinds) return highest[math.min(3,math.max(1,kinds))] end

-- Those of the kinds that the wave answers: the ones that joined, or all while none has.
local function joined(kinds,highest)
  local list={}
  for _,row in ipairs(kinds) do
    if row.step>=math.min(JOINS,cap(highest,#list+1)) then list[#list+1]=row end
  end
  return list[1] and list or kinds
end

-- How much of the damage there the set stops at the step: the shares of its kinds times the percent.
local function stopped(set,step,kinds)
  local sum=0
  for _,row in ipairs(kinds) do
    if units.holds(set,row.kind) then sum=sum+row.share*step end
  end
  return sum
end

-- What every animal resists in a wave of the base for the sector, or for no place it knows:
-- {against=the set of damage types, step=percent, kinds=the defence there}. Step 0 is plain animals. Nil
-- where the base has nothing to say.
function adaptation.plan(s,base,sector,tick)
  local options=map_rules.get()
  if not (base and options and options.adaptation) then return end
  local rules=budget.rules(options)
  local highest=options.resistances[rules.difficulty]
  local kinds=defence(s,base,sector,rules,tick)
  if not kinds then return end
  local answered,held=joined(kinds,highest),{}
  for _,row in ipairs(answered) do
    if units.holds('all',row.kind) then held[#held+1]=row end
  end
  -- What no turret and no ammunition deals counts as a kind, but no unit resists it.
  local step=held[1] and math.min(held[math.min(3,#held)].step,cap(highest,#answered)) or 0
  if step==0 then return {step=0,kinds=kinds} end
  local set=held[3] and 'all' or units.set_of{held[1].kind,held[2] and held[2].kind}
  if not units.is_set(set) then set='all' end
  return {against=set,step=step,kinds=kinds}
end

-- The unit that takes the place of the named one in a wave with the answer: itself where it stops as much.
local function resisting(name,answer)
  local function stops(unit)
    local row=units.row(unit)
    return row and row.against and stopped(row.against,row.step,answer.kinds) or 0
  end
  local fresh=units.against(units.parent(name),answer.against,answer.step)
  return stops(fresh)>stops(name) and fresh or name
end

local function count(list,name)
  local row=units.row(name)
  if not (row and row.against) then return end
  local steps=list[row.against] or {}
  list[row.against]=steps
  steps[row.step]=(steps[row.step] or 0)+1
end

-- The units that hatch from the eggs left in the base's clutch.
function adaptation.hatchlings(s,base,job,tick)
  local names,answer={},adaptation.plan(s,base,nil,tick)
  for i=1,job.remaining do names[i]=answer and resisting(job.units[i],answer) or job.units[i] end
  return names
end
function adaptation.hatched(name) count(state().hatched,name) end

-- The wave sets out for the sector, or for no place it knows, and is planned in one of the next ticks.
function adaptation.leaves(wave,sector,tick)
  local options=map_rules.get()
  if not (options and options.adaptation) then return end
  adaptation.ask(bases.get(storage.fed_combat,wave.base),tick)
  table.insert(state().leaving,{tick=tick,wave=wave,sector=sector})
end

-- Plans the first wave that left and need not wait for what its base hears: those of it that do not
-- resist what its answer says queue for their exchange. One the base has no lesson for goes as it is.
local function plan_next(q,radius,tick)
  local s=storage.fed_combat
  for i,row in ipairs(q.leaving) do
    local base=bases.get(s,row.wave.base)
    if not (base and radius) or base.heard or tick-row.tick>=HEAR_WAIT then
      table.remove(q.leaving,i)
      local answer=row.wave.group.valid and adaptation.plan(s,base,row.sector,tick)
      if not answer then return end
      local rows={}
      for _,unit in ipairs(roster.units(row.wave)) do
        local name=resisting(unit.name,answer)
        if name~=unit.name then rows[#rows+1]={unit=unit,name=name} end
      end
      if rows[1] then table.insert(q.queue,{tick=row.tick,rows=rows}) end
      return
    end
  end
end

local function in_view(unit)
  for _,player in pairs(game.connected_players) do
    local character=player.character
    if character and character.surface==unit.surface and distance(character.position,unit.position)<=VIEW_TILES^2 then return true end
  end
  return false
end

-- Puts a unit of the name in the place of a wave's member.
local function exchange(unit,name)
  local wave=roster.of(unit)
  if not wave or in_view(unit) then return end
  local old=unit.name
  local group,number=unit.commandable.parent_group,unit.unit_number
  local fresh=unit.surface.create_entity{name=name,position=unit.position,force=unit.force,raise_built=true}
  if not (fresh and fresh.valid) then return end
  fresh.orientation=unit.orientation
  fresh.health=fresh.max_health*unit.get_health_ratio()
  -- The wave tracks the new one before the engine tells of it, and the old one no more: its slots stay.
  wave.members[fresh.unit_number],wave.members[number]=fresh,nil
  units.stand_in(fresh,unit)
  group.add_member(fresh)
  unit.destroy{raise_destroy=true}
  count(state().exchanged,name)
  wave_log.adapted(wave,old,name)
end

-- As many exchanges as it takes in this tick for each wave to be done DONE_TICKS after it left.
local function due(queue,tick)
  local waiting,left=0,DONE_TICKS
  for _,batch in ipairs(queue) do waiting,left=waiting+#batch.rows,math.min(left,DONE_TICKS-(tick-batch.tick)) end
  return math.max(PER_TICK.least,math.min(PER_TICK.most,math.ceil(waiting/math.max(1,left))))
end

-- Nobody waits for an exchange any more. One that is not done costs nothing.
function adaptation.stop()
  local q=storage.fed_adaptation
  if q then q.leaving,q.queue,q.asked={},{},{} end
end

-- A mod may have gone, and its type of damage and the units against it with it: the engine knows neither.
function adaptation.migrate()
  adaptation.stop()
  local known=storage.fed_combat and storage.fed_combat.bases
  for _,id in ipairs(ordered.keys(known)) do
    local base=known[id]
    base.heard=nil
    deaths.drop_unknown_types(base.book)
  end
end

-- Every tick: one base hears its neighbours, one wave that left is planned, and the next animals are
-- exchanged, one of each wave in turn. With the setting off nobody is any more.
function adaptation.work(tick)
  local q=storage.fed_adaptation
  if not q or not (q.leaving[1] or q.queue[1] or q.asked[1]) then return end
  local options=map_rules.get()
  if not (options and options.adaptation) then return adaptation.stop() end
  local radius=budget.rules(options).relay_radius
  hear(q.asked,radius,tick)
  plan_next(q,radius,tick)
  local queue=q.queue
  for _=1,due(queue,tick) do
    local batch=table.remove(queue,1)
    if not batch then return end
    if tick-batch.tick<=LATE_TICKS then
      local row=table.remove(batch.rows)
      if batch.rows[1] then queue[#queue+1]=batch end
      if row.unit.valid then exchange(row.unit,row.name) end
    end
  end
end

-- How many units were exchanged and hatched against each set of types and step, and how many wait: of a wave
-- that is not planned yet all.
function adaptation.status()
  local s=storage.fed_adaptation or {leaving={},queue={},exchanged={},hatched={}}
  local waiting=0
  for _,batch in ipairs(s.queue) do waiting=waiting+#batch.rows end
  for _,row in ipairs(s.leaving) do waiting=waiting+table_size(row.wave.members) end
  return {exchanged=s.exchanged,hatched=s.hatched,waiting=waiting}
end

return adaptation
