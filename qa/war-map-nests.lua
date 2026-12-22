-- A smaller colony for the war map: of the nests that the map has built it leaves
-- config.nests, taken evenly from the four bases and round the ring of each. The worms stay.
-- qa/war_runs.py --nests installs this as a mod of its own beside the map, whose files and
-- worlds stay the same without it.
local config=require('config')
local BASES,RING=4,6

script.on_init(function()
  -- The map builds base after base and each ring in order, so the unit numbers tell both.
  local nests=game.surfaces.nauvis.find_entities_filtered{type='unit-spawner',force='enemy'}
  assert(#nests==BASES*RING,'the war map has '..#nests..' nests')
  table.sort(nests,function(a,b) return a.unit_number<b.unit_number end)
  for base=0,BASES-1 do
    local count,kept=math.floor(config.nests/BASES)+(base<config.nests%BASES and 1 or 0),{}
    -- Every base begins at another place of its ring, else no spitter nest would be left of two.
    for i=0,count-1 do kept[(math.floor(i*RING/count)+base)%RING]=true end
    for place=0,RING-1 do
      if not kept[place] then nests[base*RING+place+1].destroy() end
    end
  end
end)
