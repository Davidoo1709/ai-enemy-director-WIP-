-- Woods on a walk: how thick the trees and rocks stand on it.
--
-- Units do not fell a wood, they squeeze through between its trees. At a tree on every tenth tile they
-- come on at half their pace, at one on every third at an eighth of it and less. The larger
-- ones get stuck for good where the path finder keeps them off the trees (campaign.native_economy).
local woods={kinds={'tree','simple-entity'},thick=.1}

local KINDS=woods.kinds
-- The walk is looked at in stretches of 32 tiles, each in a box with at least 8 tiles on both sides.
local STRETCH,BESIDE=32,8

-- The trees and rocks for each tile on the thickest stretch of the straight walk over the points.
function woods.on_walk(surface,points)
  local thickest=0
  for i=1,#points-1 do
    local a,b=points[i],points[i+1]
    local dx,dy=b.x-a.x,b.y-a.y
    local n=math.max(1,math.ceil(math.sqrt(dx*dx+dy*dy)/STRETCH))
    for k=1,n do
      local x1,y1,x2,y2=a.x+dx*(k-1)/n,a.y+dy*(k-1)/n,a.x+dx*k/n,a.y+dy*k/n
      local left,top,right,bottom=math.min(x1,x2)-BESIDE,math.min(y1,y2)-BESIDE,math.max(x1,x2)+BESIDE,math.max(y1,y2)+BESIDE
      local count=surface.count_entities_filtered{area={{left,top},{right,bottom}},type=KINDS}
      thickest=math.max(thickest,count/((right-left)*(bottom-top)))
    end
  end
  return thickest
end

return woods
