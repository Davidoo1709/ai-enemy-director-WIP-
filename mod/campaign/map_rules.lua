local world = {}
local wave_settings=require('campaign.wave_settings')
local resistance_settings=require('campaign.resistance_settings')
local economy_settings={}
for _,setting in ipairs(wave_settings) do economy_settings[setting.name]=true end
world.economy_setting=economy_settings
-- The map's rules with the live settings as the last reader saw them. They come from the
-- synchronized settings alone, so a joining peer reads the same; every change drops them.
local rules

local function value_of(setting)
  local value=settings.global[setting.name]
  return value and value.value or setting.default
end

local function read_economy()
  local economy={}
  for _,setting in ipairs(wave_settings) do economy[setting.key]=value_of(setting) end
  return economy
end

-- The highest resistance in percent: resistances[difficulty][1 to 3], by the damage types of the defense.
local function read_resistances()
  local resistances={}
  for _,setting in ipairs(resistance_settings.list) do
    resistances[setting.difficulty]=resistances[setting.difficulty] or {}
    resistances[setting.difficulty][setting.types]=value_of(setting)
  end
  return resistances
end
local host_settings={['fed-host-port']=true,['fed-game-port']=true}

function world.init()
  rules=nil
  if not storage.enemy_director then
    storage.enemy_director = {
      enabled = settings.global['fed-map-enabled'].value,
      recruitment = settings.global['fed-map-recruitment'].value,
      surface_scope = settings.global['fed-map-surface'].value,
      initialized_tick = game.tick
    }
  end
  if not storage.fed_host_options then
    storage.fed_host_options={}
    for name in pairs(host_settings) do storage.fed_host_options[name]=settings.global[name].value end
  end
  -- The profiles of 0.20, where Mother Brain planned for the colonies.
  storage.enemy_director.admin_profiles=nil
  storage.fed_host_options['fed-brain-profile'],storage.fed_host_options['fed-brain-images']=nil,nil
  return world.get()
end

function world.accept_change(name,player_index)
  if not host_settings[name] then
    rules=nil
    return true
  end
  local current=settings.global[name].value
  local previous=storage.fed_host_options[name]
  if current==previous then return false end
  if player_index and game.is_multiplayer() then
    settings.global[name]={value=previous}
    game.get_player(player_index).print{'enemy-director.port-kept',previous}
    return false
  end
  storage.fed_host_options[name]=current
  return true
end

-- The panel's change. The next reader sees it, also before the event of the change came.
function world.change(name,value)
  settings.global[name]={value=value}
  rules=nil
end

local function live(name)
  return settings.global[name].value
end

-- Every hit and every tick reads the rules, so all readers share one table and only read it.
function world.get()
  local map = storage.enemy_director
  if not map then return nil end
  if rules then return rules end

  rules = {
    enabled = map.enabled,
    recruitment = map.recruitment,
    surface_scope = map.surface_scope,
    initialized_tick = map.initialized_tick,
    difficulty = live('fed-difficulty'),
    native_map_pacing = live('fed-native-map-pacing'),
    native_pathing = live('fed-native-pathing'),
    exploring = live('fed-exploring'),
    first_attack = live('fed-first-attack'),
    night_attacks = live('fed-night-attacks'),
    outpost_nests = live('fed-outpost-nests'),
    factory_growth = live('fed-factory-growth'),
    economy = read_economy(),
    dynamic_pauses = live('fed-dynamic-pauses'),
    experience = live('fed-experience'),
    adaptation = live('fed-adaptation'),
    resistances = read_resistances(),
    reference = live('fed-reference-mode')
  }
  return rules
end

return world
