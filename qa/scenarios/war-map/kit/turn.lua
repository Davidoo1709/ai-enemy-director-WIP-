-- Turn and mirror: the one place that knows what becomes of a position, a
-- direction and a building when a part of a base lies another way round. A turn
-- is a flip (east becomes west), then quarters clockwise, then a shift.
local turn={}

turn.ORDER={'north','east','south','west'}
turn.OUT={north={0,-1},east={1,0},south={0,1},west={-1,0}}
turn.NONE={x=0,y=0,quarters=0,flip=false}

-- Machines whose pipe connections are not alike on both sides.
local HANDED={['assembling-machine-2']=true,['assembling-machine-3']=true,['oil-refinery']=true,['chemical-plant']=true}
-- What looks the same from both ends has one direction for the two.
local TWO_WAYS={['straight-rail']=true,gate=true}

local INDEX={}
for i,side in ipairs(turn.ORDER) do INDEX[side]=i-1 end

function turn.new(x,y,quarters,flip) return {x=x,y=y,quarters=(quarters or 0)%4,flip=flip or false} end

function turn.point(t,x,y)
  if t.flip then x=-x end
  for _=1,t.quarters do x,y=-y,x end
  return x+t.x,y+t.y
end

function turn.side(t,side)
  local n=INDEX[side]
  if t.flip then n=-n end
  return turn.ORDER[(n+t.quarters)%4+1]
end

-- The turn that does the inner one first and the outer one after it.
function turn.join(outer,inner)
  local x,y=turn.point(outer,inner.x,inner.y)
  return turn.new(x,y,outer.quarters+(outer.flip and -inner.quarters or inner.quarters),outer.flip~=inner.flip)
end

-- A building's own data in the turned frame. A tank has its pipes at two
-- opposite corners: flipped it is the same as turned by a quarter.
function turn.building(t,name,row)
  local direction=row.direction
  if name=='storage-tank' then
    direction=((direction=='east')~=(t.quarters%2==1)~=t.flip) and 'east' or 'north'
  elseif direction then
    direction=turn.side(t,direction)
    if TWO_WAYS[name] then direction=(direction=='north' or direction=='south') and 'north' or 'east' end
  end
  row.direction=direction
  if HANDED[name] and t.flip then row.mirror=not row.mirror or nil end
  return row
end

return turn
