-- The line of a finished base: a closed ring, the same on every side but one.
-- From the outside in: two or three rows of wall, two tiles to walk, gun turrets
-- with the inserters that load them, the belt that brings the rounds all around,
-- laser turrets and substations. Flamethrowers stand among the guns, their pipe
-- runs under the inserters. One side is thinner: there the player was never pressed.
local lines=require('kit.lines')

-- Tiles inward from the outer wall.
local GUNS,LOADERS,BELT,LASERS,HUBS=5,7,8,9,11
-- One piece of the line repeats after so many tiles, the first after the corner.
local PIECE,CORNER=16,14

-- half_width, half_height: from the middle to the outside of the wall. options:
--   thin: the side, 1 to 4 from the north clockwise, without lasers and fire.
--   gates: for each side a list of {first tile, last tile} of the openings that a gate closes.
-- The rounds come from chests at the north-western corner, the oil comes in at the tile returned.
return function(s,gear,half_width,half_height,options)
  local sides={
    {at=s.at(-half_width,-half_height),length=2*half_width},
    {at=s.at(half_width,-half_height,1),length=2*half_height},
    {at=s.at(half_width,half_height,2),length=2*half_width},
    {at=s.at(-half_width,half_height,3),length=2*half_height}}
  local fires={}
  for n,side in ipairs(sides) do
    local p,last=side.at,side.length-1
    local gates={}
    for i,gate in ipairs(options.gates[n]) do gates[i]={gate[1],0,gate[2],2} end
    for row=0,n==options.thin and 1 or 2 do lines.wall(p,{{row,row},{last-row,row}},{gates=gates}) end
  end
  -- The belt goes around once and ends where it began.
  local w,h=half_width-BELT,half_height-BELT
  lines.belt(s,gear.belt,{{-w+3,-h},{w-1,-h},{w-1,h-1},{-w,h-1},{-w,-h+4}})
  for i=0,3 do
    s.put(gear.quick,-w+4+i,-h+1,{direction='south'})
    s.put(gear.chest,-w+4+i,-h+2,{role='ammo'})
  end
  for n,side in ipairs(sides) do
    local p,last=side.at,side.length-1
    local function open(i,width)
      for _,gate in ipairs(options.gates[n]) do
        if i+width>gate[1]-1 and i<=gate[2]+1 then return false end
      end
      return i+width<last-CORNER+4
    end
    local function put(name,i,j,extra,width)
      if open(i,width) and p.fits(name,i,j,extra and extra.direction) then return p.put(name,i,j,extra) end
    end
    side.fires={}
    for i=CORNER,last-CORNER,PIECE do
      for _,k in ipairs{i,i+8} do
        if put('gun-turret',k,GUNS,nil,2) then p.put(gear.inserter,k,LOADERS,{direction='south'}) end
      end
      put('substation',i+8,HUBS,nil,2)
      if n~=options.thin then
        put('laser-turret',i+3,LASERS,nil,2)
        put('laser-turret',i+11,LASERS,nil,2)
        if (i-CORNER)/PIECE%2==1 and put('flamethrower-turret',i+4,GUNS,{direction='north'},2) then side.fires[#side.fires+1]=i+4 end
      end
    end
    if side.fires[1] then fires[#fires+1]=side end
  end
  -- The pipe runs through the flamethrowers, along each side and around the corners.
  local row=GUNS+2
  for n,side in ipairs(fires) do
    for k=2,#side.fires do lines.pipe(side.at,{{side.fires[k-1]+2,row},{side.fires[k]-1,row}}) end
    local after=fires[n+1]
    if after then
      -- In the frame of this side the next one runs down at its end; a thin side between them has the pipe alone.
      local last=side.length-1-row
      local way={{side.fires[#side.fires]+2,row},{last,row}}
      local index=0
      for m,one in ipairs(sides) do if one==side then index=m end end
      if sides[index+1]==after then way[3]={last,after.fires[1]-1}
      else
        way[3]={last,sides[index+1].length-1-row}
        way[4]={side.length-after.fires[1],sides[index+1].length-1-row}
      end
      lines.pipe(side.at,way)
    end
  end
  return fires[1].at,fires[1].fires[1]-1,row
end
