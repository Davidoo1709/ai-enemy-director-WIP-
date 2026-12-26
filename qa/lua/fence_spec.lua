-- A wall that a mod builds of other parts (0.40, compat/defences): the beams of the laser fence of Laser
-- Fence 2.0.4 are simple entities of one tile that bar the way and hurt who hits them. A line of
-- them is a line, a gap torn into it is a breach, and none of them is a building to strike at.
package.path='mod/?.lua;'..package.path
local raw=dofile('qa/lua/turret_raw.lua')()
local BOX={{-0.49,-0.49},{0.49,0.49}}
local REFLECTS={{range=3,damage_type='physical',action={type='direct',action_delivery={type='instant',
  target_effects={{type='script',effect_id='laserfence-reflect-damage'}}}}}}
local function thing(name,fields)
  local p={type='simple-entity-with-force',name=name,flags={'placeable-neutral','player-creation'},collision_box=BOX,attack_reaction=REFLECTS}
  for k,v in pairs(fields) do p[k]=v or nil end
  return p
end
raw['simple-entity-with-force']={
  ['laserfence-beam']=thing('laserfence-beam',{}),
  -- With the setting of the mod that lets everybody through.
  ['open-beam']=thing('open-beam',{}),
  ['statue']=thing('statue',{attack_reaction=false}),
  ['mending-post']=thing('mending-post',{attack_reaction={{range=3,action={type='direct',action_delivery={type='instant',
    target_effects={{type='damage',damage={amount=-5,type='healing'}}}}}}}}),
  ['big-crystal']=thing('big-crystal',{collision_box={{-1.4,-1.4},{1.4,1.4}}}),
  -- The other ways a prototype may write its box.
  ['named-beam']=thing('named-beam',{collision_box={left_top={x=-0.4,y=-0.4},right_bottom={x=0.4,y=0.4}}}),
  ['point-beam']=thing('point-beam',{collision_box={{x=-0.4,y=-0.4},{x=0.4,y=0.4}}}),
  ['named-crystal']=thing('named-crystal',{collision_box={left_top={-0.4,-1.4},right_bottom={0.4,1.4}}}),
  ['native-thorn']=thing('native-thorn',{flags={'placeable-neutral'}})}
-- A post that uses power is a machine.
raw['simple-entity-with-force']['powered-post']=thing('powered-post',{energy_source={type='electric'}})
raw.container={['spiked-chest']=thing('spiked-chest',{type='container',inventory_size=10})}
raw.wall={['spiked-wall']=thing('spiked-wall',{type='wall'})}
local priors=require('campaign.turret_priors').build(raw)
assert(table.concat(priors.fences,' ')=='laserfence-beam named-beam open-beam point-beam','the fences are '..table.concat(priors.fences,' '))

local f=dofile('qa/lua/front_fixture.lua')()
settings={global={['fed-difficulty']={value='medium'},['fed-experience']={value=false}}}
script.register_on_object_destroyed=function(object) return object.unique_id end
f.priors.data.fences=priors.fences
prototypes.mod_data['fed-roles']={data={units={}}}
prototypes.entity['laserfence-beam']={collision_mask={layers={player=true,object=true}}}
prototypes.entity['open-beam']={collision_mask={layers={item=true,object=true,water_tile=true}}}
prototypes.get_entity_filtered=function() return {{type='simple-entity-with-force',is_building=true},{type='pipe',is_building=true}} end
local defences=require('compat.defences')
assert(table.concat(defences.fences(),' ')=='laserfence-beam','a beam that lets units through bars the way')

local contacts=require('field.contact_map')
local crossing=require('field.line_crossing')
local intel=require('field.intelligence')
local breach=require('field.breach')
local bases=require('field.bases')
local engagements=require('field.engagements')
local wave_registry=require('campaign.wave_registry')
local s=engagements.state()
local home=f.entity('unit-spawner','biter-spawner',0,0,f.enemy)
s.nests[1]={id=home.unit_number,nest=home}
s.index[home.unit_number]=1
bases.migrate(s)

local function beam(x,y)
  local e=f.entity('simple-entity-with-force','laserfence-beam',x,y,f.player)
  e.prototype.is_building=true
  return e
