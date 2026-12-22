-- What a player draws as a line: belts, pipes, poles and walls, with the turrets
-- behind them. A line is a list of corners {i,j}, the tiles it turns on.
local lines={}

local BELTS={['transport-belt']={under='underground-belt',reach=5},
  ['fast-transport-belt']={under='fast-underground-belt',reach=7}}
local PIPE_REACH=10
local BACK={north='south',east='west',south='north',west='east'}

local function toward(a,b)
  assert(a[1]==b[1] or a[2]==b[2],'a line runs askew from '..a[1]..','..a[2]..' to '..b[1]..','..b[2])
  if a[1]~=b[1] then return b[1]>a[1] and 'east' or 'west' end
  return b[2]>a[2] and 'south' or 'north'
end
lines.toward=toward

-- The tiles of a line with the direction it leaves each in.
local function tiles(points)
  local list={}
  for n=1,#points-1 do
    local a,b=points[n],points[n+1]
    local way=toward(a,b)
    local di,dj=b[1]>a[1] and 1 or b[1]<a[1] and -1 or 0,b[2]>a[2] and 1 or b[2]<a[2] and -1 or 0
    for k=n==1 and 0 or 1,math.max(math.abs(b[1]-a[1]),math.abs(b[2]-a[2])) do
      list[#list+1]={i=a[1]+di*k,j=a[2]+dj*k,way=way}
    end
    -- The corner itself already goes the new way.
    if n<#points-1 then list[#list].way=toward(b,points[n+2]) end
  end
  return list
end

-- The tile behind an obstacle where the line comes up again: the next one may be
-- the start of another crossing, so it has to be open too.
local function landing(s,list,k,reach)
  for m=k+2,math.min(#list,k+reach) do
    if list[m].way~=list[k].way and m<#list then break end
    local open=not s.standing(list[m].i,list[m].j)
    if open and (m==#list or not s.standing(list[m+1].i,list[m+1].j)) then return m end
  end
  error('a line cannot pass '..tostring(s.standing(list[k+1].i,list[k+1].j))..' at '..list[k+1].i..','..list[k+1].j)
end

-- A belt that goes underground where something stands in its way. last: the
-- direction of its last tile, where it differs from the line's own.
function lines.belt(s,name,points,last)
  local kind=BELTS[name]
  local list=tiles(points)
  list[#list].way=last or list[#list].way
  local k=1
  while k<=#list do
    local t=list[k]
    if list[k+1] and s.standing(list[k+1].i,list[k+1].j) then
      local m=landing(s,list,k,kind.reach)
      s.put(kind.under,t.i,t.j,{direction=t.way,type='input'})
      s.put(kind.under,list[m].i,list[m].j,{direction=t.way,type='output'})
      k=m+1
    else
      s.put(name,t.i,t.j,{direction=t.way})
      k=k+1
    end
  end
end

-- A pipeline: underground on its straight stretches, so that one can walk
-- through it, with pipes at its ends and corners.
function lines.pipe(s,points)
  local list=tiles(points)
  local k=1
  while k<=#list do
    local t,m=list[k],nil
    if k>1 then
      for n=k+1,math.min(#list-1,k+PIPE_REACH) do
        if list[n].way~=t.way then break end
        if not s.standing(list[n].i,list[n].j) and not s.standing(list[n+1].i,list[n+1].j) then m=n end
      end
    end
    if m and m>k+1 then
      s.put('pipe-to-ground',t.i,t.j,{direction=BACK[t.way]})
      s.put('pipe-to-ground',list[m].i,list[m].j,{direction=t.way})
      k=m+1
    else
      s.put('pipe',t.i,t.j)
      k=k+1
    end
  end
end

-- Tiles around a spot, nearest first.
local NEAR={}
for di=-4,4 do
  for dj=-4,4 do NEAR[#NEAR+1]={di,dj,di*di+dj*dj+(di+4)/100+(dj+4)/10000} end
end
table.sort(NEAR,function(a,b) return a[3]<b[3] end)

-- The building on the spot, or beside it if something stands there.
function lines.near(s,name,i,j,extra)
  for _,d in ipairs(NEAR) do
    if s.fits(name,i+d[1],j+d[2],extra and extra.direction) then return s.put(name,i+d[1],j+d[2],extra) end
  end
  error('no room for '..name..' at '..i..','..j)
end

-- Poles along a line, at most `step` tiles apart, and one at each corner.
function lines.poles(s,name,points,step,extra)
  local function pole(i,j)
    local row={}
    for k,v in pairs(extra or {}) do row[k]=v end
    lines.near(s,name,i,j,row)
  end
  pole(points[1][1],points[1][2])
  for n=1,#points-1 do
    local a,b=points[n],points[n+1]
    local far=math.max(math.abs(b[1]-a[1]),math.abs(b[2]-a[2]))
    local parts=math.ceil(far/step)
    for k=1,parts do
      pole(math.floor(a[1]+(b[1]-a[1])*k/parts+.5),math.floor(a[2]+(b[2]-a[2])*k/parts+.5))
    end
  end
end

local function within(list,i,j)
  for _,box in ipairs(list or {}) do
    if i>=box[1] and j>=box[2] and i<=box[3] and j<=box[4] then return true end
  end
end

-- A wall of `rows` rows. The outermost runs through the points, the others lie
-- to the right of the way it goes. closed: the last point joins the first. gaps
-- and gates are boxes of tiles {i1,j1,i2,j2}. What already stands keeps its place.
function lines.wall(s,points,options)
  options=options or {}
  local n=#points
  local function leg(a) return points[a],points[a%n+1] end
  local legs=options.closed and n or n-1
  local RIGHT={north={1,0},east={0,1},south={-1,0},west={0,-1}}
  for row=0,(options.rows or 1)-1 do
    -- A corner moves in by both legs that meet there.
    local corners={}
    for k=1,n do
      local di,dj=0,0
      local seen={}
      for _,l in ipairs{options.closed and (k-2)%n+1 or k-1,k} do
        if l>=1 and l<=legs then
          local a,b=leg(l)
          local way=toward(a,b)
          if not seen[way] then
            seen[way]=true
            di,dj=di+RIGHT[way][1],dj+RIGHT[way][2]
          end
        end
      end
      corners[k]={points[k][1]+row*di,points[k][2]+row*dj}
    end
    for l=1,legs do
      local a,b=corners[l],corners[l%n+1]
      for _,t in ipairs(tiles{a,b}) do
        local what=s.standing(t.i,t.j)
        if not within(options.gaps,t.i,t.j) then
          if within(options.gates,t.i,t.j) then
            if what~='gate' and what~='stone-wall' then
              s.put('gate',t.i,t.j,{direction=(t.way=='east' or t.way=='west') and 'east' or 'north',over=what=='straight-rail'})
            end
          elseif not what then s.put('stone-wall',t.i,t.j) end
        end
      end
    end
  end
end

return lines
