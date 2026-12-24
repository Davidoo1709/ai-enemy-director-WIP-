-- The way into a closed line: what a group tears down to get from where it stands to a place
-- behind it.
--
-- The engine finds that way too, but it asks for a path for every unit, and before it goes
-- through a line it looks at all the ground around the factory. Until then the units stand
-- before it, 300 to 600 ticks on a small map and longer on a large one, under the fire
-- of the turrets behind it. An attack on an area starts at once, but there every unit tears at
-- something else and no way in comes of it.
--
-- So the search here is a small one: the tiles of a box of 48 by 48 around the two places, from
-- tile to tile across their sides. Every building of the player that the units collide with is
-- in the way, walls and gates like a row of solar panels; what they walk over, belts and
-- rails, is not. A building costs as many tiles as the group could walk in the time it
-- takes to tear down what is left of it, which the caller knows, and what it cannot hurt, or not in the time of
-- 200 tiles, 1,000 ticks and more, is closed, like cliffs and the water they cannot wade through. So is a
-- building that a script protects, and what stands in the same place with it. So the way is the fastest one: round
-- the end of a line near by, and through it where it is weakest.
--
-- Trees and rocks are not torn down, but between them a group comes on slowly (field.woods). A tile costs as much
-- more as trees stand on it and the eight around it, so the way leads over the cleared side, through a
-- glade or to a gap near by, if that is faster. Where no building stands no wood is looked at.
--
-- The work of one search has an end: after 1,300 tiles where a building has to fall there is no way. A field of
-- panels 28 tiles deep stays below that. What is lost is a way through ground built all over with small buildings of
-- many kinds, or round a goal nobody can get at; there an attack on the area, where every unit finds something to
-- tear down, does as well.
--
-- A group that walks, or attacks an area, goes through a hole of 3 tiles at once, and stands
-- before one of 1 or 2 tiles as before a closed line (2.1.28), while units that attack one
-- thing find their way through a single tile each. So the way of a group (wide) takes down the
-- buildings beside it as well, wherever it is narrower than 3 tiles between two of them, or one
-- and ground that is closed.
--
-- A small unit pressed to a building stands in its outer tile. One that cannot fall is not in the way there, only its
-- other tiles are.
--
-- The place to go to may lie in a building or on closed ground, since it is often only a point on the
-- way: whatever is built over it stands in no way, and instead of closed ground the search goes to an open
-- tile near it. Costs are whole numbers and equal ones are taken in the order of the tiles, so
-- every peer finds the same way.
local woods=require('field.woods')
local dig={side=48,most=200,work=1300}

local SIDE,MOST,WORK=dig.side,dig.most,dig.work
local TILES=SIDE*SIDE
-- A tree weighs on the nine tiles around it.
local TREE=woods.toll/9

-- The price in whole tiles, nil for more than 200: the search counts up to what a way costs, and a
-- mod's wall may have any health.
local function in_tiles(price) return price and price<=MOST and math.max(1,math.ceil(price)) or nil end

-- An open tile near the one, itself if it is one: the first in the rings around it.
local function open_at(k,closed)
  local cx,cy=k%SIDE,math.floor(k/SIDE)
  for r=0,SIDE-1 do
    for y=math.max(0,cy-r),math.min(SIDE-1,cy+r) do
      for x=cx-r,cx+r,math.abs(y-cy)==r and 1 or 2*r do
        if x>=0 and x<SIDE and not closed[y*SIDE+x] then return y*SIDE+x end
      end
    end
  end
end

-- The tile a unit starts from: its own, but pressed to what stays it stands in a closed one, and then it is the open one beside
-- that on its own side. x, y is where it stands, in tiles of the box.
local function start_at(x,y,closed)
  local column,row=math.floor(x),math.floor(y)
  local k=row*SIDE+column
  if not closed[k] then return k end
  local dx,dy=x-column-.5,y-row-.5
  local across,along=k+(dx<0 and -1 or 1),k+(dy<0 and -SIDE or SIDE)
  if math.abs(dx)<math.abs(dy) then across,along=along,across end
  return not closed[across] and across or not closed[along] and along or k
