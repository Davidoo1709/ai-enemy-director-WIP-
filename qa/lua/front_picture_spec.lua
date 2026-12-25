-- The front picture (spec 5.5.1): a base sees a front only through what its units witnessed.
package.path='mod/?.lua;'..package.path
local f=dofile('qa/lua/front_fixture.lua')()
settings={global={['fed-experience']={value=true}}}
table_size=function(t) local n=0 for _ in pairs(t) do n=n+1 end return n end
prototypes=dofile('qa/lua/roles_fixture.lua').install(prototypes)
local front_picture=require('campaign.front_picture')
local targets=require('campaign.wave_targets')
-- The guns of these cases stand along the straight way with nothing beside them. The last
-- case takes the way round.
local route=require('field.route')
local ways=route.to
route.to=function() end
local deaths=require('campaign.death_memory')
local contacts=require('field.contact_map')


-- One base (id 3) whose current card stands 200 tiles east of its anchor.
local s={nests={},index={}}
local SECTOR=contacts.sector({x=200,y=0})
local function card(id,x,y,front,seen)
  return {id=id,name='assembling-machine-1',kind='assembling-machine',position={x=x,y=y},seen=seen or 0,
    purpose_rank=1,front=front}
end
local function sighting(id,name,kind,x,y,reach)
  return {id=id,name=name,type=kind,position={x=x,y=y},reach=reach,seen=0}
end
local function gun(id,x,y) return sighting(id,'gun-turret','ammo-turret',x,y or 5,18) end
local function laser(id,x,y) return sighting(id,'laser-turret','electric-turret',x,y or 5,24) end
local function front(o)
  o=o or {}
  storage={}
  local base={id=3,anchor={x=0,y=0},surface=1,members={},book={cards={card(60,200,0,'G0L0F0W0')},
    defenses=o.defenses or {},visits={},radars={}}}
  s.bases={[3]=base}
  return base
end
-- The picture of the base's first target.
local function picture() return front_picture.approach(s,s.bases[3],targets.candidates(s,3,100)[1],targets.seen(s,3),100) end

-- The picture holds only witnessed facts: the book's standing sightings on
-- the approach, by class, and the sector's death memory. A turret no unit saw, one seen destroyed and
-- one away from the approach are not counted.
do
  local book=front{defenses={gun(1,45),gun(2,70),gun(3,95),gun(4,120),gun(5,145),laser(6,170)}}.book
  book.defenses[7]=gun(7,100,60)
  book.defenses[8]=gun(8,130,3)
  book.defenses[8].destroyed=50
  f.entity('ammo-turret','gun-turret',150,0,f.player)
  deaths.record(s,3,SECTOR,'physical',2,100)
  local p=picture()
  assert(p.turrets.gun==5 and p.turrets.laser==1 and p.exposure==6 and p.deaths==2,'the picture counts '..tostring(p.turrets.gun)..' guns, exposure '..p.exposure)
  assert(front_picture.seen(p)=='5 seen gun turrets and 1 seen laser turret',front_picture.seen(p))
  -- An artillery turret covers nothing a walking unit meets.
  front{defenses={sighting(1,'artillery-turret','artillery-turret',100,0,0)}}
  assert(picture().exposure==0 and front_picture.seen(picture())=='no seen turrets','vanilla artillery counts on the approach')
end
print('PASS the front picture holds only what the base witnessed on the approach')

-- A wave that goes round the guns meets none of them: the picture is that of its way.
do
  route.to=ways
  front{defenses={gun(1,60),gun(2,80),gun(3,100)}}
  local p=picture()
  assert(p.exposure==0 and not p.turrets.gun,'the picture counts guns the way goes round: '..p.exposure)
  front{defenses={gun(1,190),gun(2,200),gun(3,210)}}
  assert(picture().exposure==3,'the picture misses the guns at the target')
end
print('PASS the front picture is that of the way round')
