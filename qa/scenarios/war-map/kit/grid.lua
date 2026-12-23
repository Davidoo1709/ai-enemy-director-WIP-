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

-- from: the first building it looks at, so that a part of a base gets a grid of its own.
return function(base,pole,from)
  from=from or 1
  local s=base.world
  local reach=wires[pole]
  local poles={}
  for n=from,#s.rows do
    if wires[s.rows[n].name] then poles[#poles+1]=s.rows[n] end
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

  -- The poles by squares of the ground, so that only the near ones are asked.
  local SQUARE=12
  local squares={}
  local function square(x,y) return math.floor(x/SQUARE)*10000+math.floor(y/SQUARE) end
  local function enter(p)
    local at=square(p.x,p.y)
    squares[at]=squares[at] or {}
    table.insert(squares[at],p)
  end
  for _,p in ipairs(poles) do enter(p) end

  -- Who has no pole yet. A new one goes where it serves the most of them, near another pole.
  local dark={}
  for n=from,#s.rows do
    local row=s.rows[n]
    if USERS[row.name] then
      local reached=false
      for a=-1,1 do
        for b=-1,1 do
          for _,by in ipairs(squares[square(row.x+a*SQUARE,row.y+b*SQUARE)] or {}) do reached=reached or supplied(row,by) end
        end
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

  -- From the first pole on the network takes the one that lies the shortest way
  -- beyond a wire, and where that is farther than a wire it goes there by new poles.
  local beyond,nearest={},{}
  local open={}
  for i=2,#poles do open[#open+1],beyond[poles[i]]=poles[i],math.huge end
  local function joins(p)
    for _,other in ipairs(open) do
      local far=apart(p,other)-math.min(wires[p.name].wire,wires[other.name].wire)
      if far<beyond[other] then beyond[other],nearest[other]=far,p end
    end
  end
  if poles[1] then joins(poles[1]) end
  while open[1] do
    local index=1
    for i=2,#open do
      if beyond[open[i]]<beyond[open[index]] then index=i end
    end
    local goal=table.remove(open,index)
    local at=nearest[goal]
    while apart(at,goal)>math.min(wires[at.name].wire,wires[goal.name].wire) do
      local last=at
      local wire=math.min(reach.wire,wires[last.name].wire)
      -- Straight on rather than askew.
      at=best(last,wire,function(p)
        if apart(p,last)>wire then return end
        return apart(p,goal)+.2*math.min(math.abs(p.x-last.x),math.abs(p.y-last.y))
      end)
      assert(apart(at,goal)<apart(last,goal)-1,'no way for poles from '..last.x..','..last.y..' to '..goal.x..','..goal.y)
      joins(at)
    end
    joins(goal)
  end
end
