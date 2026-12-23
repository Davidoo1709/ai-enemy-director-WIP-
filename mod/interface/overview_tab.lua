-- The overview: what the colonies do now, how strong they are and how the last attacks went.
-- The modules that own the facts say what is so; this one finds the words. What the enemy does is
-- for admins; other players read whether the Director is on.
local elements=require('interface.elements')
local budget=require('campaign.wave_budget')
local brood=require('campaign.brood')
local waves=require('campaign.waves')
local overview={}

local ATTACKS=4
local ANIMALS={easy='small',medium='medium',hard='big',nightmare='behemoth'}
-- The states in which nothing is commanded, and the rest after a heavy attack, say why; in
-- the others the second line tells what grows in the nests.
local EXPLAINED={disabled=true,recruitment=true,peaceful=true,reference=true,resting=true,active=true}
local IDLE={disabled=true,recruitment=true,peaceful=true}
local RESULTS={coming='blue',fight='yellow',broke_in='not_working',beaten='working',home='inactive',ended='inactive'}
local COLUMNS={'age','animal','count','target','light','result'}
local TILES={{name='waves',sprite='entity/medium-biter'},{name='scouts',sprite='entity/small-biter'},
  {name='growing',sprite='entity/biter-spawner'}}

local function situation_card(content)
  local card=elements.card(content,'situation','horizontal')
  local row=elements.flow(card,'row','horizontal',12)
  elements.icon(row,'animal','entity/small-biter',64)
  local texts=elements.flow(row,'texts','vertical',2)
  local width=elements.width-92
  local title=elements.text(texts,'title','',width,'frame_title')
  title.style.top_margin=-3
  elements.text(texts,'detail','',width)
  local mode=elements.flow(texts,'mode','horizontal',6)
  elements.dot(mode,'light')
  elements.text(mode,'words','',width-22,'grey_label')
end

local function tiles(facts)
  local row=elements.flow(facts,'tiles','horizontal',9)
  for _,tile in ipairs(TILES) do
    local card=elements.card(row,tile.name,'horizontal')
    card.style.width=(elements.width-18)/3
    local content=elements.flow(card,'row','horizontal',8)
    elements.icon(content,'icon',tile.sprite,32)
    local texts=elements.flow(content,'texts','vertical',0)
    texts.add{type='label',name='count',caption='0',style='frame_title'}
    texts.add{type='label',name='word',caption='',style='grey_label'}
  end
end

