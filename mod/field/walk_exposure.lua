-- How much of a walk lies inside seen turret reach (spec 5.2.14 point 4,
-- 5.2.6 widening): the exact length of a polyline inside the union of the
-- turrets' reach circles, or the parts of them in their arcs (field.turret_cover), each tile counted
-- once however many reaches overlap there, without the ground too near to a turret for its fire; and how far a place lies from a walk. Pure arithmetic over
-- ordered lists.
local exposure={}

local function dist(a,b) return math.sqrt((a.x-b.x)^2+(a.y-b.y)^2) end

-- The squared distance from p to the straight walk a-b.
function exposure.dist2(p,a,b)
  local dx,dy=b.x-a.x,b.y-a.y
  local length=dx*dx+dy*dy
  local t=length>0 and math.max(0,math.min(1,((p.x-a.x)*dx+(p.y-a.y)*dy)/length)) or 0
  return (p.x-(a.x+t*dx))^2+(p.y-(a.y+t*dy))^2
end

-- The part of the stretch a-b in the arc the turret fires into, or not farther beside it than the
-- margin, as fractions of the stretch; nil when none is. A turret without an arc turns all around.
local function aimed(t,a,b,margin)
  if not t.arc then return 0,1 end
  local from,to=0,1
  for _,edge in ipairs(t.arc) do
    local depth=(a.x-t.position.x)*edge.x+(a.y-t.position.y)*edge.y+margin
    local rise=(b.x-a.x)*edge.x+(b.y-a.y)*edge.y
    if rise>0 then from=math.max(from,-depth/rise)
    elseif rise<0 then to=math.min(to,-depth/rise)
    elseif depth<0 then return end
  end
  if to>=from then return from,to end
end

-- The squared distance from the turret to the part of the straight walk a-b that lies in its arc,
-- widened by the margin; nil when none does.
function exposure.aimed2(t,a,b,margin)
  if not t.arc then return exposure.dist2(t.position,a,b) end
  local from,to=aimed(t,a,b,margin)
  if not from then return end
  local dx,dy=b.x-a.x,b.y-a.y
  return exposure.dist2(t.position,{x=a.x+dx*from,y=a.y+dy*from},{x=a.x+dx*to,y=a.y+dy*to})
end

-- Where the line through a and b enters and leaves the circle of the radius around the turret, as
-- fractions of the stretch a-b; nil when it does not, or the stretch has no length.
local function chord(t,a,b,radius)
  local dx,dy=b.x-a.x,b.y-a.y
  local square=dx*dx+dy*dy
  local fx,fy=a.x-t.position.x,a.y-t.position.y
  local half=fx*dx+fy*dy
  local disc=half*half-square*(fx*fx+fy*fy-radius^2)
  if disc<=0 then return end
  local root=math.sqrt(disc)
  return (-half-root)/square,(-half+root)/square
end

-- The part of the stretch a-b under the turret's fire, as fractions of the stretch; nil when none is,
-- or the stretch has no length. One that leads through its dead zone has a second part behind it.
local function inside(t,a,b)
  local enters,leaves=chord(t,a,b,t.reach)
  if not enters then return end
  local first,last=aimed(t,a,b,0)
  if not first then return end
  local from,to=math.max(first,enters),math.min(last,leaves)
  if to<=from then return end
  local near,far
  if t.dead then near,far=chord(t,a,b,t.dead) end
  if not near or near>=to or far<=from then return from,to end
  if near<=from then
    if far<to then return far,to end
    return
  end
  if far>=to then return from,near end
  return from,near,far,to
end

-- The length of the walk along the path inside any turret's reach, each
-- tile once. Turrets are {position, reach, arc, dead}.
function exposure.length(turrets,path)
  local total=0
  for i=1,#path-1 do
    local a,b=path[i],path[i+1]
    local spans={}
    for _,t in ipairs(turrets) do
      local from,to,again,last=inside(t,a,b)
      if from then spans[#spans+1]={from,to} end
      if again then spans[#spans+1]={again,last} end
    end
    table.sort(spans,function(p,q) return p[1]<q[1] or (p[1]==q[1] and p[2]<q[2]) end)
    local reached,length=0,0
    for _,span in ipairs(spans) do
      local from=math.max(span[1],reached)
      if span[2]>from then
        length=length+span[2]-from
        reached=span[2]
      end
    end
    total=total+length*dist(a,b)
  end
  return total
end

-- The same for one turret.
function exposure.within(t,path)
  local total=0
  for i=1,#path-1 do
    local from,to,again,last=inside(t,path[i],path[i+1])
    if from then total=total+(to-from+(again and last-again or 0))*dist(path[i],path[i+1]) end
  end
  return total
end

-- How far along the path the walk first enters the turret's reach; nil when
-- it never does.
function exposure.entry(t,path)
  local walked=0
  for i=1,#path-1 do
    local a,b=path[i],path[i+1]
    local from=inside(t,a,b)
    if from then return walked+from*dist(a,b) end
    walked=walked+dist(a,b)
  end
end

-- What is left of the path from where it first enters the reach of a turret; nil when it never does.
function exposure.rest(turrets,path)
  local first
  for _,t in ipairs(turrets) do
    local entry=exposure.entry(t,path)
    if entry and (not first or entry<first) then first=entry end
  end
  if not first then return end
  local rest,walked={},0
  for i=1,#path-1 do
    local a,b=path[i],path[i+1]
    local length=dist(a,b)
    if walked+length>first then
      local f=math.max(0,first-walked)/length
      rest[1]=rest[1] or {x=a.x+(b.x-a.x)*f,y=a.y+(b.y-a.y)*f}
      rest[#rest+1]=b
    end
    walked=walked+length
  end
  return rest
end

return exposure
