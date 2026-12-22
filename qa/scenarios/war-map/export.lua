-- The base as one JSON, for pictures: everything that stands in the world after
-- it is laid, as the engine has it, relative to the middle of the base.
--   buildings: {name,x,y,direction,...}, ore: {name,x,y,amount}, trees: {name,x,y},
--   cliffs: {orientation,x,y}, water: runs {y,x of the first tile,x of the last,name},
--   enemies: {name,x,y}, places and nests as the plan has them.
local world=require('world')
local export={}

local SIDES={[0]='north',[4]='east',[8]='south',[12]='west'}

function export.write(q,s,name,reach)
  local o=world.ORIGIN
  local box={{o.x-reach,o.y-reach},{o.x+reach,o.y+reach}}
  local function rows(filter,row)
    filter.area=box
    local list={}
    for i,e in ipairs(s.find_entities_filtered(filter)) do list[i]=row(e,e.position.x-o.x,e.position.y-o.y) end
    return list
  end
  local water={}
  for _,tile in ipairs(s.find_tiles_filtered{area=box,name={'water','deepwater'}}) do
    water[#water+1]={tile.position.y-o.y,tile.position.x-o.x,tile.name}
  end
  table.sort(water,function(a,b) return a[1]<b[1] or a[1]==b[1] and a[2]<b[2] end)
  local runs={}
  for _,tile in ipairs(water) do
    local run=runs[#runs]
    if run and run[1]==tile[1] and run[3]==tile[2]-1 and run[4]==tile[3] then run[3]=tile[2]
    else runs[#runs+1]={tile[1],tile[2],tile[2],tile[3]} end
  end
  helpers.write_file('base.json',helpers.table_to_json{
    base=name,seed=s.map_gen_settings.seed,reach=reach,quarters=q.quarters,flip=q.flip,places=q.places,nests=q.nests,
    buildings=rows({force='player'},function(e,x,y)
      local row={name=e.name,x=x,y=y,direction=e.supports_direction and SIDES[e.direction] or nil}
      if e.type=='underground-belt' then row.type=e.belt_to_ground_type end
      if e.type=='assembling-machine' then
        local recipe=e.get_recipe()
        row.recipe,row.mirror=recipe and recipe.name,e.mirroring or nil
      end
      return row
    end),
    ore=rows({type='resource'},function(e,x,y) return {e.name,x,y,e.amount} end),
    trees=rows({type='tree'},function(e,x,y) return {e.name,x,y} end),
    cliffs=rows({type='cliff'},function(e,x,y) return {e.cliff_orientation,x,y} end),
    enemies=rows({force='enemy'},function(e,x,y) return {e.name,x,y} end),
    water=runs},false,0)
end

return export
