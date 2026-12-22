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
prototypes.mod_data={}

local function damage(amount,kind)
  return {{type='direct',action_delivery={{type='instant',target_effects={{type='damage',damage={amount=amount,type=kind}}}}}}}
end
prototypes.item={['firearm-magazine']={ammo_category={name='bullet'},
  get_ammo_type=function() return {action=damage(5,'physical'),range_modifier=1} end}}
prototypes.get_item_filtered=function() return prototypes.item end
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
  -- A wave that was sent has its row in the report and keeps nothing.
  wave.sent,wave.weighed=true,nil
  order.peripheral(s,wave,12)
  assert(not wave.weighed,'a wave that was sent keeps the candidates')
  asked('a wave that was sent',1)
  local row={id=902,members={},slots=1,weighed={list={}}}
  require('campaign.wave_log').sent(row,nil,{},{},nil,12)
  assert(not row.weighed,'a logged wave keeps the candidates')
  targets.candidates=work
end
print('PASS one decision of a wave works out the candidates of its base once')
