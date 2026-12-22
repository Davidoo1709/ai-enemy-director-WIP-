-- The way into a closed line (field/dig): the walls a group tears down from where it stands to
-- a place behind them, in the order it comes to them.
package.path='mod/?.lua;'..package.path
local f=dofile('qa/lua/front_fixture.lua')()
local dig=require('field.dig')

-- A map of the rows, a character for a tile: # a wall of the player, G a gate, n a wall of nobody, ~ water,
-- C a cliff, a the start and b the goal. The first tile lies at (100, -40).
local X,Y=100,-40
local function surface_of(rows)
  local walls,water,cliffs,from,to={},{},{},nil,nil
  for j,line in ipairs(rows) do
    for i=1,#line do
      local c,p=line:sub(i,i),{x=X+i-.5,y=Y+j-.5}
      if c=='#' or c=='G' or c=='n' then
        walls[#walls+1]={valid=true,unit_number=j*1000+i,type=c=='G' and 'gate' or 'wall',name='w',position=p,
          force=c=='n' and game.forces.neutral or f.player}
      elseif c=='~' then water[#water+1]={position={x=X+i-1,y=Y+j-1}}
      elseif c=='C' then
        cliffs[#cliffs+1]={bounding_box={left_top={x=p.x-.4,y=p.y-.4},right_bottom={x=p.x+.4,y=p.y+.4}}}
      elseif c=='a' then from=p elseif c=='b' then to=p end
    end
  end
  local asked=0
  local function within(list,area)
    asked=asked+1
    assert(area[2][1]-area[1][1]==dig.side and area[2][2]-area[1][2]==dig.side,'the search looks at more than its box')
    local found={}
    for _,e in ipairs(list) do
      local p=e.position or e.bounding_box.left_top
      if p.x>=area[1][1] and p.x<area[2][1] and p.y>=area[1][2] and p.y<area[2][2] then found[#found+1]=e end
    end
    return found
  end
  local function find(q)
    if q.type=='cliff' then return within(cliffs,q.area) end
    local kinds,list={},{}
    for _,kind in ipairs(q.type) do kinds[kind]=true end
    for _,e in ipairs(within(walls,q.area)) do
      if kinds[e.type] then list[#list+1]=e end
    end
    return list
  end
  local surface={find_entities_filtered=find,
    find_tiles_filtered=function(q) assert(q.collision_mask=='water_tile') return within(water,q.area) end}
  return surface,from,to,function() return asked end
end
-- The tiles of the walls on the way, column and row of the map; nil without a way.
local function way(rows,wide)
  local surface,from,to=surface_of(rows)
  local walls=dig.walls(surface,from,to,wide)
  if not walls then return end
  local names={}
  for i,e in ipairs(walls) do names[i]=math.floor(e.position.x-X)+1 ..','..math.floor(e.position.y-Y)+1 end
  return table.concat(names,' ')
end

-- A closed ring: straight through, the outer line first.
assert(way{
  '...........',
  '.#########.',
  '.#.......#.',
  '.#.#####.#.',
  'a#.#.b.#.#.',
  '.#.#####.#.',
  '.#.......#.',
  '.#########.'}=='2,5 4,5','a double line')
-- The lines of the rows go on beyond the box, up as the first row and down as the last one
-- does; the first of the rows is row 41 then.
local function tall(rows,below)
  local list={}
  for _=1,40 do list[#list+1]=rows[1] end
  for _,line in ipairs(rows) do list[#list+1]=line end
  for _=1,40 do list[#list+1]=below or rows[#rows] end
  return list
end
-- A gate is a wall like another, and one of nobody is none.
assert(way(tall{'.#.','aGb','.#.'})=='2,42','a gate')
assert(way(tall{'.n.','anb','.n.'})=='','a wall that nobody owns')
-- Nothing in the way: no wall, however many stand beside it.
assert(way(tall{'.#.','a.b','.#.'})=='','an open way')
print('PASS a group tears down the walls on its way in, in their order')

-- The outer line ends near by: it goes round that end and through the one behind.
assert(way(tall({'.#.#...','a#.#.b.','.#.#...'},'...#...')):find('^4,%d+$'),'the thinnest place')
-- A wall costs as much as 40 tiles of way: it walks round one that ends 15 tiles off, and not
-- round one that ends 25 tiles off.
local function ending(n)
  local rows={'.#.','a#b'}
  for _=1,n do rows[#rows+1]='.#.' end
  return tall(rows,'...')
end
assert(way(ending(15))=='','a wall that ends 15 tiles off is torn down')
assert(way(ending(25))=='2,42','a wall that ends 25 tiles off is walked round')
print('PASS it goes in where the line is thinnest, and round an end that is near')

-- A group that walks needs three tiles: it takes the walls beside its way as well, in each
-- line, and only as many as are missing.
assert(way(tall{'.#.#..','a#.#.b','.#.#..'},true)=='2,42 2,41 2,43 4,42 4,41 4,43','the way of a group: '..way(tall{'.#.#..','a#.#.b','.#.#..'},true))
assert(way(tall{'.#.','a.b','.#.'},true)=='2,41 2,43','a hole of one tile')
assert(way(tall{'.#.','a.b','...','.#.'},true)=='2,41' and way(tall{'.#.','...','a.b','.#.'},true)=='2,44','a hole of two tiles')
assert(way(tall{'.#.','...','a.b','...','.#.'},true)=='','a hole of three tiles')
-- Beside water one wall is missing at most, and what cannot fall does not count.
assert(way(tall({'.#.','a.b','.~.'},'.~.'),true)=='2,41','a hole beside water')
-- It walks round an end for three walls where it would not for one, and along a wall beside it.
assert(way(ending(25),true)=='','a group tears down three walls instead of a walk of 50 tiles')
print('PASS a group that walks goes in through three tiles')

-- Water and cliffs are closed.
for _,tile in ipairs{'~','C'} do
  assert(way(tall({'.#.','a#b','.#.'},'.'..tile..'.'))=='2,42','a line that ends at '..tile..' is open')
  local shut=string.rep(tile,5)
  assert(way{shut,tile..'a'..tile..'#b',shut}==nil,'a way over '..tile)
end
-- The end of a row of tiles does not touch the start of the next one.
for _,line in ipairs{'#a~b.','#b~a.'} do assert(way(tall{'#.~..',line,'#.~..'})==nil,'a way out of the box at one side and in at the other') end
-- Too far apart for the box, and at its edge.
local surface,_,_,asked=surface_of{'#'}
assert(dig.walls(surface,{x=100,y=0},{x=164,y=0})==nil and dig.walls(surface,{x=100,y=0},{x=100,y=-64})==nil and asked()==0,'a search beyond the box')
assert(#dig.walls(surface,{x=100,y=0},{x=163,y=0})==0 and asked()==1,'without a wall it looks for no water')
print('PASS water, cliffs and the edge of its box end the search')
