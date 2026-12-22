-- One update of the wave cycle sorts the stock by bases once, however many bases look for
-- their clutch in it, and sees who waits as it is at each look.
package.path='mod/?.lua;'..package.path
local f=dofile('qa/lua/front_fixture.lua')()
f.enemy.get_evolution_factor=function() return .5 end
f.map.peaceful_mode=false
table_size=function(t) local n=0 for _ in pairs(t) do n=n+1 end return n end
prototypes.mod_data={['fed-roles']={data={units={['small-biter']={role='biter',tier=1,slots=1,price=1,evolution=0}}}}}
package.loaded['field.breach']={open_near=function() end}
local card
package.loaded['campaign.wave_targets']={known=function() return card end}
local bases=require('field.bases')
local brood=require('campaign.brood')
local units=require('campaign.brood_units')
local cycle=require('campaign.wave_cycle')
local s=require('field.engagements').state()

local lookups=0
local of=bases.of
bases.of=function(...) lookups=lookups+1 return of(...) end

local gone,started
local function start(wave)
  gone[#gone+1]=wave.base
  if started then started(wave) end
end
cycle.bind{waiting=function() end,host=function() end,start=start,slots_of=function() return 1 end,
  register=function(group,id) return {base=id,group=group} end}

-- Bases of one nest each that all hold a ready clutch of so many units. Returns the rows of
-- the cycle, the base ids and the stock records of each base.
local function colony(count,size)
  s.nests,s.index,s.bases,s.base_cells,s.queues={},{},nil,nil,nil
  gone,started,card={},nil,nil
  storage.fed_brood={scout_jobs={},assault_jobs={},stock={},stock_size=0,local_count={},born=0,spots={},spent=0,failed=0,lost=0}
  storage.fed_cycle={bases={},bought=0,alone=0,ended={},outcomes={}}
  storage.fed_director={}
  local homes={}
  for i=1,count do
    local nest=f.entity('unit-spawner','biter-spawner',200*i,0,f.enemy)
    homes[i],s.nests[i],s.index[nest.unit_number]=nest,{id=nest.unit_number,nest=nest},i
  end
  bases.migrate(s)
  local ids,records={},{}
  for i,nest in ipairs(homes) do
    ids[i],records[i]=of(s,nest).id,{}
    storage.fed_cycle.bases[ids[i]]={clutch={preset='nests',bought=0,ready=0}}
  end
  -- The units of the bases hatched in turns, so their numbers interleave.
  for _=1,size do
    for i,nest in ipairs(homes) do
      local u=f.entity('unit','small-biter',nest.position.x+3,0,f.enemy)
      u.ai_settings={join_attacks=true}
      u.commandable={set_command=function(c) u.commandable.command=c end}
      local record={unit=u,origin=nest.unit_number,home=nest,base=ids[i],clutch=true}
      storage.fed_brood.stock[u.unit_number]=record
      units.wait_at_nest(u)
      table.insert(records[i],record)
    end
  end
  storage.fed_brood.stock_size=count*size
  return storage.fed_cycle.bases,ids,records
end
local function update(tick,alone)
  game.tick,lookups=tick,0
  cycle.update(s,tick,{joint_strikes=3,alone_ticks=alone or 36000})
end

-- The looks of clutches that wait on cost one pass over the stock, and so do those of
-- clutches that all leave.
for _,case in ipairs{{4,45},{12,60}} do
  local count,size=table.unpack(case)
  local rows,ids=colony(count,size)
  update(600)
  assert(#gone==0 and rows[ids[count]].clutch.ready==0,'a clutch left before its time')
  assert(lookups==count*size,count..' waiting clutches read the base of a unit '..lookups..' times for '..count*size..' units')
  update(36000)
  assert(#gone==count,#gone..' of '..count..' clutches left')
  assert(lookups==count*size,count..' leaving clutches read the base of a unit '..lookups..' times for '..count*size..' units')
end
-- The same holds for three clutches that agree on a joint strike.
do
  colony(3,45)
  card={position={x=3000,y=0}}
  update(1200,1200)
  assert(#gone==1 and storage.fed_director.blow==1200,'no joint strike')
  assert(lookups==135,'a joint strike read the base of a unit '..lookups..' times for 135 units')
end
print('PASS an update sorts the stock by bases once')

-- Each clutch leaves with its own units, by unit number, and none twice.
do
  local _,_,records=colony(3,5)
  local seen,parties={},{}
  started=function(wave) parties[#parties+1]=wave.group.members end
  update(36000)
  for i,party in ipairs(parties) do
    assert(#party==5,'clutch '..i..' left with '..#party..' units')
    for k,u in ipairs(party) do
      assert(u==records[i][k].unit and not seen[u],'clutch '..i..' took a unit that is not its own')
      seen[u]=true
    end
  end
  assert(#parties==3)
end
print('PASS each clutch leaves with its own units')

-- A clutch that comes home while another one leaves in the same update is there for its base.
do
  local rows,ids,records=colony(2,3)
  local clutch=rows[ids[2]].clutch
  local list={}
  for i,record in ipairs(records[2]) do list[i],record.clutch=record.unit,nil end
  rows[ids[2]].clutch=nil
  started=function(wave)
    if wave.base==ids[1] then cycle.on_returned({base=ids[2],clutch=clutch},list,36000) end
  end
  update(36000)
  assert(table.concat(gone,' ')==ids[1]..' '..ids[2],'a clutch that came home in the update was not seen')
end
print('PASS who waits is read anew at each look')
