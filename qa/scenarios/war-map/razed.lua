-- How often each place of the player was razed. Its works are the buildings within its wall that
-- are neither turret nor wall (worth.works). A place is razed at the moment when the enemy has torn
-- down so many of them that less than a quarter of the worth of the start still stands. The robots
-- put them up again, and once half of it stands the place can be razed once more.
local area=require('area')
local worth=require('worth')
local razed={}

local DOWN,UP=.25,.5

-- The worth of the works that stand in the place, without the one that dies right now.
local function standing(s,q,place,dying)
  local rx,ry=area.reach(place)
  local x,y=q.origin.x+place.x,q.origin.y+place.y
  local sum=0
  for _,e in ipairs(s.find_entities_filtered{force='player',area={{x-rx,y-ry},{x+rx,y+ry}}}) do
    if e~=dying and e.prototype.is_building and worth.works(e) and area.depth(place,e.position.x-x,e.position.y-y)>0 then
      sum=sum+worth.of(e)
    end
  end
  return sum
end

function razed.new(s,q)
  local state={}
  for i,place in ipairs(q.places) do
    local all=standing(s,q,place)
    state[i]={name=place.name,worth=all,stands=all,times=0}
  end
  return state
end

-- The enemy destroyed one of the works of the place. What the robots have put up since the last
-- look is counted before the place is called razed.
function razed.lost(state,s,q,place,building,tick)
  for i,row in ipairs(state) do
    if q.places[i]==place then
      row.stands,row.hurt=row.stands-worth.of(building),true
      if row.down or row.stands>=DOWN*row.worth then return end
      row.stands=standing(s,q,place,building)
      if row.stands<DOWN*row.worth then row.down,row.times,row.first=true,row.times+1,row.first or tick end
      return
    end
  end
end

-- With every sample: what stands again of the places that lost something.
function razed.look(state,s,q)
  for i,row in ipairs(state) do
    if row.hurt then
      row.stands=standing(s,q,q.places[i])
      row.hurt=row.stands<row.worth or nil
      if row.stands>=UP*row.worth then row.down=nil end
    end
  end
end

-- How often in all, the tick of the first time, and how often each place, those with none left out.
function razed.result(state)
  local result={total=0,places={}}
  for _,row in ipairs(state) do
    if row.times>0 then
      result.total,result.places[row.name]=result.total+row.times,row.times
      result.first=math.min(result.first or row.first,row.first)
    end
  end
  return result
end

return razed
