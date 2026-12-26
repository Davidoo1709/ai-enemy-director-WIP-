-- Death memory (spec 5.2.7): each base keeps, per 32-tile sector
-- (contacts.sector), a decaying count of its units' deaths and of the damage
-- types that killed them, with a half-life of 18,000 ticks. At most 64
-- sectors per base: a new sector drops the one recorded longest ago (ties to
-- the lower sector key). The base learns deaths only from delivered wave
-- notes and from loss records, never from the deaths themselves.
--
-- book.deaths = {[sector]={count=number, by_type={[damage_type]=number}, tick=integer, looked=tick|nil}}
-- holds each sector's values as of its tick; reads decay them to the asked tick.
-- book.lessons = {{[damage_type]=waves}}, the oldest first: what killed the last waves that were beaten, in
-- waves and not in slots. A wave counts by the part of it that fell, so a small one teaches as much as a
-- large one, and only later defeats push a lesson out, never the time: a base that sends a wave every half
-- hour learns as well. It is what the base's animals adapt to (campaign.adaptation).
-- looked is when a scout last looked there (or a probe left for it and was
-- lost): a loss recorded later is open, and calls for a probe (intelligence).
-- counted, in a row of deaths and in the book, is the note of campaign.adaptation on what counts as a defence.
-- book.help_deaths holds rows of the same shape, with no damage types: what those lost who
-- came to help a nest under attack (nest_help), which counts among the deaths as well.
local bases=require('field.bases')
local ordered=require('field.ordered')
-- A decayed rest below least counts as no recent loss.
local deaths={half_life=18000,limit=64,least=0.5}

local HALF,LIMIT=deaths.half_life,deaths.limit
-- The base keeps the lessons of so many beaten waves. A wave of fewer slots than LEAST teaches only a part.
local WAVES,LEAST=8,8

local function factor(row,tick) return 0.5^((tick-row.tick)/HALF) end

-- The rows of the base's list (deaths or help_deaths) to write to.
local function memory(s,base_id,list)
  local base=bases.get(s,base_id)
  if not base then return end
  base.book[list]=base.book[list] or {}
  return base.book[list]
end

local function oldest(rows)
  local key,row
  for _,k in ipairs(ordered.keys(rows)) do
    if not row or rows[k].tick<row.tick then key,row=k,rows[k] end
  end
  return key
end

local function add(rows,sector,damage_type,amount,tick)
  if not rows then return end
  local row=rows[sector]
  if row then
    local f=factor(row,tick)
    row.count=row.count*f
    for _,kind in ipairs(ordered.keys(row.by_type)) do row.by_type[kind]=row.by_type[kind]*f end
    row.tick=tick
  else
    if table_size(rows)>=LIMIT then rows[oldest(rows)]=nil end
    row={count=0,by_type={},tick=tick}
    rows[sector]=row
  end
  row.count=row.count+amount
  if damage_type then row.by_type[damage_type]=(row.by_type[damage_type] or 0)+amount end
end

-- Adds amount deaths in the sector at the tick; damage_type may be nil when
-- the base does not know how they died (a loss record).
function deaths.record(s,base_id,sector,damage_type,amount,tick)
  add(memory(s,base_id,'deaths'),sector,damage_type,amount,tick)
end

local function total(by_type)
  local sum=0
  for _,kind in ipairs(ordered.keys(by_type)) do sum=sum+by_type[kind] end
  return sum
end

-- The base heard what killed so many slots of a wave, by type, of which the given slots still live. What
-- nobody could name counts among its size and teaches nothing.
function deaths.learn(s,base_id,by_type,living)
  local fell=total(by_type)
  local rows=fell>0 and memory(s,base_id,'lessons')
  if not rows then return end
  local size=math.max(LEAST,living+fell)
  -- Parts of a wave join one row until it holds a whole one, so there are never many rows.
  local row=rows[#rows]
  for _,kind in ipairs(ordered.keys(by_type)) do
    if kind~='unknown' then
      if not row or total(row)>=1 then
        row={}
        rows[#rows+1]=row
      end
      row[kind]=(row[kind] or 0)+by_type[kind]/size
    end
  end
  local held=0
  for _,part in ipairs(rows) do held=held+total(part) end
  while held-total(rows[1] or {})>=WAVES do held=held-total(table.remove(rows,1)) end
end

-- How many of the last beaten waves of the base of the book each type of damage killed.
function deaths.lessons(book)
  local result={}
  for _,row in ipairs(book.lessons or {}) do
    for kind,waves in pairs(row) do result[kind]=(result[kind] or 0)+waves end
  end
  return result
end

-- Types of damage that no mod has any more teach nothing.
function deaths.drop_unknown_types(book)
  for _,row in ipairs(book.lessons or {}) do
    for _,kind in ipairs(ordered.keys(row)) do
      if not prototypes.damage[kind] then row[kind]=nil end
    end
  end
end

-- So many of the recorded deaths were of units that came to help a nest there.
function deaths.record_help(s,base_id,sector,amount,tick) add(memory(s,base_id,'help_deaths'),sector,nil,amount,tick) end

local function count(s,base_id,list,sector,tick)
  local base=bases.get(s,base_id)
  local row=base and base.book[list] and base.book[list][sector]
  return row and row.count*factor(row,tick) or 0
end

function deaths.count(s,base_id,sector,tick) return count(s,base_id,'deaths',sector,tick) end
function deaths.count_help(s,base_id,sector,tick) return count(s,base_id,'help_deaths',sector,tick) end

function deaths.by_type(s,base_id,sector,tick)
  local base=bases.get(s,base_id)
  local row=base and base.book.deaths and base.book.deaths[sector]
  local result={}
  if row then
    local f=factor(row,tick)
    for kind,n in pairs(row.by_type) do result[kind]=n*f end
  end
  return result
end

-- The base forgets all its dead, and what killed them.
function deaths.forget(book) book.deaths,book.help_deaths,book.lessons,book.climbed,book.counted=nil,nil,nil,nil,nil end

-- A scout looked at the sector at the tick.
function deaths.look(book,sector,tick)
  local row=book.deaths and book.deaths[sector]
  if row then row.looked=math.max(row.looked or 0,tick) end
end

-- The sector of the latest loss no scout has looked at since, among the given
-- sectors (a set), and the loss's tick; ties go to the lower sector key.
function deaths.open(book,among,tick)
  local best
  for _,sector in ipairs(ordered.keys(book.deaths or {})) do
    local row=book.deaths[sector]
    if among[sector] and (not row.looked or row.looked<row.tick) and row.count*factor(row,tick)>=deaths.least
        and (not best or row.tick>book.deaths[best].tick) then best=sector end
  end
  return best,best and book.deaths[best].tick
end

return deaths
