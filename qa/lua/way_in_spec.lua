-- Which hole a wave came in through (breach.passed): the one in the wall, not the place of a
-- turret it killed behind it, however near that lies to its track.
package.path='mod/?.lua;'..package.path
local f=dofile('qa/lua/front_fixture.lua')()
local breach=require('field.breach')
local bases=require('field.bases')

local HOLE={x=176.5,y=23.5}
-- The wall round a factory, 40 tiles to each side of the straight way, open for 5 tiles at the
-- hole.
for y=-39,39 do
  if math.abs(y+.5-HOLE.y)>2 then f.entity('wall','stone-wall',HOLE.x,y+.5,f.player) end
end
for x=176,264 do
  for _,y in ipairs{-40,40} do f.entity('wall','stone-wall',x+.5,y+.5,f.player) end
end
local function fallen(x,y,tick) return {position={x=x,y=y},tick=tick,type='ammo-turret',near={}} end
local function hole(tick) return {position={x=HOLE.x,y=HOLE.y},tick=tick,type='wall',near={}} end

-- The way in of a wave that killed turrets behind the wall and stands at the last of them now.
-- It knows the holes itself (own) or from its base (known).
local function way(own,known,gaps)
  bases.get=function() return {book={breaches=known,weak_points=gaps}} end
  local wave={base=1,phase='dispatched',steps={},step=1,slots=20,notes={cards={},defenses={},breaches=own,deaths={},repair={}},
    group={position={x=196,y=-14}},track={}}
  for i,p in ipairs{{24,0},{155,0},{168,10},{177,22},{189,19},{194,14},{197,8},{196,-6}} do wave.track[i]={x=p[1],y=p[2]} end
  return breach.passed({},wave,500,true),wave
end
local function through(label,own,known)
  local inside,wave=way(own,known)
  assert(inside and not inside.beside,label..': the wave is not inside through a hole')
  assert(inside.position.x==HOLE.x and inside.position.y==HOLE.y,label..': it came in at '..inside.position.x..','..inside.position.y)
  local again
  for _,b in ipairs(wave.notes.breaches) do again=again or b.tick==500 and b.type end
  assert(again=='wall',label..': the hole does not count as open anew')
end

through('the hole alone',{},{hole(100)})
through('a fallen turret on its track',{},{fallen(196,16,120),hole(100)})
through('its own turret',{fallen(196,16,400)},{hole(100)})
through('more turrets than it looks at places',
  {fallen(196,16,400),fallen(195,10,410),fallen(197,4,420),fallen(196,-2,430)},{hole(100)})
-- A gap that a scout filed is a hole as well.
do
  local inside=way({fallen(196,16,400),fallen(195,10,410),fallen(197,4,420),fallen(196,-2,430)},{},
    {{id='gap',position={x=HOLE.x,y=HOLE.y},span=5,seen=100}})
  assert(inside and inside.position.x==HOLE.x and inside.position.y==HOLE.y,'the gap a scout filed is no way in')
end
-- Without a hole in a wall the place of a turret is the way in as before.
do
  local inside=way({},{fallen(177,22,100)})
  assert(inside and inside.position.x==177 and inside.position.y==22,'the gap of a turret in the line is no way in')
end
print('PASS a wave came in through the hole of the wall, not where a turret behind it fell')
