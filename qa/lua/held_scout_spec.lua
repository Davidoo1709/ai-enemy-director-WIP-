-- A scout that a closed wall or rocks hold while its group keeps the order (engine scene
-- closed-wall, 2.1.28): after 600 ticks on one spot the walk is over, as after an order that
-- failed for good.
local fixture=dofile('qa/lua/trail_fixture.lua')
local function equal(v,w,label) assert(v==w,(label or '')..' expected '..tostring(w)..' got '..tostring(v)) end

-- The scout stands at x tiles on its way, the group with its order, from tick 15 on.
local function out(kind,x,spec)
  local f=fixture()
  f.air=function(p) return math.max(0,p.x) end
  local op=f.trip(0,kind,spec)
  op.group.command={type=defines.command.go_to_location}
  op.scout.position=f.point(x)
  return f,op
end
-- Updates every 15 ticks from the tick on until the trip gives an order; its tick.
local function wait(f,op,from,to,move)
  for tick=from,to,15 do
    if move then move(op.scout.position,tick) end
    local result=f.step(op,tick,false)
    if result then return result,tick end
  end
end

do
  local f,op=out("trail",28)
  local old=op.destination
  local result,tick=wait(f,op,15,3000)
  equal(tick,615,"the tick at which the held walk ends")
  local t=op.field_notes.trail
  assert(op.field_notes.stage=='out' and result.position and f.dist2(result.position,old)>8^2,"The scout was sent to the same place again")
  assert(#t.failed==1 and f.dist2(t.failed[1],old)==0,"The leg into the wall is not marked as failed")
  -- The next order, given as the mission gives it, has its own 600 ticks.
  op.field_notes.stop=nil
  local _,again=wait(f,op,630,3000)
  equal(again,630+600,"the tick at which the next walk ends")
  -- So has one that replaced the order in the meantime.
  f,op=out("trail",28)
  wait(f,op,15,300)
  op.destination=f.point(30,20)
  _,again=wait(f,op,315,3000)
  equal(again,315+600,"the tick at which a walk ordered later ends")
end
-- A way round leads away from the goal for a while, and a scout without an order is none
-- that a wall holds.
do
  local f,op=out("trail",28)
  assert(not wait(f,op,15,1500,function(p) p.y=p.y+.2 end),"A detour was taken for a held walk")
  f,op=out("trail",28)
  op.group.command=nil
  assert(not wait(f,op,15,1500),"A scout without an order was taken for a held one")
end
-- On the way home along its trail, and on the last walk to the nest.
do
  local f,op=out("trail",28)
  f.reach(op,1)
  f.reach(op,2)
  op.destination=require("field.way_home").return_home(f.s,op,op.scout,'budget').position
  equal(op.field_notes.stage,'back',"stage")
  local result,tick=wait(f,op,15,3000)
  assert(result.position and tick==615,"A scout held on its way home waits for the deadline")
  op.field_notes.stage,op.field_notes.stop='home',nil
  op.destination=f.point(0)
  op.scout.position=f.point(20)
  result,tick=wait(f,op,630,3000)
  assert(result.position and tick==1230 and f.dist2(result.position,f.nest.position)==0,"The last walk home was not given anew")
  _,tick=wait(f,op,1245,3000)
  equal(tick,1245+600,"the tick at which it is given once more")
end
-- A search looks from where it is held and brings home what it saw. A messenger tries another
-- way, as its order is no walk through a wall.
do
  local f,op=out("search",60,{position={x=100,y=0},contact_id=99,seen=0})
  local result,tick=wait(f,op,15,3000)
  assert(tick==615 and op.field_notes.stage=='home' and #op.field_notes.visits==1
    and f.dist2(result.position,f.nest.position)==0,"The search did not look from where it was held")
end
do
  local receiver={valid=true,unit_number=41}
  local f,op=out("relay",60,{position={x=100,y=0},receiver=receiver,pursuit="relay:77:1:0"})
  local result,tick=wait(f,op,15,3000)
  assert(tick==615 and op.field_notes.stage=='out' and f.dist2(result.position,f.point(100))>8^2,"The messenger was sent into the wall again")
end
print("PASS a scout that a wall holds goes on after 600 ticks")
