-- What waves and scouts note of closed walls, how their base hears of it, and that a way round leads round the wall as
-- well (0.40, field/wall_notes, field/route).
package.path='mod/?.lua;'..package.path
local f=dofile('qa/lua/front_fixture.lua')()
settings={global={},startup={}}
data={extend=function(_,rows) for _,row in ipairs(rows) do settings.global[row.name]={value=row.default_value} end end}
dofile('mod/settings.lua')
local wall_notes=require('field.wall_notes')
local route=require('field.route')
local notes=require('campaign.wave_notes')
local bases=require('field.bases')
local engagements=require('field.engagements')

local placed={}
local function clear() for _,e in ipairs(placed) do e.valid=false end placed={} end
local function wall(x,y,kind) placed[#placed+1]=f.entity(kind or 'wall',kind or 'stone-wall',x+.5,y+.5,f.player) end
local function column(x,from,to) for y=from,to do wall(x,y) end end
local function row(y,from,to) for x=from,to do wall(x,y) end end
local function unit(x,y,sight)
  local u=f.entity('unit','small-biter',x,y,f.enemy)
  u.prototype.vision_distance=sight or 30
  return u
end
local tick=0
-- What a unit notes from the place: the closed cells and the open ones, by key.
local function seen(x,y,book,o)
  o=o or {}
  tick=tick+(o.after or 1000)
  game.tick=tick
  local own=o.notes or {}
  wall_notes.look(own,book,unit(x,y,o.sight),tick)
  return own.walls or {closed={},open={}},own
end
local function keys(rows)
  local list={}
  for key in pairs(rows) do list[#list+1]=key end
  table.sort(list)
  return table.concat(list,' ')
end

-- Which cells are closed.
do
  local function cell(build)
    clear()
    build()
    return keys(seen(20,4).closed)
  end
  assert(cell(function() column(3,0,7) end)=='0,0','a line through the cell leaves it open')
  assert(cell(function() column(0,0,7) end)=='0,0' and cell(function() column(7,0,7) end)=='0,0','a line at its edge leaves it open')
  assert(cell(function() row(5,0,7) end)=='0,0')
  assert(cell(function() for i=0,7 do wall(i,i) wall(i,math.min(7,i+1)) end end)=='0,0','a slanting line leaves it open')
  assert(cell(function() column(3,0,4) end)=='','a line that ends in it closes it')
  assert(cell(function() column(3,0,2) column(3,6,7) end)=='','a hole of three tiles is none')
  assert(cell(function() column(3,0,2) column(3,5,7) end)=='0,0','a hole of two tiles lets a group through')
  assert(cell(function() column(3,0,3) wall(3,4,'gate') column(3,5,7) end)=='0,0','a gate is a hole')
  assert(cell(function() wall(3,3) wall(5,6) wall(1,6) end)=='','three pieces that stand about close it')
  assert(cell(function() column(3,0,4) row(4,4,7) end)=='0,0','a corner leaves it open')
  assert(cell(function() column(4,0,4) row(4,0,3) end)=='0,0','a corner to the other side leaves it open')
  assert(cell(function() column(-3,-8,-1) end)=='-1,-1')
end
print('PASS a cell is closed where a group finds no way across')

-- How often, how far, and how many.
do
  clear()
  column(3,0,7)
  local walls,own=seen(20,4)
  assert(walls.closed['0,0'].x==4 and walls.closed['0,0'].y==4 and walls.closed['0,0'].seen==tick)
  local searches,find=0,f.map.find_entities_filtered
  f.map.find_entities_filtered=function(q) searches=searches+1 return find(q) end
  seen(30,4,nil,{notes=own,after=100})
  assert(searches==0,'it looks again after 10 tiles')
  seen(40,4,nil,{notes=own,after=1})
  assert(searches==1,'it does not look after 20 tiles')
  seen(40,4,nil,{notes=own,after=599})
  assert(searches==1)
  seen(40,4,nil,{notes=own,after=1})
  assert(searches==2,'it does not look after 600 ticks')
  -- One look in a tick for all.
  wall_notes.look({},nil,unit(20,4),tick)
  assert(searches==2,'two carriers look in a tick')
  f.map.find_entities_filtered=find
  assert(keys(seen(37,4).closed)=='','it notes walls beyond its sight')
  clear()
  for x=0,19 do column(x,0,19) end
  assert(seen(10,10).closed['0,0'])
  for x=20,21 do column(x,0,1) end
  assert(keys(seen(10,10).closed)=='','a look reads more than 400 pieces')
end
print('PASS a carrier looks for walls seldom, and never at too many')

-- The way to the base, and what leaves its book.
do
  clear()
  column(3,0,23)
  local book={cards={},defenses={}}
  local walls,own=seen(20,12,book)
  assert(keys(walls.closed)=='0,0 0,1 0,2')
  wall_notes.tell(book,own,tick)
  assert(keys(book.walls)=='0,0 0,1 0,2' and not own.walls,'the base does not hear of it')
  assert(#wall_notes.known(book,tick)==3 and #wall_notes.known(book,tick+36000)==0 and #wall_notes.known(nil,0)==0)
  -- What it knows is no news.
  assert(not select(2,seen(20,12,book)).walls,'known walls are told again')
  assert(select(2,seen(20,12,book,{after=9600})).walls,'nobody dates them anew')
  -- A gap where there was a wall, seen whole: the cell leaves the book. One at the edge of its sight says nothing.
  for _,e in ipairs(placed) do if e.valid and e.position.y>8 and e.position.y<16 then e.valid=false end end
  walls,own=seen(33,12,book)
  assert(keys(walls.open)=='','it calls a cell open that it sees in part')
  walls,own=seen(20,12,book)
  assert(keys(walls.open)=='0,1' and own.walls)
  -- It stands again before the wave is home.
  column(3,8,15)
  walls=seen(20,12,book,{notes=own})
  assert(keys(walls.open)=='','a cell that is shut again counts as open')
  for _,e in ipairs(placed) do if e.valid and e.position.y>8 and e.position.y<16 then e.valid=false end end
  walls,own=seen(20,12,book)
  wall_notes.tell(book,own,tick)
  assert(keys(book.walls)=='0,0 0,2','an open cell stays in the book')
  -- What the base never heard of and is gone is told to nobody.
  walls,own=seen(20,12,{})
  assert(own.walls)
  clear()
  assert(not select(2,seen(20,12,{},{notes=own})).walls,'a wall that came and went is news')
  -- Older news than what the base knows changes nothing.
  wall_notes.tell(book,{walls={closed={['0,0']={x=4,y=4,seen=1}},open={['0,2']=1}}},tick)
  assert(keys(book.walls)=='0,0 0,2' and book.walls['0,0'].seen>1)
  -- 256 of them, the newest, none older than 36,000 ticks.
  local many={closed={},open={}}
  for i=1,300 do many.closed['9,'..i]={x=76,y=i*8+4,seen=tick-i} end
  many.closed['8,8']={x=68,y=68,seen=tick-36000}
  book.walls=nil
  wall_notes.tell(book,{walls=many},tick)
  assert(table_size(book.walls)==256 and book.walls['9,1'] and not book.walls['9,300'] and not book.walls['8,8'])
  book.walls=nil
  wall_notes.tell(book,{walls={closed={},open={['1,1']=tick}}},tick)
  assert(book.walls==nil)
  wall_notes.tell(book,{walls={closed={['1,1']={x=12,y=12,seen=tick-36000}},open={}}},tick)
  assert(book.walls==nil,'a sight of 36,000 ticks ago is kept')
  -- A wave that joins another.
  local into={walls={closed={['1,1']={x=12,y=12,seen=5}},open={['2,2']=5}}}
  wall_notes.absorb(into,{walls={closed={['2,2']={x=20,y=20,seen=9}},open={['1,1']=9,['3,3']=9}}})
  assert(keys(into.walls.closed)=='2,2' and into.walls.open['3,3']==9 and into.walls.open['1,1']==9 and not into.walls.open['2,2'],'what the other saw is lost')
  wall_notes.absorb(into,{walls={closed={['3,3']={x=28,y=28,seen=8}},open={}}})
  assert(not into.walls.closed['3,3'],'an older sight of a wall counts for more than its gap')
  wall_notes.absorb(into,{})
end
print('PASS a base hears of walls and of their gaps')

-- A wave notes them as it looks and tells its base at a nest.
do
  clear()
  column(3,0,7)
  prototypes.mod_data={['fed-turret-priors']=f.priors}
  settings.startup['fed-role-units']={value='off'}
  storage.enemy_director={enabled=true,recruitment='free-units',surface_scope='nauvis',initialized_tick=0}
  local s=engagements.state()
  local home=f.entity('unit-spawner','biter-spawner',60,4,f.enemy)
  s.nests[1]={id=home.unit_number,nest=home}
  s.index[home.unit_number]=1
  bases.migrate(s)
  local base=bases.of(s,home)
  local g=f.map.create_unit_group{position={x=20,y=4},force=f.enemy}
  local u=unit(20,4)
  u.commandable={}
  g.add_member(u)
  local wave={id=1,base=base.id,group=g,members={[u.unit_number]=u},phase='dispatched',steps={},step=1,slots=1}
  tick=tick+1000
  game.tick=tick
  notes.observe(s,wave,tick)
  assert(wave.notes.walls.closed['0,0'] and notes.deliver(s,wave,tick) and base.book.walls['0,0'],'a wave does not tell of the wall')
  -- And its ways count them (wave_staging): the guns are passed round the end of the wall.
  base.book.walls={}
  for y=-20,9 do base.book.walls['12,'..y]={x=100,y=y*8+4,seen=tick} end
  local staging=require('campaign.wave_staging')
  local guns={{position={x=100,y=0},reach=18},{position={x=100,y=-40},reach=18}}
  local way=staging.round(base,{x=0,y=0},{x=200,y=0},'small-biter',guns,0)
  local far=0
  for _,p in ipairs(way) do far=math.max(far,p.y) end
  base.book.walls=nil
  local near=0
  for _,p in ipairs(staging.round(base,{x=0,y=0},{x=200,y=0},'small-biter',guns,0)) do near=math.max(near,p.y) end
  assert(near<60 and far>80,'the way round leads through the wall: '..near..', '..far)
end
print('PASS a wave tells of the walls it saw, and its way leads round their end')

-- The way itself. Two guns in a wall that runs on: without the wall the way passes beside them, through it.
do
  local guns={{position={x=300,y=0},reach=18},{position={x=300,y=-60},reach=18}}
  local function walls(x,from,to)
    local list={}
    for y=from,to,8 do list[#list+1]={x=x,y=y+4} end
    return list
  end
  local function crosses(way,list)
    for i=1,#way-1 do
      local a,b=way[i],way[i+1]
      local n=math.ceil(math.sqrt((a.x-b.x)^2+(a.y-b.y)^2))
      for k=0,n do
        local x,y=a.x+(b.x-a.x)*k/n,a.y+(b.y-a.y)*k/n
        for _,w in ipairs(list) do if math.abs(w.x-x)<=4 and math.abs(w.y-y)<=4 then return true end end
      end
    end
    return false
  end
  local from,to={x=0,y=0},{x=600,y=0}
  local line=walls(300,-400,120)
  local blind,wise=route.find(from,to,guns,5),route.find(from,to,guns,5,nil,line)
  assert(crosses(blind.way,line),'the case shows nothing')
  assert(not crosses(wise.way,line),'the way round leads through the wall')
  local far=0
  for _,p in ipairs(wise.way) do far=math.max(far,p.y) end
  assert(far>=128 and far<=190,'it goes round the wall at y='..far)
  assert(wise.length<=1200)
  -- The order of the cells changes nothing, and none is the same as nil.
  local other={}
  for i=#line,1,-1 do other[#other+1]=line[i] end
  assert(#route.find(from,to,guns,5,nil,other).way==#wise.way and route.find(from,to,guns,5,nil,{}).length==blind.length)
  -- Its end too far: the way crosses it, and so does one that is told a shorter limit.
  assert(crosses(route.find(from,to,guns,5,nil,walls(300,-900,900)).way,walls(300,-900,900)),'no way at all where the wall has no end near by')
  assert(crosses(route.find(from,to,guns,5,620,line).way,line))
  -- One wall costs once, however many pieces of it lie in a cell of the grid: a way round 240 tiles longer is not worth it.
  local long=walls(300,-900,270)
  local double=walls(300,-900,270)
  for _,x in ipairs{300,308} do for _,w in ipairs(walls(x,-900,270)) do double[#double+1]=w end end
  assert(crosses(route.find(from,to,guns,5,nil,long).way,long) and crosses(route.find(from,to,guns,5,nil,double).way,long),'a thick wall costs twice')
  -- Behind a wall that has a wide gap it goes through that.
  local gap=walls(300,-400,-40)
  for _,w in ipairs(walls(300,56,400)) do gap[#gap+1]=w end
  assert(not crosses(route.find(from,to,{{position={x=300,y=-60},reach=18}},5,nil,gap).way,gap),'it does not find the gap')
end
print('PASS a way round leads round the end of a wall where that is near enough')
