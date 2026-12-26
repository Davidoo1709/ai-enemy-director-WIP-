-- A mod nobody made: a damage type of its own, and a gun turret whose only magazine deals it.
local function copy(kind,from,name,fields)
  local p=table.deepcopy(data.raw[kind][from])
  p.name=name
  for key,value in pairs(fields) do p[key]=value end
  data:extend{p}
end
data:extend{{type='damage-type',name='qa-plasma'},{type='ammo-category',name='qa-cell',icon='__base__/graphics/icons/firearm-magazine.png'}}
copy('ammo','firearm-magazine','qa-cell',{ammo_category='qa-cell',ammo_type={action={type='direct',action_delivery={type='instant',
  target_effects={{type='damage',damage={amount=12,type='qa-plasma'}}}}}}})
copy('item','gun-turret','qa-plasma-turret',{place_result='qa-plasma-turret'})
copy('ammo-turret','gun-turret','qa-plasma-turret',{minable={mining_time=0.5,result='qa-plasma-turret'}})
local attack=data.raw['ammo-turret']['qa-plasma-turret'].attack_parameters
attack.ammo_category,attack.ammo_categories='qa-cell',nil
for name,parts in pairs{['qa-plasma-turret']='gun-turret',['qa-cell']='iron-plate'} do
  data:extend{{type='recipe',name=name,ingredients={{type='item',name=parts,amount=1}},results={{type='item',name=name,amount=1}}}}
end
