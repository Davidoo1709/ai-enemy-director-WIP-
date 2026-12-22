-- What the scripted player of a stage does for his base (player.lua tells the
-- fields). Before there are robots he goes round himself: he fills the guns every
-- thirty seconds and comes a minute and a half after an attack.
return {
  -- The first hours: he has little and is everywhere at once.
  red={magazine='firearm-magazine',rounds=10,refill=3600,reaction=7200,added=1,most=3},
  green={magazine='piercing-rounds-magazine',rounds=20,refill=1800,reaction=5400,added=2,most=8},
  chemical={magazine='piercing-rounds-magazine',rounds=20,refill=600,reaction=3600,added=2,most=10,robots=10,
    stock={['gun-turret']=20,['laser-turret']=10,['flamethrower-turret']=5,['stone-wall']=400,gate=10,['big-electric-pole']=10,
      ['medium-electric-pole']=50,substation=5,['electric-mining-drill']=20,['steel-furnace']=20,['assembling-machine-2']=20,
      radar=5,roboport=2,boiler=10,['steam-engine']=20,['offshore-pump']=2,pipe=50,['pipe-to-ground']=20,inserter=50,
      ['fast-inserter']=50,['steel-chest']=50,['storage-chest']=5,['fast-transport-belt']=200,['fast-underground-belt']=10,
      ['fast-splitter']=5,lab=5,pumpjack=5,['solar-panel']=20,accumulator=20,['repair-pack']=100}}
}