end

-- The buildings that a group at the one place tears down on its fastest way to the other, at
-- most 28 tiles away, as entities in the order it comes to them; none where the way is open, nil
-- when there is none within the box. about = {layers=the collision layers of the units, forces=
-- those they fight, price(prototype, quality)=what such a building costs in tiles while it is whole, or nil, wide=true for a
-- group that walks, shut=places from which the way keeps the distance apart}.
function dig.way(surface,from,to,about)
  local wide,shut=about.wide,about.shut or {}
  local left,top=math.floor((from.x+to.x-SIDE)/2),math.floor((from.y+to.y-SIDE)/2)
  local area={{left,top},{left+SIDE,top+SIDE}}
  -- Each tile's building as its place in the list, and which tiles are closed.
  local list,costs,owner,closed,fixed={},{},{},{},{}
  local gx,gy=math.floor(to.x)-left,math.floor(to.y)-top
  local goal=gy*SIDE+gx
  -- There may be a thousand, of a few kinds: what the kind says is read once.
  local kinds={}
  for _,e in ipairs(surface.find_entities_filtered{area=area,force=about.forces,collision_mask=about.layers}) do
    local quality=e.quality
    local name=e.name..' '..quality.name
    local kind=kinds[name]
    if kind==nil then
      local proto=e.prototype
      kind=proto.is_building and {w=proto.tile_width,h=proto.tile_height,price=about.price(proto,quality)} or false
      kinds[name]=kind
    end
    if kind then
      local p,w,h,cost=e.position,kind.w,kind.h,in_tiles(kind.price and e.destructible and kind.price*e.get_health_ratio())
      if w~=h then w,h=e.tile_width,e.tile_height end
      for _,q in ipairs(shut) do
        if (p.x-q.x)^2+(p.y-q.y)^2<=about.apart^2 then cost=nil end
      end
      local x1,y1=math.floor(p.x-w/2+.5)-left,math.floor(p.y-h/2+.5)-top
      local i=#list+1
      list[i],costs[i],fixed[i]=e,cost or 0,not cost
      -- What lies over the goal is not in the way.
      local over=gx>=x1 and gx<x1+w and gy>=y1 and gy<y1+h
      for y=math.max(0,y1),over and -1 or math.min(SIDE-1,y1+h-1) do
        for x=math.max(0,x1),math.min(SIDE-1,x1+w-1) do
          local k=y*SIDE+x
          if not fixed[owner[k]] then owner[k]=i end
          -- What stands beside a building at the edge of the box is not known.
          if not cost or wide and (x==0 or y==0 or x==SIDE-1 or y==SIDE-1) then closed[k]=true end
        end
      end
    end
  end
  if not list[1] then return {} end
  if surface.count_tiles_filtered{area=area,collision_mask=about.layers,limit=1}>0 then
    for _,t in ipairs(surface.find_tiles_filtered{area=area,collision_mask=about.layers}) do
      closed[(t.position.y-top)*SIDE+t.position.x-left]=true
    end
  end
  for _,e in ipairs(surface.find_entities_filtered{area=area,type='cliff'}) do
    local b=e.bounding_box
    for y=math.max(top,math.floor(b.left_top.y)),math.min(top+SIDE,math.ceil(b.right_bottom.y))-1 do
      for x=math.max(left,math.floor(b.left_top.x)),math.min(left+SIDE,math.ceil(b.right_bottom.x))-1 do
        closed[(y-top)*SIDE+x-left]=true
      end
    end
  end
  -- What the wood adds to the price of a tile, in whole tiles; nil where the box has none.
  local slow
  for _,e in ipairs(surface.find_entities_filtered(woods.among(area,about.layers))) do
    local p=e.position
    local column,row=math.floor(p.x)-left,math.floor(p.y)-top
    slow=slow or {}
    for y=math.max(0,row-1),math.min(SIDE-1,row+1) do
      for x=math.max(0,column-1),math.min(SIDE-1,column+1) do
        local k=y*SIDE+x
        slow[k]=(slow[k] or 0)+TREE
      end
    end
  end
  goal=open_at(goal,closed)
  if not goal then return end
  local start=start_at(from.x-left,from.y-top,closed)

  -- The nearest tile on one side that stays in the way once the building of the tile is gone,
  -- within 2, and how far it is. What lies beyond the box is not known and counts as such a tile
  -- (-1).
  local function side(k,step,own)
    local column=k%SIDE
    for d=1,2 do
      local n=k+d*step
      if n<0 or n>=TILES or (step==1 or step==-1) and (column+d*step<0 or column+d*step>=SIDE) then return -1,d end
      if closed[n] or owner[n] and owner[n]~=own then return n,d end
    end
  end
  -- What must fall for the way over the tile, its own building first, and false where nothing
  -- must. With less than 3 tiles between two things, those right beside the tile fall. One that
  -- stays closes the tile.
  local falls,work={},0
  local function what_falls(k)
    local own=owner[k]
    -- Closed tiles are not asked, but for the start.
    if fixed[own] then own=nil end
    local found=own and {own} or false
    if wide then
      for step=1,SIDE,SIDE-1 do
        local a,da=side(k,-step,own)
        local b,db=side(k,step,own)
        for i=1,a and b and 2 or 0 do
          local building=i==1 and da==1 and owner[a] or i==2 and db==1 and owner[b]
          if building and fixed[building] then closed[k]=true
          elseif building then
            found=found or {}
            found[#found+1]=building
          end
        end
      end
    end
    falls[k]=found
    if found then work=work+1 end
    return found
  end
  -- What the buildings that fall for one tile cost, less those that fall for the tile before it.
  local NONE={}
  local function toll(new,old)
    local sum=0
    old=old or NONE
    for i=1,#new do
      local b=new[i]
      if b~=old[1] and b~=old[2] and b~=old[3] and b~=old[4] and b~=old[5] then sum=sum+costs[b] end
    end
    return sum
  end

  -- The tiles wait in lists by what the way through them costs at least; the newest of a list
  -- comes first.
  gx,gy=goal%SIDE,math.floor(goal/SIDE)
  local cost,reached,done={[start]=0},{},{}
  local at=math.abs(start%SIDE-gx)+math.abs(math.floor(start/SIDE)-gy)
  local lists,waiting={[at]={start}},1
  what_falls(start)
  local steps={1,-1,SIDE,-SIDE}
  while waiting>0 and work<WORK and not done[goal] do
    local row=lists[at]
    while row and row[1] do
      local k=row[#row]
      row[#row]=nil
      waiting=waiting-1
      if not done[k] then
        done[k]=true
        if k==goal then break end
        local column,spent=k%SIDE,cost[k]
        for i=1,4 do
          local n=k+steps[i]
          if n>=0 and n<TILES and not (i==1 and column==SIDE-1 or i==2 and column==0) and not done[n] and not closed[n] then
            local fall=falls[n]
            if fall==nil then fall=what_falls(n) end
            local c=spent+1+(slow and math.floor(slow[n] or 0) or 0)+(fall and toll(fall,falls[k]) or 0)
            if not closed[n] and (not cost[n] or c<cost[n]) then
              cost[n],reached[n]=c,k
              local f=c+math.abs(n%SIDE-gx)+math.abs(math.floor(n/SIDE)-gy)
              local next_row=lists[f]
              if next_row then next_row[#next_row+1]=n else lists[f]={n} end
              waiting=waiting+1
            end
          end
        end
      end
    end
    lists[at]=nil
    at=at+1
  end
  if not done[goal] then return end
  local tiles,k={},goal
  while k do tiles[#tiles+1],k=k,reached[k] end
  local way,taken={},{}
  for i=#tiles,1,-1 do
    for _,b in ipairs(falls[tiles[i]] or {}) do
      if not taken[b] then way[#way+1],taken[b]=list[b],true end
    end
  end
  return way
end

return dig
