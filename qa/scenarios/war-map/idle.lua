-- Enemy units that stand still under a loaded turret, looked at once a second
-- and from the engine alone. Such a unit neither walked nor hurt anything: what
-- tears at a wall or spits stands still too, but it fights.
local idle={}

-- Less than this many tiles in a second is no walk, and so long after its last
-- blow a unit still counts as fighting: a spitter shoots every other second.
local STILL,FIGHTING=.5,180
-- A pack: so many units that all stand longer than so many seconds, each within
-- so many tiles of another.
local PACK,LONG,TOGETHER=10,5,5

function idle.loaded(turret)
  if turret.type=='ammo-turret' then return not turret.get_inventory(defines.inventory.turret_ammo).is_empty() end
  if turret.type=='electric-turret' then return turret.energy>0 end
  return turret.get_fluid_count()>0
end

function idle.new() return {seconds=0,packs=0,longest=0,seen={},fought={}} end

function idle.fights(state,unit,tick) state.fought[unit.unit_number]=tick end

-- Packs grow and lose units: one is new when none of its units stood in a pack before.
local function packs(state,waiting)
  local open={}
  for i=1,#waiting do open[i]=true end
  for i=1,#waiting do
    if open[i] then
      open[i]=nil
      local pack,n={waiting[i]},1
      while pack[n] do
        for k=i+1,#waiting do
          if open[k] and (waiting[k].x-pack[n].x)^2+(waiting[k].y-pack[n].y)^2<=TOGETHER^2 then
            open[k]=nil
            pack[#pack+1]=waiting[k]
          end
        end
        n=n+1
      end
      if #pack>=PACK then
        local known,longest=false,0
        for _,row in ipairs(pack) do known,longest=known or row.pack,math.max(longest,row.still) end
        for _,row in ipairs(pack) do row.pack=true end
        if not known then state.packs=state.packs+1 end
        state.longest=math.max(state.longest,longest)
      end
    end
  end
end

function idle.sample(state,s,tick)
  local seen,waiting={},{}
  for _,turret in ipairs(s.find_entities_filtered{force='player',type={'ammo-turret','electric-turret','fluid-turret'}}) do
    if idle.loaded(turret) then
      local range=turret.prototype.attack_parameters.range
      for _,unit in ipairs(s.find_entities_filtered{position=turret.position,radius=range,force='enemy',type='unit'}) do
        local id=unit.unit_number
        if not seen[id] then
          local at,last=unit.position,state.seen[id]
          local row={x=at.x,y=at.y,still=0}
          if last and (at.x-last.x)^2+(at.y-last.y)^2<STILL^2 and tick-(state.fought[id] or -FIGHTING)>=FIGHTING then
            row.still,row.pack=last.still+1,last.pack
            state.seconds=state.seconds+1
            if row.still>LONG then waiting[#waiting+1]=row end
          end
          seen[id]=row
        end
      end
    end
  end
  state.seen=seen
  for id,last in pairs(state.fought) do
    if tick-last>=FIGHTING then state.fought[id]=nil end
  end
  packs(state,waiting)
end

-- What the record keeps when the run is over.
function idle.result(state) return {seconds=state.seconds,packs=state.packs,longest=state.longest} end

return idle
