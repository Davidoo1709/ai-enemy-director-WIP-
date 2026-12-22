-- A shuttle: one straight track with a stop at each end, and a train with a
-- locomotive at both of its ends, so that it needs no loop. The track runs from
-- north to south; rails stand on every second tile, so its column i is odd.
local rail={}

-- Tiles from the middle of one vehicle to the next.
local COUPLED=7

-- From tile north to tile south (both even), the rails cover columns i-1 and i.
-- stops: the names of the northern and the southern one. At each the two wagons
-- stand 8 to 21 tiles from that end of the track.
function rail.shuttle(s,trains,i,north,south,stops)
  for j=north,south-2,2 do s.put('straight-rail',i-1,j,{direction='north'}) end
  -- A stop stands to the right of the train that comes in, in a mirrored base too:
  -- there the right is on the other side of this frame.
  local right=s.turn.flip and -2 or 2
  s.put('train-stop',i+right-1,north,{direction='north',station=stops[1]})
  s.put('train-stop',i-right-1,south-2,{direction='south',station=stops[2]})
  local train={stops=stops,stock={}}
  for k,row in ipairs{{'locomotive','south'},{'cargo-wagon','south'},{'cargo-wagon','south'},{'locomotive','north'}} do
    local y=south-6-COUPLED*(k-1)
    local x
    x,y=s.point(i,y)
    train.stock[k]={name=row[1],x=x,y=y,direction=s.side(row[2])}
  end
  trains[#trains+1]=train
end

-- Inserters beside the wagons, on the eastern side of the track, and none where
-- two wagons meet. into: they fill the wagons from the belt east of them.
function rail.beside(s,gear,i,from,to,into)
  for j=from,to do
    if j~=from+6 then s.put(gear.quick,i+1,j,{direction=into and 'east' or 'west'}) end
  end
end

return rail
