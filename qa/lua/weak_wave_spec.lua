-- What a wave does that is too weak for its target (update 0.34): it leaves its plan only for
-- a target whose way is open or that it can win. One decision works out the candidates of its
-- base once.
package.path='mod/?.lua;'..package.path
local f=dofile('qa/lua/front_fixture.lua')()
settings={global={}}
data={extend=function(_,rows) for _,row in ipairs(rows) do settings.global[row.name]={value=row.default_value} end end}
dofile('mod/settings.lua')
storage.enemy_director={enabled=true,recruitment='free-units',surface_scope='nauvis',initialized_tick=0}
defines.behavior_result={fail=1,success=2,deleted=3}
defines.group_state={gathering=0,moving=1,finished=4}
defines.compound_command={return_last=2}
f.enemy.name,f.player.name='enemy','player'
f.map.peaceful_mode=false
f.enemy.get_evolution_factor=function() return 0 end
table_size=function(t) local n=0 for _ in pairs(t) do n=n+1 end return n end
script.register_on_object_destroyed=function(object) return object.unique_id end
prototypes.mod_data={['fed-turret-priors']=f.priors}

local function damage(amount,kind)
  return {{type='direct',action_delivery={{type='instant',target_effects={{type='damage',damage={amount=amount,type=kind}}}}}}}
end
prototypes.entity['gun-turret']={name='gun-turret',type='ammo-turret',get_max_health=function() return 400 end,
  attack_parameters={cooldown=6,damage_modifier=1,ammo_categories={'bullet'},range=18,min_range=0,turn_range=1}}

require('campaign.waves')
local order=require('campaign.target_order')
local targets=require('campaign.wave_targets')
local engagements=require('field.engagements')
local bases=require('field.bases')
local s=engagements.state()
local home=f.entity('unit-spawner','biter-spawner',0,0,f.enemy)
s.nests[1]={id=home.unit_number,nest=home}
s.index[home.unit_number]=1
bases.migrate(s)
local base=bases.of(s,home)
local book=base.book

local function gun(id,x,y) return {id=id,name='gun-turret',type='ammo-turret',position={x=x,y=y},reach=18,seen=0} end
local function panel(id,x,y,guns)
  return {id=id,name='solar-panel',kind='solar-panel',position={x=x,y=y},seen=0,purpose_rank=5,guns=guns or 0}
end
-- A wave of medium biters with the health, attack and resistances of the base game.
local function wave_at(x,y,count,target)
  local members,tracked={},{}
  for i=1,count do
    local u=f.entity('unit','medium-biter',x,y,f.enemy)
    u.health,u.prototype.speed=75,.24
    u.prototype.attack_parameters={cooldown=35,damage_modifier=1,range=1,ammo_type={action=damage(15,'physical')}}
    u.prototype.resistances={physical={decrease=4,percent=.1}}
    members[i],tracked[u.unit_number]=u,true
  end
  return {base=base.id,group={valid=true,members=members,position={x=x,y=y},surface=f.map},members=tracked,slots=count,
    staging={x=x,y=y},target={kind='sector',card=target,goal={x=target.position.x,y=target.position.y}}}
