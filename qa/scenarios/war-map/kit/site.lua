-- The building site of a base: the buildings in the order they are placed, and
-- the tiles that are taken. Every part of a base is drawn in a frame of its own
-- and lands in the world by the turns of the frames around it (kit/turn.lua).
local turn=require('kit.turn')

-- Tiles across and down of a building that faces north, one tile where nothing stands here.
local SIZE={['gun-turret']={2,2},['laser-turret']={2,2},['flamethrower-turret']={2,3},
  ['big-electric-pole']={2,2},substation={2,2},accumulator={2,2},['solar-panel']={3,3},
  ['burner-mining-drill']={2,2},['electric-mining-drill']={3,3},pumpjack={3,3},
  ['stone-furnace']={2,2},['steel-furnace']={2,2},['electric-furnace']={3,3},
  ['assembling-machine-1']={3,3},['assembling-machine-2']={3,3},['assembling-machine-3']={3,3},
  lab={3,3},radar={3,3},roboport={4,4},boiler={3,2},['steam-engine']={3,5},
  ['oil-refinery']={5,5},['chemical-plant']={3,3},['storage-tank']={3,3},
  splitter={2,1},['fast-splitter']={2,1},['straight-rail']={2,2},['train-stop']={2,2}}
local ONE={1,1}

local function size(name,direction)
  local s=SIZE[name] or ONE
  if direction=='east' or direction=='west' then return s[2],s[1] end
  return s[1],s[2]
end

local function key(i,j) return i*100000+j end

-- random is the generator that all of the base's chances come from.
return function(random,root)
  local rows,taken={},{}

  local function each_tile(name,x,y,direction,visit)
    local w,h=size(name,direction)
    for i=math.floor(x-w/2+.5),math.floor(x+w/2-.5) do
      for j=math.floor(y-h/2+.5),math.floor(y+h/2-.5) do
        if visit(key(i,j))==false then return false end
      end
    end
    return true
  end

  local function frame(t)
    local s={rows=rows,random=random,turn=t,size=size}

    -- A frame within this one, its middle at x,y here.
    function s.at(x,y,quarters,flip) return frame(turn.join(t,turn.new(x,y,quarters,flip))) end

    function s.point(x,y) return turn.point(t,x,y) end

    -- By the middle of the building.
    function s.free(name,x,y,direction)
      if direction then direction=turn.side(t,direction) end
      x,y=turn.point(t,x,y)
      return each_tile(name,x,y,direction,function(at) return not taken[at] end)
    end

    function s.add(name,x,y,extra)
      local row=turn.building(t,name,extra or {})
      x,y=turn.point(t,x,y)
      each_tile(name,x,y,row.direction,function(at)
        assert(not taken[at] or row.over,'the plan puts '..name..' on '..tostring(taken[at])..' at '..x..','..y)
        taken[at]=name
      end)
      row.name,row.x,row.y=name,x,y
      rows[#rows+1]=row
      return row
    end

    -- By its first tile, the north-western one of this frame.
    local function middle(name,i,j,direction)
      local w,h=size(name,direction)
      return i+w/2,j+h/2
    end
    function s.put(name,i,j,extra)
      local x,y=middle(name,i,j,extra and extra.direction)
      return s.add(name,x,y,extra)
    end
    function s.fits(name,i,j,direction)
      local x,y=middle(name,i,j,direction)
      return s.free(name,x,y,direction)
    end

    -- What stands on a tile, nil on open ground.
    function s.standing(i,j)
      local x,y=turn.point(t,i+.5,j+.5)
      return taken[key(math.floor(x),math.floor(y))]
    end
    -- Ground that no building may use: water, cliffs, trees.
    function s.take(i,j,what)
      local x,y=turn.point(t,i+.5,j+.5)
      taken[key(math.floor(x),math.floor(y))]=what
    end
    -- A square of the world itself, whatever the frame.
    function s.claim(x,y,side,what)
      for i=x,x+side-1 do
        for j=y,y+side-1 do
          assert(not taken[key(i,j)] or taken[key(i,j)]==what,'the plan puts a '..what..' on '..tostring(taken[key(i,j)]))
          taken[key(i,j)]=what
        end
      end
    end
    return s
  end

  local base=frame(root or turn.NONE)
  -- The frame of the world itself, in which the rows are kept.
  base.world=frame(turn.NONE)
  return base
end
