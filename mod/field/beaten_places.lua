-- The places that beat a wave called to a hole there: a torn wall counts as a hole, also the outer one of three rows,
-- and without this one line would draw in wave after wave of every base around.
--
-- * book.beaten={{position, tick}}, the newest first, 16 at most. One is filed when a wave that went to a breach (called
--   there, or by its default order) came within 48 tiles of it, never came back and never got inside (wave_notes.file_loss), in the book of its base
--   and of every base whose anchor lies within the call radius of the place: as far as the hole calls.
-- * For 36,000 ticks no breach within 48 tiles of it calls a wave of these bases, nor goes before their own targets
--   (field/breach). What a base chooses by itself stays free, and so does the move of the wave that tore the hole.
-- * It ends for all of them once a wave gets inside there (breach.passed), or the place goes dark (breach.update). While one is inside none is filed: an open
--   hole with animals inside always calls.
local bases=require('field.bases')
local beaten={radius=48,limit=16,ticks=36000}

local RADIUS,LIMIT,TICKS=beaten.radius,beaten.limit,beaten.ticks

local function near(a,b) return (a.x-b.x)^2+(a.y-b.y)^2<=RADIUS^2 end

-- The place belongs to one that beat a called wave, as the book knows it.
function beaten.at(book,p,tick)
  for _,row in ipairs(book and book.beaten or {}) do
    if tick-row.tick<TICKS and near(row.position,p) then return true end
  end
  return false
end

local function note(book,p,tick)
  book.beaten=book.beaten or {}
  table.insert(book.beaten,1,{position={x=p.x,y=p.y},tick=tick})
  book.beaten[LIMIT+1]=nil
end

-- The place beat a wave of the base that was called there.
function beaten.file(s,base,p,radius,tick)
  for _,wave in pairs(storage.fed_waves and storage.fed_waves.records or {}) do
    if wave.inside and near(wave.inside.position,p) then return end
  end
  note(base.book,p,tick)
  for _,other in ipairs(bases.near(s,{anchor=p,surface=base.surface},radius)) do
    if other~=base then note(other.book,p,tick) end
  end
end

-- The place stands open again, for every base.
function beaten.open(s,p)
  for _,base in pairs(s and s.bases or {}) do
    local list=base.book.beaten or {}
    for i=#list,1,-1 do
      if near(list[i].position,p) then table.remove(list,i) end
    end
  end
end

return beaten