end
-- A closed line at x=150, thick from y=60 to y=140. The target lies behind its thin part, the
-- other card where no gun reaches, but the straight way there leads through the thick part.
local function line(thick)
  local guns,id={},100
  for y=-300,300,10 do id=id+1 guns[#guns+1]=gun(id,150,y) end
  for y=60,thick and 140 or 0,4 do id=id+1 guns[#guns+1]=gun(id,154,y) end
  return guns
end

do
  local own,other=panel(1,185,0,1),panel(2,190,170)
  book.cards,book.defenses,book.fire={own,other},line(true),{gun={rate=420,tick=0}}
  local wave=wave_at(110,0,24,own)
  assert(targets.candidates(s,base.id,0,wave.slots)[1].card.id==1,'the thin part is not the first candidate')
  assert(order.peripheral(s,wave,0)==nil,'a card behind the thick part of the line is a peripheral target')
  local options,chosen=order.options(s,wave,0,true)
  assert(options[1].band=='low','the case needs a wave too weak for its target')
  assert(chosen.kind=='suppress' and not chosen.target,'the wave left its plan for a '..chosen.kind)
  -- With the way there open it goes.
  local open=panel(3,-200,100)
  book.cards={own,other,open}
  wave=wave_at(110,0,24,own)
  chosen=select(2,order.options(s,wave,0,true))
  assert(chosen.kind=='peripheral' and chosen.target.card.id==3,'the wave did not take the target whose way is open')
end
print('PASS a weak wave leaves its plan only for a target whose way is open or that it wins')

-- The factory stands between the wave and an outlying target: the wave goes round it, by the corners of that way.
do
  local staging=require('campaign.wave_staging')
  local search,searches=staging.way_round,0
  staging.way_round=function(...)
    searches=searches+1
    return search(...)
  end
  local guns,id={},100
  for x=360,440,20 do for y=-40,40,20 do id=id+1 guns[#guns+1]=gun(id,x,y) end end
  local own,far=panel(1,400,0,1),panel(2,550,0)
  -- The wave stands west of the factory, before its base.
  local function strike(cards,x)
    book.cards,book.defenses,book.fire=cards,guns,{gun={rate=420,tick=0}}
    local wave=wave_at(x or 250,0,24,own)
    searches=0
    return order.peripheral(s,wave,0),wave
  end
  local found,wave=strike{own,far}
  assert(found and found.target.card==far and found.corridor.kind=='around' and #found.corridor.set==0,'the wave finds no way round the factory')
  assert(searches==1 and found.corridor.objective==far,'the way leads to something else')
  local options,chosen=order.options(s,wave,0,true)
  assert(options[1].band=='low' and chosen.kind=='peripheral' and chosen.corridor.kind=='around','the plan of the wave is '..chosen.kind)
  local steps=require('campaign.wave_orders').take(wave,chosen)
  local sideways,last=0,steps[#steps]
  for _,step in ipairs(steps) do sideways=math.max(sideways,math.abs(step.destination.y)) end
  assert(#steps>2 and sideways>66 and last.type=='attack_area' and last.destination.x==550 and wave.target.card==far,'the wave does not walk round')
  -- One that lies in the reach of a gun has no open way, and none is searched. Nor does one farther than twice the
  -- straight way.
  found=strike{own,panel(3,455,0)}
  assert(not found and searches==0,'a way to a guarded target was searched')
  found=strike({own,panel(4,475,0)},325)
  assert(not found and searches==1,'the way round is longer than it may be')
  -- Round a trap on the straight way as well.
  local all=guns
  guns,book.traps={},{{position={x=400,y=0},seen=0,lost=9}}
  found=strike{own,far}
  assert(found.corridor.kind=='around' and require('field.traps').exposure(book,found.corridor.path)==0,'the strike leads through a trap')
  guns=all
  book.traps=nil
  -- A fourth candidate beside its own target is counted, once for a wave, and only when none of the three is open.
  local guarded={own,panel(5,440,40,1),panel(6,360,40,1),panel(7,440,-40,1),panel(8,360,-40,1)}
  storage.fed_funnel=nil
  _,wave=strike{guarded[1],guarded[2],guarded[3],guarded[4]}
  assert(not storage.fed_funnel,'a third candidate was counted')
  found,wave=strike(guarded)
  order.peripheral(s,wave,0)
  assert(not found and storage.fed_funnel.fourth_targets==1,'the fourth candidate was not counted once')
  strike{own,far,guarded[2],guarded[3],guarded[4]}
  assert(storage.fed_funnel.fourth_targets==1,'a wave with an open target was counted')
  staging.way_round=search
end
print('PASS a peripheral strike goes round the factory that stands before its target')

-- A wave too weak for all it knows asks the neighbours of its base once for an open target (0.40).
do
  local nest=f.entity('unit-spawner','biter-spawner',0,-100,f.enemy)
  s.nests[2]={id=nest.unit_number,nest=nest}
  s.index[nest.unit_number]=2
  bases.migrate(s)
  local theirs=bases.of(s,nest).book
  assert(theirs~=book,'both nests are one base')
  settings.global['fed-difficulty'].value='nightmare'
  require('campaign.map_rules').change('fed-difficulty','nightmare')
  local function told(id,x,y)
    local card=panel(id,x,y)
    card.hops,card.trail,card.risk,card.delivered=0,{},0,0
    return card
  end
  -- The base takes the way to its target for open, so it does not ask by itself: only the wave saw the guns.
  local function play(change)
    local own=panel(1,185,0)
    own.hops,own.trail,own.risk=0,{},0
    theirs.cards,theirs.defenses={told(20,-200,100)},{}
    book.cards,book.defenses,book.fire={own},{},{gun={rate=420,tick=0}}
    bases.of(s,home).links=nil
    storage.fed_funnel=nil
    local wave=wave_at(110,0,24,own)
    wave.notes={cards={},defenses=line(true)}
    if change then change(wave,own) end
    local chosen=select(2,order.options(s,wave,0,true,wave.is_sent))
    -- It looks at what its base heard one decision later.
    if wave.heard then
      assert(wave.heard==0 and chosen.kind=='suppress' and chosen.estimate.band=='low','the wave looks twice in one step')
      chosen=select(2,order.options(s,wave,60,true,wave.is_sent))
    end
    assert(not wave.heard,'the wave never stops looking')
    return chosen,wave,storage.fed_funnel or {}
  end
  local chosen,wave,count=play()
  assert(chosen.kind=='peripheral' and chosen.target.card.id==20 and #chosen.corridor.set==0,'the wave went on at its line: '..chosen.kind)
  assert(count.waves_asked==1 and count.waves_turned==1,'the question was not counted')
  -- Once only, with an answer or without.
  chosen,wave,count=play(function(w) theirs.cards={} w.asked=nil end)
  assert(chosen.kind=='suppress' and chosen.estimate.band=='low' and count.waves_asked==1 and not count.waves_turned,'without an answer it does not strike as before')
  theirs.cards={told(20,-200,100)}
  chosen=select(2,order.options(s,wave,60,true))
  assert(chosen.kind=='suppress' and count.waves_asked==1 and #book.cards==1,'the wave asked twice')
  -- Not to a target beside a gun that the wave alone knows, though it would win there.
  chosen,wave,count=play(function(w) table.insert(w.notes.defenses,gun(900,-190,100)) end)
  assert(order.peripheral(s,wave,60).corridor.estimate.band~='low','the case needs a gun that the wave beats')
  assert(chosen.kind=='suppress' and count.waves_asked==1 and not count.waves_turned,'it turned to a target it has to fight for')
  -- Nor a wave that goes for a gun that shells nests, nor one that the operation model sent.
  chosen,wave,count=play(function(_,own) own.shelled=true end)
  assert(chosen.kind=='suppress' and not count.waves_asked,'a wave left the gun that shells nests')
  chosen,wave,count=play(function(w) w.is_sent=true end)
  assert(chosen.kind=='suppress' and not count.waves_asked,'a wave the model sent turned away')
  -- A wave that wins asks nobody.
  chosen,wave,count=play(function(w) w.notes=nil end)
  assert(chosen.kind=='direct' and not wave.asked and not count.waves_asked,'a wave with a good plan asked')
  -- At its staging point such a wave stays for its next decision and goes then, or at once under fire. An answer of the
  -- operation model decides before what its base heard.
  local decisions,dispatch=require('campaign.wave_decisions'),require('campaign.wave_dispatch')
  local waves=require('campaign.waves')
  local function staged()
    local _,wave=play(function() theirs.cards={} end)
    theirs.cards={told(20,-200,100)}
    wave.target.sector=require('field.contact_map').sector(wave.target.goal)
    wave.asked,wave.id,wave.phase,wave.hold_from,wave.hold_deadline=nil,900,'holding',0,5000
    wave.group.unique_id,wave.group.set_command,wave.group.command=900,function() end,nil
    storage.fed_waves={records={[900]=wave},groups={},cursor=0,registrations={},marked={},released={}}
    for _,unit in ipairs(wave.group.members) do wave.members[unit.unit_number]=unit end
    local seen=wave.notes.defenses
    wave.notes=nil
    require('campaign.wave_notes').of(wave).defenses=seen
    storage.fed_questions,storage.fed_link=nil,nil
    return wave,decisions.at_staging(s,wave,10)
  end
  local decision
  wave,decision=staged()
  assert(decision.hold and wave.heard==10 and wave.plan=='suppress','the wave goes on its low plan before it looked')
  local rules=dispatch.rules_now(10)
  waves.decide(70,rules)
  assert(wave.phase=='dispatched' and wave.plan=='peripheral' and wave.target.card.id==20 and not wave.heard,'the wave did not go for what its base heard of')
  wave=staged()
  dispatch.go(wave,10,rules)
  assert(wave.phase=='dispatched' and wave.plan=='suppress','the wave looked again in the same step')
  -- One that met a line on its way since goes on from where it stands.
  wave=staged()
  dispatch.strike(wave,70,rules)
  assert(wave.phase=='dispatched' and wave.target.card.id==1,'a wave under fire looks for another target')
  wave=staged()
  storage.fed_questions.waves[900]={choice='wave:900:go:'..wave.target.sector,aim=wave.target}
  waves.decide(70,rules)
  assert(wave.phase=='dispatched' and wave.plan=='suppress','the answer of the model was not followed')
  theirs.cards={}
  book.fire=nil
end
print('PASS a wave too weak for all it knows asks once for an open target')

-- The plan and the question of a wave at its staging point ask for the same candidates.
do
  local decisions=require('campaign.wave_decisions')
  local work,calls=targets.candidates,0
  targets.candidates=function(...)
    calls=calls+1
    return work(...)
  end
  local function asked(what,count)
    assert(calls==count,what..': worked out '..calls..' times instead of '..count)
    calls=0
  end
  local own,other=panel(1,185,0,1),panel(3,-200,100)
  book.cards,book.defenses,book.fire={own,other},line(true),{gun={rate=420,tick=0}}
  local wave=wave_at(110,0,24,own)
  wave.id,wave.phase,wave.hold_from,wave.hold_deadline=900,'holding',0,5000
  wave.target.sector=require('field.contact_map').sector(own.position)
  storage.fed_waves={records={[900]=wave}}
  storage.fed_link={roles={operation='ready',tactic='ready'},session='s',world='w',seq=0,pending={},host_port=10}
  local staged=decisions.at_staging(s,wave,10)
  assert(staged.staged and wave.plan=='peripheral' and decisions.status().defaulted.wave==1,
    'the case needs a wave that weighs a peripheral strike and has its menu drawn')
  asked('one decision at the staging point',1)
  assert(#wave.weighed.list==2,'the wave does not keep what it weighed')
  -- What it keeps holds for the tick and the slots it was worked out for.
  order.peripheral(s,wave,10)
  asked('the same tick',0)
  wave.slots=23
  order.peripheral(s,wave,10)
  asked('other slots',1)
  order.peripheral(s,wave,11)
  asked('the next tick',1)
  -- Whoever chooses a target reads the book as it is now.
  wave.group.position={x=0,y=0}
  book.cards={other}
  local rules={call_radius=0}
  assert(targets.choose(s,wave,11,rules).card.id==3,'the wave chose a target its base does not know any more')
  asked('a new target',1)
  -- A wave that a trail led to a target was sent before it weighs one.
  wave.sent,wave.weighed=true,nil
  for _=1,3 do order.peripheral(s,wave,12) end
  asked('a wave that was sent',1)
  local row={id=902,members={},slots=1,weighed={list={}}}
  require('campaign.wave_log').sent(row,nil,{},{},nil,12)
  assert(not row.weighed,'a logged wave keeps the candidates')
  targets.candidates=work
end
print('PASS one decision of a wave works out the candidates of its base once')
