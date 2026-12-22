-- The scripted player of the war map. He has the same hands in every arm: he
-- keeps the turrets loaded, his trains carry ore and coal, and some time after
-- an attack on a side he comes himself and puts up again what fell. How well he
-- does it belongs to the stage of his base (its table `player`):
--   magazine, rounds, refill: what a gun turret holds after he looked at it, and
--     the ticks between two looks. Without refill the base loads its turrets itself.
--   reaction: ticks between the attack on a side and his visit. added, most: the
--     turrets he adds on one visit, and at most to a side.
--   robots: for each port of the base, none before they are researched.
--   reserve: what the factory holds when the run begins. stock: for the robots.
local area=require('area')
local turn=require('kit.turn')
local hands=require('base').player
local player={}

-- What the chests of the furnaces and boilers are filled to, and a machine that
-- burns coal and has no belt for it.
local FULL,FUEL=200,20

function player.new()
  local reserve={}
  for name,n in pairs(hands.reserve or {}) do reserve[name]=n end
  return {reserve=reserve,visits={},added={},placed=0}
end

local function stock(chest)
  for name,n in pairs(hands.stock) do
    local short=n-chest.get_item_count(name)
    if short>0 then chest.insert{name=name,count=short} end
  end
end

-- Robots up to ten for every port of the network, those in the air counted.
local function crew(port)
  local network=port.logistic_network
  local robots=hands.robots
  local short=network and robots*#network.cells-network.all_construction_robots or robots
  if short>0 then port.insert{name='construction-robot',count=math.min(short,robots)} end
  local packs=50-port.get_item_count('repair-pack')
  if packs>0 then port.insert{name='repair-pack',count=packs} end
end

-- The player's own work on a building once it stands.
function player.equip(s,e,row)
  if e.type=='ammo-turret' then e.insert{name=hands.magazine,count=hands.rounds}
  -- The oil of its pipeline comes later than its first enemy.
  elseif e.type=='fluid-turret' then e.insert_fluid{name='crude-oil',amount=100}
  elseif e.name=='roboport' then crew(e)
  elseif row and row.module then e.get_module_inventory().insert{name=row.module,count=3}
  -- What burns coal starts with some. The inserters of the boilers need power themselves.
  elseif e.burner then e.insert{name='coal',count=FUEL}
  elseif row and row.role=='stock' then stock(e)
  elseif row and row.role=='coal' then e.insert{name='coal',count=FULL}
  elseif row and (row.role=='feed' or row.role=='ammo') then e.insert{name=row.item or hands.magazine,count=FULL}
  elseif row and row.role=='ore' then e.insert{name=row.ore,count=FULL} end
end

function player.load(s,tick)
  if not hands.refill or tick%hands.refill~=0 then return end
  for _,turret in ipairs(s.find_entities_filtered{type='ammo-turret',force='player'}) do
    local short=hands.rounds-turret.get_item_count(hands.magazine)
    if short>0 then turret.insert{name=hands.magazine,count=short} end
  end
end

-- The trains: everything the mines brought up goes to the reserve, and from
-- there to the furnaces and the boilers. What the factory made is used up.
function player.trains(q,s)
  local reserve=q.player.reserve
  for _,row in ipairs(q.chests) do
    local chest=s.find_entity(row.name,row.at)
    if chest and row.role=='fuel' then
      local short=FUEL-chest.get_item_count('coal')
      if short>0 then chest.insert{name='coal',count=short} end
    elseif chest and (row.role=='feed' or row.role=='ammo') then
      -- What another part of his factory makes: there is always enough of it.
      local item=row.item or hands.magazine
      local short=FULL-chest.get_item_count(item)
      if short>0 then chest.insert{name=item,count=short} end
    elseif chest and row.role=='mined' then
      for _,item in ipairs(chest.get_inventory(defines.inventory.chest).get_contents()) do
        reserve[item.name]=(reserve[item.name] or 0)+item.count
      end
      chest.clear_items_inside()
    elseif chest and row.role=='goods' then chest.clear_items_inside()
    elseif chest then
      local item=row.role=='coal' and 'coal' or row.ore
      local n=math.min(reserve[item] or 0,FULL-chest.get_item_count(item))
      if n>0 then reserve[item]=reserve[item]-chest.insert{name=item,count=n} end
    end
  end
  for _,at in ipairs(q.stocks) do
    local chest=s.find_entity('storage-chest',at)
    if chest then stock(chest) end
  end
end

-- A side was hit: the player comes a minute later, once for all hits until then.
function player.attacked(q,tick,place,side,position)
  local key=place.name..'-'..side
  if not q.player.visits[key] then
    q.player.visits[key]={due=tick+hands.reaction,place=place.name,side=side,at={x=position.x,y=position.y}}
  end
end

local function quiet(s,at,radius)
  return s.count_entities_filtered{position=at,radius=radius,force='enemy',type='unit',limit=1}==0
end

-- Two more gun turrets behind the spot that was hit.
local function strengthen(q,s,visit,place)
  local key=place.name..'-'..visit.side
  local middle={x=q.origin.x+place.x,y=q.origin.y+place.y}
  local x,y=area.behind(place,visit.side,visit.at.x-middle.x,visit.at.y-middle.y,4)
  local spot={x=middle.x+x,y=middle.y+y}
  for _=1,hands.added do
    if (q.player.added[key] or 0)>=hands.most then return end
    local p=s.find_non_colliding_position('gun-turret',spot,16,1,true)
    local turret=p and s.create_entity{name='gun-turret',position=p,force='player',raise_built=true}
    if not turret then return end
    player.equip(s,turret)
    q.player.added[key]=(q.player.added[key] or 0)+1
    q.player.placed=q.player.placed+1
  end
end

-- What the robots cannot reach or have no port for, the player puts up himself.
local function restore(q,s,place)
  local at={x=q.origin.x+place.x,y=q.origin.y+place.y}
  local rx,ry=area.reach(place)
  for _,ghost in ipairs(s.find_entities_filtered{area={{at.x-rx-8,at.y-ry-8},{at.x+rx+8,at.y+ry+8}},
      type='entity-ghost',force='player'}) do
    -- Putting up one building can take away the ghost of another.
    local _,e
    if ghost.valid then _,e=ghost.revive{raise_revive=true} end
    if e then player.equip(s,e,q.roles[e.position.x..','..e.position.y]) end
  end
  for _,port in ipairs(s.find_entities_filtered{position=at,radius=math.max(rx,ry)*1.5,name='roboport',force='player'}) do crew(port) end
end

function player.visit(q,s,tick)
  for _,place in ipairs(q.places) do
    for _,side in ipairs(turn.ORDER) do
      local key=place.name..'-'..side
      local visit=q.player.visits[key]
      if visit and tick>=visit.due and quiet(s,visit.at,48) then
        q.player.visits[key]=nil
        strengthen(q,s,visit,place)
        restore(q,s,place)
      end
    end
  end
end

-- What lies between the places is outside the reach of the robots: poles, belts and rails.
function player.walk_line(q,s)
  for _,row in ipairs(q.line) do
    local ghost=s.find_entities_filtered{ghost_name=row.name,position=row.at,radius=1,limit=1}[1]
    if ghost and quiet(s,row.at,32) then ghost.revive{raise_revive=true} end
  end
end

return player