end
local line={}
for y=-20,20 do if y~=0 then line[#line+1]=beam(100,y) end end
local HOLE={x=100,y=0}

-- The line stands on both sides of the hole.
do
  local function walk(...)
    local track={}
    for i,q in ipairs{...} do track[i]={x=q[1],y=q[2]} end
    return crossing.of(track,{position=HOLE,width=0})
  end
  assert(walk({40,0},{110,0})=='through' and not walk({40,12},{98,12}),'the way through a fence')
  assert(walk({40,12},{110,12})=='beside','the fence has no line beside its hole')
end

-- What a unit sees: the beams guard the plant like a wall, are no cards, and leave the other buildings their
-- twelve places.
do
  local unit=f.entity('unit','small-biter',90,0,f.enemy)
  local plant=f.entity('solar-panel','solar-panel',96,3,f.player)
  local pipes={}
  for i=1,3 do
    pipes[i]=f.entity('pipe','pipe',80,i,f.player)
    pipes[i].prototype.is_building=true
  end
  local _,cards=intel.wave_scan({cards={},defenses={}},unit,5,{x=0,y=0})
  local kinds={}
  for _,card in ipairs(cards) do
    kinds[card.kind]=(kinds[card.kind] or 0)+1
    if card.id==plant.unit_number then assert(card.front:match('^G0L0F0W1T0P%x+$'),'the front of the plant is '..card.front) end
  end
  assert(kinds['solar-panel']==1 and kinds.pipe==3 and not kinds['simple-entity-with-force'],'the fence hides buildings, or is one')
  intel.impact(s,home,line[1],6)
  assert(#bases.book(s,home).cards==0,'a hit on a fence is a card')
  for _,e in ipairs(pipes) do e.valid=false end
  plant.valid=false

  -- A beam falls: a breach of a wall, one for the 24 tiles around, until a beam stands there again.
  local g=f.map.create_unit_group{position={x=90,y=0},force=f.enemy}
  unit.commandable={}
  g.members[1],unit.commandable.parent_group=unit,g
  local wave=wave_registry.register(g,bases.of(s,home).id,0)
  for i=20,22 do
    line[i].health=0
    breach.record{entity=line[i],cause=unit,tick=10+i}
    line[i].valid=false
  end
  local filed=wave.notes.breaches
  assert(#filed==1 and filed[1].type=='wall' and filed[1].position.y==-1,'the gap in a fence is no breach of a wall')
  assert(not contacts.closed(unit,filed[1].position))
  -- A beam that belongs to nobody the enemy fights closes nothing.
  local stray=beam(100,filed[1].position.y)
  stray.force=f.enemy
  assert(not contacts.closed(unit,filed[1].position),'a beam of the enemy closes the hole')
  stray.valid=false
  beam(100,filed[1].position.y)
  assert(contacts.closed(unit,filed[1].position),'a fence that stands again leaves the hole open')
  -- A scout files the same.
  local op={field_notes={},scout=unit}
  intel.defense_died(op,unit,line[1],50)
  assert(op.field_notes.breaches[1].type=='wall' and not op.field_notes.gone,'a scout took a beam for a turret')
end

-- A wave tears at a fence as at a wall: its hits are no headway behind the line, and it knows that it tore one. A beam that
-- falls does not end its way in.
do
  local wave_watch=require('campaign.wave_watch')
  local biter=f.entity('unit','small-biter',98,10,f.enemy)
  local g=f.map.create_unit_group{position={x=98,y=10},force=f.enemy}
  biter.commandable={parent_group=g}
  g.members[1]=biter
  local wave=wave_registry.register(g,bases.of(s,home).id,0)
  wave.siege,wave.breakin={lows={},from=0,beyond=7},{}
  local function hit(target,health)
    wave_watch.hit{entity=target,cause=biter,tick=300,final_health=health,final_damage_amount=5}
  end
  hit(line[30],50)
  assert(wave.siege.from==300 and wave.siege.beyond==7,'a hit on a fence is headway behind it')
  assert(wave.torn==300 and wave.torn_wall==300,'the wave does not know that it tears at a fence')
  hit(line[30],0)
  assert(wave.breakin,'a beam that fell ends the way in')
end
print('PASS a fence of a mod is a line of walls')
