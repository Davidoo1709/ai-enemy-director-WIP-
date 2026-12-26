-- Compile final prototype relations into a portable positive supply graph: what a force needs
-- to stand a turret that deals a type of damage (defence:<type>). The Director resists one type
-- by more than half only where another one can be had (brood_technology).
-- Unknown scripted effects and production loops without a source grant no reach.
local catalog={}
local function product(p) return (p.type=='fluid' and 'fluid:' or 'item:')..p.name end
local function yields(o)
  local result={}
  if o and o.result then result[1]='item:'..o.result end
  for _,p in ipairs(o and o.results or {}) do
    local chance=p.independent_probability or p.probability or 1
    local shared=p.shared_probability
    if p.name and chance>0 and (not shared or shared.min<shared.max) and (p.amount or p.amount_max or 1)>0 then
      result[#result+1]=product(p)
    end
  end
  return result
end
-- What a burner takes, each by itself.
local function burns(burner)
  local options={}
  for _,name in ipairs(burner.fuel_categories or {burner.fuel_category or 'chemical'}) do options[#options+1]='fuel:'..name end
  return options
end
local function fuel(e)
  if not e or e.type=='void' then return {false} end
  if e.type=='electric' then return {'power'} end
  return e.type=='burner' and burns(e) or {}
end
local function keys(t)
  local sorted={}
  for name in pairs(t or {}) do sorted[#sorted+1]=name end
  table.sort(sorted)
  return sorted
end
-- Drop production branches which can never lead to any defence.
local function prune(graph)
  local producers,needs,kept,queue={},{},{},{}
  for _,kind in ipairs(keys(graph.defences)) do queue[#queue+1]='defence:'..kind end
  for i,r in ipairs(graph.rules) do
    for _,o in ipairs(r.yields) do producers[o]=producers[o] or {};table.insert(producers[o],i) end
  end
  local n=1
  while n<=#queue do
    local key=queue[n];n=n+1
    if not needs[key] then
      needs[key]=true
      for _,i in ipairs(producers[key] or {}) do
        if not kept[i] then
          kept[i]=true
          for _,v in ipairs(graph.rules[i].requires) do if not needs[v] then queue[#queue+1]=v end end
        end
      end
    end
  end
  local retained={}
  for i,r in ipairs(graph.rules) do if kept[i] then retained[#retained+1]=r end end
  graph.rules=retained
end
-- The type that makes up most of a shot (ties by name).
local function main_type(types)
  local best
  for _,kind in ipairs(keys(types)) do
    if not best or types[kind].amount>types[best].amount then best=kind end
  end
  return best
end

-- loads: what players can fire (turret_priors.loads).
function catalog.build(raw,loads)
  local graph={schema=3,rules={},defences={}}
  local rules=graph.rules
  local function add(input,output,extra)
    if #output==0 then return end
    local r=extra or {};r.requires=input;r.yields=output;rules[#rules+1]=r
  end
  local planet=(raw.planet or {}).nauvis or {}
  local autoplace=(planet.map_gen_settings or {}).autoplace_settings or {}
  local on_nauvis=(autoplace.entity or {}).settings or {}
  for _,name in ipairs(keys(on_nauvis)) do
    local p=(raw.resource or {})[name] or (raw['simple-entity'] or {})[name]
    if p and p.minable then
      local req={}
      if p.type=='resource' then req={'mining:'..(p.category or 'basic-solid')} end
      if p.minable.required_fluid then req[#req+1]='fluid:'..p.minable.required_fluid end
      add(req,yields(p.minable),{source=(p.autoplace and p.autoplace.control) or name,prototype=name})
    end
  end
  -- Vanilla Nauvis creates trees from the trees control even where the planet
  -- prototype leaves its entity list implicit.
  if (raw.tree or {})['tree-01'] then add({},yields(raw.tree['tree-01'].minable),{source='trees',prototype='tree-01'}) end
  local character=(raw.character or {}).character or {}
  for _,k in ipairs(character.crafting_categories or {}) do add({},{'craft:'..k}) end
  for _,k in ipairs(character.mining_categories or {}) do add({},{'mining:'..k}) end
  for _,name in ipairs(keys(raw.recipe)) do
    local r=raw.recipe[name]
    -- 2.1 lists a recipe's categories; 2.0 names one, and others beside it.
    local categories=r.categories
    if not categories then
      categories={r.category or 'crafting'}
      for _,category in ipairs(r.additional_categories or {}) do categories[#categories+1]=category end
    end
    for _,category in ipairs(categories) do
      local ingredients={'craft:'..category}
      for _,i in ipairs(r.ingredients or {}) do ingredients[#ingredients+1]=product(i) end
      add(ingredients,yields(r),{recipe=name,conditions=r.surface_conditions})
    end
  end
  for _,kind in ipairs(keys(raw)) do
    for _,name in ipairs(keys(raw[kind])) do
      local item=raw[kind][name]
      if item.stack_size then
        if item.place_result then add({'item:'..name},{'place:'..item.place_result}) end
        if item.fuel_value then
          for _,category in ipairs(item.fuel_categories or {item.fuel_category}) do
            add({'item:'..name},{'fuel:'..category})
          end
        end
      end
    end
  end
  local function building(p,inputs,outputs)
    for _,energy in ipairs(fuel(p.energy_source)) do
      local req={'place:'..p.name}
      if energy then req[#req+1]=energy end
      for _,input in ipairs(inputs) do req[#req+1]=input end
      add(req,outputs,{conditions=p.surface_conditions})
    end
  end
  for _,kind in ipairs{'assembling-machine','furnace','mining-drill','offshore-pump','boiler','solar-panel','generator','burner-generator','electric-pole'} do
    for _,name in ipairs(keys(raw[kind])) do
      local p=raw[kind][name]
      if kind=='solar-panel' then add({'place:'..name},{'generation'},{conditions=p.surface_conditions})
      elseif kind=='electric-pole' then add({'place:'..name},{'wire'},{conditions=p.surface_conditions})
      elseif kind=='generator' then
        local input=p.fluid_box and p.fluid_box.filter
        if input then add({'place:'..name,'hot:'..input},{'generation'},{conditions=p.surface_conditions}) end
      elseif kind=='burner-generator' then
        for _,energy in ipairs(burns(p.burner)) do add({'place:'..name,energy},{'generation'},{conditions=p.surface_conditions}) end
      elseif kind=='boiler' then
        local input,output=p.fluid_box and p.fluid_box.filter,p.output_fluid_box and p.output_fluid_box.filter
        if input and output and p.target_temperature and p.target_temperature>=100 then building(p,{'fluid:'..input},{'hot:'..output,'fluid:'..output}) end
      elseif kind=='offshore-pump' then
        for _,tile in ipairs(keys((autoplace.tile or {}).settings)) do
          local fluid=raw.tile and raw.tile[tile] and raw.tile[tile].fluid
          if fluid and (not p.fluid or p.fluid==fluid) then
            add({'place:'..name},{'fluid:'..fluid},{source='water',layer='tile',prototype=tile,conditions=p.surface_conditions})
          end
        end
      elseif kind=='mining-drill' then
        for _,cat in ipairs(p.resource_categories or {}) do building(p,{},{'mining:'..cat}) end
      elseif not p.fixed_recipe then
        for _,cat in ipairs(p.crafting_categories or {}) do building(p,{},{'craft:'..cat}) end
      end
    end
  end
  add({'wire','generation'},{'power'})
  -- A turret stands for the type that makes up most of its shot, with a magazine or a fluid for it.
  for _,load in ipairs(loads) do
    if load.turret then
      local kind=main_type(load.types)
      graph.defences[kind]=true
      if load.fluids then
        for _,fluid in ipairs(load.fluids) do building(load.turret,{'fluid:'..fluid.type},{'defence:'..kind}) end
      else building(load.turret,{load.item and 'item:'..load.item},{'defence:'..kind}) end
    end
  end
  prune(graph)
  return graph
end
return catalog
