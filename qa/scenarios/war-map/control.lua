-- The war map: a factory that lives, enemy bases around it, and a player by
-- script. It measures what the enemy does to the factory, with the mod and
-- without it: nothing here knows the mod, and every arm starts from one save
-- that the base game alone has made (qa/war_runs.py).
--
-- The base is one of bases/ (config.base). The map seed decides the terrain, how
-- the base lies, its weak places and the nests. The factory's smoke, the
-- evolution and the attacks are the engine's own.
local base=require('base')
local plan=require('plan')
local world=require('world')
local player=require('player')
local measure=require('measure')
local check=require('check')
local works=require('works')
local export=require('export')
local config=require('config')

-- The quiet war (config.quiet): a clean factory, whose haze reads about 15 at the nests and
-- is laid anew every 600 ticks, so that no smoke gathers. The nests take so much of it for a
-- unit that the engine sends no group: what attacks is the mod's own.
local HAZE,NO_GROUPS=24,1000

local function haze(s)
  s.clear_pollution()
  world.smoke(s,HAZE,base.smoke.chunks)
end

script.on_init(function()
  local s=game.surfaces.nauvis
  local random=game.create_random_generator(plan.seed(s.map_gen_settings.seed))
  local drawn=plan.draw(base,random)
  local q={origin=world.ORIGIN,places=drawn.places,nests=drawn.nests,quarters=drawn.quarters,flip=drawn.flip,
    chests={},stocks={},line={},roles={},player=player.new()}
  storage.war=q
  world.terrain(s,base.nature,base.chunks)
  world.research(game.forces.player,base.research)
  world.factory(q,s,drawn)
  world.nests(q,s)
  -- The smoke of the hours before: so much in a chunk of the factory, less with
  -- every chunk of distance, none from the last one on.
  world.smoke(s,base.smoke.amount,base.smoke.chunks)
  game.forces.enemy.set_evolution_factor(base.evolution,s)
end)

local function run() return storage.war end

-- The working check: the base alone, after its picture is taken.
local function make_peace(q,s)
  export.write(q,s,config.base,32*(base.chunks or world.CHUNKS))
  for _,e in ipairs(s.find_entities_filtered{force='enemy'}) do e.destroy() end
  s.clear_pollution()
end

script.on_nth_tick(60,function(event)
  local q,s=run(),game.surfaces.nauvis
  if not q.record then
    game.speed=config.speed
    if config.quiet then game.map_settings.pollution.enemy_attack_pollution_consumption_modifier=NO_GROUPS end
    if config.peace then make_peace(q,s) end
    q.record=measure.new(s,q,event.tick,config.ticks)
  end
  if config.peace then
    if works.update(q,s,event.tick,config.ticks) then log('WAR-BASE-CHECKED '..config.base) end
  end
  player.load(s,event.tick)
  measure.watch(q.record,s,event.tick)
  if event.tick%600==0 then
    if config.quiet then haze(s) end
    world.study(game.forces.player,base.research)
    player.trains(q,s)
    player.visit(q,s,event.tick)
    player.walk_line(q,s)
    measure.sample(q.record,s,event.tick)
    if event.tick-q.record.start==config.ticks then measure.finish(q.record,s) end
  end
  if config.check and check.update(q,s,event.tick) then
    log('ENEMY-DIRECTOR-PASS war-map')
    script.finish_test(true)
  end
end)

measure.listen(run,player.attacked)
