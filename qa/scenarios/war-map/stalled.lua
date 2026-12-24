-- The watchdog: groups of the enemy that have an order and do not get on. A group stalls when it
-- moved less than 3 tiles and hurt no building while it was under an order for 3,600 ticks. Told is
-- each stand once, with all the ticks it lasted. What waits by its order (a stop) or strolls is
-- under none: such ticks add nothing, and they do not end a stand either. Nor does the game's own expansion party
-- that builds its nest: it stands at the place, and one unit after another goes into the building, which takes long.
-- An order without a way fails within some ticks, and the mod lets the group stop for 60 before it
-- tries again, so a look nearly always finds that stop: one that follows a failed order counts too.
-- The mod may also give the order to a new group of the same units. That one goes on with the
-- clock of the group its units came from.
local stalled={}

local MOVED,LONG,LOOK=3,3600,60

-- True when the group has an order to go or attack, or stops since such an order failed.
local function under_order(row)
  local c=row.group.command
  if not c or c.type==defines.command.wander then return false end
  if c.type==defines.command.build_base and row.group.state==defines.group_state.wander_in_group then return false end
  return c.type~=defines.command.stop or row.failed==true
end

function stalled.new() return {groups={},told={},failed=0} end

function stalled.watch(state,id,group) state.groups[id]={group=group} end

-- The units of the new group come from the group before. Where it stands and what it hurt is taken
-- with the next look: it is made at one of its units, some tiles from the middle of the old one.
function stalled.follow(state,id,before)
  local row,old=state.groups[id],state.groups[before]
  if not (row and old) then return end
  row.since,row.ordered,row.stand,row.failed=old.since,old.ordered,old.stand,old.failed
  old.heir=row
end

-- A group is done with its order. The mod hears of a failure first and may have made the new group
-- already: then it is that one's. The end of an order that was replaced (deleted) says nothing.
function stalled.completed(state,id,result)
  local row=state.groups[id]
  while row and not row.group.valid do row=row.heir end
  if not row then return end
  if result==defines.behavior_result.fail then row.failed,state.failed=true,state.failed+1
  elseif result==defines.behavior_result.success then row.failed=nil end
end

-- Every 60 ticks. groups holds what the measure counts of each: one that neither set out nor
-- belongs to a script still gathers.
function stalled.look(state,groups,origin,tick)
  for id,row in pairs(state.groups) do
    local group,counts=row.group,groups[id]
    if not group.valid then state.groups[id]=nil
    elseif counts.sent or counts.script then
      local p=group.position
      if not row.at then row.at,row.damage,row.since,row.ordered={x=p.x,y=p.y},counts.damage,row.since or tick,row.ordered or 0 end
      if (p.x-row.at.x)^2+(p.y-row.at.y)^2>=MOVED^2 or counts.damage~=row.damage then
        row.at,row.damage,row.since,row.ordered,row.stand={x=p.x,y=p.y},counts.damage,tick,0,nil
      elseif row.since<tick and under_order(row) then
        row.ordered=row.ordered+LOOK
        if row.ordered>=LONG and not row.stand then
          row.stand={id=id,since=row.since,x=math.floor(p.x-origin.x),y=math.floor(p.y-origin.y),units=#group.members}
          state.told[#state.told+1]=row.stand
        end
      end
      if row.stand then row.stand.ticks=tick-row.since end
    end
  end
end

-- The stands in the order in which they began.
function stalled.result(state)
  table.sort(state.told,function(a,b) return a.since<b.since or a.since==b.since and a.id<b.id end)
  return state.told
end

return stalled
