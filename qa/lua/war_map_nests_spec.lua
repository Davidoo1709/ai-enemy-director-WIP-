-- The nests that qa/war_runs.py --nests leaves of the war map (qa/war-map-nests.lua): as many
-- as asked for, taken evenly from the four bases, always the same ones.
local RING={'biter','biter','spitter','biter','biter','spitter'}

local function kept(count)
  local nests,init={},nil
  -- The engine finds them in no order that tells the bases.
  for i=24,1,-1 do
    nests[#nests+1]={unit_number=100+i,destroy=function() nests[i]=false end}
  end
  package.loaded.config={nests=count}
  script={on_init=function(f) init=f end}
  game={surfaces={nauvis={find_entities_filtered=function(q)
    assert(q.type=='unit-spawner' and q.force=='enemy')
    local found={}
    for i,nest in ipairs(nests) do found[i]=nest end
    return found
  end}}}
  dofile('qa/war-map-nests.lua')
  init()
  local bases,spitters,left={0,0,0,0},0,0
  for i=1,24 do
    if nests[i] then
      local base=math.floor((i-1)/6)+1
      bases[base],left=bases[base]+1,left+1
      if RING[(i-1)%6+1]=='spitter' then spitters=spitters+1 end
    end
  end
  return table.concat(bases,' '),left,spitters
end

for count=1,23 do
  local bases,left=kept(count)
  assert(left==count,count..' nests asked for, left '..left)
  assert(bases==kept(count),'other nests the second time')
end
for count,want in pairs{[4]='1 1 1 1',[8]='2 2 2 2',[10]='3 3 2 2',[12]='3 3 3 3'} do
  assert(kept(count)==want,count..' nests: '..kept(count))
end
for _,count in ipairs{4,8,12,16} do
  local _,_,spitters=kept(count)
  assert(spitters>=count/4 and spitters<=count/2,count..' nests with '..spitters..' of spitters')
end
print('PASS a smaller colony of the war map keeps nests of every base')
