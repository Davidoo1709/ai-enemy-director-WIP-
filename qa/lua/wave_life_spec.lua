-- The whole life of waves through mod/control.lua, with everything at once: they gather, wait for the dark, stage, march
-- under fire, break in, search, hunt and go home, while a player walks about, shoots and builds, power fails, groups come
-- apart and settings change at random. In every second run the factory is a large one, so the waves have turns in the ticks
-- between the slots, and in any of them a whole group may have died the moment before. No single rule is judged here: every slot has to end without a script error, and no
-- field of a record may have two meanings, as wave.dark had in 0.40 (a tick for one module, a place for another).
-- The chance is that of a seed: a run that fails is played again as it was.
module_dir,qa_dir='mod','qa/lua'
function loads() return 0 end
local ordered=dofile('mod/field/ordered.lua')

-- What each field of a record held so far: of numbers, texts, tables and true one kind only, false beside any.
local held={}
local function one_meaning(what,record)
  for key,value in pairs(record or {}) do
    if type(key)=='string' and value~=false then
      local name,kind=what..'.'..key,type(value)
      assert((held[name] or kind)==kind,name..' is a '..kind..' now and was a '..tostring(held[name]))
      held[name]=kind
    end
  end
end
local PARTS={'notes','breach','inside','support','breakin','hunt','hunts','corridor','fire','stands','siege','clutch','razed','way','target'}

