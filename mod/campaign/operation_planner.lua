-- The missions of the colonies (spec 5.9.3): code decides them, with or without a
-- host. Once per cycle (phase 2 of campaign.work_phases) it answers an attack on a
-- nest, else drafts what the bases could do and starts the first mission that may
-- leave now. Every attack is a commanded wave (spec 5.2.12): the planner starts
-- defense, reconnaissance, colony jobs and scout breeding, and never recruits idle
-- units for an attack.
--
-- * An attacker at a nest is met at once by every unit the nest can spare, on Medium and
--   above. The defense costs no credit. What other nests and the waves at home do about the
--   attack is decided beside it (campaign.nest_help).
-- * A draft has one place for reconnaissance, then building while room remains. A
--   long trip (a trail, an escort, a round or a trip along a power line) takes the reconnaissance place while one is available: short
--   scouts never reach a distant factory. Which one is told by one order (trip_order). A probe takes turns
--   with it, and while a long trip is out so do searches and messengers. A survey of the ground around a nest
--   waits until nobody offers a long trip. Competing missions rotate inside each pool on subsequent drafts, so
--   a permanent easy target cannot hide every other opportunity. When none of them
--   leaves, a nest breeds scouts while they are short.
-- * What holds missions back: front pacing, the last front, which colony jobs leave to
--   the defense on Hard and above until one runs, the unit limit, the bank and its recon
--   credits, the recon slots, and the garrison of each nest.
local contacts = require("field.contact_map")
local recruitment = require("field.recruitment")
local engagements = require("field.engagements")
local session = require("inference.map_session")
local intelligence = require("field.intelligence")
local missions = require("field.missions")
local colonies = require("campaign.colonies")
local kinds=require("campaign.mission_kinds")
local budget=require("campaign.wave_budget")
local brood=require("campaign.brood")
local origin_reports=require('field.origin_reports')
local funnel=require('field.funnel')
local bases=require('field.bases')
local planner = {}

