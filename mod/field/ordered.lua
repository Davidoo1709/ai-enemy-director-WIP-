-- The keys of a table in ascending order, for walks whose order can decide
-- an outcome: the order of pairs is no contract.
local ordered={}

function ordered.keys(t)
  local keys={}
  for key in pairs(t or {}) do keys[#keys+1]=key end
  table.sort(keys)
  return keys
end

-- The units in the order of their numbers. Each number is read from the game once: a sort that asks
-- the units themselves reads it again for every comparison.
function ordered.units(units)
  local by_number,list={},{}
  for _,unit in ipairs(units) do by_number[unit.unit_number]=unit end
  for i,number in ipairs(ordered.keys(by_number)) do list[i]=by_number[number] end
  return list
end

return ordered
