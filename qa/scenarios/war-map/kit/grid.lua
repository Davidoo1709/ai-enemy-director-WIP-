-- The power grid of a base, set up when all its buildings stand, as a player
-- goes round at the end: what no pole reaches gets one, and the networks are
-- joined by lines of poles until there is one.
local wires={['small-electric-pole']={wire=7.5,supply=2.5},['medium-electric-pole']={wire=9,supply=3.5},
  ['big-electric-pole']={wire=30,supply=2},substation={wire=18,supply=9}}
local USERS={}
for _,name in ipairs{'electric-mining-drill','electric-furnace','assembling-machine-1','assembling-machine-2',
  'assembling-machine-3','lab','inserter','fast-inserter','long-handed-inserter','bulk-inserter','radar','roboport',
  'laser-turret','steam-engine','solar-panel','accumulator','pumpjack','oil-refinery','chemical-plant'} do USERS[name]=true end

-- One more machine at a pole is worth so many tiles of wire.
local WORTH=6

local function apart(a,b) return math.sqrt((a.x-b.x)^2+(a.y-b.y)^2) end

return function(base,pole)
  local s=base.world
  local reach=wires[pole]
  local poles={}
  for _,row in ipairs(s.rows) do
    if wires[row.name] then poles[#poles+1]=row end
  end

  local function supplied(row,by)
    local w,h=s.size(row.name,row.direction)
    local far=wires[by.name].supply
    return math.abs(row.x-by.x)<far+w/2-.1 and math.abs(row.y-by.y)<far+h/2-.1
  end

  -- The open tile within `far` of a spot that is best by `cost`.
  local function best(at,far,cost)
    local least,bx,by
    for x=math.floor(at.x-far)+.5,at.x+far do
      for y=math.floor(at.y-far)+.5,at.y+far do
        if s.free(pole,x,y) then
          local c=cost({x=x,y=y})
          if c and (not least or c<least) then least,bx,by=c,x,y end
        end
      end
    end
    assert(least,'no room for a pole at '..at.x..','..at.y)
    poles[#poles+1]=s.add(pole,bx,by)
    return poles[#poles]
  end

  -- Who has no pole yet. A new one goes where it serves the most of them, near another pole.
  local dark={}
  for _,row in ipairs(s.rows) do
    if USERS[row.name] then
      local reached=false
      for _,by in ipairs(poles) do
        if supplied(row,by) then reached=true break end
      end
      if not reached then dark[#dark+1]=row end
    end
  end
  while dark[1] do
    local by=best(dark[1],reach.supply+2,function(p)
      local here={name=pole,x=p.x,y=p.y}
      if not supplied(dark[1],here) then return end
      local near,served=math.huge,0
      for _,other in ipairs(poles) do near=math.min(near,apart(p,other)) end
      for _,row in ipairs(dark) do
        if supplied(row,here) then served=served+1 end
      end
      return near-WORTH*served
    end)
    local left={}
    for _,row in ipairs(dark) do
      if not supplied(row,by) then left[#left+1]=row end
    end
    dark=left
  end

  -- Networks by their first pole.
  local net={}
  local function root(i)
    while net[i]~=i do i=net[i] end
    return i
  end
  local function join(i)
    net[i]=i
    for k=1,i-1 do
      if apart(poles[i],poles[k])<=math.min(wires[poles[i].name].wire,wires[poles[k].name].wire) then
        local a,b=root(i),root(k)
        net[math.max(a,b)]=math.min(a,b)
      end
    end
  end
  for i=1,#poles do join(i) end
  while true do
    -- The nearest two poles of the first network and another one.
    local least,from,to
    for i=1,#poles do
      if root(i)==1 then
        for k=1,#poles do
          if root(k)~=1 then
            local far=apart(poles[i],poles[k])
            if not least or far<least then least,from,to=far,i,k end
          end
        end
      end
    end
    if not least then return end
    local at,goal=poles[from],poles[to]
    while apart(at,goal)>math.min(reach.wire,wires[goal.name].wire) do
      local wire=math.min(reach.wire,wires[at.name].wire)
      -- Straight on rather than askew.
      local last=at
      at=best(last,wire,function(p)
        if apart(p,last)>wire then return end
        return apart(p,goal)+.2*math.min(math.abs(p.x-last.x),math.abs(p.y-last.y))
      end)
      assert(apart(at,goal)<apart(last,goal)-1,'no way for poles from '..last.x..','..last.y..' to '..goal.x..','..goal.y)
      join(#poles)
    end
  end
end
