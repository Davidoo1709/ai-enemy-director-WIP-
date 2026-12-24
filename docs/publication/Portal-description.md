<!--
Mod portal texts for upload. Two fields, limits checked on 2026-11-30:
- Summary: at most 500 characters. Source: https://wiki.factorio.com/Mod_details_API
  (edit_details request body: "summary: Short description of the mod. Max length 500"; title: 1 to 250 characters).
- Description: Markdown. The same page documents no maximum length for "description"
  ("Long description of the mod in markdown format"), and https://wiki.factorio.com/Mod_portal_API lists no limit either.
Paste the text between SUMMARY and DESCRIPTION into the portal's Summary field and everything after DESCRIPTION into the
Description field. qa/test_publication.py checks the length of the summary.
Upload ten images in this order: attack, breakthrough, bases, comparison, difficulties, round-the-end, scouting-loop, roles,
decision-roles, performance. scout-way-home stays in the documents. The captions are in gallery/Captions.md.
-->

<!-- SUMMARY -->
The aliens on Nauvis attack together. Scouts see your turrets from afar and search your walls to their end. Waves gather at home, strike one point with mass, and when a wall falls, others come through the same hole. They go after you as well. Nests help each other and remember. Works on its own, a small local AI model is optional, and joining players need only the mod. Adapted to industry and weapon mods, but not played with them. For Factorio 2.0 and 2.1.

<!-- DESCRIPTION -->
**The aliens on Nauvis attack together.** They scout your factory, gather at home, strike one point with everything they have, and when a wall falls, the others come through the same hole.

- **Works on its own.** Install it from the Mods menu and play, alone or in multiplayer, on Windows or Linux. No AI model is needed.
- **Vanilla enemies.** The attackers are the biters and spitters of the base game. They know only what their own units have seen.
- **Four difficulties**, from Easy to Nightmare, which you can change during play.
- **Works in a running save.** Keep a backup.

> **The mod is still in development.** One small local model, Liquid d1-2B, can be added on a Windows host. In 16 test wars it was asked at most five times a war, and we could not show that it makes the enemy more dangerous. It is there to be tested further. The mod is complete without it.

## A breakthrough

1. **They gather at home.** Your pollution raises attack groups, as in the base game. A small group now waits at its base until it has the size of a real wave.
2. **They strike one point.** A wave goes where its base saw the weakest defense, walks round the end of a line it has seen and takes down the turrets that cover its way. Where a closed line stops it, it tears a gap into the wall.
3. **They recognize the hole.** When a turret or a wall falls in sight of a wave, the colony knows that spot as a way in.
4. **Reinforcements come.** Waves nearby, also those that still wait at home, are called to the hole.
5. **Inside, they destroy what keeps you running.** Buildings without turret cover come first, and among them power and running production. When nothing is left around them, they search on.
6. **They remember.** A later attack can use the hole again for ten minutes, or until an alien sees it closed. A hole that only killed them is a trap, and their base avoids it until one of its units sees that the guns there are gone.

## What is new in 0.40

