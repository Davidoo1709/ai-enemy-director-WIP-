-- The pieces the tabs of the Director's window are made of. A tab builds its elements once and
-- names them; after that elements.put changes only what differs, so nothing is made anew under
-- the player's cursor and an update without news writes nothing.
local elements={width=384}

-- The engine gives the numbers of a text back as strings, and an empty tooltip as nil.
local function same(a,b)
  if type(a)~='table' or type(b)~='table' then return tostring(a)==tostring(b) end
  if #a~=#b then return false end
  for i=1,#a do
    if not same(a[i],b[i]) then return false end
  end
  return true
end

function elements.put(element,field,value)
  if not same(element[field] or '',value or '') then element[field]=value end
end

function elements.flow(parent,name,direction,spacing)
  local flow=parent.add{type='flow',name=name,direction=direction}
  flow.style[direction..'_spacing']=spacing
  if direction=='horizontal' then flow.style.vertical_align='center' end
  return flow
end

function elements.heading(parent,name,caption)
  return parent.add{type='label',name=name,caption=caption,style='heading_2_label'}
end

-- A text of several lines, as wide as the space given.
function elements.text(parent,name,caption,width,style)
  local label=parent.add{type='label',name=name,caption=caption,style=style}
  label.style.single_line=false
  label.style.maximal_width=width
  return label
end

-- A dark card over the width of the tab.
function elements.card(parent,name,direction)
  local card=parent.add{type='frame',name=name,direction=direction,style='deep_frame_in_shallow_frame'}
  card.style.padding=8
  card.style.width=elements.width
  return card
end

function elements.icon(parent,name,sprite,size)
  local icon=parent.add{type='sprite',name=name,sprite=sprite,resize_to_sprite=false}
  icon.style.size=size
  icon.style.stretch_image_to_widget_size=true
  return icon
end

-- A colored light: working, not_working, yellow, blue or inactive.
function elements.light(name) return 'utility/status_'..name end

function elements.dot(parent,name)
  return parent.add{type='sprite',name=name,sprite=elements.light('inactive'),style='status_image'}
end

-- Dims what only admins may change and says so.
function elements.allow(element,admin,tooltip)
  elements.put(element,'enabled',admin)
  elements.put(element,'tooltip',admin and tooltip or {'fed-panel.admin-required'})
end

-- The box of a setting, under its name in the mod settings where no other is given.
function elements.checkbox(parent,setting,caption)
  local row=elements.flow(parent,setting,'vertical',0)
  row.add{type='checkbox',name='box',state=false,caption=caption or {'mod-setting-name.'..setting},tags={fed_setting=setting}}
  return row
end

-- The tooltip of a control. Its note, if there is one, is for everybody, also for those who may not change it.
function elements.hint(admin,note)
  local locked={'fed-panel.admin-required'}
  return admin and (note or '') or note and {'',note,'\n',locked} or locked
end

function elements.update_checkbox(parent,setting,state,admin,note)
  local box=parent[setting].box
  elements.put(box,'state',state)
  elements.put(box,'enabled',admin)
  elements.put(box,'tooltip',elements.hint(admin,note))
end

return elements
