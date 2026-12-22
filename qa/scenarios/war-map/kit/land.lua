-- The ground of a base: lakes, ore, cliffs and woods, as lists for the world to
-- lay (world.lua). A shape is an outline of corners or an ellipse {x,y,rx,ry} in
-- the frame it is drawn in. Water and cliffs come before the buildings, woods
-- after them: a tree grows only where nothing stands.
local area=require('area')

local TREES={'tree-02','tree-03','tree-04','tree-08'}
-- Every cliff stands in a cell of 4 by 4 tiles, half a tile below its middle.
local CELL=4

-- Tiles deep in the shape, negative outside.
local function depth(shape,x,y)
  if shape.rx then
    local dx,dy=x-shape.x,y-shape.y
    return (1-math.sqrt((dx/shape.rx)^2+(dy/shape.ry)^2))*math.min(shape.rx,shape.ry)
  end
  return area.depth({outline=shape},x,y)
end

local function bounds(shape,more)
  if shape.rx then return shape.x-shape.rx-more,shape.y-shape.ry-more,shape.x+shape.rx+more,shape.y+shape.ry+more end
  local left,top,right,bottom=math.huge,math.huge,-math.huge,-math.huge
  for _,c in ipairs(shape) do
    left,top,right,bottom=math.min(left,c[1]),math.min(top,c[2]),math.max(right,c[1]),math.max(bottom,c[2])
  end
  return left-more,top-more,right+more,bottom+more
end

-- Every tile of the shape with its depth. The edge wavers by up to `rough`
-- tiles, as a shore does: random heights every GRAIN tiles, evened out between.
local GRAIN=6
local function each(s,shape,rough,visit)
  local left,top,right,bottom=bounds(shape,rough)
  left,top,right,bottom=math.floor(left),math.floor(top),math.ceil(right)-1,math.ceil(bottom)-1
  local heights={}
  for a=0,math.floor((right-left)/GRAIN)+1 do
    heights[a]={}
    for b=0,math.floor((bottom-top)/GRAIN)+1 do heights[a][b]=2*s.random()-1 end
  end
  for i=left,right do
    for j=top,bottom do
      local a,b=(i-left)/GRAIN,(j-top)/GRAIN
      local a0,b0=math.floor(a),math.floor(b)
      a,b=a-a0,b-b0
      local height=(heights[a0][b0]*(1-a)+heights[a0+1][b0]*a)*(1-b)+(heights[a0][b0+1]*(1-a)+heights[a0+1][b0+1]*a)*b
      local deep=depth(shape,i+.5,j+.5)+rough*height
      if deep>0 then visit(i,j,deep) end
    end
  end
end

local function tile(s,i,j)
  local x,y=s.point(i+.5,j+.5)
  return math.floor(x),math.floor(y)
end

return function()
  local land={water={},ore={},cliffs={},trees={}}
  local ores={}

  function land.lake(s,shape,rough)
    each(s,shape,rough or 2,function(i,j,deep)
      if s.standing(i,j) then return end
      local x,y=tile(s,i,j)
      s.take(i,j,'water')
      land.water[#land.water+1]={x=x,y=y,name=deep>5 and 'deepwater' or 'water'}
    end)
  end

  -- Ore lies under what stands on it, and thicker in the middle of its patch.
  function land.patch(s,name,shape,amount)
    each(s,shape,1.5,function(i,j,deep)
      local x,y=tile(s,i,j)
      if ores[x..','..y] or s.standing(i,j)=='water' or s.standing(i,j)=='cliff' then return end
      ores[x..','..y]=true
      land.ore[#land.ore+1]={name=name,x=x+.5,y=y+.5,amount=math.floor(amount*math.min(1,.3+deep/8))}
    end)
  end

  -- The wells of an oil field, each under its pumpjack.
  function land.well(s,i,j,amount)
    local x,y=s.point(i+1.5,j+1.5)
    land.ore[#land.ore+1]={name='crude-oil',x=x,y=y,amount=amount}
  end

  -- A line of cliffs from cell to cell. Each piece tells the side it comes from
  -- and the one it goes to, so that the line has no hole.
  function land.cliff(s,points)
    local cells={}
    local function step(a,b)
      local last=cells[#cells]
      if last and last[1]==a and last[2]==b then return end
      cells[#cells+1]={a,b}
    end
    for n=1,#points-1 do
      local x,y=s.point(points[n][1],points[n][2])
      local tx,ty=s.point(points[n+1][1],points[n+1][2])
      local length=math.max(math.abs(tx-x),math.abs(ty-y))
      for k=0,length do
        local a,b=math.floor((x+(tx-x)*k/length)/CELL),math.floor((y+(ty-y)*k/length)/CELL)
        local last=cells[#cells]
        -- Pieces join at their sides, not at their corners.
        if last and last[1]~=a and last[2]~=b then step(a,last[2]) end
        step(a,b)
      end
    end
    local function toward(from,to)
      if not to then return 'none' end
      if to[1]~=from[1] then return to[1]>from[1] and 'east' or 'west' end
      return to[2]>from[2] and 'south' or 'north'
    end
    for n,cell in ipairs(cells) do
      land.cliffs[#land.cliffs+1]={x=CELL*cell[1]+2,y=CELL*cell[2]+2.5,
        orientation=toward(cell,cells[n-1])..'-to-'..toward(cell,cells[n+1])}
      s.claim(CELL*cell[1],CELL*cell[2],CELL,'cliff')
    end
  end

  -- density: trees for each open tile. A glade is a wood of density 0 drawn before.
  function land.wood(s,shape,density,rough)
    each(s,shape,rough or 4,function(i,j,deep)
      local grows=s.random()<density*math.min(1,.35+deep/8)
      local name,dx,dy=TREES[s.random(#TREES)],s.random()-.5,s.random()-.5
      if not grows or s.standing(i,j) then return end
      local x,y=s.point(i+.5+dx*.6,j+.5+dy*.6)
      s.take(i,j,'tree')
      land.trees[#land.trees+1]={name=name,x=x,y=y}
    end)
  end

  -- Open ground that no wood grows on.
  function land.glade(s,shape,rough)
    each(s,shape,rough or 3,function(i,j)
      if not s.standing(i,j) then s.take(i,j,'glade') end
    end)
  end
  return land
end
