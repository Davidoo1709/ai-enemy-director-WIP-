-- The way into a closed line (field/dig): the walls a group tears down from where it stands to
-- a place behind them, in the order it comes to them.
package.path='mod/?.lua;'..package.path
local f=dofile('qa/lua/front_fixture.lua')()
local dig=require('field.dig')

-- A map of the rows, a character for a tile: # a wall of the player, G a gate, H a hard wall, S a building of 3
-- by 3 tiles by its upper left one, F one of 2 by 2, X what nobody can hurt, P a wall
-- that a script protects, M a machine of 3 by 3 that it protects, ~ water, C a cliff, T a tree, a the start
-- and b the goal. The first tile lies at (100, -40).
local X,Y=100,-40
local KINDS={['#']={'wall',1,40},G={'gate',1,40},H={'wall',1,120},S={'solar-panel',3,30},F={'furnace',2,20},X={'wall',1},P={'wall',1,40},M={'machine',3,20}}
local LAYERS,FORCES={player=true},{f.player}
local NORMAL={name='normal'}
local function whole() return 1 end
local function surface_of(rows)
  local built,water,cliffs,trees,from,to={},{},{},{},nil,nil
  for j,line in ipairs(rows) do
    for i=1,#line do
      local c,p=line:sub(i,i),{x=X+i-.5,y=Y+j-.5}
      local kind=KINDS[c]
      if kind then
        local off=(kind[2]-1)/2
        built[#built+1]={valid=true,quality=NORMAL,get_health_ratio=c~='P' and c~='M' and whole or nil,destructible=c~='P' and c~='M',unit_number=j*1000+i,type=kind[1],name=kind[1]..(kind[3] or ''),position={x=p.x+off,y=p.y+off},
          prototype={is_building=true,tile_width=kind[2],tile_height=kind[2],price=kind[3]}}
      elseif c=='~' then water[#water+1]={position={x=X+i-1,y=Y+j-1}}
      elseif c=='C' then
        cliffs[#cliffs+1]={bounding_box={left_top={x=p.x-.4,y=p.y-.4},right_bottom={x=p.x+.4,y=p.y+.4}}}
      elseif c=='T' then trees[#trees+1]={position=p}
      elseif c=='a' then from=p elseif c=='b' then to=p end
    end
  end
  local asked=0
  local function within(list,area)
    asked=asked+1
    assert(area[2][1]-area[1][1]==dig.side and area[2][2]-area[1][2]==dig.side,'the search looks at more than its box')
    local found={}
    for _,e in ipairs(list) do
      -- The engine gives what reaches into the area as well.
      local p,r=e.position or e.bounding_box.left_top,e.prototype and e.prototype.tile_width/2-.01 or 0
      if p.x+r>=area[1][1] and p.x-r<area[2][1] and p.y+r>=area[1][2] and p.y-r<area[2][2] then found[#found+1]=e end
    end
    return found
  end
  local surface={find_entities_filtered=function(q)
      if q.type=='cliff' then return within(cliffs,q.area) end
      if q.type then
        assert(q.type[1]=='tree' and q.type[2]=='simple-entity' and #q.type==2 and q.collision_mask==LAYERS,'it asks for other things than the wood in the way')
        return within(trees,q.area)
      end
      assert(q.collision_mask==LAYERS and q.force==FORCES and not q.type,'it asks for other things than what stands in the way')
      return within(built,q.area)
    end,
    count_tiles_filtered=function(q) assert(q.collision_mask==LAYERS) return #within(water,q.area)>0 and 1 or 0 end,
    find_tiles_filtered=function(q) assert(q.collision_mask==LAYERS,'it asks for tiles that do not bar the units') return within(water,q.area) end}
  return surface,from,to,function() return asked end
end
local function price(proto) return proto.price end
-- The upper left tiles of the buildings on the way, column and row of the map; nil without a way.
local function way(rows,wide,shut)
  local surface,from,to=surface_of(rows)
  local list=dig.way(surface,from,to,{layers=LAYERS,forces=FORCES,price=price,wide=wide,shut=shut,apart=8})
  if not list then return end
  local names={}
  for i,e in ipairs(list) do names[i]=e.unit_number%1000 ..','..math.floor(e.unit_number/1000) end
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
-- A gate is a wall like another.
assert(way(tall{'.#.','aGb','.#.'})=='2,42','a gate')
-- Nothing in the way: no wall, however many stand beside it.
assert(way(tall{'.#.','a.b','.#.'})=='','an open way')
print('PASS a group tears down the walls on its way in, in their order')

-- The outer line ends near by: it goes round that end and through the one behind.
assert(way(tall({'.#.#...','a#.#.b.','.#.#...'},'...#...')):find('^4,%d+$'),'the thinnest place')
-- A wall costs as much as 40 tiles of way: it walks round one that ends 15 tiles off, and not
-- round one that ends 21 tiles off.
local function ending(n)
  local rows={'.#.','a#b'}
  for _=1,n do rows[#rows+1]='.#.' end
  return tall(rows,'...')
end
assert(way(ending(15))=='','a wall that ends 15 tiles off is torn down')
assert(way(ending(21))=='2,42','a wall that ends 21 tiles off is walked round')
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
assert(way(ending(21),true)=='','a group tears down three walls instead of a walk of 42 tiles')
print('PASS a group that walks goes in through three tiles')

-- Water and cliffs are closed.
for _,tile in ipairs{'~','C'} do
  assert(way(tall({'.#.','a#b','.#.'},'.'..tile..'.'))=='2,42','a line that ends at '..tile..' is open')
  local shut=string.rep(tile,5)
  assert(way{shut,tile..'a'..tile..'#b',shut}==nil,'a way over '..tile)
end
-- The end of a row of tiles does not touch the start of the next one.
for _,line in ipairs{'#a~b.','#b~a.'} do assert(way(tall{'#.~..',line,'#.~..'})==nil,'a way out of the box at one side and in at the other') end
-- Whatever stands in the way counts, once however many tiles it has, and the fastest way wins:
-- a panel for 30 before a wall for 40, and that before a hard one for 120.
local function line(rows,n) local list={} for i=1,n do list[i]=rows[(i-1)%#rows+1] end return list end
local solid=line({'.S...','.....','.....'},84)
solid[41]='aS..b' solid[42]='.....'
assert(way(solid)=='2,40' or way(solid)=='2,43' or way(solid)=='2,41','a line of panels: '..tostring(way(solid)))
-- Once for a group as well: 30 for the panel, not 30 for each of its tiles, against a walk of 40.
local ends_near={}
for i=1,84 do ends_near[i]=i<=60 and i%3==1 and '.S...' or '.....' end
ends_near[41]='a...b'
assert(select(2,way(ends_near,true):gsub(',',''))==1,'a group walks round a line of panels: '..way(ends_near,true))
local mixed_line=line({'.H.'},84)
mixed_line[42],mixed_line[45]='aHb','.#.'
assert(way(mixed_line)=='2,45','a group goes through hard walls beside a weak one: '..way(mixed_line))
-- The price may be anything a mod makes of it: above 200 tiles, more than 1,000 ticks of a small
-- group's work, a building counts as one nobody can hurt, and the search ends in any case.
local function priced(cost,wide)
  local surface,from,to=surface_of(tall{'.#.','a#b','.#.'})
  local budget=0
  debug.sethook(function() budget=budget+1 assert(budget<200,'the search does not end at a price of '..tostring(cost)) end,'',1e5)
  local list=dig.way(surface,from,to,{layers=LAYERS,forces=FORCES,price=function() return cost end,wide=wide})
  debug.sethook()
  return list
end
for _,cost in ipairs{200,.3,17.5} do assert(#priced(cost)==1 and #priced(cost,true)==3,'a price of '..cost) end
for _,cost in ipairs{200.5,1000,1e12,1e300,math.huge,0/0} do assert(priced(cost)==nil and priced(cost,true)==nil,'a price of '..cost) end
-- What is left of a building is what it costs, and one of a better quality costs more: three walls in a line, one shot
-- down or one of them a rare one.
local function chosen(change,pick)
  local surface,from,to=surface_of(line({'.#.'},84))
  from,to={x=X+.5,y=Y+41.5},{x=X+2.5,y=Y+41.5}
  local find=surface.find_entities_filtered
  surface.find_entities_filtered=function(q)
    local found=find(q)
    for _,e in ipairs(found) do if e.position then change(e,math.floor(e.position.y-Y)+1) end end
    return found
  end
  local list=dig.way(surface,from,to,{layers=LAYERS,forces=FORCES,price=pick or price})
  assert(#list==1)
  return math.floor(list[1].position.y-Y)+1
end
assert(chosen(function() end)==42,'the case')
assert(chosen(function(e,y) if y==45 then e.get_health_ratio=function() return .1 end end end)==45,'a wall shot down to a tenth costs as much as a whole one')
local function graded(proto,quality) return proto.price*(quality.name=='legendary' and 2.5 or 1) end
assert(chosen(function(e,y) if y~=46 then e.quality={name='legendary'} end end,graded)==46,'a legendary wall costs as much as a normal one')
-- What it cannot hurt is closed, and no group gets by right beside it.
local proof=line({'.X.'},84)
proof[42]='aXb'
assert(way(proof)==nil,'a way through what nobody can hurt')
proof[44]='.#.'
assert(way(proof)=='2,44' and way(proof,true)==nil,'one wall between what nobody can hurt')
for y=44,46 do proof[y]='.#.' end
assert(way(proof,true)=='2,45 2,44 2,46','three walls between what nobody can hurt: '..tostring(way(proof,true)))
-- So is what a script protects, whatever it would cost: one part of a line, and one that lies over a building
-- which can be torn down, in either order the game names them.
local kept=line({'.P.'},84)
kept[42]='aPb'
assert(way(kept)==nil,'a way through what a script protects')
kept[50]='.#.'
assert(way(kept)=='2,50' and way(kept,true)==nil,'one wall between what a script protects: '..tostring(way(kept)))
for _,first in ipairs{true,false} do
  local surface,from,to=surface_of(tall{'.#.','a#b','.#.'})
  local find=surface.find_entities_filtered
  surface.find_entities_filtered=function(q)
    local found=find(q)
    if not q.type then
      for i=#found,1,-1 do
        local e=found[i]
        if math.abs(e.position.y-from.y)==1 then
          table.insert(found,first and i or i+1,setmetatable({destructible=false,unit_number=1},{__index=e}))
        end
      end
    end
    return found
  end
  local function look(wide) return dig.way(surface,from,to,{layers=LAYERS,forces=FORCES,price=price,wide=wide}) end
  assert(#look()==1,'the case')
  for _,e in ipairs(look(true) or {}) do
    assert(math.abs(e.position.y-from.y)>1,'a group makes room beside its way where a protected part stays')
  end
end
-- A small unit pressed to a protected machine stands in its outer tile. Nothing falls on open ground, and in a line
-- it goes through a wall beside the machine, not through the machine.
local function pressed(rows,wide)
  local surface=surface_of(rows)
  return dig.way(surface,{x=X+2.05,y=Y+42.5},{x=X+16.5,y=Y+42.5},{layers=LAYERS,forces=FORCES,price=price,wide=wide})
end
for _,wide in ipairs{false,true} do
  local open,line_up=line({'......'},84),line({'...#..'},84)
  open[42],line_up[42],line_up[43],line_up[44]='..M...','..M...','......','......'
  assert(#assert(pressed(open,wide),'no way off a protected machine')==0,'a unit pressed to a protected machine attacks it')
  local list=pressed(line_up,wide)
  assert(list and #list==(wide and 3 or 1) and list[1].type=='wall','a line with a protected machine in it: '..(list and #list or 'no way'))
end
-- Nor is its other side open to a unit pressed to a closed line that stays: a way from there would lead through it.
for _,off in ipairs{{2.05,nil},{2.95,0}} do
  local line_up=line({'..X...'},84)
  local surface=surface_of(line_up)
  local list=dig.way(surface,{x=X+off[1],y=Y+42.5},{x=X+16.5,y=Y+42.5},{layers=LAYERS,forces=FORCES,price=price})
  assert((list and #list)==off[2],'a unit pressed to a closed line at '..off[1]..' has '..(list and 'a' or 'no')..' way in')
end
-- Two furnaces leave room for four tiles, one of them and the gap beside it for three.
local furnaces=line({'.F..','....'},84)
furnaces[42]='a..b'
assert(way(furnaces)=='2,41' and select(2,way(furnaces,true):gsub(',',''))==2,'a group between furnaces: '..way(furnaces,true))
-- A gap at the edge of what it looks at counts as one tile wide: the wall beside it falls as well.
local edge=line({'.#.'},84)
edge[42],edge[65]='a#b','...'
assert(way(edge,true)=='2,64','it takes a gap it sees one side of for open: '..way(edge,true))
-- One that is longer than wide lies as it was built: across the way here, which leaves no gap.
local pumps=line({'...'},84)
pumps[42]='a.b'
do
  local surface,from,to=surface_of(pumps)
  local list={}
  for y=1,84 do
    list[y]={valid=true,quality=NORMAL,get_health_ratio=whole,destructible=true,unit_number=y,type='pump',name='pump',position={x=X+1.5,y=Y+y},tile_width=1,tile_height=2,
      prototype={is_building=true,tile_width=2,tile_height=1,price=40}}
  end
  for y=84,1,-1 do if y%2==0 then table.remove(list,y) end end
  surface.find_entities_filtered=function(q) return q.type=='cliff' and {} or list end
  local found=dig.way(surface,from,to,{layers=LAYERS,forces=FORCES,price=price})
  assert(#found==1,'a line of turned pumps: '..#found)
end
-- A way that failed is kept away from: 8 tiles, by its side.
local long=line({'.#.'},84)
long[42]='a#b'
assert(way(long)=='2,42')
local second=way(long,false,{{x=X+1.5,y=Y+41.5}})
assert(second=='2,33' or second=='2,51','the second way in lies at '..tostring(second))
print('PASS every building in the way counts for what it takes to tear it down')

-- The work has an end. A field of panels as deep as the box has its way. One built all over with small buildings
-- round a goal that nobody can get at would take the whole box.
local function field(size,cost,ring)
  local list={}
  for y=-24,23,size do for x=-10,19,size do
    local hard=ring and math.max(math.abs(x-16),math.abs(y))==1
    list[#list+1]={valid=true,quality=NORMAL,get_health_ratio=whole,destructible=true,unit_number=#list+1,name=hard and 'hard' or 'field',position={x=x+size/2,y=y+size/2},
      prototype={is_building=true,tile_width=size,tile_height=size,price=not hard and cost or nil}}
  end end
  local tolls=0
  local ground={find_entities_filtered=function(q) return q.type and {} or list end,count_tiles_filtered=function() return 0 end}
  debug.sethook(function() tolls=tolls+1 end,'',1000)
  local found=dig.way(ground,{x=-11.5,y=.5},{x=16.5,y=.5},{layers=LAYERS,forces=FORCES,price=price,wide=true})
  debug.sethook()
  return found,tolls
end
for _,cost in ipairs{10,30,60,200} do assert(field(3,cost),'no way through panels at '..cost) end
local found,tolls=field(1,200,true)
assert(found==nil and tolls<1200,'the search takes '..tolls..' thousand steps')
print('PASS a building costs what is left of it, and the search has an end')

-- A wood before the line: between trees a group comes on slowly, so it goes to the glade, or to a gap farther off.
-- Seven rows of trees cost 7 x (1 + 20 x 1/3), a way of 12 tiles to the side twice 12.
local function wooded(glade)
  local rows={}
  for i=1,84 do rows[i]=math.abs(i-42-12)<=1 and glade and '.........#..' or i%2==0 and '.T..T..T.#..' or '...T..T..#..' end
  rows[42]='a..T..T..#.b'
  return rows
end
assert(way(wooded(false))=='10,42','without a glade it goes round trees: '..tostring(way(wooded(false))))
local by_glade=way(wooded(true))
assert(by_glade=='10,53' or by_glade=='10,54' or by_glade=='10,55','it takes no glade: '..tostring(by_glade))
-- Trees are no steps of the way, and one alone is not gone round.
local lone=tall{'.....','a.T.b','.....'}
lone[20]='...#.'
assert(way(lone)=='','a tree is torn down')
print('PASS the way in leads through the glade of a wood')

-- The goal is often a point on the way: in a building, that is not in the way, and on closed ground
-- the way leads to an open tile near it.
assert(way(tall{'.#...','a#.Sb','.#...'})=='2,42','the case')
local inside=tall{'.#...','a#.S.','.#...'}
do
  local surface,from=surface_of(inside)
  local list=dig.way(surface,from,{x=from.x+4,y=from.y+1},{layers=LAYERS,forces=FORCES,price=price})
  assert(#list==1 and list[1].type=='wall','it tears down what it goes to')
end
-- Whatever lies over the goal is not in the way, in either order the game names it: a machine too dear to fell with
-- a protected part in it, as a part of a line. The unit reaches it on its own side of the line.
for _,first in ipairs{1,2} do
  local function part(size,destructible,x,y,cost)
    return {valid=true,quality=NORMAL,get_health_ratio=whole,destructible=destructible,name='part'..size,position={x=X+x+.5,y=Y+y+.5},
      prototype={is_building=true,tile_width=size,tile_height=size,price=cost}}
  end
  local parts={part(9,true,16,16,300),part(3,false,16,16,1)}
  local built={parts[first],parts[3-first]}
  for x=-20,52 do if x<12 or x>20 then built[#built+1]=part(1,true,x,14,40) end end
  local ground=surface_of{'a'}
  ground.find_entities_filtered=function(q) return q.type and {} or built end
  local list=dig.way(ground,{x=X+.5,y=Y+16.5},parts[1].position,{layers=LAYERS,forces=FORCES,price=price})
  assert(list and #list==0,'a goal in two buildings, number '..first..' first')
end
for _,tile in ipairs{'~','C'} do
  local shore=tall{'.#....','a#.'..tile:rep(3),'.#....'}
  local surface,from=surface_of(shore)
  local list=dig.way(surface,from,{x=from.x+4,y=from.y},{layers=LAYERS,forces=FORCES,price=price})
  assert(list and #list==1,'a goal on '..tile..' ends the search')
end
local flood={}
for i=1,90 do flood[i]=('~'):rep(60) end
flood[42]=('~'):rep(28)..'#'..('~'):rep(31)
local surface=surface_of(flood)
assert(dig.way(surface,{x=X+22.5,y=Y+41.5},{x=X+36.5,y=Y+41.5},{layers=LAYERS,forces=FORCES,price=price})==nil,'a way in a box of water')
flood[42]=('~'):rep(28)..'X'..('~'):rep(31)
assert(dig.way((surface_of(flood)),{x=X+22.5,y=Y+41.5},{x=X+36.5,y=Y+41.5},{layers=LAYERS,forces=FORCES,price=price})==nil,'a way where no tile is open')
-- The search ends where nothing stands in the box, and takes any two places 28 tiles apart.
local empty,_,_,asked=surface_of{'a'}
assert(#dig.way(empty,{x=100,y=0},{x=128,y=0},{layers=LAYERS,forces=FORCES,price=price})==0 and asked()==1,'without a building it looks for no water')
for _,at in ipairs{{28,0},{0,28},{19.8,-19.8},{-28,0}} do
  local far=surface_of{'#'}
  assert(dig.way(far,{x=100.9,y=-39.1},{x=100.9+at[1],y=-39.1+at[2]},{layers=LAYERS,forces=FORCES,price=price}),'no way over 28 tiles')
end
print('PASS a goal in a building, in water or on a cliff has its way too')
