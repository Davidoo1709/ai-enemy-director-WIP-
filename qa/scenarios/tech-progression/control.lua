-- Whether the force the player plays has an answer to a swarm that resists one type of damage, as the
-- engine's own research and recipes decide it: none with guns alone, one with lasers, and none for a faction of
-- newcomers whatever another one knows.
local technology=require("campaign.brood_technology")

local function research(force,name,value)
  local tech=force.technologies[name]
  if value then
    for _,prerequisite in pairs(tech.prerequisites) do
      if not prerequisite.researched then research(force,prerequisite.name,true) end
    end
  end
  tech.researched=value
end

-- A gain of research reaches the cache within 300 ticks; the
-- scene reads it at once. A loss is read through the cache's own proof.
local function answers(gain,physical,laser,label)
  if gain then technology.invalidate() end
  local bullets,beams=technology.has_answer("physical"),technology.has_answer("laser")
  assert(bullets==physical and beams==laser,label..": "..tostring(bullets).." against bullets, "..tostring(beams).." against lasers")
end

local function prepare()
  local f=game.forces.player
  game.surfaces.nauvis.peaceful_mode=false
  for _,tech in ipairs{"gun-turret","military-2","laser-turret","flamethrower"} do research(f,tech,false) end
  answers(true,false,false,"an unarmed human")

  research(f,"gun-turret",true)
  assert(f.recipes["gun-turret"].enabled,"gun research did not unlock game recipe")
  answers(true,false,true,"with the gun turret")

  research(f,"laser-turret",true)
  answers(true,true,true,"with lasers")

  local player=game.get_player(1)
  local second=game.create_force("qa-newcomers")
  player.force=second
  answers(true,false,false,"an empty faction beside an advanced one")
  research(second,"gun-turret",true)
  answers(true,false,true,"a newcomer faction with the gun turret")

  player.force=f
  research(f,"laser-turret",false)
  answers(false,false,true,"after the laser research was taken back")

  log("ENEMY-DIRECTOR-PASS tech-progression")
  script.finish_test(true)
end

script.on_nth_tick(17,function(e)
  if not script.test_arg or not game.get_player(1) or e.tick<750 then return end
  if storage.qa_tech then return end
  storage.qa_tech=true
  prepare()
end)
