-- A wave hunts a player on foot beside it (0.40, campaign/wave_hunt), as he would try to abuse it and as he would suffer
-- from it. Everything goes through waves.poll; the groups are moved here: this shows what the Director decides.
package.path='mod/?.lua;'..package.path
local f=dofile('qa/lua/front_fixture.lua')()
settings={global={},startup={['fed-role-units']={value='off'}}}
data={extend=function(_,rows) for _,row in ipairs(rows) do settings.global[row.name]={value=row.default_value} end end}
dofile('mod/settings.lua')
storage.enemy_director={enabled=true,recruitment='free-units',surface_scope='nauvis',initialized_tick=0}
storage.fed_host_options={}
defines.behavior_result={fail=1,success=2,deleted=3}
defines.group_state={gathering=0,moving=1,attacking_distraction=2,attacking_target=3,finished=4}
defines.compound_command={return_last=2}
f.enemy.name,f.player.name='enemy','player'
f.map.peaceful_mode=false
local registered=0
script.register_on_object_destroyed=function() registered=registered+1 return registered end
prototypes.mod_data={['fed-turret-priors']=f.priors}
prototypes.quality={normal={name='normal'}}
prototypes.entity['small-spitter']=prototypes.entity['small-biter']
prototypes.entity['gun-turret']={name='gun-turret',type='ammo-turret',get_max_health=function() return 400 end,
  attack_parameters={cooldown=6,damage_modifier=1,ammo_categories={'bullet'},range=18,min_range=0,turn_range=1}}

local waves=require('campaign.waves')
local wave_registry=require('campaign.wave_registry')
local wave_steps=require('campaign.wave_steps')
local wave_hunt=require('campaign.wave_hunt')
local orders=require('campaign.wave_orders')
local notes=require('campaign.wave_notes')
local engagements=require('field.engagements')
local bases=require('field.bases')
local s=engagements.state()
local G,C,D=defines.group_state,defines.command,defines.distraction

local home=f.entity('unit-spawner','biter-spawner',400,0,f.enemy)
s.nests[1]={id=home.unit_number,nest=home}
s.index[home.unit_number]=1
bases.migrate(s)
local base=bases.of(s,home)

local function unit(name,x,y)
  local u=f.entity('unit',name,x,y,f.enemy)
  u.commandable={}
  u.prototype.attack_parameters=name=='small-spitter' and {cooldown=100,damage_modifier=12,range=13}
    or {cooldown=35,damage_modifier=1,range=1,ammo_type={action={{type='direct',action_delivery={{type='instant',
      target_effects={{type='damage',damage={amount=7,type='physical'}}}}}}}}}
  return u
end
local function building(kind,name,x,y)
  local e=f.entity(kind,name,x,y,f.player)
  e.prototype.is_building=true
  prototypes.entity[name]=prototypes.entity[name] or e.prototype
  if name=='gun-turret' then e.prototype=prototypes.entity[name] end
  return e
end
local function sighting(e) return {id=e.unit_number,name=e.name,type=e.type,position={x=e.position.x,y=e.position.y},reach=18,seen=0} end
local function person(index,x,y)
  local body=f.entity('character','character',x,y,f.player)
  return {index=index,character=body,force=f.player}
end

local tick=0
local drill=building('mining-drill','electric-mining-drill',0,0)
-- A wave of the units, inside the factory at (12, 0), that tears down the drill as a part of its way in, with nothing else known.
local function inside(o)
  o=o or {}
  wave_steps.dissolve_all('disabled')
  storage.fed_wave_log,storage.fed_breaches,storage.fed_waves.appeared=nil,nil,nil
  settings.global['fed-difficulty'].value=o.level or 'nightmare'
  tick=tick+30000
  tick=tick-tick%30
  game.tick=tick
  base.book.cards,base.book.defenses={},{}
  drill.valid=true
  local g=f.map.create_unit_group{position={x=12,y=0},force=f.enemy}
  for i=1,o.biters or 40 do g.add_member(unit('small-biter',12+(i%5),i*.2-4)) end
  for _=1,o.spitters or 0 do g.add_member(unit('small-spitter',18,0)) end
  local wave=wave_registry.register(g,base.id,tick)
  g.state=G.moving
  wave.staging={x=100,y=0}
  wave.target={kind='sector',sector='s',goal={x=0,y=0}}
  wave.corridor={kind='direct',staging=wave.staging,path={{x=400,y=0},{x=100,y=0},{x=0,y=0}},set={},near={},estimate={focus={}}}
  wave.phase,wave.dispatch_slots,wave.sent='dispatched',wave.slots,true
  wave.inside={position={x=30,y=0},tick=tick,slots=wave.slots}
  local place={type='attack',target_id=drill.unit_number,name=drill.name,position={x=0,y=0},surface='nauvis'}
  local step={type=place.type,target_id=place.target_id,name=place.name,position=place.position,surface=place.surface,distraction=o.raze and 'by_enemy' or 'none'}
  step[o.raze and 'raze' or 'dig']=true
  wave.steps,wave.step={step,{type='attack_area',destination={x=-20,y=0},radius=16,distraction='by_enemy',strike=true}},1
  wave_steps.give(wave,step,tick)
  if o.spitters then require('campaign.wave_chain').split(wave_registry.state(),wave,tick) end
  return wave
