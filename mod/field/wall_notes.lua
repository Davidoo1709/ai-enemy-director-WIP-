-- Where a base knows closed walls to stand, in cells of 8 tiles, so that a way round a line of turrets leads round
-- its wall as well (field/route). A base that knows turrets alone sent waves through the wall between two of them.
--
-- * What is noted. A cell is closed where the walls, gates and fences in it leave no way for a group between all of its
--   sides: a group walks through a hole of 3 tiles and stands before one of 2. Two pieces that stand about are
--   none, nor is a line that ends in the cell. Machines and water are not asked: what is written here is a guess at the price of a
--   way, and the way in itself is worked out where a wave stands (field/dig).
-- * Who sees it. A member of a wave and a scout, within what they see everything of: 36 and 40 tiles. The scouts' look of
--   80 and 100 tiles tells nothing of walls: around a factory it would find a thousand pieces in every look.
-- * What it costs. A carrier looks again after 16 tiles or 600 ticks, one carrier in a tick, and a look
--   that finds more than 400 pieces is given up.
-- * It is told like all they know: the base hears of it from who comes home. A cell that somebody saw whole and
--   open since goes. A book holds the 256 newest cells for 36,000 ticks.
--
-- Shapes: book.walls={[key]={x, y=the middle of the cell, seen=tick}}; in the notes of a wave or a trip
-- walls={closed={[key]={x, y, seen}}, open={[key]=tick}}, which its base does not know, and walls_seen={x, y, tick} of the last look.
local contacts=require('field.contact_map')
local ordered=require('field.ordered')
local units=require('campaign.brood_units')
local wall_notes={cell=8,limit=256,memory=36000}

local CELL,LIMIT,MEMORY=wall_notes.cell,wall_notes.limit,wall_notes.memory
local STEP,AGAIN,READ=16,600,400
-- Less open ground than so many tiles is a corner between pieces that stand about.
local PART=8
-- What the base heard within this time is no news.
local FRESH=9600
-- The tick of the last look of anybody. The handlers of one tick run on every peer alike.
local looked

local function key_of(x,y) return x..','..y end
local function dist2(a,b) return (a.x-b.x)^2+(a.y-b.y)^2 end

