-- Data stage only. The adapted units: for every biter and spitter of the nests, the Nightmare
-- tier included, one unit for each damage type that players can deal and each step of
-- resistance to it. Nothing changes a resistance in a running game, so the Director sends
-- these in place of their parents (campaign.adaptation).
--
-- * Which types: those that turrets and ammunition deal (turret_priors.loads), so a mod's own
--   damage type counts like the game's. The ones most turrets deal come first, at most
--   MOST_TYPES. A type that makes up less than PART of a shot is not what the shot is about.
-- * How much: the step in percent, or what the parent has where that is more; then there is no
--   such unit. Below the highest step a type that comes in many small hits, as from a gun or a laser, also
--   loses a flat part of each hit, the more the larger the animal: a share of the usual hit of that type, on
--   top of what the parent takes off. The highest step is hard enough by its percent alone. One heavy hit, as of a rocket, is not answered so, nor is fire, whose
--   tiny hits a flat part would undo as a whole.
-- * Small animals go no higher than SMALL_MOST: the first defences of a map must hold them.
-- * Everything else is the parent's as the final data stage has it. The mask colors lean to
--   the color of the type, the more the higher the step.
local roles=require("campaign.roles")
local prototypes_of_roles=require("campaign.role_prototypes")
local adapted={steps={25,50,70,80,90},most_types=10,small_most=50}

local PART=0.15
-- The share of a usual hit that the flat part takes off, by tier: so much for each percent of the highest step.
local FLAT={0,0.1,0.15,0.2,0.25}
-- Many small hits: at least one a second, of this size.
local OFTEN,SMALLEST,LARGEST=1,2,30

-- The colors of the game's damage types. A mod's type gets a hue of its own from its name.
local COLORS={physical={r=0.62,g=0.68,b=0.75},laser={r=1,g=0.25,b=0.3},fire={r=1,g=0.5,b=0.1},
  explosion={r=0.95,g=0.82,b=0.25},electric={r=0.3,g=0.62,b=1},poison={r=0.62,g=0.35,b=0.8},
  acid={r=0.55,g=0.85,b=0.2},impact={r=0.6,g=0.42,b=0.28}}

local function color_of(kind)
  if COLORS[kind] then return COLORS[kind] end
  local sum=0
  for i=1,#kind do sum=(sum*31+kind:byte(i))%360 end
  local function channel(shift) return 0.6+0.35*math.cos(math.rad(sum+shift)) end
  return {r=channel(0),g=channel(240),b=channel(120)}
end

local function mixed(a,b,share)
  return {r=a.r+(b.r-a.r)*share,g=a.g+(b.g-a.g)*share,b=a.b+(b.b-a.b)*share}
end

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
  for i=#list,adapted.most_types+1,-1 do list[i]=nil end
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

local function build(raw,parent,tier,kind,step,hit)
  local unit=table.deepcopy(parent)
  unit.name="fed-adapted-"..parent.name.."-"..kind.."-"..step
  unit.resistances=unit.resistances or {}
  local entry=entry_of(unit.resistances,kind)
  if not entry then
    entry={type=kind}
    unit.resistances[#unit.resistances+1]=entry
  end
  entry.percent=step
  local highest=adapted.steps[#adapted.steps]
  local flat=hit and step<highest and hit*FLAT[tier]*step/highest or 0
  entry.decrease=(entry.decrease or 0)+math.floor(flat*10+0.5)/10
  unit.localised_name={"fed-adapted.name",parent.localised_name or {"entity-name."..parent.name},
    -- A mod need not name its type for the player.
    raw["damage-type"][kind].localised_name or {"?",{"damage-type-name."..kind},kind},tostring(step)}
  unit.order=(parent.order or "").."-"..kind.."-"..step
  -- Some hundred of them would bury the enemies of the Factoriopedia: it shows the parent.
  unit.hidden_in_factoriopedia=true
  unit.factoriopedia_alternative=parent.name
  local tone,share=color_of(kind),0.35+0.35*step/100
  local function lean(tint) return mixed(tint,tone,share) end
  prototypes_of_roles.paint(unit.run_animation,lean)
  prototypes_of_roles.paint(unit.attack_parameters.animation,lean)
  prototypes_of_roles.tint_icons(unit,mixed({r=1,g=1,b=1},tone,share))
  return unit
end

-- The adapted units for data:extend, and what each is by name: {parent=, against=, step=}.
function adapted.build(raw,loads)
  local list,variants={},{}
  for _,row in ipairs(types_of(raw,loads)) do
    local hit=usual(row.hits)
    for _,role in ipairs{"biter","spitter"} do
      for tier=1,5 do
        local parent=raw.unit[roles.name(role,tier)]
        local own=parent and entry_of(parent.resistances or {},row.kind)
        for _,step in ipairs(adapted.steps) do
          if parent and step>(own and own.percent or 0) and (tier>1 or step<=adapted.small_most) then
            local unit=build(raw,parent,tier,row.kind,step,hit)
            list[#list+1]=unit
            variants[unit.name]={parent=parent.name,against=row.kind,step=step}
          end
        end
      end
    end
  end
  return list,variants
end

return adapted
