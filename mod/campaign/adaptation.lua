-- The enemy adapts to the damage that kills it. The data stage made units that resist one damage
-- type each, in steps (adapted_prototypes); this module says how many of a wave are such units, of
-- which type and step, and puts them in the place of their parents. Map setting fed-adaptation.
--
-- * Learning: what a type of damage killed goes into the lessons of the base (death_memory), in
--   slots, as survivors tell it. Of a wave nobody came back from, the base knows how many it lost
--   and shares them out by the fire of the turrets it knows around that place (suspects). The
--   lessons fade slowly. Those of the bases that a messenger reaches count as well, by NEIGHBOURS.
-- * Step: the lessons in waves of the present target size. Each further step takes fewer deaths
--   than the one before (STEPS), so that a defence of one kind fails faster and faster.
-- * Kinds of defence: the types that kill at the target, each with at least KIND_SHARE of the dead.
--   Until enough died there the lessons fill in for it. The more kinds, the lower the highest
--   step (HIGHEST): guns alone are answered to the full, a mixed line holds.
-- * Fairness: more than FAIR percent only while every hostile force can build a turret that deals
--   another type (brood_technology). Small animals have no higher step at all.
-- * Who: as many of a wave as the share of each type says. A bought clutch hatches so already.
--   The rest is exchanged as the wave sets out, PER_TICK in a tick in all, with its place, health,
--   group and place in the stock; not where a player could watch it, nor so late that the wave is far away.
--
-- storage.fed_adaptation = {queue={{tick=, rows={{unit=, name=}}}}, exchanged={[type]={[step]=n}},
-- hatched={[type]={[step]=n}}}
local map_rules=require('campaign.map_rules')
local budget=require('campaign.wave_budget')
local units=require('campaign.brood_units')
local technology=require('campaign.brood_technology')
local deaths=require('campaign.death_memory')
local turret_fire=require('campaign.turret_fire')
local roster=require('campaign.wave_roster')
local wave_log=require('campaign.wave_log')
local bases=require('field.bases')
local ordered=require('field.ordered')
local adaptation={}

-- Percent, and the lost waves from which on it is reached.
local STEPS={{percent=25,from=0.45},{percent=50,from=0.8},{percent=70,from=1.05},{percent=80,from=1.2},{percent=90,from=1.3}}
-- The highest step against one, two, and three or more kinds of defence.
local HIGHEST={easy={25,25,0},medium={50,50,25},hard={80,70,50},nightmare={90,80,70}}
local KIND_SHARE,FAIR,NEIGHBOURS=0.15,50,0.5
-- The lessons weigh as much in the mix at a target as the deaths of this part of a wave.
local PRIOR=0.25
-- The turrets so near to its target count for the end of a wave.
local SUSPECT_TILES=96
local PER_TICK,LATE_TICKS,VIEW_TILES=5,600,64

local function state()
  local s=storage.fed_adaptation
  if not s then
    s={queue={},exchanged={},hatched={}}
    storage.fed_adaptation=s
  end
  return s
end

local function distance(a,b) return (a.x-b.x)^2+(a.y-b.y)^2 end

-- The shares of the damage types that the standing turrets of the book around the place fire, or
-- none where it knows no turret.
function adaptation.suspects(book,place,tick)
  local shots,sums,total={},{},0
  for _,d in ipairs(place and book.defenses or {}) do
    local proto=bases.standing(d) and distance(d.position,place)<=SUSPECT_TILES^2 and prototypes.entity[d.name]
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

-- What the base and those that a messenger of it reaches lost to each type, in slots.
local function lessons(s,base,tick,rules)
  local sums=deaths.lessons(base.book,tick)
  for _,link in ipairs(rules.relay_radius and bases.links(s,base,rules.relay_radius,tick) or {}) do
    for kind,n in pairs(deaths.lessons(bases.get(s,link.base).book,tick)) do sums[kind]=(sums[kind] or 0)+n*NEIGHBOURS end
  end
  return sums
end

local function sum(list)
  local total=0
  for _,kind in ipairs(ordered.keys(list)) do total=total+list[kind] end
  return total
end

-- The highest step of the lost waves, no higher than the given percent; 0 below the first.
local function step_of(waves,most)
  local percent=0
  for _,step in ipairs(STEPS) do
    if waves>=step.from and step.percent<=most then percent=step.percent end
  end
  return percent
end

