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
