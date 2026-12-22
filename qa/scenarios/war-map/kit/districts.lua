-- Whole parts of a factory, each complete in itself on 90 by 72 tiles or less.
-- A base may be one of them, or many side by side (bases/large.lua).
local blocks=require('kit.blocks')
local lines=require('kit.lines')
local districts={}

-- Mines, furnaces, boilers with their pond, science and goods. It lies between
-- -46,-31 and 39,34.
function districts.works(s,gear,land)
  land.lake(s,{x=-4,y=27,rx=6,ry=4},1)
  blocks.mine(s.at(-46,-24),gear,land,'iron-ore',3,2500)
  lines.belt(s,gear.belt,{{-25,-24},{-21,-24},{-21,-22},{-19,-22}})
  blocks.smelter(s.at(-17,-20,1),gear,5)
  blocks.mine(s.at(-46,22),gear,land,'copper-ore',3,2500)
  lines.belt(s,gear.belt,{{-25,22},{-24,22},{-24,21},{-19,21}})
  blocks.smelter(s.at(-18,20,3),gear,5)
  -- Coal: west to the iron, round the rows to the boilers and the copper.
  blocks.mine(s.at(34,-27,2),gear,land,'coal',2,2500)
  s.put('fast-splitter',19,-29,{direction='west'})
  lines.belt(s,gear.belt,{{18,-29},{-12,-29},{-12,-22},{-17,-22}})
  lines.belt(s,gear.belt,{{18,-28},{17,-28},{17,-20},{38,-20},{38,21}})
  s.put('fast-splitter',37,22,{direction='south'})
  lines.belt(s,gear.belt,{{37,23},{37,29},{25,29}})
  lines.belt(s,gear.belt,{{38,23},{38,33},{-12,33},{-12,21},{-17,21}})
  blocks.steam(s.at(4,26),gear,3,'west')
  blocks.pump(s.at(4,27,1),0,0)
  lines.belt(s,gear.belt,{{-18,-8},{-18,-1}})
  lines.belt(s,gear.belt,{{-18,7},{-18,1}})
  lines.belt(s,gear.belt,{{-18,0},{26,0}})
  blocks.depot(s.at(27,0),gear,1)
  blocks.science(s.at(-12,0),gear)
  blocks.row(s.at(-12,1,2,true),gear,{{recipe='firearm-magazine',feed=true,out='chest'},{recipe='copper-cable',feed=true,pass='>'},
    {recipe='electronic-circuit',feed=true,out='chest'},{recipe='iron-gear-wheel',feed=true,out='chest'},{recipe='pipe',feed=true,out='chest'}})
  s.put('roboport',30,8)
  s.put('storage-chest',34,8,{role='stock'})
  s.put('radar',-30,-6)
end

-- Eight small mines, each with electric furnaces and chests behind it. All power
-- comes from elsewhere, 15 MW. It lies between -44,-36 and 44,36.
function districts.smelting(s,gear,land)
  local ores={'iron-ore','copper-ore','iron-ore','stone'}
  for column=0,1 do
    for k,ore in ipairs(ores) do
      local x,y=44*column-44,18*k-45
      blocks.mine(s.at(x,y),gear,land,ore,2,4000)
      lines.belt(s,gear.belt,{{x+14,y},{x+15,y},{x+15,y-2},{x+17,y-2},{x+17,y-1}})
      blocks.smelter(s.at(x+19,y),gear,3)
      blocks.depot(s.at(x+30,y),gear,2)
    end
  end
  s.put('roboport',-6,-2)
  s.put('storage-chest',-2,-2,{role='stock'})
end

-- Four plants of ten boilers, each with its coal mine and its pond: 72 MW. It
-- lies between -43,-36 and 45,36.
function districts.power(s,gear,land)
  for column=0,1 do
    for row=0,1 do
      local p=s.at(44*column-43,36*row-36)
      land.lake(p,{x=3,y=27,rx=3,ry=4},.5)
      blocks.mine(p.at(8,8),gear,land,'coal',3,4000)
      lines.belt(p,gear.belt,{{29,8},{42,8},{42,32}},'west')
      blocks.steam(p.at(7,29),gear,5,'west')
      blocks.pump(p.at(7,30,1),0,0)
    end
  end
end

-- Solar blocks side by side. It lies between 0,0 and 18*columns,18*rows.
function districts.sun(s,gear,columns,rows)
  for a=0,columns-1 do
    for b=0,rows-1 do blocks.solar(s.at(18*a,18*b),gear) end
  end
end

return districts
