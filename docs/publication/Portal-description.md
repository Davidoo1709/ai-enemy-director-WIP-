<!--
Mod portal texts for upload. Two fields, limits checked on 2026-11-30:
- Summary: at most 500 characters. Source: https://wiki.factorio.com/Mod_details_API
  (edit_details request body: "summary: Short description of the mod. Max length 500"; title: 1 to 250 characters).
- Description: Markdown. The same page documents no maximum length for "description"
  ("Long description of the mod in markdown format"), and https://wiki.factorio.com/Mod_portal_API lists no limit either.
Paste the text between SUMMARY and DESCRIPTION into the portal's Summary field and everything after DESCRIPTION into the
Description field. qa/test_publication.py checks the length of the summary.
Upload the gallery in the order of gallery/Captions.md.
-->

<!-- SUMMARY -->
The aliens on Nauvis attack together. Scouts follow your pollution and search your walls to their end. Waves gather at home, go round the end of a line, strike one point with mass, and when a wall falls, others come through the same hole. Nests help each other. They remember traps and weak spots. Works on its own: the small local AI model on a Windows host is optional. Joining players need only the mod. Built for clean vanilla Factorio 2.0 and 2.1.

<!-- DESCRIPTION -->
**The aliens on Nauvis attack together.** They scout your factory, gather at home, strike one point with everything they have, and when a wall falls, the others come through the same hole.

> **0.30 is a major update, and the mod is still in development.** One of the two local models, the optional planner Mother Brain and part of the old logic are gone, and most of the attack logic is new. The reason is our own tests: the models made the enemy no more dangerous. Today's models are not yet good enough to replace very well written scripts. One decision model, Liquid d1-2B, stays so that it can be tested further with the mod. You do not need it: the mod is complete without it.

## What is new in 0.33

- **Waves go round the end of a line.** When a base has seen where your line of turrets ends, its waves walk round that end, up to twice the direct way, and no longer along the outside under turret fire.
- **Scouts find the end.** A scout follows a line to its end, over several trips if need be, and its base remembers the end.
- **Nests help each other.** A fight that lasts calls the nests around. How far depends on the difficulty.
- **Hard and Nightmare are harder.** Their colonies earn and save more, and they attack even where your pollution reaches no nest. Nightmare waves grow up to 112 units instead of 80, and several bases can strike together. A young colony grows into this.
- **Units walk round rocks and walls.** A new map setting, on by default, raises the price of going through your buildings.

## A breakthrough

1. **They gather at home.** Your pollution raises attack groups, as in the base game. A small group now waits at its base until it has the size of a real wave.
2. **They strike one point.** A wave goes where its base saw the fewest turrets, walks round the end of a line it has seen, takes down the turrets that cover its way and does not turn back.
3. **They recognize the hole.** When a turret or a wall falls in sight of a wave, the colony knows that spot as a way in.
4. **Reinforcements come.** Waves nearby, also those that still wait at home, are called to the hole. They widen it, form up out of reach of the turrets they know and cross at the middle of the gap.
5. **Inside, they destroy what keeps you running.** Buildings without turret cover come first, and among them power and running production.
6. **They remember.** A later attack can use the hole again for ten minutes, or until an alien sees it closed. A hole that only killed them is a trap, and their base avoids it for good.

## What it changes, measured

We played the same start saves three times: with the base game, with the mod alone and with the mod and its model. That makes 50 runs of each, on 25 different factory layouts.

- **The factory's line was broken** in 34 runs with the base game, 30 with the mod alone and 29 with the model.
- **Destroyed inside the walls**, outposts included, in raw resources per run: 1,071, 2,501 and 2,506. Most of it falls in the outposts.
- **Destroyed in all**, walls and turrets included: 3,702, 4,826 and 4,832.
- The model made no difference that stands out from the spread of the runs.

So the mod breaks your main line about as often as the base game. The difference to look at is what happens after the wall is open. The test is one kind of factory at one stage of the game, Medium difficulty, 17 minutes per run, with a script that repairs and adds turrets. It says nothing about other stages, long games or your own defenses. These figures are from 0.30.

