-- Data stage only. The adapted units: every biter and spitter of the nests, the Nightmare tier
-- included, once more for each set of damage types it may resist and each step of resistance.
-- Nothing changes a resistance in a running game, so the Director sends these in place of their
-- parents (campaign.adaptation).
--
-- * Which types: those that turrets and ammunition deal (turret_priors.loads), so a mod's own
--   damage type counts like the game's. A type that makes up less than PART of a shot is not what
--   the shot is about.
-- * Which sets: each type alone, each pair, and all of them together, each at every step a player can
--   set (campaign.map_rules). Only the MOST_PAIRED types that most turrets deal are resisted in pairs, as
--   these grow with the square: five types make up to 832 units. Alone these are resisted, and any other that
--   a turret deals, MOST_ALONE at most, 52 units for each. The set of all holds every type.
-- * How much: the step in percent against every type of the set, or what the parent has where that
--   is more. A unit that would resist nothing better than its parent is not made. A type that comes in
--   many small hits, as from a gun or a laser, also loses a flat part of each hit, the more the larger
--   the animal: a share of the usual hit of that type, on top of what the parent takes off. One heavy
--   hit, as of a rocket, is not answered so, nor is fire, whose tiny hits a flat part would undo as a
--   whole. From HARD on, the highest step of Nightmare for a set of this size, the percent alone is
--   hard enough.
-- * Small animals go no higher than SMALL_MOST: the first defences of a map must hold them.
-- * Everything else is the parent's as the final data stage has it, its look included. The name says
--   what the animal resists.
local roles=require("campaign.roles")
local units=require("campaign.brood_units")
local adapted={steps={25,50,70,75,80,90},most_paired=5,most_alone=10,small_most=50}

local PART=0.15
-- The share of a usual hit that the flat part takes off at FULL percent, by tier; less at a lower step.
local FLAT,FULL={0,0.1,0.15,0.2,0.25},90
-- The step without a flat part, of one type, a pair and all.
local HARD={90,80,75}
-- Many small hits: at least one a second, of this size.
local OFTEN,SMALLEST,LARGEST=1,2,30

-- The damage types to resist, the one most turrets deal first, then the one most ammunition
-- deals (ties by name): {kind=, hits={the single hits of its many small ones}}.
local function types_of(raw,loads)
  local rows,list={},{}
  for _,load in ipairs(loads) do
    local total=0
    for _,sum in pairs(load.types) do total=total+sum.amount end
    for kind,sum in pairs(load.types) do
      if sum.amount>=PART*total and raw["damage-type"][kind] then
        local row=rows[kind]
        if not row then
          row={kind=kind,turrets={},guns=0,rounds=0,hits={}}
          rows[kind]=row
          list[#list+1]=row
        end
        row.rounds=row.rounds+1
        if load.turret then
          if not row.turrets[load.turret.name] then row.turrets[load.turret.name],row.guns=true,row.guns+1 end
          if sum.often>=OFTEN and sum.hit>=SMALLEST and sum.hit<=LARGEST then row.hits[#row.hits+1]=sum.hit end
        end
      end
    end
  end
  table.sort(list,function(a,b)
    if a.guns~=b.guns then return a.guns>b.guns end
    if a.rounds~=b.rounds then return a.rounds>b.rounds end
    return a.kind<b.kind
  end)
  return list
end

-- The sets of the damage types, given with the most common first, so many of which turrets deal:
-- {name=, kinds=, hard=}.
function adapted.sets(kinds,of_turrets)
  local list={}
  local function add(name,of,size) list[#list+1]={name=name,kinds=of,hard=HARD[size]} end
  local most=math.min(#kinds,adapted.most_paired)
  for i=1,math.max(most,math.min(of_turrets,adapted.most_alone)) do add(units.set_of{kinds[i]},{kinds[i]},1) end
  for i=1,most do
    for j=i+1,most do add(units.set_of{kinds[i],kinds[j]},{kinds[i],kinds[j]},2) end
  end
  add("all",kinds,3)
  return list
end

-- The usual one of the small hits: the middle one, the smaller of two. Nil without any.
local function usual(hits)
  table.sort(hits)
  return hits[math.ceil(#hits/2)]
end

local function entry_of(list,kind)
  for _,entry in ipairs(list) do
    if entry.type==kind then return entry end
  end
end

-- Whether the step is more than the parent has against one of the types.
local function better(parent,kinds,step)
  for _,kind in ipairs(kinds) do
    local own=entry_of(parent.resistances or {},kind)
    if step>(own and own.percent or 0) then return true end
  end
  return false
end

-- "physical 80%, laser 80%", or "all damage 75%". A mod need not name its type for the player.
local function resisted(raw,unit,set,step)
  if set.name=="all" then return {"fed-adapted.all",tostring(step)} end
  local text={""}
  for i,kind in ipairs(set.kinds) do
    text[#text+1]=i>1 and ", " or nil
    text[#text+1]={"fed-adapted.part",{"?",{"fed-damage-type."..kind},raw["damage-type"][kind].localised_name or {"damage-type-name."..kind},kind},
      tostring(entry_of(unit.resistances,kind).percent)}
  end
  return text
end

local function build(raw,parent,tier,set,step,hits)
  local unit=table.deepcopy(parent)
  local label=set.name:gsub("%+","-and-").."-"..step
  unit.name="fed-adapted-"..parent.name.."-"..label
  unit.resistances=unit.resistances or {}
  for _,kind in ipairs(set.kinds) do
    local entry=entry_of(unit.resistances,kind)
    if not entry then
      entry={type=kind}
      unit.resistances[#unit.resistances+1]=entry
    end
    entry.percent=math.max(step,entry.percent or 0)
    local flat=hits[kind] and step<set.hard and hits[kind]*FLAT[tier]*step/FULL or 0
    entry.decrease=(entry.decrease or 0)+math.floor(flat*10+0.5)/10
  end
  unit.localised_name={"fed-adapted.name",parent.localised_name or {"entity-name."..parent.name},resisted(raw,unit,set,step)}
  unit.order=(parent.order or "").."-"..label
  -- Some hundred of them would bury the enemies of the Factoriopedia: it shows the parent.
  unit.hidden_in_factoriopedia=true
  unit.factoriopedia_alternative=parent.name
  return unit
end

-- The adapted units for data:extend, what each is by name: {parent=, against=the name of its set, step=},
-- and the damage types of the set of all.
function adapted.build(raw,loads)
  local list,variants,kinds,hits,of_turrets={},{},{},{},0
  for i,row in ipairs(types_of(raw,loads)) do
    kinds[i],hits[row.kind]=row.kind,usual(row.hits)
    if row.guns>0 then of_turrets=i end
  end
  for _,set in ipairs(adapted.sets(kinds,of_turrets)) do
    for _,role in ipairs{"biter","spitter"} do
      for tier=1,5 do
        local parent=raw.unit[roles.name(role,tier)]
        for _,step in ipairs(adapted.steps) do
          if parent and better(parent,set.kinds,step) and (tier>1 or step<=adapted.small_most) then
            local unit=build(raw,parent,tier,set,step,hits)
            list[#list+1]=unit
            variants[unit.name]={parent=parent.name,against=set.name,step=step}
          end
        end
      end
    end
  end
  return list,variants,kinds
end

return adapted
