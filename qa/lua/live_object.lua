-- An object of the game with the fields. As in the engine, one that is gone (valid=false)
-- raises on every read but its validity. What a spec itself keeps on it, named in own, stays
-- readable.
return function(kind,fields,own)
  return setmetatable({},{__newindex=fields,__pairs=function() return next,fields end,__index=function(_,key)
    if not fields.valid and key~='valid' and not (own and own[key]) then error(kind..' was invalid: '..tostring(key),2) end
    return fields[key]
  end})
end