local function attack_rows(facts)
  local card=elements.card(facts,'attacks','vertical')
  elements.text(card,'none',{'fed-panel.attacks-none'},elements.width-16,'grey_label')
  local rows=card.add{type='table',name='rows',column_count=#COLUMNS}
  rows.style.horizontal_spacing=6
  rows.style.vertical_spacing=8
  for i=1,ATTACKS do
    rows.add{type='label',name='age_'..i,style='grey_label'}.style.width=50
    elements.icon(rows,'animal_'..i,'entity/medium-biter',24)
    rows.add{type='label',name='count_'..i,style='bold_label'}.style.width=36
    rows.add{type='label',name='target_'..i}.style.width=128
    elements.dot(rows,'light_'..i)
    rows.add{type='label',name='result_'..i}.style.width=80
  end
end

function overview.build(content)
  situation_card(content)
  local facts=elements.flow(content,'facts','vertical',8)
  facts.style.top_margin=8
  local strength=elements.flow(facts,'strength','horizontal',8)
  elements.heading(strength,'title',{'fed-panel.strength'})
  local gap=strength.add{type='empty-widget',name='gap'}
  gap.style.horizontally_stretchable=true
  strength.add{type='label',name='amount'}
  strength.style.width=elements.width
  strength.tooltip={'fed-panel.strength-help'}
  local bar=facts.add{type='progressbar',name='bar',value=0,tooltip={'fed-panel.strength-help'}}
  bar.style.width=elements.width
  bar.style.bar_width=14
  bar.style.color={1,.62,.11}
  tiles(facts)
  elements.heading(facts,'attacks_title',{'fed-panel.attacks'})
  attack_rows(facts)
end

local function age(ticks)
  local minutes=math.floor(ticks/3600)
  if minutes<1 then return {'fed-panel.age-now'} end
  if minutes<60 then return {'fed-panel.age-minutes',minutes} end
  return {'fed-panel.age-hours',math.floor(minutes/60)}
end

-- The building by the name the player reads in the game. A mod that is gone took its name along.
local function target_name(target)
  local prototype=target.name and prototypes.entity[target.name]
  return prototype and prototype.localised_name or {'fed-panel.target-'..target.kind}
end

local function update_attacks(facts,tick)
  local card=facts.attacks
  local list=waves.attacks(ATTACKS,tick)
  elements.put(card.none,'visible',#list==0)
  elements.put(card.rows,'visible',#list>0)
  for i=1,ATTACKS do
    local attack=list[i]
    for _,column in ipairs(COLUMNS) do elements.put(card.rows[column..'_'..i],'visible',attack~=nil) end
    if attack then
      local target=target_name(attack.target)
      elements.put(card.rows['age_'..i],'caption',age(tick-attack.tick))
      elements.put(card.rows['count_'..i],'caption',attack.animals)
      elements.put(card.rows['target_'..i],'caption',target)
      -- A long name is cut in its column.
      elements.put(card.rows['target_'..i],'tooltip',target)
      elements.put(card.rows['light_'..i],'sprite',elements.light(RESULTS[attack.result]))
      elements.put(card.rows['result_'..i],'caption',{'fed-panel.result-'..attack.result})
    end
  end
end

local function update_tile(facts,name,count)
  local texts=facts.tiles[name].row.texts
  elements.put(texts.count,'caption',count)
  elements.put(texts.word,'caption',{'fed-panel.tile-'..name,count})
end

local function update_facts(facts,account,rules,out,growing,tick)
  local cap=budget.cap(account,rules)
  elements.put(facts.strength.amount,'caption',{'fed-panel.strength-value',account.credits,cap})
  elements.put(facts.bar,'value',cap>0 and math.min(1,account.credits/cap) or 0)
  update_tile(facts,'waves',out)
  update_tile(facts,'scouts',budget.recon_parties(account))
  update_tile(facts,'growing',growing)
  update_attacks(facts,tick)
end

local MODES={waiting='rules',ready='model',loading='loading',degraded='degraded',['port-conflict']='port',reference='reference'}
local MODE_LIGHTS={loading='yellow',degraded='yellow',['port-conflict']='yellow'}

function overview.update(content,view)
  local options,tick=view.options,game.tick
  local state,out,growing=options.enabled and 'active' or 'disabled',0,0
  if view.admin then
    state,out=waves.situation(options,tick)
    growing=brood.status(nil,nil,tick,true).queued
  end
  local row=content.situation.row
  elements.put(row.animal,'sprite','entity/'..ANIMALS[options.difficulty]..'-biter')
  local texts=row.texts
  elements.put(texts.title,'caption',{'fed-panel.state-'..state})
  elements.put(texts.detail,'caption',EXPLAINED[state] and {'fed-panel.detail-'..state}
    or growing>0 and {'fed-panel.growing',growing} or {'fed-panel.growing-none'})
  elements.put(texts.mode.light,'sprite',elements.light(IDLE[state] and 'inactive' or MODE_LIGHTS[view.status] or 'working'))
  local difficulty={'string-mod-setting.fed-difficulty-'..options.difficulty}
  elements.put(texts.mode.words,'caption',options.enabled and {'fed-panel.mode',difficulty,{'fed-panel.mode-'..MODES[view.status]}} or difficulty)
  local shown=view.admin and options.enabled
  elements.put(content.facts,'visible',shown)
  if shown then update_facts(content.facts,storage.fed_director,budget.rules(options),out,growing,tick) end
end

return overview