For 0.33 we ran test wars of 17 minutes on the same kind of map, with the same 32 seeds against 0.32. On Nightmare the value destroyed was about 30% higher (6,515 instead of 5,026). On Hard and Medium we saw no sure difference. Where no pollution reaches the nests, Nightmare almost never attacked in 0.32 and now attacks about ten times in 30 minutes. These are test wars of a script against the mod, not real play. [All figures and how we test](https://github.com/Peckerhacker10203/ai-enemy-director-WIP-/blob/main/docs/publication/Testing.md)

## Scouts and how to stop them

On Medium and above, a pale and harmless scout can follow your pollution to the factory, up to about 380 tiles. It sees 40 tiles and walks along your turret line, out of reach, until it finds a gap, the end of the line or a building that no turret covers. A gap is a stretch of at least 24 tiles that stays 8 tiles outside every turret's reach: gun turrets more than about 76 tiles apart. What it brings home decides where the next wave goes, and a wave whose base knows the end of a line walks round it.

A scout needs up to five trips to find a far end. In our tests it found the ends of lines up to about 200 tiles from a nest. It does not find an end behind a lake, and a wave whose base knows nothing of the line still attacks it head-on.

- **Keep them blind.** A complete line hides what lies behind it: a scout sees about 14 tiles past gun turrets, 8 past lasers, 2 past flamethrowers and nothing past rocket turrets.
- **Hunt them** with robots, vehicles, spidertrons or your own gun. A dead scout reports nothing.
- **Strengthen your weakest side first**, cover your outposts and put turrets behind the wall too.
- **Repair a hole at once.** Every wave nearby is on its way to it.
- **Close the end of a line, too.** A line of turrets that stops in the open is a way round for every wave whose base has seen the end.

## Nests help each other

When a fight at a nest lasts, the nests around send their spare units, and a wave that gathers near the fight comes too. They also answer a turret that shells a nest from out of sight. Helping costs the colony no credits.

| | Easy | Medium | Hard | Nightmare |
| --- | --- | --- | --- | --- |
| Who helps | nobody | its own base | bases within 96 tiles | bases within 160 tiles |
| Units at most | - | 8 | 16 | 32 |

Help from far away is slow. A nest that falls within seconds is often gone before it comes.

## Where there is no pollution

By default, **Exploring beyond your pollution** is on. Where no nest smells any of your smoke, scouts walk out in every direction to find your factory: on Medium after 60 minutes of the map, on Hard after 30 and on Nightmare after 15. Easy does not do it. On Hard and Nightmare, a colony that learns of your factory this way attacks it, even without pollution. Medium only scouts.

Set it to **Scouts** for scouting without those attacks, or to **Off**. Pollution still raises attack groups as in the base game.

## Walls, rocks and the pathfinder

**Let enemies walk round rocks and walls** is a map setting, on by default. It raises the price that the game's pathfinder pays to go through a building or a rock, so enemy units walk round the end of a short wall instead of chewing through it. A closed ring of walls is still attacked. Medium walks round up to about 64 tiles of wall, Hard up to about 160 and Nightmare up to about 300. Easy keeps the price of the base game. The price applies to every enemy unit of every mod, and it stays in the map if you remove the Director while the setting is on. Switch it off first, and the saved price comes back.

## Role units, if you want them

The attackers are the biters and spitters of the base game. Only the scout is a unit of this mod. Tanks, runners, swarm biters, artillery spitters and biters that resist lasers or fire are ready but **off**, because in our tests they made the attacks no more dangerous. To try them, set **Role units** to **On** in the startup settings. Each has a weakness, none is immune to a turret, and none outranges a laser turret.

## Start playing

**Without the model, or joining a game:** back up your save and install **AI Enemy Director** from Factorio's Mods menu. Windows and Linux both work. The panel says **Waiting for host** when no host program runs. That is fine: the rules of the mod do the work.

**With the model, solo or as host on Windows x64:** back up your save, close Factorio, extract the matching host ZIP and run `Start.cmd`. It installs the mod, downloads the model (1.1 GB) with its runtime and starts Factorio through Steam. Wait for **Decision model ready** in the panel.

- **Factorio 2.0.77** · [Game and Windows host 0.33.20](https://github.com/Peckerhacker10203/ai-enemy-director-WIP-/releases/tag/v0.33.20)
- **Factorio 2.1.25 and later 2.1 patches** · [Game and Windows host 0.33.21](https://github.com/Peckerhacker10203/ai-enemy-director-WIP-/releases/tag/v0.33.21)

**Updating from 0.32?** Back up your save. It goes on in 0.33, but it cannot go back. Waves that were under way plan their way anew.

**Updating from 0.20?** If you use the host, you need the new host ZIP: the old one does not work with this version. Your save goes on, but it cannot go back to 0.20.

[How the Director works](https://github.com/Peckerhacker10203/ai-enemy-director-WIP-/blob/main/docs/How-the-director-works.md) · [FAQ: setup, difficulty, data](https://mods.factorio.com/mod/factorio-enemy-director/faq)

## Compatibility

Built for clean vanilla Factorio. There is no support for other mods for now; other enemy-AI mods are incompatible. The Director works on Nauvis with base Factorio or Space Age. Both editions declare 49 enemy-AI mods incompatible, among them **Rampant, fixed**, **Enemy Race Manager** and **Enemy AI Enhancement**, because two controllers would give the same group different orders. With one of them active, Factorio turns the Director off and the other mod keeps running. Mods that only add enemy types, such as **Bob's Enemies** or **Armoured Biters**, are not blocked.

AI Enemy Director is a free, unofficial community mod. Its own code is supplied as is under MIT. Third-party terms and mandatory rights under applicable law remain in effect. [License](https://github.com/Peckerhacker10203/ai-enemy-director-WIP-/blob/main/LICENSE) · [Third-party notices](https://github.com/Peckerhacker10203/ai-enemy-director-WIP-/blob/main/packaging/legal/Third-party-components.txt)
