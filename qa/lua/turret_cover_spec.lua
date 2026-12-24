-- What a seen turret covers (turret_cover.covers): its reach with the margin, the edge left out.
package.path='mod/?.lua;'..package.path
local cover=require('field.turret_cover')
local function gun(x,y,reach) return {position={x=x,y=y},reach=reach} end
local list={gun(0,0,18),gun(100,0,10)}
assert(cover.in_reach(list,{x=17.9,y=0}) and cover.in_reach(list,{x=109,y=0}),'a point in reach is not covered')
assert(not cover.in_reach(list,{x=18,y=0}) and not cover.in_reach(list,{x=50,y=0}),'a point out of reach is covered')
assert(cover.covers(list,{x=0,y=25},8) and not cover.covers(list,{x=0,y=26},8),'the margin does not count')
-- One cut below zero (trail.begin) covers nothing, however far below.
assert(not cover.covers({gun(0,0,-20)},{x=5,y=0},8),'a turret without a reach covers something')
assert(not cover.in_reach({gun(0,0,-20)},{x=5,y=0}),'a turret without a reach fires')
assert(not cover.in_reach({},{x=0,y=0}))
-- The edge has some slack, and one with an arc fires on nothing behind it (fire_arc_spec has the arcs).
assert(not cover.in_reach(list,{x=18-1e-9,y=0}),'the edge itself is in reach')
local east=gun(0,0,18)
east.arc={{x=1,y=1},{x=1,y=-1}}
assert(cover.in_reach({east},{x=10,y=0}) and not cover.in_reach({east},{x=-10,y=0}),'the arc does not count')
print('PASS a turret covers what lies in its reach and margin')

-- How many reaches a walk enters is the same whether the distances are worked out in place or by walk_exposure.
do
  local exposure=require('field.walk_exposure')
  local state=1
  local function random(n) state=(state*16807)%2147483647 return state%n end
  local entered=0
  for _=1,300 do
    local turrets,path={},{}
    for i=1,8 do
      turrets[i]=gun(random(200)-100,random(200)-100,random(30))
      if i==1 then turrets[i].arc={{x=0,y=1},{x=.6,y=.8}} end
    end
    for i=1,2+random(4) do path[i]={x=random(200)-100,y=random(200)-100} end
    -- A leg may have no length.
    path[#path+1]={x=path[#path].x,y=path[#path].y}
    local count=0
    for _,t in ipairs(turrets) do
      for i=1,#path-1 do
        local d=exposure.aimed2(t,path[i],path[i+1],0)
        if d and d<cover.reach2(t) then count=count+1 break end
      end
    end
    entered=entered+count
    assert(cover.exposure(turrets,path)==count,'a walk enters '..cover.exposure(turrets,path)..' reaches, not '..count)
  end
  assert(entered>300,'the walks enter no reach')
  -- The edge itself is no part of a reach.
  assert(cover.exposure({gun(0,10,10)},{{x=-20,y=0},{x=20,y=0}})==0 and cover.exposure({gun(0,10,10.001)},{{x=-20,y=0},{x=20,y=0}})==1)
end
print('PASS a walk enters the reaches that walk_exposure finds')
