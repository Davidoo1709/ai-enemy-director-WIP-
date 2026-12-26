-- The tables by difficulty in the documents say what the rules do: docs/How-the-director-works.md
-- and docs/publication/Portal-FAQ.md against campaign.wave_budget and
-- campaign.wave_notes, at the default settings.
package.path='mod/?.lua;'..package.path
dofile('qa/lua/front_fixture.lua')()
game.map_settings={unit_group={max_unit_group_size=200}}
local budget=require('campaign.wave_budget')
local notes=require('campaign.wave_notes')
local LEVELS={'easy','medium','hard','nightmare'}

-- The rows of a document's tables, as {[first cell]={cells of the four difficulties}}.
local function rows(path)
  local file=assert(io.open(path,'rb'))
  local list={}
  for line in file:read('*a'):gmatch('[^\r\n]+') do
    local name,rest=line:match('^| (.-) |(.*)$')
    local cells={}
    for cell in (rest or ''):gmatch('%s*(.-)%s*|') do cells[#cells+1]=cell end
    if #cells==4 and name~='' and name~='---' then
      assert(not list[name],path..': two rows '..name)
      list[name]=cells
    end
  end
  file:close()
  return list
end

local function check(table_of,name,want)
  local row=assert(table_of[name],'no row '..name)
  for i,level in ipairs(LEVELS) do
    local rules=budget.rules{difficulty=level,exploring='scouts-and-attacks',economy={}}
    local text=tostring(want(rules,level))
    assert(row[i]==text,name..', '..level..': the document says '..row[i]..', the rules say '..text)
  end
end

local function size(rules,evolution) return budget.target_slots(rules,evolution) end
local function yes(value) return value and 'yes' or 'no' end
local function help(rules,key) return rules.help and rules.help[key] or '-' end

local how=rows('docs/How-the-director-works.md')
check(how,'Wave size at evolution 0, in places',function(r) return size(r,0) end)
check(how,'Wave size at evolution 1, in places',function(r) return size(r,1) end)
check(how,'Nests that send units, at most',function(r) return help(r,'donors') end)
check(how,'Units, at most',function(r) return help(r,'units') end)
check(how,'Fronts at once, defending nests included',function(r) return r.front_limit end)
check(how,'Scouting missions at once',function(r) return r.recon_limit end)
check(how,'Recon credits held at most',function(r) return r.recon_cap end)
check(how,'Smallest scout stock',function(r) return r.scout_minimum end)
check(how,'Rest after a heavy attack of its own units',function(r) return (r.recovery_ticks/60)..' s' end)
check(how,'Credit income per half minute',function(r) return r.income..' to '..3*r.income end)
check(how,'Most that pollution adds',function(r) return r.pollution_income end)
check(how,'Bank, at most',function(r) return r.credit_cap end)
check(how,'Units hatched at most / clutches',function(r) return r.brood_stock..' / '..r.brood_clutches end)
check(how,'Least clutch, share of the target wave',function(r) return ({[.5]='1/2',[.75]='3/4',[1]='all'})[r.clutch_share] end)
check(how,'A ready clutch goes without a native group after',function(r)
  return r.alone_ticks<3600 and (r.alone_ticks/60)..' s' or (r.alone_ticks/3600)..' min'
end)
check(how,'A base buys only for a target it knows',function(r) return yes(r.aimed) end)

local faq=rows('docs/publication/Portal-FAQ.md')
check(faq,'Wave size in places, from evolution 0 to 1',function(r) return size(r,0)..' to '..size(r,1) end)
check(faq,'Animals at evolution 1, Factorio 2.0',function(r) return size(r,1) end)
check(faq,'A hole calls waves within',function(_,level) return notes.call_radius[level]..' tiles' end)
check(faq,'Scouting missions at once',function(r) return r.recon_limit end)
check(faq,'Units that help, at most',function(r) return help(r,'units') end)
check(faq,'Bases that hear of a fresh report',function(r) return r.relay_radius and 'within '..r.relay_radius..' tiles' or "the scout's own" end)
check(faq,'Scouts walk out where no nest smells smoke',function(r)
  return r.roam and 'after '..(r.roam.after/3600)..' min, up to '..r.roam.tiles..' tiles' or 'no'
end)
check(faq,'Attacks where your pollution reaches no nest',function(r) return yes(r.own_cycle) end)
-- Where bases tell each other, a large factory lets them strike together as well (wave_budget).
check(faq,'Bases strike together',function(r) return r.joint_strikes<=1 and r.relay_radius and 'with a large factory' or yes(r.joint_strikes>1) end)
