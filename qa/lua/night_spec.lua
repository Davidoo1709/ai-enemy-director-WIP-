-- When waves wait for the dark (campaign.night, the setting fed-night-attacks): by day, unless the night
-- does not come within a day of the base game or is over at once.
package.path='mod/?.lua;'..package.path
local night=require('campaign.night')
local budget=require('campaign.wave_budget')

local function surface(o)
  local s={dusk=.25,evening=.45,morning=.55,dawn=.75,ticks_per_day=25000,daytime=0,always_day=false,freeze_daytime=false}
  for key,value in pairs(o) do s[key]=value end
  return s
end
for label,row in pairs{
  ['noon']={true,{}},['the middle of dusk, just before']={true,{daytime=.349}},['the middle of dusk']={false,{daytime=.351}},
  ['midnight']={false,{daytime=.5}},['the middle of dawn, just before']={false,{daytime=.649}},['the middle of dawn']={true,{daytime=.651}},
  ['other hours']={true,{dusk=.4,evening=.5,daytime=.44}},['other hours, dark']={false,{dusk=.4,evening=.5,daytime=.46}},
  ['the sun always shines']={false,{always_day=true}},['the sun stands still']={false,{freeze_daytime=true}},
  -- 0.3 of a day are 600 ticks at 2,000.
  ['a night of 600 ticks']={true,{ticks_per_day=2001}},['a shorter one']={false,{ticks_per_day=1999}},
  -- 0.35 of 71,000 ticks are 24,850.
  ['a long day whose night is near']={true,{ticks_per_day=71000}},['a longer one']={false,{ticks_per_day=72000}},
} do
  assert(night.awaited(surface(row[2]))==row[1],label..': waves '..(row[1] and 'do not wait' or 'wait'))
end
print('PASS waves wait for a night that comes')

-- The setting is off at first, and then no rule asks for the sun.
do
  game={surfaces={nauvis=setmetatable({},{__index=function(_,key) error('the sun was asked for '..key) end})}}
  local function by_day(options) return budget.wave_rules(nil,budget.rules(options),600).by_day end
  settings={global={}}
  data={extend=function(_,rows) for _,row in ipairs(rows) do settings.global[row.name]=row.default_value end end}
  dofile('mod/settings.lua')
  assert(settings.global['fed-night-attacks']==false)
  assert(by_day{difficulty='hard',economy={},night_attacks=false}==false and by_day{difficulty='hard',economy={}}==false)
  game.surfaces.nauvis=surface{}
  assert(by_day{difficulty='easy',economy={},night_attacks=true}==true,'the setting does nothing')
  game.surfaces.nauvis=surface{daytime=.5}
  assert(by_day{difficulty='easy',economy={},night_attacks=true}==false)
end
print('PASS the night counts only with its setting')