end
local function records()
  local list={}
  for id,wave in pairs(wave_registry.state().records) do list[#list+1]=wave end
  table.sort(list,function(a,b) return a.id<b.id end)
  return list
end
local function hunting()
  for _,wave in ipairs(records()) do if wave.hunt then return wave end end
end
local function near(group,p)
  local best
  for _,u in ipairs(group.members) do
    local d=math.sqrt((u.position.x-p.x)^2+(u.position.y-p.y)^2)
    if not best or d<best then best=d end
  end
  return best or math.huge
end
-- A wave that hunted for so many ticks, and what it holds of the players: how often they got away, and since when they
-- have peace.
local function past(ticks,away,peace) return {ticks=ticks,out={},away=away or {},peace=peace or {}} end
-- The members of the hunters run at him, that far in a slot, and stop a tile before him.
local function chase(wave,speed)
  local step=wave.steps[wave.step]
  if not (step and step.hunt and wave.group.members[1]) then return end
  local e=wave.group.command.target
  if not (e and e.valid) then return end
  local p=e.position
  for _,u in ipairs(wave.group.members) do
    local dx,dy=p.x-u.position.x,p.y-u.position.y
    local d=math.sqrt(dx*dx+dy*dy)
    local go=math.min(speed,math.max(0,d-1))
    if d>0 then u.position={x=u.position.x+dx*go/d,y=u.position.y+dy*go/d} end
  end
  wave.group.position=wave.group.members[1].position
end
-- The game for so many ticks. act(ticks since then) may move people about.
local function run(ticks,o)
  o=o or {}
  local from,most,spent=tick,0,0
  while tick-from<ticks do
    tick=tick+15
    game.tick=tick
    if o.act then o.act(tick-from) end
    local count=0
    for _,wave in ipairs(records()) do
      if wave.hunt and wave.group.valid then
        count=count+#wave.group.members
        chase(wave,o.speed or 3)
      end
    end
    most=math.max(most,count)
    if count>0 then spent=spent+15 end
    waves.poll(tick,{})
    if o.stop and o.stop() then break end
  end
  return most,spent
end
local function built(e,index) wave_hunt.built{entity=e,player_index=index,tick=tick} end
local function rest() for _,p in ipairs(game.connected_players) do if p.character then p.character.valid=false end end game.connected_players={} end

-- He stands five tiles from them with empty turrets round him: a third of the front goes for him within 60 ticks, nobody else.
do
  local wave=inside{biters=45}
  local he=person(1,7,3)
  game.connected_players={he}
  local before=#wave.group.log
  run(30)
  local party=hunting()
  assert(party and party~=wave,'nobody goes for a player five tiles off')
  local c=party.group.command
  assert(c.type==C.attack and c.target==he.character and c.distraction==D.by_enemy,'the hunters get another order')
  assert(#party.group.members==15 and #wave.group.members==30 and party.slots+wave.slots==45,'not a third of the front goes')
  assert(#wave.group.log==before and wave.steps[wave.step].dig,'the hunt stops the wave')
  for _,u in ipairs(wave.group.members) do
    for _,v in ipairs(party.group.members) do
      assert((u.position.x-7)^2+(u.position.y-3)^2>=(v.position.x-7)^2+(v.position.y-3)^2,'not the nearest go')
    end
  end
  assert(party.half_of==wave.id and party.inside and party.inside~=wave.inside and party.sent,'the hunters are no part of the wave')
  assert(wave.dispatch_slots==30 and party.dispatch_slots==15,'those who hunt count as lost')
  -- He dies: they join their wave again, which goes on.
  he.character.valid=false
  party.group.command=nil
  waves.on_command_completed{unit_number=party.group.unique_id,result=2,tick=tick}
  run(30)
  assert(#records()==1 and records()[1].slots==45 and records()[1].dispatch_slots==45,'the hunters do not join their wave again')
  assert(records()[1].steps[records()[1].step].dig,'the joined wave has another order')
  rest()
  -- Their wave is gone on: they are a wave of their own with the steps they shared.
  wave=inside{biters=45}
  he=person(1,7,3)
  game.connected_players={he}
  run(30)
  party=hunting()
  wave.group.position={x=-60,y=0}
  for _,u in ipairs(wave.group.members) do u.position={x=-60,y=0} end
  he.character.valid=false
  run(30)
  assert(#records()==2 and not party.hunt and party.steps[party.step].dig and party.group.command.target==drill,'the hunters forget what they came for')
  rest()
end
print('PASS a wave goes for a player beside it and razes on')

-- How many: a small wave as a whole, with its spitters; a large one 24 at most; Medium 8 within 10 tiles, once; Easy nobody.
do
  local function party(o,x,y)
    local wave=inside(o)
    game.connected_players={person(1,x or 7,y or 3)}
    run(60)
    local found=hunting()
    rest()
    return found and #found.group.members+(found.support and #found.support.group.members or 0),found==wave,wave
  end
  local n,whole=party{biters=23}
  assert(n==23 and whole,'a wave of 23 does not turn as a whole')
  n,whole=party{biters=24}
  assert(n==12 and not whole,'a wave of 24 sends '..tostring(n))
  n,whole=party{biters=15,spitters=8}
  assert(n==23 and whole,'the spitters of a small wave stay')
  n,whole=party{biters=16,spitters=8}
  assert(n==8 and not whole,'half of a small front at most: '..tostring(n))
  assert(party{biters=100}==24,'more than 24 go')
  assert(party({biters=40,level='medium'})==8 and party({biters=40,level='hard'})==14)
  assert(party({biters=40},12,-19.5)==14 and not party({biters=40},12,-21),'he is noticed from another distance than 16 tiles')
  assert(party({biters=40,level='medium'},12,-13)==8 and not party({biters=40,level='medium'},12,-15),'Medium sees as far')
  assert(not party{level='easy'},'on Easy somebody hunts')
  -- Half of a small front would be no party: all of it goes, and the spitters raze on.
  for _,o in ipairs{{biters=7,spitters=20},{biters=7,spitters=5,level='medium'},{biters=2,spitters=30}} do
    local wave
    n,whole,wave=party(o)
    assert(n==o.biters and not whole,'of a front of '..o.biters..' go '..tostring(n))
    assert(#wave.group.members==o.spitters and wave.slots==o.spitters and wave.group.command.target==drill,
      'the spitters do not raze on')
  end
  assert(party{biters=8,spitters=20}==4)
  -- The spitters have the order as soon as their front is gone.
  local small=inside{biters=7,spitters=20}
  game.connected_players={person(1,7,3)}
  run(60,{stop=hunting})
  assert(hunting()~=small and not small.support and small.group.command,'the wave has an empty front')
  -- Another wave hunts him with 20 already: there is room for 4.
  hunting().hunt=nil
  local g=f.map.create_unit_group{position={x=12,y=0},force=f.enemy}
  for _=1,20 do g.add_member(unit('small-biter',12,0)) end
  local other=wave_registry.register(g,base.id,tick)
  wave_steps.dissolve_all('disabled')
  small=inside{biters=7,spitters=20}
  other.id=-1
  other.hunt={player=1}
  wave_registry.state().records[-1]=other
  wave_hunt.poll({small.id},tick)
  wave_hunt.poll({small.id},tick+15)
  assert(#small.support.group.members==20 and #small.group.members==7,'27 hunt him')
  wave_registry.state().records[-1]=nil
  rest()
end
print('PASS a wave sends as many as its size and the difficulty say')

-- Nobody hunts: a wave that was not sent, that waits, or is on its march; a player in a vehicle, on another surface, dead.
do
  local function hunts(change,x,y)
    local wave=inside()
    local he=person(1,x or 7,y or 3)
    game.connected_players={he}
    change(wave,he)
    run(60)
    local found=hunting()
    rest()
    return found~=nil
  end
  for _,phase in ipairs{'gathering','staging','holding','defending','adopted','home'} do
    assert(not hunts(function(wave) wave.phase=phase wave.defense={} wave.stand=nil wave.steps={{type='stop',ticks=600}} end),phase..' hunts')
    assert(not hunts(function(wave) wave.phase=phase wave.defense={} end),phase..' hunts')
  end
  assert(not hunts(function(wave) wave.steps,wave.step={{type='stop',ticks=600}},1 end),'a front that waits hunts')
  for _,where in ipairs{'inside','outside'} do
    assert(hunts(function(wave)
      table.insert(wave.steps,1,{type='stop',ticks=600,distraction='by_damage',head=true})
      wave.support={id=0,group=f.map.create_unit_group{position={x=30,y=0},force=f.enemy},from={x=30,y=0}}
      wave.support.group.add_member(unit('small-spitter',30,0))
      wave.members[wave.support.group.members[1].unit_number]=wave.support.group.members[1]
      wave.support.followed=tick
      if where=='outside' then wave.inside=nil end
    end)==(where=='inside'),where..' a front that waits for its spitters')
  end
  assert(not hunts(function(_,he) he.physical_vehicle={valid=true} end),'a car is hunted')
  assert(not hunts(function(_,he) he.character.surface={name='vulcanus'} end),'somebody on another planet is hunted')
  assert(not hunts(function(_,he) he.character=nil end))
  assert(not hunts(function(_,he) he.character.destructible=false end),'who cannot be hurt is hunted')
  -- His body stands there while he looks at the map: it is hunted like him.
  assert(hunts(function(_,he) he.controller_type='remote' end))
  -- On a leg of its way before it is inside: within 10 tiles, and not under the fire of a gun.
  local function march(fire)
    return function(wave)
      wave.inside=nil
      wave.steps,wave.step={{type='go_to',destination={x=12,y=100},radius=8,distraction='none'},wave.steps[2]},1
      wave.fire=fire and {gun=tick}
    end
  end
  assert(hunts(march(),12,-13) and not hunts(march(),12,-15),'a march sees him from another distance than 10 tiles')
  assert(not hunts(march(true),12,-9),'a player lures a wave off its march under fire')
  for _,fire in ipairs{false,true} do
    assert(hunts(function(wave) march(fire)(wave) wave.inside={position={x=0,y=0},tick=0,slots=1} end,12,-14),'inside a leg is a march')
    -- It came round the open end of a line, and razed something behind it.
    assert(hunts(function(wave)
      march(fire)(wave)
      wave.razed={id=1,position={x=12,y=0},seen=tick}
      base.book.defenses={{id=2,name='gun-turret',type='ammo-turret',position={x=70,y=0},reach=18,seen=tick}}
    end,12,-14),'who came round the end of a line marches on past him')
    assert(not hunts(function(wave) march(fire)(wave) wave.razed={id=1,position={x=12,y=0},seen=tick} end,12,-14),'an outpost is a factory')
  end
end
print('PASS nobody is hunted by a wave that was not sent, that waits or marches')

-- An admin names him (wave_hunt.want): every wave goes for him as far as it sees, also from its march and after he got away three
-- times, for 36,000 ticks. Peace after a hunt, a wall and a vehicle hold for him as well, and on Easy nobody can be named.
do
  local function hunts(o)
    local wave=inside{level=o.level}
    if o.march then
      wave.inside=nil
      wave.steps,wave.step={{type='go_to',destination={x=12,y=100},radius=8,distraction='none'},wave.steps[2]},1
    end
    wave.hunts=o.peace and past(0,nil,{[1]={tick=tick-o.peace,away=true}}) or o.hunts
    local he=person(1,12,o.y)
    he.physical_vehicle=o.car
    game.connected_players={he}
    local taken=not o.nobody and wave_hunt.want(o.index or 1,tick-(o.ago or 0))
    run(60)
    local found=hunting()~=nil
    rest()
    wave_hunt.want(nil,tick)
    return found,taken
  end
  local out=past(0,{[1]=3})
  assert(not hunts{march=true,y=-30,nobody=true} and hunts{march=true,y=-30},'a march does not go for a named player')
  assert(not hunts{y=-30,index=2},'the wrong player is hunted')
  assert(not hunts{y=-10,hunts=out,nobody=true} and hunts{y=-10,hunts=out},'who got away three times is let go though he is named')
  assert(not hunts{y=-14,peace=400,nobody=true} and hunts{y=-14,peace=400} and not hunts{y=-14,peace=100},'the peace of who got away')
  assert(hunts{y=-30,ago=35900} and not hunts{y=-30,ago=36000},'he is named for another time than 36,000 ticks')
  assert(not hunts{y=-10,car={valid=true}},'a named player in a car is hunted')
  local found,taken=hunts{y=-7,level='easy'}
  assert(not found and taken==false,'on Easy a player can be named')
end
print('PASS a player whom an admin named is hunted on sight')

-- A wall between: no hunt, nobody tears it down, and the way is looked for again only after 120 ticks. A hunt ends at one.
do
  local wall={}
  local function shut(x)
    for y=-30,30 do wall[#wall+1]=building('wall','stone-wall',x+.5,y+.5) end
  end
  local function open() for _,e in ipairs(wall) do e.valid=false end wall={} end
  local dig=require('field.dig')
  local searches,way=0,dig.way
  dig.way=function(...) searches=searches+1 return way(...) end
  local wave=inside()
  shut(9)
  game.connected_players={person(1,7,3)}
  run(120)
  assert(not hunting() and searches==1,'a player behind a closed wall is hunted, or looked for '..searches..' times')
  open()
  run(60)
  local party=hunting()
  assert(party,'he is not hunted once the wall is open')
  -- He slips through a gate and shuts it.
  game.connected_players[1].character.position={x=7,y=0}
  for _,u in ipairs(party.group.members) do u.position={x=12,y=0} end
  shut(9)
  run(120,{speed=0,act=function()
    for _,step in ipairs(party.hunt and party.steps or {}) do assert(step.name~='stone-wall','a wall is torn down for a player') end
  end})
  assert(not hunting(),'they stand before the wall he went behind')
  open()
  rest()
  -- One search a slot for all, that of wave_dig included.
  wave=inside()
  game.connected_players={person(1,7,3)}
  local slot=wave_registry.state()
  run(60,{act=function() slot.dug=tick end})
  assert(not hunting(),'two searches run in a slot')
  rest()
  dig.way=way
end
print('PASS nobody tears a wall down for a player')

-- Turrets: more than one for every 8 hunters that fire at him 10 tiles off, and the wave stays with what it does; those
-- that have it in their reach for 120 ticks and never hit it are empty. Beside them no turret saves him.
do
  local guns,he={}
  local function guarded(n,o)
    o=o or {}
    for _,e in ipairs(guns) do e.valid=false end
    guns={}
    local wave=inside{biters=o.biters or 45}
    for i=1,n do
      guns[i]=building('ammo-turret','gun-turret',o.x or 7,5+i*2)
      base.book.defenses[i]=sighting(guns[i])
    end
    he=person(1,o.at or 2,3)
    game.connected_players={he}
    run(o.ticks or 30,{act=function(t) if o.fire and t>=(o.fire) then wave.fire={gun=tick} end end})
    return hunting()
  end
  assert(guarded(1) and not guarded(2),'fifteen hunters go at him under two guns')
  assert(guarded(4,{ticks=180}),'empty guns save him')
  assert(not guarded(4,{ticks=180,fire=0}),'loaded guns count as empty')
  assert(not guarded(2,{ticks=90}),'a gun counts as empty at once')
  -- Out of the reach of the members nothing says so.
  assert(not guarded(4,{ticks=300,x=-8}),'guns that nobody has stood under count as empty')
  -- They begin to fire: the hunt no longer pays, unless the hunters are at him.
  local party=guarded(4,{ticks=150})
  party.fire={gun=tick}
  he.character.position={x=-6,y=3}
  run(30,{speed=0})
  assert(not party.hunt,'he draws his hunters before loaded guns')
  assert(guarded(4,{fire=0,at=7}),'four loaded guns save somebody five tiles off')
  -- He sets turrets down as they bite, two or five, and loads them.
  for _,o in ipairs{{2},{5},{5,true}} do
    guarded(0)
    party=hunting()
    he.character.position={x=party.group.position.x,y=party.group.position.y}
    for i=1,o[1] do
      guns[i]=building('ammo-turret','gun-turret',he.character.position.x-2,he.character.position.y+i*2)
      built(guns[i],1)
    end
    run(300,{act=function()
      if o[2] then party.fire={gun=tick} end
      assert(party.hunt,o[1]..' turrets call the hunters off him')
    end})
    assert(notes.of(party).defenses[1],'they did not see the turrets')
  end
  guarded(0)
  rest()
end
-- However many stand among turrets, the wave works out what it knows of these once in a look.
do
  local order=require('campaign.target_order')
  local seen,asked=order.seen,0
  local function looks(people)
    local wave=inside()
    local guns={}
    for i=1,16 do guns[i]=building('ammo-turret','gun-turret',28,-8-i*.1) end
    for i,e in ipairs(guns) do notes.of(wave).defenses[i]=sighting(e) end
    -- He stands farther off than the 6 tiles in which no turret saves him.
    game.connected_players={}
    for i=1,people do game.connected_players[i]=person(i,28,i-3) end
    order.seen=function(...) asked=asked+1 return seen(...) end
    asked=0
    tick=tick+30
    game.tick=tick
    wave_hunt.poll({wave.id},tick)
    wave_hunt.poll({wave.id},tick+15)
    order.seen=seen
    assert(not hunting(),'the case needs players whom nobody hunts')
    for _,e in ipairs(guns) do e.valid=false end
    rest()
    return asked
  end
  local one,five=looks(1),looks(5)
  assert(one>0 and five==one,'five players cost '..five..' looks at the turrets and one '..one)
end
print('PASS a wave does not hunt a player among turrets that fire')

-- How long. He runs: 0.15 a tick is caught, 0.3 has got away after 180 to 240 ticks. The leash, the time, half of them dead.
do
  local function away(o)
    local wave=inside{biters=45}
    local he=person(1,7,3)
    game.connected_players={he}
    local gun=o.gun and building('ammo-turret','gun-turret',7,8)
    if gun then base.book.defenses[1]=sighting(gun) end
    run(30)
    local party=hunting()
    local from,caught=tick,false
    run(1200,{speed=o.speed or 3,act=function(t) o.act(he,t,party) end,stop=function()
      caught=caught or party.hunt and near(party.group,he.character.position)<=2
      return not party.hunt
    end})
    local peace=wave.hunts.peace[1]
    local left=peace.tick==tick and (peace.away and 'away' or 'left')
    if gun then gun.valid=false end
    rest()
    return tick-from,caught,left,party
  end
  -- 0.2 a tick, the pace of a small biter, is 3 tiles a slot.
  local _,caught=away{act=function(he,t,party)
    he.character.position={x=7-t*.15,y=3}
    if party.hunt then assert(math.abs(party.steps[party.step].position.x-he.character.position.x)<=7,'they look where he was') end
  end}
  assert(caught,'who walks is not caught')
  local took,got,left=away{act=function(he,t) he.character.position={x=7-t*.3,y=3} end}
  assert(took<=240 and not got and left=='away','who runs is hunted for '..took..' ticks')
  -- Nobody gets nearer than 8 tiles, over a ditch or whatever holds them.
  took=away{speed=0,act=function(he) he.character.position={x=1,y=3} end}
  assert(took>=150 and took<=210,'hunters that get no nearer hunt for '..took..' ticks')
  took=away{act=function(he,t) he.character.position={x=7-math.min(t*.12,31.5),y=3} end}
  assert(took>=585 and took<=630,'a hunt lasts '..took..' ticks')
  took,caught=away{act=function(he,t) he.character.position={x=7-t*.16,y=3} end}
  assert(caught and took<240,'the leash is longer than 32 tiles: '..took)
  took=away{act=function(_,t,party)
    if t==60 then
      for i=1,8 do
        local u=party.group.members[#party.group.members]
        waves.entity_died{entity=u,damage_type={name='physical'},tick=tick}
        table.remove(party.group.members)
        u.valid=false
      end
    end
  end}
  assert(took<=90,'half of the hunters are dead and the rest goes on')
  -- He stands 5 tiles off where they do not get: nobody takes that for a line to break through, nor turns on the gun there.
  took=away{speed=0,gun=true,act=function() end}
  assert(took>=585,'their order is changed after '..took..' ticks')
  -- He leaves the planet.
  took=away{act=function(he,t) if t>=60 then he.character.surface={name='platform'} end end}
  assert(took<=90,'they hunt somebody who is gone')
  -- He steps into a car.
  took,_,left=away{act=function(he,t) he.physical_vehicle=t>=60 and {valid=true} or nil end}
  assert(took<=90 and left=='left','they run after a car, or he got away by it')
end
print('PASS a player who is too fast, too far or in a car has got away')

-- He runs in circles for 3,600 ticks: three hunts, 1,200 ticks and 24 animals at most, and the drill is under attack all the while.
do
  for _,radius in ipairs{4,8,12} do
    local wave=inside{biters=60}
    local he=person(1,7,3)
    game.connected_players={he}
    local hunts={}
    local most,spent=run(3600,{speed=2.4,act=function(t)
      he.character.position={x=12+radius*math.cos(t/30),y=radius*math.sin(t/30)}
      local party=hunting()
      if party then
        hunts[party.hunt.tick]=true
        assert(#wave.group.members>=36 and not wave.hunt,'he keeps the wave from its work')
      end
    end})
    assert(most<=24 and table_size(hunts)<=3 and table_size(hunts)>=1 and spent<=1230,radius..' tiles: '..table_size(hunts)..' hunts of '..most..' in '..spent..' ticks')
    rest()
  end
  -- He is hunted by one party of a wave, however long, and what is left of the 1,200 ticks bounds the last hunt.
  local function long(biters,hunts)
    local wave=inside{biters=biters}
    wave.hunts=hunts
    game.connected_players={person(1,7,3)}
    local most,spent=run(700,{speed=0})
    rest()
    return most,spent
  end
  assert(long(36)==12,'a wave sends a second party after the same player')
  local _,last=long(36,past(1000))
  assert(last>=195 and last<=240 and long(36,past(1200))==0,'the last hunt lasts '..last..' ticks')
  -- Friends take turns: two parties at a time and 1,200 ticks for the whole wave.
  local wave=inside{biters=90}
  game.connected_players={person(1,7,3),person(2,7,-3),person(3,8,0),person(4,6,0)}
  local hunts,parties={},0
  run(3600,{speed=0,act=function()
    local now=0
    for _,w in ipairs(records()) do
      if w.hunt then now,hunts[w.hunt.tick..' '..w.hunt.player]=now+1,true end
    end
    parties=math.max(parties,now)
  end})
  assert(parties==2 and table_size(hunts)<=4,parties..' parties at once, '..table_size(hunts)..' hunts')
  rest()
end
print('PASS a player wins little by running in circles, and friends by taking turns')

-- Two waves, one player: 24 animals for him, over all waves. Two players: the nearest first.
do
  local function both(n)
    local first=inside{biters=n}
    local g=f.map.create_unit_group{position={x=12,y=0},force=f.enemy}
    for _=1,n do g.add_member(unit('small-biter',12,0)) end
    local second=wave_registry.register(g,base.id,tick)
    g.state=G.moving
    second.phase,second.sent,second.dispatch_slots,second.inside='dispatched',true,50,{position={x=30,y=0},tick=tick,slots=50}
    second.target,second.corridor,second.staging=first.target,first.corridor,first.staging
    second.steps,second.step={first.steps[1],first.steps[2]},1
    wave_steps.give(second,second.steps[1],tick)
    game.connected_players={person(1,7,3)}
    local most=run(120,{speed=0})
    rest()
    return most
  end
  assert(both(50)==24 and both(20)==24,'more than 24 of two waves hunt one player')
  local wave=inside{biters=40}
  game.connected_players={person(1,2,0),person(2,8,0)}
  run(30)
  assert(hunting().hunt.player==2,'the farther one is hunted first')
  rest()
end
print('PASS no more than 24 hunt one player')

-- He dies and comes back: ten seconds of peace, unless he shoots or builds.
do
  local function back(act)
    inside()
    game.connected_players={person(1,7,3)}
    wave_hunt.appeared{player_index=1,tick=tick}
    local from=tick
    run(900,{act=act,stop=hunting})
    local took=hunting() and tick-from
    rest()
    return took
  end
  local took=back()
  assert(took>=600 and took<=645,'who comes to life is hunted after '..tostring(took))
  local him={type='character',valid=true,player={index=1}}
  assert(back(function(t) if t==60 then wave_hunt.shot(him) end end)<=90,'who shoots is left alone')
  assert(back(function(t) if t==60 then wave_hunt.shot{type='character',valid=true,player={index=2}} end end)>=600,'he answers for the shots of a friend')
  local chest=building('container','wooden-chest',300,300)
  assert(back(function(t) if t==60 then built(chest,1) end end)<=90,'who builds is left alone')
  wave_hunt.shot(nil)
  wave_hunt.shot{type='car',valid=true}
end
print('PASS who comes back to life has ten seconds')

-- He sets down a turret in view of them: for 300 ticks they see him from 30 tiles, and a player they let go is hunted again.
do
  local function far(o)
    inside{biters=40,level=o.level}
    game.connected_players={person(1,12,o.y or -30)}
    local gun=building('ammo-turret','gun-turret',o.x or 12,-20)
    built(gun,not o.robot and 1 or nil)
    gun.valid=false
    run(30)
    local found=hunting()
    rest()
    return found
  end
  assert(far{},'who builds turrets before their eyes is not hunted')
  assert(not far{robot=true},'he answers for his robots')
  assert(not far{x=57},'they saw a turret beyond their sight')
  assert(not far{level='medium'} and far{level='medium',y=-19},'Medium sees a builder from another distance than 16 tiles')
  -- 330 ticks later it is forgotten.
  inside()
  game.connected_players={person(1,12,-80)}
  local gun=building('ammo-turret','gun-turret',12,-20)
  built(gun,1)
  gun.valid=false
  run(330)
  game.connected_players[1].character.position={x=12,y=-30}
  run(60)
  assert(not hunting(),'a turret of long ago gives him away')
  rest()
  -- One set down before they let him go says nothing after it.
  inside()
  built(building('ammo-turret','gun-turret',12,-34),1)
  local wave=hunting() or records()[1]
  wave.built[1].tick,wave.hunts=tick-30,past(0,nil,{[1]={tick=tick,away=true}})
  game.connected_players={person(1,12,-18)}
  run(60)
  assert(not hunting(),'a turret set down before they let him go gives him away')
  rest()
  -- Let go, he stands 14 tiles off and is left alone, comes within 10 or sets down a turret.
  local function again(act,stays)
    local wave=inside()
    wave.hunts=past(0,nil,{[1]={tick=tick,away=not stays or nil}})
    local he=person(1,12,-18)
    game.connected_players={he}
    local from=tick
    run(1500,{act=function(t) act(he,t) end,stop=hunting})
    rest()
    return hunting() and tick-from
  end
  local took=again(function() end)
  assert(took>=1200 and took<=1245,'who got away is hunted again after '..tostring(took))
  took=again(function(he) he.character.position={x=12,y=-10} end)
  assert(took>=300 and took<=345,'who comes near is hunted again after '..tostring(took))
  took=again(function() end,true)
  assert(took>=300 and took<=345,'who did not get away is hunted again after '..tostring(took))
  local late
  took=again(function(_,t) if t==60 then late=building('ammo-turret','gun-turret',12,-22) built(late,1) end end)
  late.valid=false
  assert(took<=90,'who sets down a turret is hunted again after '..tostring(took))
end
print('PASS a player who sets down turrets is hunted from afar')

-- A turret set down beside a wave that razes inside is its next target, whoever built it, once each and eight at most.
do
  local function turned(o)
    local wave=inside{raze=not o.dig,biters=40}
    if o.outside then wave.inside=nil wave.track={{x=12,y=0}} end
    if o.strike then wave.steps,wave.step={wave.steps[2]},1 end
    local gun=building('ammo-turret','gun-turret',12,o.y or -12)
    built(gun)
    run(o.wait or 30)
    local target=wave.group.command.target
    gun.valid=false
    return target==gun,wave
  end
  local at,wave=turned{}
  assert(at and wave.steps[wave.step].raze and wave.steps[wave.step+1].target_id==drill.unit_number,'a new gun beside them is left')
  run(30)
  assert(wave.group.command.target==drill,'they do not go back to the drill')
  assert(not turned{y=-22} and not turned{dig=true},'a gun far off, or on the way in, turns the wave')
  assert(turned{outside=true} and turned{strike=true},'what razes a building without a wall round it leaves a new gun')
  base.book.cards={}
  assert(not turned{strike=true,outside=true},'a gun turns a wave that comes for something')
  -- One of 600 ticks ago is none, and one it could not fell is left.
  wave=inside{dig=true,biters=40}
  local gun=building('ammo-turret','gun-turret',12,-12)
  built(gun)
  wave.built[1].tick=tick-600
  wave.steps[1].raze=true
  run(30)
  assert(wave.group.command.target~=gun,'a gun of long ago is a new one')
  wave.built[1].tick=tick
  run(30)
  assert(wave.group.command.target==gun)
  table.remove(wave.steps,wave.step)
  wave_steps.advance(wave,tick)
  run(60)
  assert(wave.group.command.target==drill,'it goes at the same gun again')
  gun.valid=false
  wave=inside{raze=true}
  local times=0
  for i=1,12 do
    local gun=building('ammo-turret','gun-turret',12,-12)
    built(gun)
    run(30)
    if wave.group.command.target==gun then times=times+1 end
    gun.valid=false
    run(30)
  end
  assert(times==8,'it runs after '..times..' guns')
end
print('PASS a turret set down beside a wave is its next target')

-- What the hunters are to the rest: no loss of a march, and they know what the wave knew. A wave of an older save hunts too.
do
  local wave=inside{biters=45}
  wave.steps,wave.step={{type='go_to',destination={x=12,y=100},radius=8,distraction='none'},wave.steps[2]},1
  wave.inside=nil
  local gun=building('ammo-turret','gun-turret',60,0)
  notes.of(wave).defenses[1]=sighting(gun)
  notes.of(wave).gone={[7]=tick}
  wave.march_loss={tick=tick,slots=45,left=45}
  wave.aside={{id=5}}
  wave.razed={id=6,position={x=300,y=0},seen=tick}
  game.connected_players={person(1,7,3)}
  run(30)
  local party=hunting()
  assert(party and not orders.worn(wave) and not wave.broke,'those who hunt count as lost on the march')
  local told=notes.of(party)
  assert(party.razed==wave.razed,'the hunters forget that they are in a factory')
  assert(told.defenses[1].id==gun.unit_number and told.defenses[1]~=notes.of(wave).defenses[1] and told.gone[7] and party.aside[1].id==5,
    'the hunters forget what the wave knew')
  assert(wave.steps[wave.step].type=='go_to' and wave.group.valid)
  gun.valid=false
  rest()
  -- Those who leave the second half of a wave are a part of the whole.
  wave=inside{biters=45}
  wave.half_of=7
  game.connected_players={person(1,7,3)}
  run(30)
  assert(hunting().half_of==7)
  rest()
end
print('PASS the hunters are a part of their wave')

-- A wave on its dispatch order (a walk, perhaps a weak point, the strike) strikes. Two friends are hunted one after the
-- other: the walk behind it goes once, and no attack with it.
for _,weak in ipairs{false,true} do
  local wave=inside{biters=60}
  wave.inside,wave.track=nil,{{x=12,y=0}}
  local commands={{type='go_to',destination={x=100,y=0},radius=8,distraction='none'}}
  if weak then commands[2]={type='attack_area',destination={x=14,y=0},radius=8,distraction='by_enemy'} end
  commands[#commands+1]={type='attack_area',destination={x=0,y=0},radius=16,distraction='by_enemy',strike=true}
  wave.steps,wave.step={{type='compound',plan=true,commands=commands}},1
  wave_steps.give(wave,wave.steps[1],tick)
  game.connected_players={person(1,7,3),person(2,7,-3)}
  run(120,{speed=0})
  assert(#records()==3,'not both are hunted')
  for _,part in ipairs(records()) do
    assert(#part.steps[#part.steps].commands==(weak and 2 or 1) and part.steps[#part.steps].commands[1].type=='attack_area',
      'a hunt takes an attack from the order')
  end
  rest()
end
print('PASS two hunts leave the order of the wave whole')

-- What he wins by killing his hunters, or by a car: 300 ticks, however far off he stands. Their time counts for the wave.
do
  local function beside(o)
    local wave=inside{biters=o.biters or 60}
    for i,u in ipairs(wave.group.members) do u.position={x=12,y=i%8} end
    local he=person(1,o.x or 7,0)
    game.connected_players={he}
    local from,starts,last=tick,{},nil
    run(o.ticks or 4500,{speed=o.speed or 0,act=function(t)
      -- They bite at the drill meanwhile.
      drill.health=100-t/100
      local party=hunting()
      if party and starts[#starts]~=party.hunt.tick-from then starts[#starts+1]=party.hunt.tick-from end
      if party and tick-party.hunt.tick>=(o.lasts or 0) then o.act(he,party) last=tick
      elseif last and tick-last>=30 then he.physical_vehicle=nil end
    end})
    drill.health=100
    rest()
    return starts
  end
  local function kills(_,party)
    while party.group.members[1] do
      local u=party.group.members[1]
      waves.entity_died{entity=u,damage_type={name='physical'},tick=tick}
      table.remove(party.group.members,1)
      u.valid=false
    end
  end
  for _,x in ipairs{7,-1} do
    local starts=beside{biters=52,x=x,act=kills}
    assert(starts[2]-starts[1]<=345 and starts[3]-starts[2]<=345,'who killed his hunters has '..starts[2]-starts[1]..' ticks of peace')
  end
  local starts=beside{act=function(he) he.physical_vehicle={valid=true} end}
  assert(#starts>=10 and starts[#starts]>=4000,'by stepping into a car he is rid of them after '..#starts..' hunts')
  -- Parties that die after 290 ticks each: 1,200 are gone with the fifth.
  starts=beside{biters=190,lasts=290,speed=3,act=kills}
  assert(#starts==4 or #starts==5,'the time of dead hunters is not counted: '..#starts..' hunts')
  -- He ran away three times and is left alone; his friend is not.
  for _,o in ipairs{{'nightmare',3},{'medium',1}} do
    for n=o[2]-1,o[2] do
      local wave=inside{biters=60,level=o[1]}
      wave.hunts=past(0,{n})
      game.connected_players={person(1,7,3)}
      run(60)
      assert((hunting()~=nil)==(n<o[2]),o[1]..': who got away '..n..' times')
      game.connected_players[#game.connected_players+1]=person(2,7,-3)
      run(60)
      assert(hunting() and (n<o[2] or hunting().hunt.player==2),'a friend answers for him')
      rest()
    end
  end
end
print('PASS only who gets away wins peace')

-- He stands five tiles off among turrets, empty or just set down, and lives: they do not leave him while he is there, and
-- the wave razes on. Then he dies.
for _,fresh in ipairs{false,true} do
  local wave=inside{biters=45}
  local he=person(1,7,3)
  game.connected_players={he}
  local guns={}
  for i=1,4 do
    guns[i]=building('ammo-turret','gun-turret',7,3+i*2)
    if fresh then built(guns[i],1) else base.book.defenses[i]=sighting(guns[i]) end
  end
  local first,hunted=nil,0
  run(585,{act=function(t)
    -- They bite at the drill meanwhile.
    drill.health=100-t/10
    if hunting() then first,hunted=first or t,hunted+15 end
    assert(wave.steps[wave.step].dig and wave.group.command.target==drill,'he keeps the wave from its work')
  end})
  assert(first and first<=60 and hunted>=510,'he is hunted from '..tostring(first)..' on for '..hunted..' ticks')
  drill.health=100
  he.character.valid=false
  run(30)
  assert(not hunting() and #records()==1,'the hunters do not come back')
  for _,e in ipairs(guns) do e.valid=false end
  rest()
end
print('PASS a player beside a wave is hunted until he is dead, whatever turrets stand there')

-- Two players do anything at any time, and so does the engine with the groups: no script error, and the bounds hold.
do
  local GAMES=10
  local seed=1
  local function chance(n)
    seed=(seed*1103515245+12345)%2147483648
    return math.floor(seed/65536)%n+1
  end
  local WALK=math.pi/4
  local function complete(wave,group)
    if group.valid and group.command then
      group.command=nil
      waves.on_command_completed{unit_number=group.unique_id,result=chance(4)==1 and 1 or 2,tick=tick}
    end
  end
  for game_number=1,GAMES do
    seed=game_number*7919
    local wave=inside{biters=8+chance(60),spitters=chance(3)>1 and chance(20) or nil,raze=chance(2)==1,level=({'medium','hard','nightmare'})[chance(3)]}
    local kind=chance(4)
    if kind==1 then
      wave.inside,wave.track=nil,{{x=12,y=0}}
      local commands={{type='go_to',destination={x=100,y=0},radius=8,distraction='none'},
        {type='attack_area',destination={x=0,y=0},radius=16,distraction='by_enemy',strike=true}}
      wave.steps,wave.step={{type='compound',plan=true,commands=commands}},1
      wave_steps.give(wave,wave.steps[1],tick)
    elseif kind==2 then
      wave.phase,wave.inside,wave.track='breach',nil,{{x=12,y=0}}
      wave.breach={entry=1,point={x=0,y=0},from={x=100,y=0},type='wall',near={},done={}}
    end
    local people,guns={person(1,7,3),person(2,8,-4)},{}
    run(1500,{speed=chance(4),act=function(t)
      game.connected_players={}
      for i,p in ipairs(people) do
        local what,body=chance(60),p.character
        if not body and what<=20 then
          p.character=f.entity('character','character',chance(30),chance(30)-15,f.player)
          p.physical_vehicle=nil
          wave_hunt.appeared{player_index=i,tick=tick}
        elseif body and what==1 then
          body.valid=false
          p.character=nil
        elseif what==2 then p.physical_vehicle=not p.physical_vehicle and {valid=true} or nil
        elseif what==3 then p.away=not p.away
        elseif body and what<=6 then
          local gun=building('ammo-turret','gun-turret',body.position.x+chance(3),body.position.y+chance(3))
          guns[#guns+1]=gun
          built(gun,chance(3)>1 and i or nil)
        elseif body and what<=8 then wave_hunt.shot{type='character',valid=true,player=p}
        elseif body and what<=50 then
          local r=chance(8)*WALK
          body.position={x=body.position.x+4*math.cos(r),y=body.position.y+4*math.sin(r)}
        end
        if not p.away then game.connected_players[#game.connected_players+1]=p end
      end
      if guns[1] and chance(20)==1 then table.remove(guns,1).valid=false end
      if chance(200)==1 then drill.valid=false end
      for _,w in ipairs(records()) do
        local g=chance(3)==1 and w.support and w.support.group or w.group
        local what=chance(40)
        if what<=2 then complete(w,g)
        elseif what==3 then w.fire={gun=tick}
        elseif what==4 then g.state=chance(4)
        elseif what<=8 and g.valid and g.members[1] then
          local u=g.members[chance(#g.members)]
          waves.entity_died{entity=u,damage_type={name='physical'},tick=tick}
          for k,v in ipairs(g.members) do if v==u then table.remove(g.members,k) break end end
          u.valid=false
        elseif what==9 and chance(10)==1 and g.valid then g.destroy() g.valid=false
        end
      end
      local on={}
      for _,w in ipairs(records()) do
        if w.hunt then on[w.hunt.player]=(on[w.hunt.player] or 0)+1 end
      end
      for i=1,2 do assert((on[i] or 0)<=1,'two parties of a wave on one player') end
    end})
    for _,w in ipairs(records()) do assert(not w.hunts or w.hunts.ticks<=1800,'the hunts lasted '..tostring(w.hunts and w.hunts.ticks)) end
    for _,e in ipairs(guns) do e.valid=false end
    for _,p in ipairs(people) do if p.character then p.character.valid=false end end
    game.connected_players={}
  end
end
print('PASS whatever two players do, the game goes on')
