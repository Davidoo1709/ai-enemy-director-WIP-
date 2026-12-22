-- A big working factory for the time that the mod costs: thirty districts of 90
-- by 72 tiles behind one ring, more than 30,000 buildings, and enemy bases all
-- around it. It is no war to judge attacks by.
local blocks=require('kit.blocks')
local districts=require('kit.districts')
local lines=require('kit.lines')
local ring=require('kit.ring')
local grid=require('kit.grid')
local new_land=require('kit.land')
local kit=require('kit.gear')
local gear=kit.late

-- W: works with science, S: smelting, P: power, L: solar panels. The north-western
-- one leaves room for the oil of the ring.
local PLAN={'LWSWSW','WSWPWS','SWLWSW','WSWPWL','LWSWSW'}
local ACROSS,DOWN=90,72
local WIDE,HIGH=292,202

local DRAW={
  W=function(s,land) districts.works(s.at(4,-1),kit.chemical,land) end,
  S=function(s,land) districts.smelting(s,gear,land) end,
  P=function(s,land) districts.power(s,gear,land) end,
  L=function(s) districts.sun(s.at(-45,-36),gear,4,4) end
}

local function draw(s)
  local land=new_land(true)
  local function gate(length)
    local first=s.random(30,math.floor(length/2)-30)
    return {{first,first+3},{length-first-4,length-first-1}}
  end
  local from=1
  local fires,oil_i,oil_j=ring(s,gear,WIDE,HIGH,{thin=s.random(2,4),
    gates={{{400,403}},gate(2*HIGH),gate(2*WIDE),gate(2*HIGH)}})
  grid(s,gear.pole,from)
  for row,kinds in ipairs(PLAN) do
    for column=1,#kinds do
      from=#s.rows+1
      local kind=kinds:sub(column,column)
      local x,y=ACROSS*(column-3.5),DOWN*(row-3)
      -- Every other one lies the other way round, but for the corner with the oil.
      local turned=row+column>2 and (row+column)%2==1 and 2 or 0
      DRAW[kind](s.at(x,y,turned),land)
      grid(s,gear.pole,from)
    end
  end
  -- Four wells in the corner that the solar panels leave free.
  local left,top=-3*ACROSS+74,-2.5*DOWN
  for k=0,3 do
    blocks.well(s,land,left+2,top+8+8*k)
    lines.pipe(s,{{left+5,top+7+8*k},{left+8,top+7+8*k}})
  end
  local x,y=-WIDE+oil_i,-HIGH+oil_j
  lines.pipe(s,{{left+9,top+31},{left+9,y+10},{x-6,y+10},{x-6,y-1},{x-5,y-1},{x-5,y},{x,y}})
  grid(s,gear.pole)
  -- Three enemy bases before each side.
  local nests={}
  for k=-1,1 do
    for _,way in ipairs{-1,1} do
      for _,at in ipairs{{k*190+s.random(-20,20),way*(HIGH+s.random(110,150))},{way*(WIDE+s.random(110,150)),k*130+s.random(-20,20)}} do
        nests[#nests+1]={x=at[1],y=at[2],spawners=10,worms=6,worm='big-worm-turret'}
      end
    end
  end
  return {places={{name='main',x=0,y=0,outline={{-WIDE,-HIGH},{WIDE,-HIGH},{WIDE,HIGH},{-WIDE,HIGH}},line=13,
      kinds={north='triple',east='triple',south='triple',west='triple'}}},
    nests=nests,water=land.water,ore=land.ore,cliffs=land.cliffs,trees=land.trees}
end

return {
  evolution=.9,
  chunks=16,
  research={packs={'automation-science-pack','logistic-science-pack','military-science-pack','chemical-science-pack'},
    known={},next={'fluid-wagon','cliff-explosives','landfill'}},
  smoke={amount=300,chunks=15},
  nature={water=.3},
  player=require('kit.hands').late,
  draw=draw
}