-- Whether the walls of the cell shut it: tiles={[y*8+x]=true}, x and y from 0. A group walks over a tile when
-- no wall stands beside it, as far as the cell shows.
local function shut(tiles)
  local barred={}
  for k in pairs(tiles) do
    local x,y=k%CELL,math.floor(k/CELL)
    for ny=math.max(0,y-1),math.min(CELL-1,y+1) do
      for nx=math.max(0,x-1),math.min(CELL-1,x+1) do barred[ny*CELL+nx]=true end
    end
  end
  -- The one part of open ground, of 8 tiles and more, must touch all four sides. Two such parts lie on both sides of a wall
  -- or of its corner.
  local done,parts,sides={},0,{}
  for first=0,CELL*CELL-1 do
    if not (barred[first] or done[first]) then
      local open,at,touched={first},1,{}
      done[first]=true
      while open[at] do
        local k=open[at]
        local x,y=k%CELL,math.floor(k/CELL)
        at=at+1
        for _,n in ipairs{x>0 and k-1 or -1,x<CELL-1 and k+1 or -1,y>0 and k-CELL or -1,y<CELL-1 and k+CELL or -1} do
          if n>=0 and not (barred[n] or done[n]) then done[n],open[#open+1]=true,n end
        end
        if x==0 then touched.west=true elseif x==CELL-1 then touched.east=true end
        if y==0 then touched.north=true elseif y==CELL-1 then touched.south=true end
      end
      if #open>=PART then parts,sides=parts+1,touched end
    end
  end
  return not (parts==1 and sides.west and sides.east and sides.north and sides.south)
end

-- The cells that the pieces shut, by key.
local function closed_cells(pieces)
  local cells,closed={},{}
  for _,e in ipairs(pieces) do
    local x,y=math.floor(e.position.x),math.floor(e.position.y)
    local cx,cy=math.floor(x/CELL),math.floor(y/CELL)
    local key=key_of(cx,cy)
    local cell=cells[key] or {x=cx,y=cy,tiles={}}
    cells[key]=cell
    cell.tiles[(y-cy*CELL)*CELL+x-cx*CELL]=true
  end
  for key,cell in pairs(cells) do
    if shut(cell.tiles) then closed[key]={x=(cell.x+.5)*CELL,y=(cell.y+.5)*CELL} end
  end
  return closed
end

-- The unit looks at the walls around it for the notes of its party, when a look is due.
function wall_notes.look(notes,book,unit,tick)
  local last,p=notes.walls_seen,unit.position
  if looked==tick or last and tick-last.tick<AGAIN and dist2(last,p)<STEP^2 then return end
  looked=tick
  notes.walls_seen={x=p.x,y=p.y,tick=tick}
  local sight=units.sight(unit)
  local pieces=contacts.walls(unit,sight,READ)
  if not pieces then return end
  local known,own=book and book.walls or {},notes.walls or {closed={},open={}}
  local closed=closed_cells(pieces)
  -- What it knows and sees whole, and what is not shut, is open.
  local whole=math.max(0,sight-CELL*.75)^2
  local function opened(rows)
    for key,row in pairs(rows) do
      if not closed[key] and dist2(row,p)<=whole then own.closed[key],own.open[key]=nil,known[key] and tick or nil end
    end
  end
  opened(known)
  opened(own.closed)
  for key,cell in pairs(closed) do
    own.open[key]=nil
    if not (known[key] and tick-known[key].seen<FRESH) then own.closed[key]={x=cell.x,y=cell.y,seen=tick} end
  end
  notes.walls=(next(own.closed) or next(own.open)) and own or nil
end

-- The rows without those that are too many, the oldest first, then by key.
local function bound(rows,tick)
  local keys={}
  for _,key in ipairs(ordered.keys(rows)) do
    if tick-rows[key].seen>=MEMORY then rows[key]=nil else keys[#keys+1]=key end
  end
  if #keys<=LIMIT then return end
  table.sort(keys,function(a,b)
    if rows[a].seen~=rows[b].seen then return rows[a].seen>rows[b].seen end
    return a<b
  end)
  for i=LIMIT+1,#keys do rows[keys[i]]=nil end
end

-- What the one holds goes into the walls of the other, by the newer sight.
local function join(walls,from)
  for key,row in pairs(from.closed) do
    if not (walls[key] and walls[key].seen>=row.seen) then walls[key]={x=row.x,y=row.y,seen=row.seen} end
  end
  for key,tick in pairs(from.open) do
    if walls[key] and walls[key].seen<=tick then walls[key]=nil end
  end
end

-- The base hears what a party saw of walls.
function wall_notes.tell(book,notes,tick)
  if not notes.walls then return end
  book.walls=book.walls or {}
  join(book.walls,notes.walls)
  bound(book.walls,tick)
  if not next(book.walls) then book.walls=nil end
  notes.walls=nil
end

-- A wave takes the notes of the one that joined it.
function wall_notes.absorb(into,from)
  if not from.walls then return end
  local own=into.walls or {closed={},open={}}
  into.walls=own
  join(own.closed,from.walls)
  join(own.closed,{closed={},open=own.open})
  for key,tick in pairs(from.walls.open) do own.open[key]=math.max(own.open[key] or 0,tick) end
  for key in pairs(own.closed) do own.open[key]=nil end
end

-- The middles of the cells that the book holds for closed at the tick.
function wall_notes.known(book,tick)
  local list={}
  for _,key in ipairs(ordered.keys(book and book.walls)) do
    local row=book.walls[key]
    if tick-row.seen<MEMORY then list[#list+1]={x=row.x,y=row.y} end
  end
  return list
end

return wall_notes
