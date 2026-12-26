-- The command /enemy-director for admins and the server console, and the same orders for other mods in the remote interface.
-- What they do is told in campaign/admin_orders; here words become arguments, and everybody who may give orders reads what was done.
--
-- * Only an admin or the server itself is heard. Mods are part of the map and need no admin.
-- * Bad input changes nothing and is answered with one line, to whoever wrote it alone. A mod gets false and that line.
-- * Another mod may call before the Director has set itself up on the map: it gets false and one line too.
-- * A command runs in the same tick on every machine and reads nothing but the state they share.
local orders=require('campaign.admin_orders')
local map_rules=require('campaign.map_rules')
local commands_of={}

-- Beyond the edge of any map, and more credits or minutes than anybody means.
local EDGE,MOST_CREDITS,MOST_MINUTES=2000000,1000000,1440

local function number_in(value,least,most)
  value=type(value)=='string' and tonumber(value) or value
  return type(value)=='number' and value>=least and value<=most and value or nil
end
local function whole_in(value,least,most)
  value=number_in(value,least,most)
  return value and value%1==0 and value or nil
end

-- A place on Nauvis: a table {x=, y=} or {x, y}, a map tag as the chat writes it, or two numbers.
local function place(value)
  local x,y,surface
  if type(value)=='table' then x,y=value.x or value[1],value.y or value[2]
  elseif type(value)=='string' then
    x,y,surface=value:match('^%[gps=([^,%]]+),([^,%]]+),?([^%]]*)%]$')
    if not x then x,y=value:match('^([^%s,]+)[%s,]+([^%s,]+)$') end
  end
  x,y=number_in(x,-EDGE,EDGE),number_in(y,-EDGE,EDGE)
  return x and y and (not surface or surface=='' or surface=='nauvis') and {x=x,y=y} or nil
end

-- Where the words name no place it is the one the player stands at or looks at.
local function place_or_own(value,player)
  if value~=nil and value~='' then return place(value) end
  return player and player.surface.name=='nauvis' and {x=player.position.x,y=player.position.y} or nil
end

-- argument: reads what follows the name, nil when that is no good. An order without it takes none.
commands_of.status={run=function(_,tick) return orders.status(tick) end,quiet=true}
commands_of.credits={argument=function(value)
  value=whole_in(value,-MOST_CREDITS,MOST_CREDITS)
  return value~=0 and value or nil
end,run=orders.credits}
commands_of.attack={argument=place_or_own,run=orders.attack}
commands_of.hunt={argument=function(value) return type(value)=='string' and value~='' and value or nil end,run=orders.hunt}
commands_of.scout={argument=place_or_own,run=orders.scout}
commands_of.pause={argument=function(value) return whole_in(value,1,MOST_MINUTES) end,run=orders.pause}
commands_of.resume={run=function(_,tick) return orders.resume(tick) end}
commands_of.calm={run=function(_,tick) return orders.calm(tick) end}

-- One line to who gave the order: a player, or the console and whoever is connected to it.
local function answer(player,text)
  if player then return player.print(text) end
  localised_print(text)
  rcon.print(text)
end

-- Every admin in the game and the log of the server read what was done, and whether an admin, the server or a mod did it. The mod
-- reads no player names.
local function tell_all(who,text)
  local line={'fed-admin.told',who,text}
  for _,player in ipairs(game.connected_players) do
    if player.admin then player.print(line) end
  end
  log(line)
end

-- Runs the order. Whether it was given, and what to say to who gave it.
local function run(name,value,player,who)
  local order=commands_of[name]
  local argument
  if order.argument then argument=order.argument(value,player)
  elseif value~=nil and value~='' then return false,{'fed-admin.usage-'..name} end
  if order.argument and argument==nil then return false,{'fed-admin.usage-'..name} end
  if not (map_rules.get() and storage.fed_director) then return false,{'fed-admin.not-ready'} end
  local done,text=order.run(argument,game.tick)
  if done and not order.quiet then tell_all(who,text) end
  return done or false,text
end

local function command(event)
  local player=event.player_index and game.get_player(event.player_index)
  if event.player_index and not (player and player.admin) then return answer(player,{'fed-admin.denied'}) end
  local name,value=(event.parameter or ''):match('^%s*(%S*)%s*(.-)%s*$')
  if not commands_of[name] then return answer(player,{'fed-admin.help'}) end
  local done,text=run(name,value,player,{player and 'fed-admin.admin' or 'fed-admin.console'})
  -- An admin has read it with the others.
  if not (done and player) or commands_of[name].quiet then answer(player,text) end
end

local admin_commands={}

function admin_commands.register() commands.add_command('enemy-director',{'fed-admin.command'},command) end

-- The orders as functions of the remote interface: (value) returns whether it was given, and the text.
function admin_commands.interface(interface)
  for name,order in pairs(commands_of) do
    if not order.quiet then
      interface[name]=function(value) return run(name,value,nil,{'fed-admin.mod'}) end
    end
  end
  return interface
end

return admin_commands
