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
The aliens on Nauvis attack together. Scouts follow your pollution and search your walls to their end. Waves gather at home, go round the end of a line, strike one point with mass, and when a wall falls, others come through the same hole. Nests help each other. They remember traps and weak spots. Works on its own: the small local AI model on a Windows host is optional. Joining players need only the mod. Built for clean vanilla Factorio 2.0 and 2.1.

<!-- DESCRIPTION -->
**The aliens on Nauvis attack together.** They scout your factory, gather at home, strike one point with everything they have, and when a wall falls, the others come through the same hole.

- **Works on its own.** Install it from the Mods menu and play, alone or in multiplayer, on Windows or Linux. No AI model is needed.
- **Vanilla enemies.** The attackers are the biters and spitters of the base game. They know only what their own units have seen.
- **Four difficulties**, from Easy to Nightmare, which you can change during play.
- **Works in a running save.** Keep a backup.

> **The mod is still in development.** One small local model, Liquid d1-2B, can be added on a Windows host. In 16 test wars with 0.35 it was asked at most four times a war, and we could not show that it makes the enemy more dangerous. It is there to be tested further. The mod is complete without it.

## A breakthrough

1. **They gather at home.** Your pollution raises attack groups, as in the base game. A small group now waits at its base until it has the size of a real wave.
2. **They strike one point.** A wave goes where its base saw the weakest defense, walks round the end of a line it has seen and takes down the turrets that cover its way. Where a closed line stops it, it tears down one way in.
3. **They recognize the hole.** When a turret or a wall falls in sight of a wave, the colony knows that spot as a way in.
4. **Reinforcements come.** Waves nearby, also those that still wait at home, are called to the hole.
5. **Inside, they destroy what keeps you running.** Buildings without turret cover come first, and among them power and running production.
6. **They remember.** A later attack can use the hole again for ten minutes, or until an alien sees it closed. A hole that only killed them is a trap, and their base avoids it until one of its units sees that the guns there are gone.

## What is new in 0.35

- **Waves tear down their own way in.** A wave that stands before a closed line picks the fastest way through, tears it down and goes in. Before, it could stand under your guns for a long time. A row of solar panels or machines in the line is torn down like a wall.
- **Attacks have an end.** A wave whose second way in fails as well attacks what it can reach around its target. If that brings nothing, it takes another target or goes home. One that finds no way in and only stands under fire leaves after about three seconds.
- **Waves stand under your guns far less.** A front that waits for its support does not run at turrets it only sees, and goes at once when it is hit. Where a turret holds a wave, the wave attacks it before it takes an open way.
- **Bases ask each other.** On Hard and Nightmare, a base that finds guns on every way to its targets asks the nests around for an open one that their units saw.
- **Flamethrower turrets have a back.** The aliens see which way one faces, and waves choose their way and gather by the ground it can hit.
- **Scouts stay out of reach.** The game could walk a scout round a wood and under your turrets. The scout now breaks such a walk off. Messengers between bases and parties that found new nests go round the turrets their base knows, too.
- **Waves get through woods.** From Medium on, the mod had made a tree as dear as a wall for the game's path search, and whole waves stood before a wood. Now they cross it. They prefer glades and the side with fewer trees.
- **A colony no longer sits idle on its savings.** Smoke can lead every scout to the same empty spot. The base then knew no target and, on Hard and Nightmare, bought nothing. Now it remembers such trails and sends the next scout another way.
- **Turrets are enough to go by.** A base that knows your line but no building behind it now uses that for its next wave.
- **A new window** with three tabs. **Overview** says in words what the colonies do and how the last four attacks went. The radar contacts are gone.
- **The 2.1 edition needs Factorio 2.1.28.**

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

A wave has a number of places. On Factorio 2.1 a big animal takes two and a behemoth three, on 2.0 every animal takes one. That is why waves of large animals are smaller on 2.1.

## How to defend yourself

On Medium and above, a pale and harmless scout can follow your pollution to the factory, up to about 380 tiles. It sees 40 tiles and walks along your turret line, out of reach, until it finds a gap, the end of the line or a building that no turret covers. What it brings home decides where the next wave goes.

- **Keep them blind.** A complete line hides what lies behind it: a scout sees about 14 tiles past gun turrets, 8 past lasers, 2 past flamethrowers and nothing past rocket turrets.
- **Close the gaps and the end of a line.** A gap is a stretch of at least 24 tiles that stays 8 tiles outside every turret's reach: gun turrets more than about 76 tiles apart. A line that stops in the open is a way round for every wave whose base has seen the end.
- **Hunt the scouts** with robots, vehicles, spidertrons or your own gun. A dead scout reports nothing.
- **Strengthen your weakest side first**, cover your outposts and put turrets behind the wall too.
- **Cover every part of the wall with turrets.** A closed wall alone only costs a wave time: it tears down a way through where that is fastest.
- **Repair a hole at once.** Every wave nearby is on its way to it.