local reached={}
local function story(seed)
  local value=seed
  -- 1 to n.
  local function chance(n)
    value=(value*1103515245+12345)%2147483648
    return math.floor(value/65536)%n+1
  end
  return function(scene)
    local f,raise=scene.fixture,scene.raise
    local map=f.map
    defines.entity_status.no_power,prototypes.quality=2,{normal={name='normal'}}
    map.ticks_per_day,map.daytime,map.dusk,map.evening,map.morning,map.dawn=25000,0,.25,.45,.55,.75
    local function place(type_name,name,x,y,health)
      local proto=prototypes.entity[name] or {name=name}
      prototypes.entity[name],proto.type=proto,type_name
      if not proto.get_max_health then
        proto.tile_width,proto.tile_height,proto.collision_mask,proto.get_max_health=1,1,{layers={player=true}},function() return health end
      end
      return scene.build(type_name,name,x,y,health)
    end
    prototypes.entity['gun-turret'].tile_width,prototypes.entity['gun-turret'].tile_height=2,2

    -- Two bases, and in the east a factory behind a wall with guns, open to the south; an outpost to the north.
    local nests={scene.nest(0,0),scene.nest(0,300)}
    local walls,poles={},{}
    for y=-60,40 do walls[#walls+1]=place('wall','stone-wall',180,y,60) end
    for i=1,8 do scene.gun(188,-60+i*11) end
    for i=1,12 do scene.built[#scene.built+1]=place('assembling-machine','assembling-machine-1',200+i%4*22,-40+math.floor(i/4)*25,120) end
    for i=1,6 do poles[i]=place('electric-pole','small-electric-pole',192+i*9,8,40) scene.built[#scene.built+1]=poles[i] end
    scene.built[#scene.built+1]=place('mining-drill','electric-mining-drill',60,-240,120)
    for _,e in ipairs(scene.turrets) do scene.built[#scene.built+1]=e end
    -- Now and then nobody gets anywhere.
    local held_till=0
    function barred(from,to)
      if game.tick<held_till then return true end
      if (from.x<180)==(to.x<180) then return false end
      for _,e in ipairs(walls) do
        if e.valid and math.abs(e.position.y-to.y)<1.5 then return true end
      end
      return false
    end

    scene.start()
    if seed%2==0 then require('field.factory_size').large=function() return true end end
    for _,n in ipairs(nests) do
      for i=1,6 do raise('on_entity_spawned',{spawner=n,entity=scene.unit('small-biter',n.position.x+2,n.position.y-i,n)}) end
    end
    local bases,log=require('field.bases'),require('campaign.wave_log')
    local event=log.event
    log.event=function(wave,what,...)
      reached[what]=true
      return event(wave,what,...)
    end
    local function facts(e,more)
      local row={id=e.unit_number,type=e.type,name=e.name,position={x=e.position.x,y=e.position.y},seen=game.tick}
      for key,v in pairs(more) do row[key]=v end
      return row
    end
    -- What the scouts of the bases tell every now and then, half of the guns, and that the factory stands dark at one hour.
    local function news()
      for _,n in ipairs(nests) do
        local book=bases.book(storage.fed_combat,n)
        book.unreachable,book.cards,book.defenses=nil,{},{}
        for _,e in ipairs(scene.built) do
          if e.valid and e.type=='ammo-turret' and chance(2)==1 then book.defenses[#book.defenses+1]=facts(e,{reach=18})
          elseif e.valid and e.type~='ammo-turret' then
            book.cards[#book.cards+1]=facts(e,{kind=e.type,origin=n.unit_number,delivered=game.tick,hops=0,trail={n.unit_number},productive=true,
              health=100,max_health=100,force_index=1,purpose='production',purpose_rank=e.type=='electric-pole' and 1 or 3})
          end
        end
        local shift={id=1,position={x=210,y=-10},day=25000,phases={}}
        for phase=1,4 do shift.phases[phase]=chance(2)==1 and {seen=game.tick,confirmed=game.tick} or nil end
        book.industry={sites={},shifts={shift}}
      end
      storage.fed_director.credits=math.max(storage.fed_director.credits,60)
    end

    -- One player, whose bodies come and go.
    local player={index=1,force=f.player}
    local function appears(x,y)
      player.character=f.entity('character','character',x,y,f.player)
      player.character.player=player
      raise('on_player_respawned',{player_index=1})
    end
    require('field.prey').players=function() return {player} end
    local artillery=place('artillery-turret','artillery-turret',300,0,2000)

    local function wave()
      local list=storage.fed_waves.records
      local ids=ordered.keys(list)
      local found=ids[1] and list[ids[chance(#ids)]]
      return found and found.group.valid and found.group.members[1] and found or nil
    end
    local function member(w) return w.group.members[chance(#w.group.members)] end
    local function hurt(u,cause,amount)
      u.health=u.health-amount
      raise('on_entity_damaged',{entity=u,cause=cause,original_damage_amount=amount,final_damage_amount=amount,final_health=u.health,
        force=f.player,damage_type={name='physical'}})
      if u.valid and u.health<=0 then scene.die(u,cause) end
    end
    local function falls(e,by)
      raise('on_entity_damaged',{entity=e,cause=by,original_damage_amount=9,final_damage_amount=9,final_health=0,force=f.enemy,damage_type={name='physical'}})
      raise('on_entity_died',{entity=e,cause=by,damage_type={name='physical'},force=f.enemy})
      e.valid=false
    end
    local function beside(p,far) return p.x+chance(2*far+1)-far-1,p.y+chance(2*far+1)-far-1 end

    local levels={'easy','medium','hard','nightmare','nightmare'}
    -- {how rarely, what}: one slot in so many. What is given a wave needs one that is out there.
    local EVENTS={
      {40,function() scene.gather(chance(9)-5,chance(2)==1 and 3 or 303,2+chance(30),chance(3)==1 and chance(12) or 0) end},
      {9,wave=true,function(w) local x,y=beside(w.group.position,8) if player.character and player.character.valid then player.character.position={x=x,y=y} else appears(x,y) end end},
      {3,wave=true,function(w) if player.character and player.character.valid then hurt(member(w),player.character,8) end end},
      {60,function() if player.character then player.character.valid=false end end},
      {50,function() player.physical_vehicle=chance(2)==1 and {valid=true} or nil end},
      {30,wave=true,function(w)
        local x,y=beside(w.group.position,10)
        local e=scene.gun(x,y)
        scene.built[#scene.built+1]=e
        raise('on_built_entity',{entity=e,player_index=1})
      end},
      {40,wave=true,function(w) hurt(member(w),artillery,20) end},
      -- The engine finds no way, or drops the group with its order.
      {25,wave=true,function(w)
        w.group.command=nil
        raise('on_ai_command_completed',{unit_number=w.group.unique_id,result=defines.behavior_result.fail,was_distracted=false})
      end},
      {120,wave=true,function(w)
        local g,id=w.group,w.group.unique_id
        for _,u in ipairs(g.members) do u.commandable.parent_group=nil end
        g.valid=false
        raise('on_object_destroyed',{registration_number=id})
      end},
      {40,wave=true,function(w) scene.leave(member(w)) end},
      {150,function() held_till=game.tick+300*chance(5) end},
      -- Who stands at the wall tears a hole, who is in fells a pole, and guns go out with it.
      {12,wave=true,function(w)
        for _,e in ipairs(walls) do
          if e.valid and math.abs(e.position.x-w.group.position.x)<5 and math.abs(e.position.y-w.group.position.y)<2 then falls(e,member(w)) end
        end
      end},
      {4,wave=true,function(w)
        local pole=poles[chance(#poles)]
        if pole.valid and w.group.position.x>140 then
          falls(pole,member(w))
          for _,e in ipairs(scene.turrets) do if e.valid and chance(2)==1 then e.status=2 end end
        end
      end},
      {30,function() for _,e in ipairs(scene.turrets) do if e.valid then e.status=chance(3)==1 and 2 or 1 end end end},
      {200,function()
        settings.global['fed-difficulty'].value=levels[chance(#levels)]
        raise('on_runtime_mod_setting_changed',{setting='fed-difficulty'})
      end},
      {200,function()
        settings.global['fed-night-attacks'].value=chance(3)==1
        raise('on_runtime_mod_setting_changed',{setting='fed-night-attacks'})
      end},
      -- What fell is built again, and the bases hear of it.
      {150,function()
        for _,e in ipairs(walls) do e.valid,e.health=true,60 end
        for i,e in ipairs(poles) do poles[i]=e.valid and e or place('electric-pole','small-electric-pole',192+i*9,8,40) if poles[i]~=e then scene.built[#scene.built+1]=poles[i] end end
        news()
      end}}
    news()
    -- Before a turn of the waves everyone in the front, in the support group or in both dies, one that fights sooner.
    function before_turn()
      if chance(200)>1 then return end
      local w=wave()
      if not w or w.group.state~=defines.group_state.attacking_target and chance(4)>1 then return end
      local support,how=w.support and w.support.group,chance(4)
      for _,g in ipairs{how<4 and w.group or support or w.group,how==3 and support or nil} do
        reached[g==support and 'support_dies' or 'front_dies']=true
        for _,u in ipairs{table.unpack(g.members)} do scene.die(u,artillery) end
      end
    end
    function before_slot()
      map.daytime=(game.tick/25000+seed*.17)%1
      for _,row in ipairs(EVENTS) do
        if chance(row[1])==1 then
          local w=wave()
          if w or not row.wave then row[2](w) end
        end
      end
      for _,w in pairs(storage.fed_waves.records) do
        reached[w.phase]=true
        for _,name in ipairs{'leaves','support','inside','answers','broke','dark'} do reached[name]=reached[name] or w[name] and true end
        reached.barred=reached.barred or w.breakin and w.breakin.barred
        one_meaning('wave',w)
        for _,part in ipairs(PARTS) do if type(w[part])=='table' then one_meaning(part,w[part]) end end
        for _,step in ipairs(w.steps) do one_meaning('step',step) end
      end
      for _,row in pairs(storage.fed_cycle.bases) do
        one_meaning('cycle',row)
        one_meaning('clutch',row.clutch)
      end
      for _,base in pairs(storage.fed_combat.bases) do one_meaning('book',base.book) end
      for _,entry in ipairs(storage.fed_breaches and storage.fed_breaches.queue or {}) do one_meaning('entry',entry) end
    end
    scene.play(12000)
  end
end

-- Four runs, and more until waves came to all of this, ten at most.
local WANTED='gathering leaves holding staging dispatched support answers breaks_in replan dig breach dark barred inside further '..
  'searches hunts gave_up home front_dies support_dies'
local function missing()
  for what in WANTED:gmatch('%S+') do if not reached[what] then return what end end
end
local seed=0
while seed<4 or seed<10 and missing() do
  seed=seed+1
  storage,before_slot,before_turn=nil,nil,nil
  scene_of=story(seed)
  local ok,why=xpcall(function() dofile('qa/lua/wave_scene.lua') end,debug.traceback)
  assert(ok,'seed '..seed..' at tick '..tostring(game.tick)..': '..tostring(why))
end
local lacks=missing()
assert(not lacks,'no wave came to that: '..tostring(lacks))
print('PASS waves live and die in the open game without a script error, and no field has two meanings')
