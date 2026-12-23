-- The colonies strike while a player is away at one of their nests (Hard and Nightmare).
--
-- * A raid is a character, a car, a tank or a spider that hits nests for more than 600 ticks, with no
--   more than 600 between two hits. Who destroys one nest goes on to the next, so hits near the last
--   place belong to the same raid, whatever base the nest is of. Turrets set down at a nest are none.
-- * The bases around help the attacked one (nest_help). Those farther away, as far as a messenger
--   walks (rules.relay_radius), hear of the raid, and nobody else does. One that is raided itself keeps
--   its clutch at home.
-- * Of these all that know a target leave now (wave_cycle.strike_now): a ready clutch does not wait,
--   and the bank buys as soon as it can pay the least clutch. At most one such blow leaves in
--   18,000 ticks.
local bases=require('field.bases')
local targets=require('campaign.wave_targets')
local cycle=require('campaign.wave_cycle')
local away={}

local RAIDERS={character=true,car=true,['spider-vehicle']=true}
local SERIOUS_TICKS,LULL_TICKS,NEAR=600,600,96
-- At most so many raids are followed at a time.
local RAIDS=8
local BLOW_TICKS=18000

local function near(a,b) return (a.x-b.x)^2+(a.y-b.y)^2<=NEAR^2 end

-- The attacker hit the nest, which sees it.
function away.note(s,nest,attacker,tick)
  local base=RAIDERS[attacker.type] and bases.of(s,nest)
  if not base then return end
  local p=nest.position
  s.raids=s.raids or {}
  for _,raid in ipairs(s.raids) do
    if tick-raid.last<=LULL_TICKS and near(raid.at,p) then
      raid.at,raid.last,raid.base={x=p.x,y=p.y},tick,base.id
      return
    end
  end
  if #s.raids<RAIDS then s.raids[#s.raids+1]={from=tick,last=tick,at={x=p.x,y=p.y},base=base.id} end
end

-- The ids of the bases that hear of the raid, neither help nor are raided themselves and know a target,
-- the nearest first.
local function hearers(s,raid,tick,rules)
  local base,ids=bases.get(s,raid.base),{}
  if not base then return ids end
  local busy={}
  for _,other in ipairs(bases.near(s,base,rules.help.radius)) do busy[other.id]=true end
  for _,other in ipairs(s.raids) do busy[other.base]=true end
  for _,link in ipairs(bases.links(s,base,rules.relay_radius,tick)) do
    if not busy[link.base] and targets.known(s,link.base,tick) then ids[#ids+1]=link.base end
  end
  return ids
end

-- Every 60 ticks, before the cycle: the raids that are over are forgotten, and one that lasts sends
-- the blow.
function away.update(s,tick,rules)
  for i=#(s.raids or {}),1,-1 do
    if tick-s.raids[i].last>LULL_TICKS then table.remove(s.raids,i) end
  end
  if not rules.own_cycle or rules.early or rules.by_day or tick-cycle.last_strike()<BLOW_TICKS then return end
  for _,raid in ipairs(s.raids or {}) do
    if raid.last-raid.from>SERIOUS_TICKS and cycle.strike_now(hearers(s,raid,tick,rules),tick,rules) then return end
  end
end

return away
