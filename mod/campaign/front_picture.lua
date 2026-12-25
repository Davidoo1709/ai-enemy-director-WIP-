-- The front picture: what a base knows of the way to a target, for the words of a wave's
-- menu (spec 5.5.1). It holds only what the base's units witnessed on the approach to the target:
-- the book's defense sightings that no survivor saw destroyed and whose reach that walk enters
-- (turret_cover.exposure), by class of the generic reading (compat.weapons); exposure is their
-- number. Vanilla artillery covers no walk. deaths is the sector's death memory.
local deaths=require('campaign.death_memory')
local turret_cover=require('field.turret_cover')
local weapons=require('compat.weapons')
local front_picture={}

local function class_of(d)
  local p=prototypes and prototypes.entity and prototypes.entity[d.name]
  return weapons.profile(p,d.name,d.type).class
end

-- The base's picture of the approach to the target, on the way its score was counted on
-- (wave_targets), with the turrets given as seen standing.
function front_picture.approach(s,home,target,turrets,tick)
  local path=target.way or {home.anchor,target.goal}
  local p={turrets={},exposure=0,deaths=deaths.count(s,home.id,target.sector,tick)}
  for _,d in ipairs(turrets) do
    if turret_cover.exposure({d},path)==1 then
      local class=class_of(d)
      p.turrets[class]=(p.turrets[class] or 0)+1
      p.exposure=p.exposure+1
    end
  end
  return p
end

local NOUNS={gun='gun turret',laser='laser turret',flame='flamethrower turret',railgun='railgun turret',
  tesla='tesla turret'}
local function count(n,noun) return n..' '..noun..(n==1 and '' or 's') end
local function listing(parts)
  if #parts<2 then return parts[1] end
  return table.concat(parts,', ',1,#parts-1)..' and '..parts[#parts]
end

-- The picture's seen turrets by name for a wave's menu, most first: "3 seen gun
-- turrets and 1 seen laser turret", or "no seen turrets".
function front_picture.seen(p)
  local by_noun,nouns={},{}
  for class,n in pairs(p.turrets) do
    local noun=NOUNS[class] or 'other turret'
    if not by_noun[noun] then nouns[#nouns+1]=noun end
    by_noun[noun]=(by_noun[noun] or 0)+n
  end
  if #nouns==0 then return 'no seen turrets' end
  table.sort(nouns,function(a,b) return by_noun[a]>by_noun[b] or (by_noun[a]==by_noun[b] and a<b) end)
  local parts={}
  for i,noun in ipairs(nouns) do parts[i]=count(by_noun[noun],'seen '..noun) end
  return listing(parts)
end

return front_picture
