-- The hunt: a wave that meets a player on foot goes for him, and at a turret that is set down beside it.
--
-- A unit turns on a player by itself only on an order that lets it (by_enemy). On its way in, before a turret and at
-- a gap a wave has others, and so it tore down drills while a player stood five tiles off and loaded turrets.
--
-- * Whom. The character of a connected player whose force the wave fights, alive and on foot on Nauvis
--   (field/prey). For 600 ticks after he came to life or into the game he is left alone, unless he shoots or builds.
-- * When. The wave was sent. One that gathers, stages, holds or, not yet inside, waits for its support group hunts nobody. A member
--   sees him within 16 tiles, or within 30 for 300 ticks after he set down a turret in view of a member. On a leg of its way
--   before it is in a factory (order.within), a wave takes notice of him only within 10 tiles, and not under the fire of a
--   turret: he would lure it off, and what that fire asks for is decided by its march (wave_march).
--   He can be reached: no building, water or cliff shuts the way (field/dig). For nobody a wall is torn down.
--   It pays: no more than one turret for every 8 slots of the hunters fires at him, as far as the wave knows. One
--   that has had a member in its reach for 120 ticks without a hit on the wave is taken for empty. Within 6 tiles no turret
--   saves him: they are under its fire like him, and he would only have to set down two more, or load them.
-- * How many. A wave of fewer than 24 units turns as a whole. Of a larger one the nearest third of the front goes, 12 at least and
--   24 at most, as a wave of its own (orders.detach): the rest goes on with its order, so he never stops a
--   wave. Half of the front stays, but a front of fewer than 8 goes as a whole, and the spitters behind it go on razing alone. No more than 24 hunt one player, whatever the number of waves, and one wave has two such parties at most.
-- * How long. Until he is dead, away or in a vehicle, behind more turrets than pay, or a wall shuts him off. He has got away
--   once the nearest hunter has not come 2 tiles nearer for 180 ticks and is more than 6 off, whatever makes him so
--   fast, once he is 32 tiles from where the hunt began, or after 600 ticks. Once half of the hunters are dead they leave him.
-- * Peace. From the beginning of a hunt on the rest of the wave, and after it all of it, takes no notice of him for 300 ticks,
--   and for 1,200 once he got away, while he stays more than 10 tiles off. A turret he sets down ends both. Who kills his
--   hunters, or steps into a car and out again, has not got away.
-- * What he can win with it. A wave hunts for 1,200 ticks in its life, its parts together, those that died included, and nobody again who got
--   away three times: the others it hunts as before.
-- * An admin can name one player (wave_hunt.want): for 36,000 ticks every wave that is out goes for him as far as its members
--   see, also on its way, and none leaves him alone for good. All else holds for him as well.
-- * After it the party joins its wave again where that is within 32 tiles, else it goes on as a wave of its own with the
--   steps they shared.
-- * A turret set down within 16 tiles of a member of a wave that razes a building, or strikes in a factory, is its next target for 600 ticks,
--   whoever built it: empty it is worth nothing, loaded it is what stops them. Eight at most for a wave.
-- * Medium: 10 tiles, 16 after a turret, 8 animals, and who got away once is left alone. Easy: none of it. No wave is ever sent for a player,
--   and the defence of nests, the groups of the game itself and scouts have rules of their own.
--
-- What it goes by is what a member sees or feels: no health, armour or ammunition is read.
--
-- Shapes: wave.hunt={player=index, tick, x, y=where he stood then, best=the nearest a hunter came, gained=when, looked=the
-- tick of the last search for the way, animals=how many hunt}; wave.hunts={ticks=how long all its hunts lasted, out={[id of the
-- part that hunts now]=since when}, away={[index]=how often he got away}, peace={[index]={tick, away=true|nil}}}, the
-- same in all parts of a wave; wave.shut={[index]=the tick the way to him was found closed}; wave.party=true for hunters
-- that left their wave; wave.built={{id, name, position, surface, tick, player=index|nil, taken}} are the 8 newest
-- turrets set down in view, wave.taken how many of them it went for; wave.unshot={from, last} the time it has stood under turrets
-- without a hit. storage.fed_waves.appeared={[index]=tick}, storage.fed_waves.wanted={player=index, tick}. The hunt is an attack step with hunt=index in front of the wave's steps.
local dig=require('field.dig')
local prey=require('field.prey')
local contacts=require('field.contact_map')
local ordered=require('field.ordered')
local seen_turret=require('field.seen_turret')
local turret_cover=require('field.turret_cover')
local weapons=require('compat.weapons')
local units=require('campaign.brood_units')
local orders=require('campaign.wave_orders')
local order=require('campaign.target_order')
local notes=require('campaign.wave_notes')
local roster=require('campaign.wave_roster')
local wave_log=require('campaign.wave_log')
local wave_registry=require('campaign.wave_registry')
local wave_steps=require('campaign.wave_steps')
local wave_meeting=require('campaign.wave_meeting')
local wave_dispatch=require('campaign.wave_dispatch')
local wave_groups=require('campaign.wave_groups')
local wave_dig=require('campaign.wave_dig')
local FULL={near=16,armed=30,least=12,most=24,hunts=3}
local wave_hunt={limits={medium={near=10,armed=16,least=8,most=8,hunts=1},hard=FULL,nightmare=FULL}}

