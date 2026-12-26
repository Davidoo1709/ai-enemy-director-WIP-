-- What an admin, or another mod, may ask of the Director (interface/admin_commands). Each order works through the rules the
-- colonies play by anyway and opens no second path:
--
-- * attack: the building nearest to the place becomes a card of the bases nearest to it, as many as the difficulty lets run fronts,
--   and the first target of their next wave (intelligence.order_strike). Those that have a clutch, or for which the bank can pay
--   one, strike now (wave_cycle.order_strike).
-- * hunt: the waves that are out go for the player (wave_hunt.want), and the bases strike where he stands.
-- * scout: the next free scout looks at the place (intelligence.ordered_scout), paid like any other.
-- * credits, pause and calm change the bank, its wait and what the bases know.
--
-- Whoever calls has checked the arguments. An order returns true, or nil when it could not be given, and a text that says what comes of it.
local adaptation=require('campaign.adaptation')
local map_rules=require('campaign.map_rules')
local budget=require('campaign.wave_budget')
local cycle=require('campaign.wave_cycle')
local waves=require('campaign.waves')
local wave_hunt=require('campaign.wave_hunt')
local targets=require('campaign.wave_targets')
local engagements=require('field.engagements')
local contacts=require('field.contact_map')
local intelligence=require('field.intelligence')
local bases=require('field.bases')
local ordered=require('field.ordered')
local prey=require('field.prey')
local orders={radius=32}

-- The situations in which the Director commands nothing (waves.situation).
local OFF={disabled=true,recruitment=true,peaceful=true,reference=true}

local function minutes(ticks) return math.ceil(ticks/3600) end
local function whole(value) return math.floor(value+0.5) end

-- The Director commands no wave on this map now: the text that says so.
local function off(tick)
  local now=waves.situation(map_rules.get(),tick)
  if OFF[now] then return {'fed-admin.off',{'fed-panel.state-'..now}} end
end

local function rules_now() return budget.rules(map_rules.get()) end

-- Why no own attack may leave now, or nil: a pause of an admin, the wait for the first attack, or the day.
local function held(rules,tick)
  local state=storage.fed_director
  if budget.held(state,tick) then return {'fed-admin.held',minutes(state.grace_until-tick)} end
  local now=budget.wave_rules(state,rules,tick)
  if now.early then return {'fed-admin.early'} end
  if now.by_day then return {'fed-admin.by-day'} end
end

function orders.status(tick)
  local state,rules,s=storage.fed_director,rules_now(),engagements.state()
  local now,out=waves.situation(map_rules.get(),tick)
  local known,aware=0,0
  for _,id in ipairs(ordered.keys(s.bases)) do
    known=known+1
    if targets.known(s,id,tick) then aware=aware+1 end
  end
  local text={'fed-admin.status',{'string-mod-setting.fed-difficulty-'..rules.difficulty},{'fed-panel.state-'..now},state.credits,
    budget.cap(state,rules),out,known,aware}
  local waits=not OFF[now] and held(rules,tick)
  return true,waits and {'',text,' ',waits} or text
end

function orders.credits(amount,tick)
  local state,rules=storage.fed_director,rules_now()
  budget.grant(state,rules,tick,amount)
  return true,{'fed-admin.credits',state.credits,budget.cap(state,rules)}
end

function orders.attack(p,tick)
  local no=off(tick)
  if no then return nil,no end
  local rules,s=rules_now(),engagements.state()
  no=held(rules,tick)
  if no then return nil,no end
  local near=bases.nearest(s,p,rules.front_limit)
  if not near[1] then return nil,{'fed-admin.no-base'} end
  local building=contacts.building_near(bases.nests(s,near[1])[1],p,orders.radius)
  if not building then return nil,{'fed-admin.no-building',orders.radius} end
  local ids={}
  for i,base in ipairs(near) do
    intelligence.order_strike(s,base,building,tick)
    ids[i]=base.id
  end
  local at=building.position
  local place,name={'fed-admin.place',whole(at.x),whole(at.y)},building.localised_name
  local strike=cycle.order_strike(s,ids,tick,rules)
  if strike>0 then return true,{'fed-admin.attack',strike,name,place} end
  local credits,price=storage.fed_director.credits,cycle.strike_price(rules)
  if credits>=price then return true,{'fed-admin.attack-next',name,place} end
  local later={'fed-admin.attack-later',name,place,credits,price}
  -- A base that buys no wave of its own needs the order for it.
  return true,rules.own_cycle and later or {'',later,' ',{'fed-admin.credits-alone'}}
end

function orders.hunt(name,tick)
  local no=off(tick)
  if no then return nil,no end
  local index=prey.named(name)
  if not index then return nil,{'fed-admin.no-player',name} end
  local body
  for _,row in ipairs(prey.all()) do
    if row.index==index then body=row.character end
  end
  if not body then return nil,{'fed-admin.not-on-foot',name} end
  if not wave_hunt.want(index,tick) then return nil,{'fed-admin.no-hunt'} end
  local _,strike=orders.attack(body.position,tick)
  return true,{'',{'fed-admin.hunt',name},' ',strike}
end

function orders.scout(p,tick)
  local no=off(tick)
  if no then return nil,no end
  local state,s=storage.fed_director,engagements.state()
  if budget.held(state,tick) then return nil,{'fed-admin.held',minutes(state.grace_until-tick)} end
  if not bases.nearest(s,p,1)[1] then return nil,{'fed-admin.no-base'} end
  s.scout_order={position={x=p.x,y=p.y},tick=tick}
  return true,{'fed-admin.scout',{'fed-admin.place',whole(p.x),whole(p.y)}}
end

function orders.pause(count,tick)
  budget.hold(storage.fed_director,tick+count*3600)
  return true,{'fed-admin.pause',count}
end

function orders.resume(tick)
  local state=storage.fed_director
  if not budget.held(state,tick) then return nil,{'fed-admin.not-held'} end
  budget.hold(state,tick)
  return true,{'fed-admin.resume'}
end

function orders.calm(tick)
  local state,s=storage.fed_director,engagements.state()
  budget.grant(state,rules_now(),tick,-math.huge)
  for _,id in ipairs(ordered.keys(s.bases)) do intelligence.calm(s.bases[id]) end
  s.scout_order=nil
  cycle.calm()
  adaptation.stop()
  wave_hunt.want(nil,tick)
  return true,{'fed-admin.calm'}
end

return orders
