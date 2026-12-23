-- The default order (spec 5.2.3): where a wave goes, decided from its base's
-- book in the adoption tick, without a model call.
--
-- 1. A breach in reach (5.2.6): an open breach queue entry within the call
--    radius of the wave, which the wave joins.
-- 2. A new weaker outpost (5.2.8): a current card of an outpost. The
--    book's cards chained within 32 tiles of each other form one outpost,
--    old cards included. It is flagged when every one of its cards lies
--    more than 64 tiles from every card outside it and every defense
--    sighting the book holds (destroyed turrets are still knowledge), and
--    none lies inside a seen turret's reach or was seen with guns over it
--    (card.guns: the book may not know the turrets themselves). The flag is
--    computed on read (targets.outpost), so a turret seen there later clears
--    it. A sector
--    holding a card of a flagged outpost holds only cards of that outpost,
--    so its card carries the flag. An outpost goes first while no seen turret
--    fires on the walk to it that step 3 counts, for one behind a line is
--    guarded by that, and while the decayed deaths in its sector are fewer
--    than half the slots of the wave choosing; among outposts the sector
--    order of step 3 holds. Otherwise it ranks as a sector, where its turrets
--    and deaths already weigh, and so does a lured card.
-- 3. The weakest witnessed sector. Among the base's cards seen within 36,000
--    ticks, every 32-tile sector (contacts.sector) is represented by its card
--    of the highest purpose rank, then nearest the base anchor, then the lowest
--    id. Its score is the fire of the seen turrets whose reach the walk from the anchor to
--    that card enters (turret_cover.near_walk over the book's defense sightings not
--    marked destroyed), each by its damage a second in gun turrets, from 0.5 to 4
--    (turret_fire.weight), + 0.5 x the sector's recent deaths (death memory), or the
--    slots lost in the traps the walk enters when those are more. The dead of another sector
--    count here too, by the share of the turrets on this walk that fire on the walk there as
--    well, where that is more: a line that beat a wave is as deadly one sector further
--    along. So do the dead that another base counts within 48 tiles of the card, the most that one of them does: the
--    bases within the call radius, no farther than a messenger of the difficulty goes, know of each other's
--    defeats at once. Not where a wave stands inside a hole within 48 tiles: there the line is open. The walk is the straight
--    one, or the way round (field/route) where less fire falls on that: a card behind the
--    open end of a line counts none of its turrets. The traps of the straight walk count
--    either way. One search from the anchor answers for all the cards of the base, and only
--    where a turret fires on a straight walk. - 2
--    when a filed weak point leads to the card: the scout's weak point the
--    card was seen through, or a breach the book holds as a weak point
--    within 24 tiles of the walk, neither a trap (ruling T37-12). The lowest score goes
--    first; ties go to the higher purpose rank, the nearer goal, the lower card id. A
--    lured card (5.7.6: unguarded, with at most two others beside it, near a spot where a
--    wave found no more, targets.lured) comes after every other: it stands for its sector, and is a
--    target, only when nothing else is left, one that stands alone where a wave found
--    nothing else after the others. Before those come the sectors that hold nothing but infrastructure, as belts and
--    pipes (purpose rank 0), and that a turret guards the way to: a wave is not worth a belt. One whose way is open
--    keeps its place. A sector a wave of the base could not walk
--    to, or attacked without headway, in the last 18,000 ticks comes last of all
--    (rulings T37-2 and T37-15): no path is checked in advance.
--    One base at a time goes for a gun that shells nests (intelligence.shelled), and one that only heard of it as
--    long as the base it shot at has no wave: for any other base the gun is no target meanwhile.
-- 4. No witnessed target (no current card, or no base): the wave marches the
--    pollution trail (wave_trail), at whose end it may go at the weakest place of the line
--    its base knows (targets.weakest).
--
-- A target is {kind="breach"|"sector"|"trail"|"further", card=, sector=, goal=,
-- score=, seen_turrets=, deaths=, last="lured"|"unreachable"|nil, way=the way round its
-- score was counted on, nil for the straight walk}; a breach
-- target holds its queue entry's id in entry=, a further one is where a wave goes on
-- after its plan (wave_orders.further), and a trail target before any
-- sighting only its kind. At the end of a march it may be a turret's place:
-- sector and goal without a card. A sector target is a card taken from the
-- book, an outpost's included, so the sector retarget (R90, cycle.retarget)
-- keeps or turns both alike.
-- Arguments named base are base ids.
local bases=require('field.bases')
local turret_cover=require('field.turret_cover')
local line_notes=require('field.line_notes')
local contacts=require('field.contact_map')
local deaths=require('campaign.death_memory')
local breach=require('field.breach')
local notes=require('campaign.wave_notes')
local traps=require('field.traps')
local route=require('field.route')
local fire=require('campaign.turret_fire')
local defences=require('compat.defences')
local intel=require('field.intelligence')
local budget=require('campaign.wave_budget')
local map_rules=require('campaign.map_rules')
local wave_registry=require('campaign.wave_registry')
local targets={card_ticks=36000,unreachable_ticks=18000,death_weight=0.5,weak_point=2,outpost_gap=64,outpost_chain=32}