local LIMITS,LULL,SENT=wave_hunt.limits,wave_steps.lull_ticks,wave_registry.sent_phases
local CLOSE,AWAY,LEASH,JOIN=10,6,32,32
local ARMED_TICKS,GRACE,SPARED,AGAIN,SHUT=300,600,1200,300,120
local HUNT_TICKS,ALL_TICKS,TIRED,LOOK_TICKS=600,1200,180,60
local WANTED=36000
-- Fewer than so many are no party.
local FEW=4
local SLOTS_A_GUN,UNSHOT=8,120
-- The members of a wave whose centre is farther off are not asked.
local ASKED=60
local GUN_NEAR,GUN_TICKS,GUNS=16,600,8

local turrets={}
for _,kind in ipairs(weapons.turrets) do turrets[kind]=true end

local function dist2(a,b) return (a.x-b.x)^2+(a.y-b.y)^2 end

-- The member of the list nearest the place, and how far off it is. Ties go to the first.
local function nearest(list,p)
  local best,least
  for _,unit in ipairs(list) do
    local d=dist2(unit.position,p)
    if not least or d<least then best,least=unit,d end
  end
  return best,least and math.sqrt(least)
end

-- The wave and the parts that left it, those of them that live.
local function parts(wave)
  local root,list=wave.half_of or wave.id,{}
  local records=wave_registry.state().records
  for _,id in ipairs(ordered.keys(records)) do
    if (records[id].half_of or id)==root then list[#list+1]=records[id] end
  end
  return list
end

-- What all parts of the wave have in common, once a hunt for the player began or ended: the peace he has from now on.
-- Only one of them goes for him, also when that one dies: a player who kills a party gets no second one at once.
local function tell_all(wave,index,tick,away)
  local hunts=wave.hunts
  hunts.peace[index]={tick=tick,away=away}
  for _,part in ipairs(parts(wave)) do
    if part~=wave then
      part.hunts={ticks=hunts.ticks,out={},away={},peace={}}
      for _,name in ipairs{'out','away','peace'} do
        for key,value in pairs(hunts[name]) do part.hunts[name][key]=value end
      end
    end
  end
end

-- The hunts of parts that died count as long as they lasted.
local function count_dead(wave,tick)
  local out,records=wave.hunts.out,wave_registry.state().records
  for id,since in pairs(out) do
    if not records[id] then wave.hunts.ticks,out[id]=wave.hunts.ticks+tick-since,nil end
  end
end

-- He set down a turret in view of the wave within 300 ticks, and after the given tick.
local function armed(wave,index,tick,since)
  for _,row in ipairs(wave.built or {}) do
    if row.player==index and tick-row.tick<=ARMED_TICKS and row.tick>(since or -1) then return true end
  end
  return false
end

-- How many of the turrets that the wave knows (order.seen) and does not take for empty fire at the place. The unit is its
-- member nearest to it.
local function guns_at(wave,seen,unit,p,tick)
  local all,over=0,0
  for _,t in ipairs(seen) do
    if turret_cover.fires_at(t,p) then
      all=all+1
      if turret_cover.fires_at(t,unit.position) then over=over+1 end
    end
  end
  local since=wave.unshot
  if over==0 then
    wave.unshot=nil
    return all
  end
  if not since or tick-since.last>LOOK_TICKS then since={from=tick} end
  since.last,since.from=tick,math.max(since.from,wave.fire and wave.fire.gun or 0)
  wave.unshot=since
  return tick-since.from>=UNSHOT and all-over or all
end

-- That many slots leave him to his turrets: he is not beside their unit, and more fire at him than pay.
local function guarded(wave,seen,unit,p,off,slots,tick)
  local guns=guns_at(wave,seen,unit,p,tick)
  return off>AWAY and SLOTS_A_GUN*guns>slots
end

-- Whether the unit can walk to the place without tearing anything down, nil when another search ran in this slot.
local function reachable(unit,p,tick)
  local s=wave_registry.state()
  if s.dug==tick then return end
  s.dug=tick
  return dig.way(unit.surface,unit.position,wave_dig.ahead(unit.position,p),{layers=unit.prototype.collision_mask.layers,
    forces=contacts.hostile_forces(unit),price=function() end})~=nil
end

-- The step the wave is on lets it hunt: no wait, unless inside for its support group, and no march under fire.
local function free(wave,tick)
  local step=wave.steps[wave.step]
  if not (SENT[wave.phase] and step) or step.type=='stop' and not (step.head and wave.inside) or wave.release_due then return false end
  local gun=wave.fire and wave.fire.gun
  return not (gun and tick-gun<=LULL and orders.marches(wave)) or order.within(storage.fed_combat,wave,tick)
end

local function wanted(index,tick)
  local row=wave_registry.state().wanted
  return row~=nil and row.player==index and tick-row.tick<WANTED
end

-- How far from a member the wave takes notice of the player.
local function notice(wave,index,limits,tick)
  if wanted(index,tick) then return ASKED end
  if orders.walks(wave) and not order.within(storage.fed_combat,wave,tick) then return math.min(CLOSE,limits.near) end
  return armed(wave,index,tick) and limits.armed or limits.near
end

-- The wave leaves him alone for now: it hunted him lately, or he was just born. Or for good: he got away too often.
local function spared(wave,index,off,limits,tick)
  local sought=wanted(index,tick)
  if not sought and wave.hunts and (wave.hunts.away[index] or 0)>=limits.hunts then return true end
  local born=wave_registry.state().appeared
  if born and born[index] and tick-born[index]<GRACE then return true end
  if wave.shut and wave.shut[index] and tick-wave.shut[index]<SHUT then return true end
  local peace=wave.hunts and wave.hunts.peace[index]
  if not peace or armed(wave,index,tick,peace.tick) then return false end
  return tick-peace.tick<(peace.away and off>CLOSE and not sought and SPARED or AGAIN)
end

-- How many units hunt the player, those of all waves, and whether the wave may send one more party after him.
local function hunted(wave,index)
  local count,parties,own=0,0,false
  local root=wave.half_of or wave.id
  for id,other in pairs(wave_registry.state().records) do
    local hunt=other.hunt
    if hunt then
      if hunt.player==index then count=count+table_size(other.members) end
      if (other.half_of or id)==root then parties,own=parties+1,own or hunt.player==index end
    end
  end
  return count,parties<2 and not own
end

-- Those who go: true for the whole wave, else the units, the nearest of the front first; nil when there is no room for them.
local function hunters(wave,p,room,limits)
  local all=table_size(wave.members)
  if all<=room and all<limits.most then return true end
  local front=roster.among(wave,{wave.group})
  table.sort(front,function(a,b)
    local da,db=dist2(a.position,p),dist2(b.position,p)
    if da~=db then return da<db end
    return a.unit_number<b.unit_number
  end)
  local n=math.min(math.max(limits.least,math.ceil(#front/3)),limits.most,room,math.floor(#front/2))
  if n<FEW then
    if #front>=2*FEW or #front>room then return end
    n=#front
  end
  local list={}
  for i=1,n do list[i]=front[i] end
  return list
end

local function slots_of(list)
  local slots=0
  for _,unit in ipairs(list) do slots=slots+wave_registry.slots(unit) end
  return slots
end

-- What the party knows as it leaves: the turrets and buildings its wave saw, and what it does not go for again.
local function brief(wave,party)
  local from,to=notes.of(wave),notes.of(party)
  local function copy(rows)
    local list={}
    for i,row in ipairs(rows or {}) do
      list[i]={}
      for key,value in pairs(row) do list[i][key]=value end
    end
    return list
  end
  to.cards,to.defenses=copy(from.cards),copy(from.defenses)
  for _,name in ipairs{'gone','missing'} do
    for id,tick in pairs(from[name] or {}) do
      to[name]=to[name] or {}
      to[name][id]=tick
    end
  end
  party.aside,party.built,party.taken,party.broke=copy(wave.aside),copy(wave.built),wave.taken,wave.broke
  party.unshot=wave.unshot and copy{wave.unshot}[1]
end

local function begin(wave,who,row,off,tick)
  local body=row.character
  local p={x=body.position.x,y=body.position.y}
  local step={type='attack',hunt=row.index,target_id=body.unit_number,name=body.name,position=p,surface=body.surface.name,
    distraction='by_enemy'}
  local party=wave
  orders.take_over(wave)
  if who==true then
    table.insert(wave.steps,wave.step,step)
  else
    party=orders.detach(wave,who,step,tick,wave_registry.register)
    wave_registry.recount(wave)
    wave_dispatch.share(wave,party)
    party.sent,party.party=true,true
    brief(wave,party)
    wave.dispatch_slots=wave.dispatch_slots and math.max(wave.slots,wave.dispatch_slots-party.slots)
    -- Those who hunt are no loss of its march.
    wave.march_loss=nil
    -- Nobody is left in its front: the spitters take over its order.
    if #roster.among(wave,{wave.group})==0 then wave_groups.settle(wave,tick) end
  end
  party.hunt={player=row.index,tick=tick,x=p.x,y=p.y,best=off,gained=tick,looked=tick,animals=table_size(party.members)}
  wave.hunts=wave.hunts or {ticks=0,out={},away={},peace={}}
  wave.hunts.out[party.id]=tick
  tell_all(wave,row.index,tick)
  wave_log.event(wave,'hunts',p,party.hunt.animals,tick)
  wave_groups.pull_out(party,function() wave_steps.advance(party,tick) end)
  if party.group.valid then party.group.start_moving() end
end

-- The wave looks for a player to hunt. True when a hunt began.
local function look(wave,tick,players,limits)
  if wave.hunts and wave.hunts.ticks>=ALL_TICKS then return false end
  local at,rows,members=wave.group.position,{}
  for _,row in ipairs(players) do
    local p=row.character.position
    -- Whom it leaves alone beside it, it leaves alone anywhere: that asks no member.
    local count,may=0,dist2(at,p)<=ASKED^2 and not spared(wave,row.index,0,limits,tick)
    if may then count,may=hunted(wave,row.index) end
    if may and count<limits.most then
      members=members or roster.units(wave)
      local unit,off=nearest(members,p)
      if unit and off<=math.min(units.sight(unit),notice(wave,row.index,limits,tick)) and contacts.hostile(unit,row.character)
          and not spared(wave,row.index,off,limits,tick) then
        rows[#rows+1]={row=row,unit=unit,off=off,room=limits.most-count}
      end
    end
  end
  table.sort(rows,function(a,b)
    if a.off~=b.off then return a.off<b.off end
    return a.row.index<b.row.index
  end)
  -- One list for all of them: it is the dearest part of a look.
  local seen=rows[1] and order.seen(storage.fed_combat,wave)
  for _,found in ipairs(rows) do
    local row,p=found.row,found.row.character.position
    local who=hunters(wave,p,found.room,limits)
    if who and not guarded(wave,seen,found.unit,p,found.off,who==true and wave.slots or slots_of(who),tick) then
      local open=reachable(found.unit,p,tick)
      if open==nil then return false end
      if open then
        begin(wave,who,row,found.off,tick)
        return true
      end
      wave.shut=wave.shut or {}
      wave.shut[row.index]=tick
    end
  end
  return false
end

-- The party joins its wave again where a part of that is near and no hunter itself. Nil when there is none.
local function rejoin(wave,tick)
  local most=game.map_settings.unit_group.max_unit_group_size
  for _,other in ipairs(parts(wave)) do
    if other~=wave and SENT[other.phase] and other.group.valid and not (other.hunt or other.release_due) and next(other.members)~=nil
        and dist2(other.group.position,wave.group.position)<=JOIN^2 and wave.slots+other.slots<=orders.split_slots
        and table_size(wave.members)+table_size(other.members)<=most then
      local sent=(wave.dispatch_slots or wave.slots)+(other.dispatch_slots or other.slots)
      local stays=wave_meeting.merge(wave,other,tick)
      stays.dispatch_slots,stays.march_loss=sent,nil
      return stays
    end
  end
end

-- The hunt is over: the wave lets him go, or he got away, and its own steps go on.
local function let_go(wave,tick,away)
  local hunt,hunts,hunting=wave.hunt,wave.hunts,wave.steps[wave.step]
  hunting=hunting and hunting.hunt
  wave.hunt=nil
  hunts.ticks,hunts.out[wave.id]=hunts.ticks+tick-hunt.tick,nil
  if away then hunts.away[hunt.player]=(hunts.away[hunt.player] or 0)+1 end
  tell_all(wave,hunt.player,tick,away)
  if hunting then table.remove(wave.steps,wave.step) end
  local party=wave.party
  wave.party=nil
  if party and SENT[wave.phase] then
    local stays=rejoin(wave,tick)
    if stays and stays~=wave then return end
    hunting=hunting or stays~=nil
  end
  if hunting then wave_groups.pull_out(wave,function() wave_steps.advance(wave,tick) end) end
end

-- The hunt goes on, or it is over.
local function follow(wave,tick)
  local hunt,step=wave.hunt,wave.steps[wave.step]
  local body=step and step.hunt and seen_turret.find(step.target_id,step)
  if not body then return let_go(wave,tick) end
  local p=body.position
  local unit,off=nearest(roster.among(wave,{wave.group}),p)
  if not unit then return end
  if off<=hunt.best-2 then hunt.best,hunt.gained=off,tick end
  local spent=tick-hunt.tick
  if off>AWAY and tick-hunt.gained>=TIRED or dist2(p,hunt)>LEASH^2 or spent>=HUNT_TICKS then return let_go(wave,tick,true) end
  if wave.hunts.ticks+spent>=ALL_TICKS or 2*table_size(wave.members)<=hunt.animals
      or guarded(wave,order.seen(storage.fed_combat,wave),unit,p,off,wave.slots,tick) then return let_go(wave,tick) end
  if tick-math.max(hunt.gained,hunt.looked)>=LOOK_TICKS then
    local open=reachable(unit,p,tick)
    if open then hunt.looked=tick
    elseif open==false then
      wave.shut=wave.shut or {}
      wave.shut[hunt.player]=tick
      return let_go(wave,tick)
    end
  end
  step.position={x=p.x,y=p.y}
end

-- A turret that was set down beside the wave as it razes is its next target.
local function turn_on_gun(wave,tick)
  local step=wave.steps[wave.step]
  if not wave.built or (wave.taken or 0)>=GUNS or not step
      or not (step.raze or step.strike and order.within(storage.fed_combat,wave,tick)) then return end
  for _,row in ipairs(wave.built) do
    if not row.taken and tick-row.tick<=GUN_TICKS and row.id~=step.target_id then
      local unit,off=nearest(roster.units(wave),row.position)
      local attack=unit and off<=GUN_NEAR and orders.against(wave,row)[1]
      if attack then
        local open=reachable(unit,row.position,tick)
        if open==nil then return end
        row.taken=true
        if open then
          wave.taken=(wave.taken or 0)+1
          table.insert(wave.steps,wave.step,attack)
          return wave_groups.pull_out(wave,function() wave_steps.advance(wave,tick) end)
        end
      end
    end
  end
end

-- Every slot: each wave looks in every second one. The searches of a slot are one, that of wave_dig before them.
function wave_hunt.poll(ids,tick)
  local records=wave_registry.state().records
  local limits,players=LIMITS[settings.global['fed-difficulty'].value]
  for _,id in ipairs(ids) do
    local wave=records[id]
    if wave and wave.group.valid and (math.floor(tick/15)+id)%2==0 then
      if wave.hunts then count_dead(wave,tick) end
      if wave.hunt then follow(wave,tick)
      elseif limits and free(wave,tick) then
        players=players or prey.all()
        if not (players[1] and look(wave,tick,players,limits)) then turn_on_gun(wave,tick) end
      end
    end
  end
end

-- An admin wants the waves to hunt the player with the index from now on, or nobody any more. False where the difficulty
-- knows no hunt.
function wave_hunt.want(index,tick)
  if index and not LIMITS[settings.global['fed-difficulty'].value] then return false end
  wave_registry.state().wanted=index and {player=index,tick=tick}
  return true
end

-- A player came to life or into the game.
function wave_hunt.appeared(event)
  local s=wave_registry.state()
  s.appeared=s.appeared or {}
  s.appeared[event.player_index]=event.tick
end

-- He does something, and is left alone no longer.
local function acts(index)
  local s=storage.fed_waves
  if s and s.appeared then s.appeared[index]=nil end
end

-- Somebody hit a unit.
function wave_hunt.shot(cause)
  local player=cause and cause.valid and cause.type=='character' and cause.player
  if player then acts(player.index) end
end

-- A player or a robot built something: the waves of which a member sees the turret remember it.
function wave_hunt.built(event)
  local e=event.entity
  if event.player_index then acts(event.player_index) end
  local s=storage.fed_waves
  if not (s and next(s.records) and e and e.valid and turrets[e.type] and e.surface.name=='nauvis') then return end
  for _,id in ipairs(ordered.keys(s.records)) do
    local wave=s.records[id]
    if SENT[wave.phase] and wave.group.valid and dist2(wave.group.position,e.position)<=ASKED^2 then
      local unit,off=nearest(roster.units(wave),e.position)
      if unit and off<=units.sight(unit) and contacts.hostile(unit,e) then
        wave.built=wave.built or {}
        wave.built[#wave.built+1]={id=e.unit_number,name=e.name,position={x=e.position.x,y=e.position.y},surface=e.surface.name,
          tick=event.tick,player=event.player_index}
        if #wave.built>GUNS then table.remove(wave.built,1) end
      end
    end
  end
end

return wave_hunt