-- How the base answers the defence at the target's sector, or that of all it fought without one:
-- {kind=, share= of the wave, step=percent} for each kind of defence, the largest share first.
function adaptation.plan(s,base,sector,tick)
  local options=map_rules.get()
  if not (base and options and options.adaptation) then return {} end
  local rules=budget.rules(options)
  local learned=lessons(s,base,tick,rules)
  local known=sum(learned)
  if known<=0 then return {} end
  local wave=budget.target_slots(rules,game.forces.enemy.get_evolution_factor(game.surfaces.nauvis))
  local here=sector and deaths.by_type(s,base.id,sector,tick) or {}
  local prior=PRIOR*wave/known
  local dead=sum(here)+PRIOR*wave
  local plan={}
  for _,kind in ipairs(ordered.keys(learned)) do
    local share=((here[kind] or 0)+prior*learned[kind])/dead
    if share>=KIND_SHARE then plan[#plan+1]={kind=kind,share=share} end
  end
  local most=HIGHEST[rules.difficulty][math.min(3,math.max(1,#plan))]
  for _,row in ipairs(plan) do
    row.step=step_of(learned[row.kind]/wave,most)
    if row.step>FAIR and not technology.has_answer(row.kind) then row.step=FAIR end
  end
  table.sort(plan,function(a,b) return a.share>b.share or a.share==b.share and a.kind<b.kind end)
  return plan
end

-- The names of the units as the plan wants them. One that resists a type of the plan keeps to it. The
-- others take turns between the types and none, so that each has its share of every kind of unit.
local function wanted(names,plan)
  local quota,given,result,rest={},{},{},{}
  local plain=#names
  for k,row in ipairs(plan) do
    quota[k],given[k]=row.step>0 and math.floor(#names*row.share+0.5) or 0,0
    plain=plain-quota[k]
  end
  -- Rounding up may give away one too many.
  if plain<0 then quota[1],plain=quota[1]+plain,0 end
  local none=#plan+1
  quota[none],given[none]=plain,0
  local function place(i,k)
    given[k]=given[k]+1
    local parent=units.parent(names[i])
    result[i]=k==none and parent or units.against(parent,plan[k].kind,plan[k].step)
  end
  for i,name in ipairs(names) do
    local row,kept=units.row(name),nil
    for k,answer in ipairs(plan) do
      if row and row.against==answer.kind and given[k]<quota[k] then kept=k end
    end
    if kept then place(i,kept) else rest[#rest+1]=i end
  end
  for k=1,none do quota[k],given[k]=quota[k]-given[k],0 end
  for n,i in ipairs(rest) do
    local best,most
    for k=1,none do
      local due=quota[k]*n/#rest-given[k]
      if given[k]<quota[k] and (not best or due>most) then best,most=k,due end
    end
    place(i,best)
  end
  return result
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
  local names={}
  for i=1,job.remaining do names[i]=job.units[i] end
  local plan=adaptation.plan(s,base,nil,tick)
  return plan[1] and wanted(names,plan) or names
end
function adaptation.hatched(name) count(state().hatched,name) end

-- The wave sets out for the sector, or for no place it knows: those of it that are not what the
-- plan wants wait for their exchange. One the base has no lesson for goes as it is.
function adaptation.leaves(wave,sector,tick)
  local s=storage.fed_combat
  local plan=adaptation.plan(s,bases.get(s,wave.base),sector,tick)
  if not plan[1] then return end
  local members,names,rows=roster.units(wave),{},{}
  for i,unit in ipairs(members) do names[i]=unit.name end
  for i,name in ipairs(wanted(names,plan)) do
    if name~=names[i] then rows[#rows+1]={unit=members[i],name=name} end
  end
  if rows[1] then table.insert(state().queue,{tick=tick,rows=rows}) end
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
  wave_log.adapted(wave,name)
end

-- Every tick: the next exchanges, those of the wave that left first before the others.
function adaptation.work(tick)
  local queue=storage.fed_adaptation and storage.fed_adaptation.queue
  if not queue then return end
  for _=1,PER_TICK do
    local batch=queue[1]
    if not batch then return end
    local row=table.remove(batch.rows)
    if tick-batch.tick>LATE_TICKS or not batch.rows[1] then table.remove(queue,1) end
    if tick-batch.tick<=LATE_TICKS and row.unit.valid then exchange(row.unit,row.name) end
  end
end

-- How many units were exchanged and hatched against each type and step, and how many wait.
function adaptation.status()
  local s=storage.fed_adaptation or {queue={},exchanged={},hatched={}}
  local waiting=0
  for _,batch in ipairs(s.queue) do waiting=waiting+#batch.rows end
  return {exchanged=s.exchanged,hatched=s.hatched,waiting=waiting}
end

return adaptation
