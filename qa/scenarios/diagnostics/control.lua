local mod_gui = require('mod-gui')
local production_tick = script.get_event_handler(defines.events.on_tick)
local click_event = defines.events.on_gui_click
local tab_event = defines.events.on_gui_selected_tab_changed
local click = assert(script.get_event_handler(click_event))

script.on_event(defines.events.on_tick, function(event)
  if production_tick then production_tick(event) end
  if not script.test_arg then return end

  local player = game.get_player(1)
  if not player then return end
  player.admin = false
  local opener = mod_gui.get_button_flow(player).enemy_director_open
  click{ name = click_event, tick = event.tick, player_index = player.index, element = opener }
  local function tab(name)
    local pane = assert(player.gui.screen.enemy_director_panel, 'toolbar did not open the window').body.pane
    for index, row in ipairs(pane.tabs) do
      if row.content.name == name then pane.selected_tab_index = index end
    end
    script.get_event_handler(tab_event){name = tab_event, tick = event.tick, player_index = player.index, element = pane}
    return pane[name].content
  end
  local mode = script.test_arg == 'unrequested' and 'waiting' or script.test_arg
  local help = tab('help')
  assert(help.model.row.title.caption[1] == 'fed-panel.model-' .. mode, 'the window does not show the scenario map mode')
  assert(help.export.enabled, 'players without admin rights cannot export their own report')
  assert(not tab('overview').facts.visible, 'the figures of the colonies are visible to an ordinary player')
  player.admin = true
  local facts = tab('overview').facts
  assert(facts.visible == (mode ~= 'disabled') and (mode == 'disabled' or facts.strength.amount.caption[1] == 'fed-panel.strength-value'),
    'an admin does not see the figures')
  player.admin = false
  local export = tab('help').export

  if script.test_arg == 'unrequested' then
    click{ name = click_event, tick = event.tick, player_index = player.index + 1, element = export }
  else
    click{ name = click_event, tick = event.tick, player_index = player.index, element = export }
    settings.global['fed-difficulty'] = {value = 'hard'}
    click{ name = click_event, tick = event.tick, player_index = player.index, element = export }
  end

  log('ENEMY-DIRECTOR-PASS diagnostics')
  script.finish_test(true)
end)
