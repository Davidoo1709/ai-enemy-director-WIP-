-- The live settings of the map, which admins change. What a difficulty does is told from the
-- rules it plays by (campaign.wave_budget), so the text cannot fall behind them.
local elements=require('interface.elements')
local budget=require('campaign.wave_budget')
local settings_tab={}

local DIFFICULTIES={{value='easy',animal='small'},{value='medium',animal='medium'},{value='hard',animal='big'},
  {value='nightmare',animal='behemoth'}}
local EXPLORING={'off','scouts','scouts-and-attacks'}
-- The minutes the window offers for the first attack; the Mod settings take any other.
local FIRST_ATTACK={0,30,60,120}
-- The boxes, two in a row. note: a few words on it in its tooltip, where its name does not say enough. caption: a
-- shorter name than that of the mod settings, which has no room in half the width.
local BEHAVIOUR={{setting='fed-dynamic-pauses',field='dynamic_pauses',note={'fed-panel.note-fed-dynamic-pauses'}},
  {setting='fed-night-attacks',field='night_attacks'},
  {setting='fed-outpost-nests',field='outpost_nests',note={'fed-panel.note-fed-outpost-nests'}},
  {setting='fed-factory-growth',field='factory_growth',note={'fed-panel.note-fed-factory-growth'}},
  {setting='fed-experience',field='experience'},{setting='fed-adaptation',field='adaptation'},
  {setting='fed-native-pathing',field='native_pathing'},
  {setting='fed-native-map-pacing',field='native_map_pacing',note={'fed-panel.note-fed-native-map-pacing'},
    caption={'fed-panel.box-fed-native-map-pacing'}}}

local function choice(setting,value) return {fed_setting=setting,fed_value=value} end

function settings_tab.build(content)
  elements.heading(content,'difficulty_title',{'mod-setting-name.fed-difficulty'})
  local row=elements.flow(content,'difficulty','horizontal',8)
  local width=(elements.width-24)/4
  for _,level in ipairs(DIFFICULTIES) do
    local column=elements.flow(row,level.value,'vertical',2)
    column.style.horizontal_align='center'
    column.style.width=width
    local button=column.add{type='sprite-button',name='button',sprite='entity/'..level.animal..'-biter',style='button',
      tags=choice('fed-difficulty',level.value)}
    button.style.size={width,64}
    button.style.padding=4
    column.add{type='label',name='word',caption={'string-mod-setting.fed-difficulty-'..level.value},style='semibold_label'}
  end
  local card=elements.card(content,'effect','vertical')
  elements.text(card,'words','',elements.width-16)

  elements.heading(content,'exploring_title',{'mod-setting-name.fed-exploring'}).style.top_margin=6
  row=elements.flow(content,'exploring','horizontal',6)
  for _,value in ipairs(EXPLORING) do
    local button=row.add{type='button',name=value,caption={'string-mod-setting.fed-exploring-'..value},tags=choice('fed-exploring',value)}
    button.style.width=(elements.width-12)/3
    button.style.padding=0
  end

  elements.heading(content,'first_attack_title',{'mod-setting-name.fed-first-attack'}).style.top_margin=6
  row=elements.flow(content,'first_attack','horizontal',6)
  for _,minute in ipairs(FIRST_ATTACK) do
    local button=row.add{type='button',name='m'..minute,caption=tostring(minute),tags=choice('fed-first-attack',minute)}
    button.style.width=(elements.width-18)/4
    button.style.padding=0
  end

  elements.heading(content,'behaviour_title',{'fed-panel.behaviour'}).style.top_margin=6
  local behaviour=content.add{type='table',name='behaviour',column_count=2}
  behaviour.style.horizontal_spacing=12
  behaviour.style.vertical_spacing=6
  for _,option in ipairs(BEHAVIOUR) do
    elements.checkbox(behaviour,option.setting,option.caption).style.minimal_width=(elements.width-12)/2
  end
end

-- What the rules of the chosen difficulty let the colonies do, in three short sentences.
local function effect(rules)
  local help=rules.help
  local nests=not help and {'fed-panel.effect-help-none'} or help.radius>0 and {'fed-panel.effect-help',help.radius,help.units}
    or {'fed-panel.effect-help-own',help.units}
  return {'fed-panel.effect',{rules.own_cycle and 'fed-panel.effect-attacks-free' or 'fed-panel.effect-attacks-pollution'},nests,
    rules.roam and {'fed-panel.effect-roam',math.floor(rules.roam.after/3600)} or {'fed-panel.effect-roam-none'}}
end

function settings_tab.update(content,view)
  local options=view.options
  for _,level in ipairs(DIFFICULTIES) do
    local button=content.difficulty[level.value].button
    elements.put(button,'toggled',options.difficulty==level.value)
    elements.allow(button,view.admin,{'mod-setting-description.fed-difficulty'})
  end
  elements.put(content.effect.words,'caption',effect(budget.rules(options)))
  for _,value in ipairs(EXPLORING) do
    local button=content.exploring[value]
    elements.put(button,'toggled',options.exploring==value)
    elements.allow(button,view.admin,{'mod-setting-description.fed-exploring'})
  end
  for _,minute in ipairs(FIRST_ATTACK) do
    local button=content.first_attack['m'..minute]
    elements.put(button,'toggled',options.first_attack==minute)
    elements.allow(button,view.admin,{'mod-setting-description.fed-first-attack'})
  end
  for _,option in ipairs(BEHAVIOUR) do
    elements.update_checkbox(content.behaviour,option.setting,options[option.field],view.admin,option.note)
  end
end

return settings_tab
