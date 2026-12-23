-- Reconnaissance parties carry reports home. Defense and colony jobs are
-- fronts; every attack is a commanded wave.
local kinds={}

local recon={scout=true,trail=true,escort=true,relay=true,search=true,probe=true,roam=true,round=true,line=true}

function kinds.is_recon(kind)
  return recon[kind]==true
end

-- A trail, an escorted trail, a roaming scout and one on a round or along a power line walk cautious legs behind a
-- stocked scout.
local trails={trail=true,escort=true,roam=true,round=true,line=true}
function kinds.follows_trail(kind)
  return trails[kind]==true
end

return kinds
