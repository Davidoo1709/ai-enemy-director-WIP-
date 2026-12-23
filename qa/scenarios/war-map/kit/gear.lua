-- What the player builds with at each stage: belt, inserter, quick (the inserter
-- where much passes), long, boiler (the one that feeds it), pole with the tiles it
-- supplies to each side (reach), furnace, machine and chest.
return {
  -- The first hours.
  red={belt='transport-belt',inserter='inserter',quick='inserter',long='long-handed-inserter',boiler='burner-inserter',
    pole='small-electric-pole',reach=2.5,furnace='stone-furnace',machine='assembling-machine-1',chest='wooden-chest'},
  green={belt='transport-belt',inserter='inserter',quick='fast-inserter',long='long-handed-inserter',boiler='inserter',
    pole='medium-electric-pole',reach=3.5,furnace='stone-furnace',machine='assembling-machine-1',chest='iron-chest'},
  chemical={belt='fast-transport-belt',inserter='inserter',quick='fast-inserter',long='long-handed-inserter',boiler='inserter',
    pole='medium-electric-pole',reach=3.5,furnace='steel-furnace',machine='assembling-machine-2',chest='steel-chest'},
  late={belt='fast-transport-belt',inserter='fast-inserter',quick='bulk-inserter',long='long-handed-inserter',boiler='inserter',
    pole='medium-electric-pole',reach=3.5,furnace='electric-furnace',machine='assembling-machine-2',chest='steel-chest'}
}