- **Scouts see far.** They see turrets from 100 tiles away, and the machines, power plants, labs and roboports of a factory from 80. They keep 8 tiles outside the reach that each turret really has.
- **The enemy can deal with more mods.** It tells production, power, defense and mere helpers apart by what a building is and does. That covers mods for industry, logistics, terrain and weapons, without a list of names. [Which mods](https://mods.factorio.com/mod/factorio-enemy-director/faq)
- **Waves keep to their way.** A few hits do not draw a wave off. When it loses too much, it decides once for all its animals and attacks what holds it.
- **You are a target, too.** From Medium on, a wave that meets you on foot sends some of its animals after you, while the others go on. A turret you set down beside a wave in your factory becomes its next target.
- **They search on inside.** A wave that has razed everything around it looks for more in your factory before it goes home.
- **Dead turrets stop nobody.** A turret without power, ammunition or fuel holds no wave back. When a wave cuts the power of your turrets, waves nearby come to the dark place.
- **They use the moment.** On Hard and Nightmare, bases farther away can strike while you attack a nest. On Nightmare, bases that strike together arrive at about the same time.
- **They settle where they won.** On Hard and Nightmare the enemy may found a nest where it destroyed an outpost: at most three on the map at a time, and only with enemy expansion on.
- **Artillery draws attacks.** One that shells nests stays a target for ten minutes after its last shot, and parties that found new nests keep out of its range.
- **Time to get ready.** On a new map the first attack of the Director itself waits until you can build a turret, or until an hour after its scouts begin to roam. On Easy and Medium it rests longer after an attack that cost you many machines.
- **Three new settings:** the minute of the first attack, attacks at night only, and nests at won outposts.

[Full changelog](https://github.com/Davidoo1709/ai-enemy-director-WIP-/blob/main/mod/changelog.txt)

## What the difficulty changes

| | Easy | Medium | Hard | Nightmare |
| --- | --- | --- | --- | --- |
| Animals in a wave at evolution 1, Factorio 2.1 | about 14 | about 21 | about 28 | about 50 |
| Animals in a wave at evolution 1, Factorio 2.0 | 32 | 48 | 64 | 112 |
| Scouts follow your pollution | no | yes | yes | yes |
| Attacks on a factory without pollution at a nest | no | no | yes | yes |
| Who helps an attacked nest | nobody | its own base | bases within 96 tiles | bases within 160 tiles |
| Bases strike together | no | no | no | yes |
| A wave hunts a player on foot | no | with up to 8 animals | with up to 24 | with up to 24 |
| Attacks while you are away at a nest | no | no | yes | yes |
| Nests at won outposts | no | no | yes | yes |

A wave has a number of places. On Factorio 2.1 a big animal takes two and a behemoth three, on 2.0 every animal takes one. That is why waves of large animals are smaller on 2.1.

## What your defense is up against

On Medium and above, a pale and harmless scout can follow your pollution to the factory, up to about 380 tiles. It walks along your turret line, out of reach, and looks for a gap, the end of the line or a building that no turret covers. What it brings home decides where the next wave goes, so your weakest side counts more than your strongest one.

A closed wall alone only costs a wave time, turrets without power or ammunition stop nobody, and every wave nearby is on its way to an open hole. Outposts, artillery and you yourself are targets as well.

The enemy is not all-knowing. It goes by what its own units have seen or felt, and a dead scout reports nothing. In our tests scouts found the ends of lines up to about 200 tiles from a nest, but none behind a lake. A wave whose base knows nothing of a line attacks it head-on.

## Measured

We built nine test bases, from the first hours to a late fortress, and let the enemy attack each of them for 17 minutes. A script plays the defender: it repairs and rebuilds, and on most bases it adds gun turrets. Each number is the mean of 8 wars on Nightmare from the same start saves: what the destroyed buildings cost in raw resources, without walls.

| Destroyed per war | Base game | Mod 0.40 |
| --- | ---: | ---: |
| Starter | 1,776 | 2,366 |
| Classic | 3,648 | 7,520 |
| Corner | 620 | 6,006 |
| Frontier | 603 | 5,967 |
| Woods | 445 | 1,561 |
| Cliffs | 1,490 | 9,604 |
| Lakes | 1,070 | 5,730 |
| Outposts | 1,802 | 7,034 |
| Fortress | 472 | 6,779 |

Compare each base with itself, because they differ in what there is to lose. 0.40 destroys more than the base game on all nine, and on none of them does chance alone explain the difference.

We built the bases ourselves, a script is no human player, and single wars on the same base differ by thousands. The wars ran on Factorio 2.1.28 only. The test says nothing about long games or your own defenses. [All figures, also for the other difficulties](https://github.com/Davidoo1709/ai-enemy-director-WIP-/blob/main/docs/publication/Testing.md)

## Settings worth knowing

Admins find the map settings below on the tab **Settings** of the mod's window, and in Factorio's Mod settings.

- **Difficulty** (map setting): Medium by default.
- **Exploring beyond your pollution** (map setting): where no nest smells your smoke, scouts walk out in every direction to find your factory, on Medium after 60 minutes of the map, on Hard after 30 and on Nightmare after 15. On Hard and Nightmare the colony then attacks it. Set it to **Scouts** for scouting without those attacks, or to **Off**.
- **Walk round rocks and walls** (map setting, on by default): the game's pathfinder pays more to go through a building or a rock, so units walk round the end of a short wall. A closed ring of walls is still attacked. It applies to every enemy unit of every mod and stays in the map if you remove the Director while it is on. Switch it off first, and the saved price comes back.
- **First own attack not before minute** (map setting, 0 by default): the Director sends no attack of its own before that minute of the map. Attack groups that your pollution raises keep coming.
- **Attack at night only** (map setting, off by default): waves set out in the dark only. An open hole in a wall still draws them out by day, and those that are out fight on.
- **Nests at won outposts** (map setting, on by default): on Hard and Nightmare the enemy may settle where it destroyed an outpost. It needs enemy expansion on the map.
- **Role units** (startup setting, off by default): tanks, runners, swarm biters, artillery spitters and biters that resist lasers or fire. In our tests they made the attacks no more dangerous. They bring variety. None is immune to a turret, and none outranges a laser turret.

## Start playing

**Without the model, or joining a game:** back up your save and install **AI Enemy Director** from Factorio's Mods menu. The tab **Model and help** of its window then says **No model connected**. That is how it should be.

**With the model, solo or as host on Windows x64:** back up your save, close Factorio, extract the matching host ZIP and run `Start.cmd`. It installs the mod, downloads the model (1.1 GB) with its runtime and starts Factorio through Steam. Wait for **The model is ready** on the tab **Model and help**.

- **Factorio 2.0.77** · [Game and Windows host 0.40.20](https://github.com/Davidoo1709/ai-enemy-director-WIP-/releases/tag/v0.40.20)
- **Factorio 2.1.28 and later 2.1 patches** · [Game and Windows host 0.40.21](https://github.com/Davidoo1709/ai-enemy-director-WIP-/releases/tag/v0.40.21)

**Updating?** Back up your save. It goes on in 0.40, but it cannot go back to an older version. If you use the host, take the new host ZIP, too.

[How the Director works](https://github.com/Davidoo1709/ai-enemy-director-WIP-/blob/main/docs/How-the-director-works.md) · [FAQ: setup, difficulty, data](https://mods.factorio.com/mod/factorio-enemy-director/faq)

## Compatibility

Made for the base game and adapted to mods for industry, logistics, terrain and weapons: checked with synthetic tests, not played together with them. Mods with enemies or enemy AI of their own are not supported. The Director works on Nauvis with base Factorio or Space Age.

**As a rule, a mod that leaves the enemies alone should work.**

- **No matter to the Director:** interface mods, calculators, libraries, recipe viewers and the like.
- **Judged by what they are:** another warehouse, solar panel, power plant, machine, belt, ore, wall or turret. A bigger chest is a chest to the enemy, and a new solar panel is power.
- **Not supported:** mods with enemies, nests or an enemy AI of their own.

The Director goes by what a building, a turret or a tile is and does, and not by a list of names. We adapted it by reading the code of these mods and checked it with synthetic tests: their traits, rebuilt in a small test mod of our own. **We have not played the Director together with any of them.**

| Mod | Version we read |
| --- | --- |
| Krastorio 2 | 2.1.5 |
| Bob's industrial mods and Bob's Warfare | the releases for Factorio 2.0 (Warfare 2.1.0, Power 2.1.0) |
| Angel's mods, without Angel's Exploration | the releases for Factorio 2.0 (Refining 2.0.4, Industries 1.1.0) |
| Rampant Arsenal (Fork) | 1.0.4 |
| Laser Fence | 2.0.4 |
| Pyanodon, in part | Alien Life 3.1.9, Industry 3.1.6 and single files of Alternative Energy |

The mod portal shows 20 mods from this table, each with a release for both editions, as **optional** on the Director's dependencies page. None of them is needed. The game then loads the Director after them, so that it sees their buildings and turrets as they end up.

Both editions declare 53 mods incompatible. 51 of them control the enemy, among them **Rampant, fixed**, **Enemy Race Manager** and **Enemy AI Enhancement**: two controllers would give the same group different orders. **Bob's Enemies** and **Factorio+** replace the nests of the base game, and the Director would find none. With one of the 53 active, Factorio turns the Director off and the other mod keeps running.

AI Enemy Director is a free, unofficial community mod. Its own code is supplied as is under MIT. Third-party terms and mandatory rights under applicable law remain in effect. [License](https://github.com/Davidoo1709/ai-enemy-director-WIP-/blob/main/LICENSE) · [Third-party notices](https://github.com/Davidoo1709/ai-enemy-director-WIP-/blob/main/packaging/legal/Third-party-components.txt)