-- Keep only aggregate counts. Targets, routes and entity references never enter this history.
local function review_window(s,tick)
  local start=tick-tick%600
  local rows=s.raid_reviews
  if not rows then rows={};s.raid_reviews=rows end
  local row=rows[#rows]
  if not row or row.start_tick~=start then
    if #rows==12 then table.remove(rows,1) end
    row={start_tick=start,scans=0}
    rows[#rows+1]=row
  end
  return row
end

local function count_reason(row,reason)
  row[reason]=(row[reason] or 0)+1
end

-- Reconnaissance has its own slots; colony jobs are fronts.
local function slot_class(v) return kinds.is_recon(v.kind) and 'recon' or 'front' end

local function slot_open(v,offer)
  if slot_class(v)=='recon' then return offer.recon_open==true end
  return not offer.front_gate
end

-- Whether a colony job may take a front. The offer keeps the last one for the defense; while a
-- nest is defended (every operation is a defense) it serves as that already, so whoever pokes
-- nests does not stop the colonies from growing.
local function building_open(s,offer)
  return offer.building_open or not offer.front_gate and next(s.operations)~=nil
end

-- The defense against the alarm's attacker: the group's id and its size.
local function defend(s,defense,tick)
  local nest,attacker=s.alarm.nest,s.alarm.attacker
  local id,count=engagements.defend(s,defense,tick,nest,attacker,true)
  if not id then return end
  session.assign(id,'defend:'..nest.unit_number..':'..attacker.unit_number,tick)
  s.alarm=nil
  return id,count
end

-- Whether the mission may leave now. A draft passes its memo
-- (intelligence.draft_memo) for base knowledge.
local function eligible(s,v,rules,tick,memo)
  if not contacts.is_nest(v.nest) or not v.nest.active or v.nest.surface.peaceful_mode
    or v.nest.surface.no_enemies_mode then return false end
  if v.kind=='colony' then return colonies.valid(v,tick,rules) end
  return rules.model_missions and intelligence.eligible(s,v,tick,rules,memo)
end

-- The one order of the long trips, or of the nests they leave from (list, each with its nest): a scouting credit
-- goes to the base that sent the fewest in the last 36,000 ticks, at a tie to one that knows no target that stands open, then to a trail
-- before a round and to a round before a trip along a power line, and then to the
-- first of the list. So a base that found something is not left without scouts, and no other one waits for good.
local later={round=1,line=2}
local function trip_order(s,tick,list)
  local known,rows={},{}
  for i,item in ipairs(list) do
    local base=bases.of(s,item.nest)
    local id=base and base.id or 0
    if not known[id] then
      local trips,open=intelligence.scouting(s,item.nest,tick)
      known[id]={trips=trips,open=open}
    end
    rows[i]={item=item,base=known[id],later=later[item.kind] or 0,index=i}
  end
  table.sort(rows,function(a,b)
    if a.base.trips~=b.base.trips then return a.base.trips<b.base.trips end
    if a.base.open~=b.base.open then return b.base.open end
    if a.later~=b.later then return a.later<b.later end
    return a.index<b.index
  end)
  local ordered={}
  for i,row in ipairs(rows) do ordered[i]=row.item end
  return ordered
end

-- The nest offers a long trip that may leave now.
local function offers_trip(s,nest,tick,rules,memo)
  for _,v in ipairs(intelligence.propose(s,nest,tick,rules,memo)) do
    if kinds.follows_trail(v.kind) and eligible(s,v,rules,tick,memo) then return true end
  end
  return false
end

-- Long scouting starts at the polluted nests on Medium and above: at the first in the order of the trips
-- that offers one. Nests alike take turns, so that no single one holds the place; a nest already in the window
-- or without a stocked scout passes it to the next.
local function scent_origin(account,s,tick,sighting,rules,memo)
  if rules.difficulty=='easy' then return end
  local scented,rows=budget.scent_origins(account,s,tick),{}
  for step=1,#scented do
    local slot=(account.scent_cursor+step-2)%#scented+1
    local e=scented[slot]
    if e~=sighting and brood.take_scout(e.nest) then rows[#rows+1]={nest=e.nest,entry=e,slot=slot} end
  end
  local chosen
  rows=trip_order(s,tick,rows)
  for _,row in ipairs(rows) do
    if offers_trip(s,row.nest,tick,rules,memo) then chosen=row break end
  end
  chosen=chosen or rows[1]
  if not chosen then return end
  account.scent_cursor=chosen.slot%#scented+1
  return chosen.entry
end

-- The nest from which scouts roam, where there is no polluted one.
local function roam_origin(account,s,tick,rules)
  local nest=budget.roam_nursery(account,s,tick,rules)
  return nest and s.nests[s.index[nest.unit_number]]
end

-- Give a recent industry sighting and the next polluted nest, or the one scouts roam from,
-- one place each in the normal four-nest window. The other places continue rotating, and an
-- unvisited origin gives no negative evidence about an otherwise live promise.
local function origins(s,tick,rules,memo)
  local entries={}
  -- An industry sighting is spent only on a draft with open fronts.
  local sighting
  if not rules.front_gate then sighting=origin_reports.take(s,tick) end
  if sighting then entries[#entries+1]=sighting end
  local scent=scent_origin(storage.fed_director,s,tick,sighting,rules,memo) or roam_origin(storage.fed_director,s,tick,rules)
  if scent and scent~=sighting then entries[#entries+1]=scent end
  for _=1,math.min(4,#s.nests) do
    if #entries==4 then break end
    local e=s.nests[s.offer]
    s.offer=s.offer%#s.nests+1
    if e~=sighting and e~=scent then entries[#entries+1]=e end
  end
  return entries,sighting~=nil
end

function planner.scout_nursery(tick,rules)
  return budget.scout_nursery(storage.fed_director,engagements.state(),tick,rules)
end

-- The turn of a place of the drafts of a window, or of the whole map, from 1.
local function turn(of,place)
  if not of then return 1 end
  of[place]=(of[place] or 0)+1
  return of[place]
end

-- A base's card searches go before the frontier surveys of its nests (ruling R4): a card
-- is searched only while it is current enough to report, and a frontier waits for nothing.
-- In one rotation with the surveys of four origin nests the searches came too late.
local function searches_first(s,recon)
  local searching={}
  for _,v in ipairs(recon) do
    local base=v.kind=='search' and bases.of(s,v.nest)
    if base then searching[base.id]=true end
  end
  if not next(searching) then return recon end
  local kept={}
  for _,v in ipairs(recon) do
    local base=v.frontier and bases.of(s,v.nest)
    if not (base and searching[base.id]) then kept[#kept+1]=v end
  end
  return kept
end

-- The candidate of the list that has the turn of the place, nil for an empty list. An empty
-- list takes no turn.
local function pick(list,of,place)
  if #list>0 then return list[(turn(of,place)-1)%#list+1] end
end

-- A scout is out on a long trip.
local function trip_out(s)
  for _,trip in pairs(s.missions or {}) do if kinds.follows_trail(trip.spec.kind) then return true end end
  return false
end

-- What takes turns with the long trips: what follows from a report of the base, while such a trip is out.
local function beside_trips(s,recon)
  local list={}
  for _,v in ipairs(trip_out(s) and recon or {}) do
    if not v.frontier then list[#list+1]=v end
  end
  return list
end

-- The missions the bases could start now, in the order they are tried: one for
-- reconnaissance, then up to three places with building. Reconnaissance takes its turns
-- over the drafts in which it is open and has a candidate: its slot opens once in 30
-- drafts, so a turn in every draft would come to the same candidate again and again.
-- The turn is one for the whole map: between two slots the window of nests moves on, so
-- a turn of its own for each window would take the first candidate of a window nobody
-- has drafted before, and on a map of many nests the probes, which stand last, would
-- never leave.
local function draft(s,offer,tick)
  local recon,trails,probes,roams,building={},{},{},{},{}
  local memo=intelligence.draft_memo()
  local review=review_window(s,tick)
  review.scans=review.scans+1
  if offer.defense_only then count_reason(review,"defense_only") end
  if #s.nests==0 then count_reason(review,"no_registered_origin") end
  local window=s.nests[s.offer]
  -- Whether a nest can send an ordinary unit as a scout: it is paid from
  -- recon credits, so one spare unit suffices whatever the bank holds.
  local spares={}
  local function spare(nest)
    local id=nest.unit_number
    if spares[id]==nil then
      spares[id]=offer.recon_open==true and recruitment.capacity(nest,1,offer.reserve and 3 or 2)>0
    end
    return spares[id]
  end
  -- Members of one base offer their base's missions under one identity.
  local offered_intel={}
  local checked_colonies={}
  local fronts_open=building_open(s,offer)
  local function colony_offers(nest)
    local id=nest.unit_number
    if checked_colonies[id] then return end
    checked_colonies[id]=true
    for _,spec in ipairs(colonies.propose(s,nest,tick,offer)) do
      if eligible(s,spec,offer,tick,memo) then building[#building+1]=spec end
    end
  end
  if not offer.defense_only or offer.model_missions then
    local entries,reported=origins(s,tick,offer,memo)
    if reported then count_reason(review,"recent_industry_sighting") end
    for _,e in ipairs(entries) do
      if contacts.is_nest(e.nest) and e.nest.active and not e.nest.surface.peaceful_mode and not e.nest.surface.no_enemies_mode then
        -- A base mission leaves from whichever member can send it, so every
        -- origin asks its base.
        for _,spec in ipairs(intelligence.propose(s,e.nest,tick,offer,memo)) do
          local first=not offered_intel[spec.id]
          offered_intel[spec.id]=true
          if first and slot_open(spec,offer) and eligible(s,spec,offer,tick,memo) then
            -- A trail or an escort carries the stocked scout its proposal
            -- required; other reconnaissance a stocked scout or a spare unit
            -- of the member it leaves from.
            if spec.kind=='roam' then roams[#roams+1]=spec
            elseif kinds.follows_trail(spec.kind) then trails[#trails+1]=spec
            elseif spare(spec.nest) or brood.take_scout(spec.nest) then
              local pool=spec.kind=='probe' and probes or recon
              pool[#pool+1]=spec
            end
          end
        end
        if fronts_open then colony_offers(e.nest) end
      else count_reason(review,"inactive_origin") end
    end
    if fronts_open and offer.model_missions and (offer.difficulty=="hard" or offer.difficulty=="nightmare") then
      for _=1,2 do
        local nest=colonies.next_origin(tick)
        if nest then colony_offers(nest) end
      end
    end
  end
  local round=turn(window,'draft_round')
  local scouting=#trails>0 and beside_trips(s,recon) or searches_first(s,recon)
  for _,last in ipairs{probes,roams} do
    for _,spec in ipairs(last) do scouting[#scouting+1]=spec end
  end
  local list={}
  if #trails>0 and (#scouting==0 or turn(s,'trip_turn')%2==1) then list[1]=trip_order(s,tick,trails)[1]
  else list[1]=pick(scouting,s,'recon_turn') end
  for pass=0,math.min(#building,3-#list)-1 do list[#list+1]=building[(round+pass-1)%#building+1] end
  return list
end

-- Starts the mission: the group's id and its size, or nil.
local function start(s,v,offer,tick)
  if v.kind=='colony' then return colonies.launch(v,offer,tick) end
  offer.garrison=offer.reserve and 3 or 2
  return missions.launch(s,v,offer,tick)
end

-- What leaves now: the party's id, its size and what it is booked as (recon, front or
-- defense). Without an offer nothing does; gate is why the fronts are closed.
function planner.launch(offer,tick,gate)
  local s=engagements.state()
  if gate then count_reason(review_window(s,tick),gate) end
  if not offer then return end
  if offer.defense and engagements.has_alarm(tick) then
    local id,count=defend(s,offer.defense,tick)
    if id then
      count_reason(review_window(s,tick),'emergency_defense')
      return id,count,'defense'
    end
  end
  if offer.front_gate and not offer.recon_open then return end
  for _,v in ipairs(draft(s,offer,tick)) do
    if v.kind=='escort' then funnel.count('escorts_offered',1,'escort') end
    local id,count=start(s,v,offer,tick)
    if id then
      count_reason(review_window(s,tick),'launched')
      session.assign(id,v.id,tick)
      return id,count,slot_class(v)
    end
    -- Reconnaissance that does not leave is counted by its kind, whatever
    -- stopped it; a trail holds its origin's trail offers.
    if slot_class(v)=='recon' then
      funnel.count('recon_unlaunched',1,v.kind)
      intelligence.trail_unlaunched(s,v,tick)
    end
  end
  -- Breeding scouts is paid from recon credits and takes no slot.
  brood.top_up_scouts(tick,offer,planner.scout_nursery(tick,offer))
end

-- Reference play only defends its nests, on Hard and above as ever: idle units are never
-- recruited for an attack.
function planner.try_operation(defense, tick)
  local s = engagements.state()
  if not (defense and defense.reserve and engagements.has_alarm(tick)) then return end
  local a = s.alarm
  local id, count = engagements.defend(s,defense,tick,a.nest,a.attacker)
  if id then s.alarm=nil return id,count end
end

return planner
