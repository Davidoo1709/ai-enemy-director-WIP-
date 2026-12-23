-- The optional model: whether it answers and how to add it, the combat test without models,
-- and the support report.
local elements=require('interface.elements')
local help_tab={}

local LIGHTS={ready='working',loading='yellow',degraded='not_working',['port-conflict']='not_working'}
-- The states in which the steps to the model help.
local STEPS={waiting=true,degraded=true,['port-conflict']=true}
-- In a multiplayer game the model runs beside the server: nobody who joins can add one, and no
-- player can change a port.
local SHARED={waiting='model-shared-text',['port-conflict']='model-port-conflict-shared-text'}

function help_tab.build(content)
  local card=elements.card(content,'model','vertical')
  local row=elements.flow(card,'row','horizontal',8)
  elements.dot(row,'light')
  row.add{type='label',name='title',style='heading_2_label'}
  elements.text(card,'words','',elements.width-16)
  content.add{type='button',name='check',caption={'fed-panel.check'},tags={fed_action='check'}}.style.minimal_width=180

  local steps=elements.flow(content,'steps','vertical',4)
  steps.style.top_margin=6
  elements.heading(steps,'title',{'fed-panel.steps'})
  for i=1,3 do elements.text(steps,'step_'..i,{'fed-panel.step-'..i},elements.width) end
  elements.text(steps,'port','',elements.width,'grey_label')

  local test=elements.flow(content,'test','vertical',0)
  test.style.top_margin=6
  local note=elements.text(elements.checkbox(test,'fed-reference-mode'),'note',{'fed-panel.note-fed-reference-mode'},elements.width-22,'grey_label')
  note.style.left_margin=22

  elements.heading(content,'support_title',{'fed-panel.support'}).style.top_margin=6
  elements.text(content,'support_text',{'fed-panel.support-text'},elements.width)
  content.add{type='button',name='export',caption={'fed-panel.support-save'},tooltip={'fed-panel.support-help'},
    tags={fed_action='export'}}.style.minimal_width=200
end

function help_tab.update(content,view)
  local status,shared,port=view.status,view.shared,view.game_port
  elements.put(content.model.row.light,'sprite',elements.light(LIGHTS[status] or 'inactive'))
  elements.put(content.model.row.title,'caption',{'fed-panel.model-'..status})
  local words=shared and SHARED[status] or 'model-'..status..'-text'
  elements.put(content.model.words,'caption',{'fed-panel.'..words,port})
  elements.put(content.check,'visible',status~='disabled' and status~='reference')
  elements.allow(content.check,view.admin,{'fed-panel.check-help'})
  elements.put(content.steps,'visible',STEPS[status]==true and not shared)
  elements.put(content.steps.port,'caption',{'fed-panel.game-port',port})
  elements.update_checkbox(content.test,'fed-reference-mode',view.options.reference,view.admin,
    view.admin and {'mod-setting-description.fed-reference-mode'} or nil)
end

return help_tab
