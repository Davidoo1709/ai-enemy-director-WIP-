-- The watchdog: groups of the enemy that have an order and do not get on. A group stalls when it
-- moved less than 3 tiles and hurt no building while it was under an order for 3,600 ticks. Told is
-- each stand once, with all the ticks it lasted. What waits by its order (a stop) or strolls is
-- under none: such ticks add nothing, and they do not end a stand either, for a wave whose orders
-- fail waits between them.
local stalled={}

local MOVED,LONG,LOOK=3,3600,60

local function under_order(group)
  local c=group.command
  return c~=nil and c.type~=defines.command.stop and c.type~=defines.command.wander
end

function stalled.new() return {groups={},told={}} end

function stalled.watch(state,id,group) state.groups[id]={group=group} end

-- Every 60 ticks. groups holds what the measure counts of each: one that neither set out nor
-- belongs to a script still gathers.
function stalled.look(state,groups,origin,tick)
  for id,row in pairs(state.groups) do
    local group,counts=row.group,groups[id]
    if not group.valid then state.groups[id]=nil
    elseif counts.sent or counts.script then
      local p=group.position
      if not row.at or (p.x-row.at.x)^2+(p.y-row.at.y)^2>=MOVED^2 or counts.damage~=row.damage then
        row.at,row.damage,row.since,row.ordered,row.stand={x=p.x,y=p.y},counts.damage,tick,0,nil
      elseif under_order(group) then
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
