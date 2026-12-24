-- The trace of a measuring package (qa/measuring_package.py): which base learned what when, why a
-- wave tears at a wall, and where its members stand at the moment the mod calls it inside. The mod
-- calls these functions at the places the package adds; they write rows and decide nothing.
local trace={}

-- A war of 60,000 ticks fills far less. One more row says that the rest is missing.
local LIMIT=20000

local function tile(p) return p and {x=math.floor(p.x+.5),y=math.floor(p.y+.5)} end

local function write(row)
  local rows=storage.fed_trace or {}
  storage.fed_trace=rows
  row.tick=game.tick
  if #rows<LIMIT then rows[#rows+1]=row
  elseif #rows==LIMIT then rows[#rows+1]={what='full',tick=row.tick} end
end

local function base_of(book)
  for id,base in pairs(storage.fed_combat.bases) do
    if base.book==book then return id end
  end
end

-- A card went into the book. New is one the book did not hold, or one whose guns were counted anew
-- as some where there were none, or none where there were some. hops: 0 for what its own units saw,
-- else over how many bases it came. guns is nil where nobody counted.
function trace.card(book,card,before)
  if before and (before.guns==0)==(card.guns==0) then return end
  write{what='card',base=base_of(book),id=card.id,name=card.name,at=tile(card.position),seen=card.seen,guns=card.guns,
    hops=card.hops,again=before~=nil or nil}
end

-- A turret the book did not hold.
function trace.gun(book,sighting,before)
  if before then return end
  write{what='gun',base=base_of(book),id=sighting.id,name=sighting.name,at=tile(sighting.position),seen=sighting.seen}
end

-- A base asked the others and took in so many targets.
function trace.asked(base,cards) write{what='asked',base=base.id,cards=#cards} end

-- A wave leaves its order to go in through what stands in its way. torn: it tore at a wall under
-- this order, else it stood still; the ages are in ticks: how long it stood, since the order, since
-- it was last hit, since its last headway.
function trace.dig(wave,step,goal,way,torn,gained)
  local tick=game.tick
  local function age(since) return since and tick-since or nil end
  local first=way[1]
  write{what='dig',wave=wave.id,base=wave.base,phase=wave.phase,at=tile(wave.group.position),goal=tile(goal),
    order=step.type,plan=wave.plan,known=wave.target and wave.target.seen_turrets,torn=torn or nil,
    stood=age(wave.stands and wave.stands.tick),ordered=age(wave.ordered),hurt=age(wave.hurt),gained=age(gained),
    failed=wave.breakin and wave.breakin.failed,things=#way,first=first.name,first_at=tile(first.position)}
end

-- The mod counts the wave as inside. members: where each of them stands.
function trace.inside(wave)
  local ids,members={},{}
  for id,unit in pairs(wave.members) do
    if unit~=true and unit.valid then ids[#ids+1]=id end
  end
  table.sort(ids)
  for i,id in ipairs(ids) do members[i]=tile(wave.members[id].position) end
  write{what='inside',wave=wave.id,base=wave.base,at=tile(wave.inside.position),members=members}
end

return trace