local CARD_TICKS,DEATH_WEIGHT,WEAK_POINT=targets.card_ticks,targets.death_weight,targets.weak_point
local OUTPOST_GAP,OUTPOST_CHAIN=targets.outpost_gap,targets.outpost_chain
local NEIGHBOURS=8
-- A base asks its neighbours for the turrets on the ways to so many of its first targets: the one a wave takes, the
-- three of a peripheral strike (target_order), and as many that may take their places once it knows more.
local WARNED=8

local function distance(a,b) return (a.x-b.x)^2+(a.y-b.y)^2 end
local function point(p) return {x=p.x,y=p.y} end

local function current(card,tick) return card.seen<=tick and tick-card.seen<=CARD_TICKS end

-- All seen turrets of the base: its defense sightings that count as standing, but for those seen silent lately.
local function standing(book)
  local list={}
  for _,d in ipairs(book.defenses or {}) do
    if bases.standing(d) then list[#list+1]=d end
  end
  return defences.felt(defences.loud(list),book.reaches)
end

-- Those of them that a wave can keep out of (defences): any other fires on every way alike.
local function planned(book) return defences.avoidable(standing(book),defences.wave_reach) end

-- The seen turrets of the base, or none without a base.
function targets.seen(s,base_id)
  local base=bases.get(s,base_id)
  return base and standing(base.book) or {}
end

-- The book's cards that may be decoys, as a set of ids, and those of them that stand alone
-- where a wave found nothing else (contacts.lured).
function targets.lured(book,tick) return contacts.lured(book.cards or {},bases.lures(book,tick)) end

-- The card's outpost: the book's cards chained to it within 32 tiles, one
-- after another, the card included, and its members by id. Each card joins
-- once, so the work is bounded by the square of the book's cards.
local function cluster(cards,card)
  local list,member={card},{[card.id]=true}
  local i=1
  while list[i] do
    local p=list[i].position
    for _,other in ipairs(cards) do
      if not member[other.id] and distance(other.position,p)<=OUTPOST_CHAIN^2 then
        list[#list+1],member[other.id]=other,true
      end
    end
    i=i+1
  end
  return list,member
end

-- Whether a card of the list lies within 64 tiles of the position.
local function within_gap(list,p)
  for _,card in ipairs(list) do
    if distance(card.position,p)<=OUTPOST_GAP^2 then return true end
  end
  return false
end

-- The outpost flag against the given seen turrets, which may lie outside the book.
local function outpost(book,card,tick,turrets)
  if card.shelled or not current(card,tick) then return false end
  local list,member=cluster(book.cards or {},card)
  for _,other in ipairs(book.cards or {}) do
    if not member[other.id] and within_gap(list,other.position) then return false end
  end
  -- Every defense sighting counts here, destroyed or standing, so the
  -- coverage below only matters for turrets reaching beyond 64 tiles. A turret
  -- that is no weapon guards nothing.
  for _,held in ipairs{book.defenses or {},turrets} do
    for _,d in ipairs(held) do
      if defences.reaches_units(d.name) and within_gap(list,d.position) then return false end
    end
  end
  for _,c in ipairs(list) do
    if (c.guns or 0)>0 or turret_cover.in_reach(turrets,c.position) then return false end
  end
  return true
end

-- A new weaker outpost (5.2.8): the card is current, every card of its
-- outpost lies more than 64 tiles from every card outside the outpost and
-- every defense sighting of the book, no seen turret covers any of them, and none
-- was seen with guns over it. Whether turrets fire on the way there is for the caller to ask (seen_turrets).
-- The seen turrets are the book's, or for a wave those it counts as standing.
function targets.outpost(book,card,tick,seen) return outpost(book,card,tick,seen or planned(book)) end

-- The order of the sectors: those out of reach last, before them the lured
-- cards, those that stand alone after the others, before them mere infrastructure behind turrets, then lower score, higher purpose rank, nearer goal,
-- lower card id. Rows carry unreachable, lured, alone, guarded_belt (nil while unscored), score (0 while unscored), rank,
-- distance, card.
local function before(a,b)
  if a.unreachable~=b.unreachable then return b.unreachable end
  if a.lured~=b.lured then return b.lured end
  if a.alone~=b.alone then return b.alone end
  if a.guarded_belt~=b.guarded_belt then return b.guarded_belt end
  if a.score~=b.score then return a.score<b.score end
  if a.rank~=b.rank then return a.rank>b.rank end
  if a.distance~=b.distance then return a.distance<b.distance end
  return a.card.id<b.card.id
end

-- The default order of the candidates: the outposts that keep first place
-- (rows marked first), then the rest, each part in the order of the sectors.
local function ahead(a,b)
  if a.first~=b.first then return a.first end
  return before(a,b)
end

-- A wave of the base could not walk to the sector, or made no headway there, within
-- 18,000 ticks.
local function unreachable(book,sector,tick)
  local row=book.unreachable and book.unreachable[sector]
  return row~=nil and tick-row.seen<targets.unreachable_ticks
end

-- The gun that shells nests and that is another base's matter now, by its id, or nil: a wave of that base is on its
-- way to it, or the base only heard of it and the one it shot at has a wave of its own.
local function taken(s,base)
  local id=base.shelled and base.shelled.id
  if not id then return end
  local shot_at
  for _,card in ipairs(base.book.cards) do
    if card.id==id then
      local entry=s.nests[s.index[card.origin] or 0]
      shot_at=entry and entry.base
    end
  end
  for _,wave in pairs(wave_registry.state().records) do
    if wave.base~=base.id and wave.phase~='home' then
      local card=wave.target and wave.target.card
      if card and card.id==id or shot_at and wave.base==shot_at then return id end
    end
  end
end

-- Each sector's representative card among the base's current cards, by sector.
local function representatives(s,base,tick)
  local rows,lured,alone={},targets.lured(base.book,tick)
  local elsewhere=taken(s,base)
  for _,card in ipairs(base.book.cards or {}) do
    if current(card,tick) and card.id~=elsewhere then
      local sector=contacts.sector(card.position)
      local row={card=card,sector=sector,lured=lured[card.id] or false,alone=alone[card.id] or false,
        unreachable=unreachable(base.book,sector,tick),score=0,rank=card.purpose_rank or 0,distance=distance(base.anchor,card.position)}
      local old=rows[sector]
      if not old or before(row,old) then rows[sector]=row end
    end
  end
  return rows
end

-- A current card of the base that a wave may attack now, neither a possible decoy that stands
-- alone nor out of reach, the nearest of the highest rank, or nil. A few buildings side by side
-- may be a small factory: a base that knows nothing else goes on attacking them, down to the
-- last one. It weighs no defence, so it is cheap enough to be asked again and again.
function targets.known(s,base_id,tick)
  local base=bases.get(s,base_id)
  local best
  for _,row in pairs(base and representatives(s,base,tick) or {}) do
    if not row.alone and not row.unreachable and (not best or before(row,best)) then best=row end
  end
  return best and best.card
end

-- The ways from the base's anchor round its seen turrets and traps to the cards of the rows,
-- searched at the first call: way(card) is the way to the card, or nil. They are those of a
-- lone unit, so that waves of every size share a search; the plan of a wave counts its own.
local function ways(base,rows,turrets)
  local field
  return function(card)
    if not field then
      local goals,circles={},traps.circles(base.book)
      for _,row in pairs(rows) do goals[#goals+1]=row.card.position end
      for _,t in ipairs(turrets) do circles[#circles+1]=t end
      field=route.field(base.anchor,goals,circles,0)
    end
    local found=route.to(field,card.position)
    return found and found.way
  end
end

-- The turrets that fire on the walk. The list asks it for every card and turret of the
-- base, so it takes the reading that works the distance out in place.
local function firing(turrets,walk) return turret_cover.near_walk(turrets,walk,0) end

-- The fire of the turrets of a list in gun turrets as the book knows it at the tick, as a function
-- that reads each kind of turret once.
function targets.firepower(book,tick)
  local weights={}
  return function(guns)
    local total=0
    for _,t in ipairs(guns) do
      weights[t.name]=weights[t.name] or fire.weight(book,t.name,tick)
      total=total+weights[t.name]
    end
    return total
  end
end

-- What the base knows of the way to the row's card: the turrets that fire on it (guns) and
-- their fire (power), the dead
-- of its sector, the slots lost in the traps on it, and whether a weak point leads there.
local function survey(s,base,row,turrets,tick,way,power)
  local card,book,walk=row.card,base.book,{base.anchor,row.card.position}
  local guns,lost=firing(turrets,walk),(traps.exposure(book,walk))
  local round=guns[1] and way(card)
  local fewer=round and firing(turrets,round)
  if fewer and power(fewer)<power(guns) then row.way,guns,lost=round,fewer,math.max(lost,(traps.exposure(book,round))) end
  local gap=card.weak_point and line_notes.find_weak_point(book.weak_points or {},card.weak_point)
  row.weak=gap and not traps.at(book,gap.position) or breach.weak_points(book,base.anchor,card.position,tick)[1]
  row.power=power(guns)
  row.guns,row.lost,row.dead=guns,lost,deaths.count(s,base.id,row.sector,tick)
end

-- The most dead that the turrets on the row's walk have to their name at another sector: those of
-- that sector, by the share of these turrets that fire on the walk there as well.
local function shared(rows,row)
  local own,most={},0
  for _,t in ipairs(row.guns) do own[t.id]=true end
  for _,other in pairs(rows) do
    if other~=row and other.dead>0 then
      local both=0
      for _,t in ipairs(other.guns) do
        if own[t.id] then both=both+1 end
      end
      if both>0 then most=math.max(most,other.dead*both/#row.guns) end
    end
  end
  return most
end

-- The bases whose defeats the base knows of at once, by id: the nearest 8 within the call radius that a
-- messenger reaches. None where the difficulty has no messengers.
local function neighbours(s,base,tick)
  local options=map_rules.get()
  local radius,list=options and budget.rules(options).relay_radius,{}
  if not radius then return list end
  local call=notes.call_radius[options.difficulty]^2
  for _,link in ipairs(bases.links(s,base,radius,tick)) do
    if link.d>call or #list>=NEIGHBOURS then break end
    list[#list+1]=link.base
  end
  return list
end

-- Where waves stand inside holes.
local function holes()
  local list={}
  for _,wave in pairs(wave_registry.state().records) do
    if wave.inside then list[#list+1]=wave.inside.position end
  end
  return list
end

-- What the bases lost near the place, 0 near a hole that a wave stands inside of.
local function defeats(s,known,inside,p,tick)
  for _,hole in ipairs(inside) do
    if distance(hole,p)<=deaths.near^2 then return 0 end
  end
  return deaths.around(s,known,p,tick)
end

-- The losses at an outpost and in the traps on the way there leave it open to a wave of
-- the given slots.
local function open(loss,slots) return 2*loss<slots end

-- The weakest place of a line, for a wave whose base knows turrets and no building behind them:
-- of the 48 turrets nearest its anchor the one with the least fire on the straight walk there,
-- its own included (ties: the nearer one, then the lower unit number), or nil.
local LINE=48
function targets.weakest(s,base_id,turrets,tick)
  local base=bases.get(s,base_id)
  if not base then return end
  local rows,power={},targets.firepower(base.book,tick)
  for i,t in ipairs(turrets) do rows[i]={turret=t,distance=distance(base.anchor,t.position)} end
  local function nearer(a,b) return a.distance<b.distance or (a.distance==b.distance and a.turret.id<b.turret.id) end
  table.sort(rows,nearer)
  local best
  for i=1,math.min(LINE,#rows) do
    local row=rows[i]
    row.fire=power(firing(turrets,{base.anchor,row.turret.position}))
    if not best or row.fire<best.fire then best=row end
  end
  return best and best.turret
end

-- The base's targets in the default order for a wave of the given slots:
-- an outpost keeps first place while no turret fires on the way there and the decayed
-- deaths in its sector, or the slots lost in the traps on the way, are fewer than half the
-- slots. Without slots no wave chooses, and the order is that of the sectors alone.
function targets.candidates(s,base_id,tick,slots)
  local base=bases.get(s,base_id)
  if not base then return {} end
  local turrets=planned(base.book)
  local rows,found={},representatives(s,base,tick)
  local way,power=ways(base,found,turrets),targets.firepower(base.book,tick)
  for _,row in pairs(found) do survey(s,base,row,turrets,tick,way,power) end
  local known=neighbours(s,base,tick)
  local inside=known[1] and holes() or {}
  for _,row in pairs(found) do
    row.loss=math.max(row.dead,row.lost,shared(found,row),defeats(s,known,inside,row.card.position,tick))
    row.score=row.power+DEATH_WEIGHT*row.loss-(row.weak and WEAK_POINT or 0)
    row.first=slots~=nil and not (row.lured or row.unreachable) and not row.guns[1] and open(row.loss,slots)
      and outpost(base.book,row.card,tick,turrets)
    row.guarded_belt=row.card.purpose_rank==0 and row.guns[1]~=nil
    rows[#rows+1]=row
  end
  table.sort(rows,ahead)
  local list={}
  for i,row in ipairs(rows) do
    list[i]={kind='sector',card=row.card,sector=row.sector,goal=point(row.card.position),score=row.score,
      seen_turrets=#row.guns,deaths=row.dead,loss=row.loss,way=row.way,last=row.unreachable and 'unreachable' or row.lured and 'lured' or nil}
  end
  return list
end

-- The candidates once the base heard which turrets its neighbours know on the ways to the first of them
-- (intelligence.ask_guns). It asks once: to work out the list anew is the dearest part of it.
local function warned(s,wave,tick,radius,list)
  local base,walks=bases.get(s,wave.base),{}
  for i=1,math.min(WARNED,#list) do walks[i]=list[i].way or {base.anchor,list[i].goal} end
  if not (walks[1] and intel.ask_guns(s,wave.base,walks,radius,tick)) then return list end
  return targets.candidates(s,wave.base,tick,wave.slots)
end

-- The candidates of the wave's base for its slots, worked out now. The wave keeps its last
-- list, for the decisions of the same tick and the support report's row (wave_log), which
-- drops it: wave.weighed={tick, slots, list}. Where even the best has guns on the way or cost
-- lives lately the base first asks its neighbours for one that stands open (intel.ask). Of a gun that shells a nest of
-- theirs it hears before (intel.hear_shelling), and of the turrets they know on its ways, also to the targets that
-- they tell it of (warned).
function targets.weigh(s,wave,tick)
  local radius=budget.rules(map_rules.get()).relay_radius
  intel.hear_shelling(s,wave.base,radius,tick)
  local list=warned(s,wave,tick,radius,targets.candidates(s,wave.base,tick,wave.slots))
  if list[1] and list[1].score>0 and intel.ask(s,wave.base,radius,tick) then
    list=warned(s,wave,tick,radius,targets.candidates(s,wave.base,tick,wave.slots))
  end
  wave.weighed={tick=tick,slots=wave.slots,list=list}
  return list
end

-- The same where one decision asks again: the list the wave keeps from this tick, else a new
-- one.
function targets.weighed(s,wave,tick)
  local kept=wave.weighed
  if kept and kept.tick==tick and kept.slots==wave.slots then return kept.list end
  return targets.weigh(s,wave,tick)
end

-- The base of a wave asks its neighbours for open targets whatever its own list says: what the members saw on the way it
-- does not know yet. True when it learned of one; the wave weighs anew then.
function targets.ask_again(s,wave,tick)
  if not intel.ask(s,wave.base,budget.rules(map_rules.get()).relay_radius,tick) then return false end
  wave.weighed=nil
  return true
end

-- The wave's target under the wave rules: a breach in reach, the first
-- candidate of its base for the wave's slots, or the pollution trail.
function targets.choose(s,wave,tick,rules)
  local entry=breach.open_near(s,wave.base,wave.group.position,tick,rules)
  if entry then return {kind='breach',entry=entry.id,sector=contacts.sector(entry.position),goal=point(entry.position)} end
  return targets.weigh(s,wave,tick)[1] or {kind='trail'}
end

return targets