The scouts have limits. A far end can take them up to five trips. In our tests they found the ends of lines up to about 200 tiles from a nest, but none behind a lake. A wave whose base knows nothing of a line attacks it head-on.

## Measured

We built nine test bases, from the first hours to a late fortress, and let the enemy attack each of them for 17 minutes. A script plays the defender: it repairs and rebuilds, and on most bases it adds gun turrets. Each number is the mean of 8 wars on Nightmare from the same start saves: what the destroyed buildings cost in raw resources, without walls.

| Destroyed per war | Base game | Mod 0.35 |
| --- | ---: | ---: |
| Starter | 1,776 | 2,341 |
| Classic | 3,648 | 8,227 |
| Corner | 620 | 5,800 |
| Frontier | 603 | 5,062 |
| Woods | 445 | 3,301 |
| Cliffs | 1,490 | 5,596 |
| Lakes | 1,070 | 7,858 |
| Outposts | 1,802 | 8,148 |
| Fortress | 472 | 5,159 |

Compare each base with itself, because they differ in what there is to lose. 0.35 destroys more than the base game on all nine, and on none of them is chance enough to explain it.

We built the bases ourselves, a script is no human player, and single wars on the same base differ by thousands. The wars ran on Factorio 2.1.28 only. The test says nothing about long games or your own defenses. [All figures, also for the other difficulties](https://github.com/Davidoo1709/ai-enemy-director-WIP-/blob/main/docs/publication/Testing.md)

## Settings worth knowing

Admins find the map settings below on the tab **Settings** of the mod's window, and in Factorio's Mod settings.

- **Difficulty** (map setting): Medium by default.
- **Exploring beyond your pollution** (map setting): where no nest smells your smoke, scouts walk out in every direction to find your factory, on Medium after 60 minutes of the map, on Hard after 30 and on Nightmare after 15. On Hard and Nightmare the colony then attacks it. Set it to **Scouts** for scouting without those attacks, or to **Off**.
- **Walk round rocks and walls** (map setting, on by default): the game's pathfinder pays more to go through a building or a rock, so units walk round the end of a short wall. A closed ring of walls is still attacked. It applies to every enemy unit of every mod and stays in the map if you remove the Director while it is on. Switch it off first, and the saved price comes back.
- **Role units** (startup setting, off by default): tanks, runners, swarm biters, artillery spitters and biters that resist lasers or fire. In our tests they made the attacks no more dangerous. They bring variety. None is immune to a turret, and none outranges a laser turret.

## Start playing

**Without the model, or joining a game:** back up your save and install **AI Enemy Director** from Factorio's Mods menu. The tab **Model and help** of its window then says **No model connected**. That is how it should be.

**With the model, solo or as host on Windows x64:** back up your save, close Factorio, extract the matching host ZIP and run `Start.cmd`. It installs the mod, downloads the model (1.1 GB) with its runtime and starts Factorio through Steam. Wait for **The model is ready** on the tab **Model and help**.

- **Factorio 2.0.77** · [Game and Windows host 0.35.20](https://github.com/Davidoo1709/ai-enemy-director-WIP-/releases/tag/v0.35.20)
- **Factorio 2.1.28 and later 2.1 patches** · [Game and Windows host 0.35.21](https://github.com/Davidoo1709/ai-enemy-director-WIP-/releases/tag/v0.35.21)

**Updating?** Back up your save. It goes on in 0.35, but it cannot go back to an older version. If you use the host, take the new host ZIP, too.

[How the Director works](https://github.com/Davidoo1709/ai-enemy-director-WIP-/blob/main/docs/How-the-director-works.md) · [FAQ: setup, difficulty, data](https://mods.factorio.com/mod/factorio-enemy-director/faq)

## Compatibility

Built for clean vanilla Factorio. There is no support for other mods for now; other enemy-AI mods are incompatible. The Director works on Nauvis with base Factorio or Space Age. Both editions declare 51 enemy-AI mods incompatible, among them **Rampant, fixed**, **Enemy Race Manager** and **Enemy AI Enhancement**, because two controllers would give the same group different orders. With one of them active, Factorio turns the Director off and the other mod keeps running. Mods that only add enemy types, such as **Bob's Enemies** or **Armoured Biters**, are not blocked.

AI Enemy Director is a free, unofficial community mod. Its own code is supplied as is under MIT. Third-party terms and mandatory rights under applicable law remain in effect. [License](https://github.com/Davidoo1709/ai-enemy-director-WIP-/blob/main/LICENSE) · [Third-party notices](https://github.com/Davidoo1709/ai-enemy-director-WIP-/blob/main/packaging/legal/Third-party-components.txt)
