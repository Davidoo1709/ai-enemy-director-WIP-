-- The players whom a wave may hunt (campaign/wave_hunt): the character of everyone who is connected, alive and on
-- foot on Nauvis. A body whose player looks at the map stands there to be seen and counts. Who sits in a car,
-- a tank, a spider or a train is none: the units turn on that by themselves. Players go by their index in storage.
local prey={}

-- Whoever plays now, in the order of the index. The scenes, which run without a player, put their own in its place.
function prey.players() return game.connected_players end

-- The index of the player with the name who plays now, or nil. The game looks the name up: the mod reads that of nobody.
function prey.named(name)
  local player=game.get_player(name)
  return player and player.connected and player.index or nil
end

-- The rows {index, character} of those who can be hunted now.
function prey.all()
  local list={}
  for _,player in ipairs(prey.players()) do
    local body=player.character
    if body and body.valid and body.surface.name=='nauvis' and not player.physical_vehicle then
      list[#list+1]={index=player.index,character=body}
    end
  end
  return list
end

-- The body with the unit number while that player still walks in it, else nil: he is dead, gone or drives.
function prey.find(index,id)
  for _,row in ipairs(prey.all()) do
    if row.index==index and row.character.unit_number==id then return row.character end
  end
end

return prey
