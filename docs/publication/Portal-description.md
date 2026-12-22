<!--
Mod portal texts for upload. Two fields, limits checked on 2026-11-30:
- Summary: at most 500 characters. Source: https://wiki.factorio.com/Mod_details_API
  (edit_details request body: "summary: Short description of the mod. Max length 500"; title: 1 to 250 characters).
- Description: Markdown. The same page documents no maximum length for "description"
  ("Long description of the mod in markdown format"), and https://wiki.factorio.com/Mod_portal_API lists no limit either.
Paste the text between SUMMARY and DESCRIPTION into the portal's Summary field and everything after DESCRIPTION into the
Description field. qa/test_publication.py checks the length of the summary.
Upload eight images in this order: attack, breakthrough, round-the-end, versions, scouting-loop, roles, decision-roles,
performance. scout-way-home and comparison stay in the documents. The captions are in gallery/Captions.md.
-->

<!-- SUMMARY -->
The aliens on Nauvis attack together. Scouts follow your pollution and search your walls to their end. Waves gather at home, go round the end of a line, strike one point with mass, and when a wall falls, others come through the same hole. Nests help each other. They remember traps and weak spots. Works on its own: the small local AI model on a Windows host is optional. Joining players need only the mod. Built for clean vanilla Factorio 2.0 and 2.1.

<!-- DESCRIPTION -->
**The aliens on Nauvis attack together.** They scout your factory, gather at home, strike one point with everything they have, and when a wall falls, the others come through the same hole.

- **Works on its own.** Install it from the Mods menu and play, alone or in multiplayer, on Windows or Linux. No AI model is needed.
- **Vanilla enemies.** The attackers are the biters and spitters of the base game. They know only what their own units have seen.
- **Four difficulties**, from Easy to Nightmare, which you can change during play.
- **Works in a running save.** Keep a backup.

> **The mod is still in development.** One small local model, Liquid d1-2B, can be added on a Windows host. In our tests the models made the enemy no more dangerous than well written rules, so it is there only to be tested further. The mod is complete without it.

## A breakthrough

1. **They gather at home.** Your pollution raises attack groups, as in the base game. A small group now waits at its base until it has the size of a real wave.
2. **They strike one point.** A wave goes where its base saw the weakest defense, walks round the end of a line it has seen, takes down the turrets that cover its way and does not turn back.
3. **They recognize the hole.** When a turret or a wall falls in sight of a wave, the colony knows that spot as a way in.
4. **Reinforcements come.** Waves nearby, also those that still wait at home, are called to the hole.
5. **Inside, they destroy what keeps you running.** Buildings without turret cover come first, and among them power and running production.
6. **They remember.** A later attack can use the hole again for ten minutes, or until an alien sees it closed. A hole that only killed them is a trap, and their base avoids it until one of its units sees that the guns there are gone.

## What is new in 0.34

- **The enemy fights with more sense.** A wave breaks the front row of your line before it goes for what stands behind. It weighs your turrets by the damage they do, not by their number. A line that beat a wave stays a bad place to attack, also a few tiles further along.
- **Hard and Nightmare stay hard with few nests.** A small colony can always save for one whole wave, and on Nightmare a clutch that attacks alone has about the size of one.
- **Scouts get past trees, rocks and cliffs.** Before, a single tree beside your wall could end the search. They also report what is gone.
- **The bases keep their knowledge** over updates of Factorio and of other mods, unless turrets, enemy units or walls really changed.
- **Colonies build stronger worms** on Hard and Nightmare, by evolution as in the base game.

[Full changelog](https://github.com/Peckerhacker10203/ai-enemy-director-WIP-/blob/main/mod/changelog.txt)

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
- **Repair a hole at once.** Every wave nearby is on its way to it.

The scouts have limits. A far end can take them up to five trips. In our tests they found the ends of lines up to about 200 tiles from a nest, but none behind a lake. A wave whose base knows nothing of a line attacks it head-on.

## Measured

A script plays the same factory again and again: it repairs, rebuilds and adds gun turrets while the enemy attacks for 17 minutes. Each number is the mean of 32 wars on the same start saves, in the raw resources that the destroyed buildings cost.

| Destroyed per war | Medium | Hard | Nightmare |
| --- | ---: | ---: | ---: |
| Base game, which has no such setting | 3,942 | 3,942 | 3,942 |
| Mod 0.33 | 4,320 | 4,538 | 6,515 |
| Mod 0.34 | 4,650 | 5,029 | 8,189 |

On Nightmare 0.34 destroys about twice as much as the base game and a quarter more than 0.33. On Medium and Hard it also destroys more than 0.33 on average, but that gain is within chance.

It is one kind of factory at one stage of the game, and a script is no human player. The test says nothing about long games or your own defenses. [All figures and how we test](https://github.com/Peckerhacker10203/ai-enemy-director-WIP-/blob/main/docs/publication/Testing.md)

## Settings worth knowing

- **Difficulty** (map setting): Medium by default.
- **Exploring beyond your pollution** (map setting): where no nest smells your smoke, scouts walk out in every direction to find your factory, on Medium after 60 minutes of the map, on Hard after 30 and on Nightmare after 15. On Hard and Nightmare the colony then attacks it. Set it to **Scouts** for scouting without those attacks, or to **Off**.
- **Let enemies walk round rocks and walls** (map setting, on by default): the game's pathfinder pays more to go through a building or a rock, so units walk round the end of a short wall. A closed ring of walls is still attacked. It applies to every enemy unit of every mod and stays in the map if you remove the Director while it is on. Switch it off first, and the saved price comes back.
- **Role units** (startup setting, off by default): tanks, runners, swarm biters, artillery spitters and biters that resist lasers or fire. In our tests they made the attacks no more dangerous. They bring variety. None is immune to a turret, and none outranges a laser turret.

## Start playing

**Without the model, or joining a game:** back up your save and install **AI Enemy Director** from Factorio's Mods menu. The panel then says **Running on its own rules (no model connected)**. That is how it should be.

**With the model, solo or as host on Windows x64:** back up your save, close Factorio, extract the matching host ZIP and run `Start.cmd`. It installs the mod, downloads the model (1.1 GB) with its runtime and starts Factorio through Steam. Wait for **Decision model ready** in the panel.

- **Factorio 2.0.77** · [Game and Windows host 0.34.20](https://github.com/Peckerhacker10203/ai-enemy-director-WIP-/releases/tag/v0.34.20)
- **Factorio 2.1.25 and later 2.1 patches, tested up to 2.1.28** · [Game and Windows host 0.34.21](https://github.com/Peckerhacker10203/ai-enemy-director-WIP-/releases/tag/v0.34.21)

**Updating?** Back up your save. It goes on in 0.34, but it cannot go back to an older version. If you use the host, take the new host ZIP, too.

[How the Director works](https://github.com/Peckerhacker10203/ai-enemy-director-WIP-/blob/main/docs/How-the-director-works.md) · [FAQ: setup, difficulty, data](https://mods.factorio.com/mod/factorio-enemy-director/faq)

## Compatibility

Built for clean vanilla Factorio. There is no support for other mods for now; other enemy-AI mods are incompatible. The Director works on Nauvis with base Factorio or Space Age. Both editions declare 49 enemy-AI mods incompatible, among them **Rampant, fixed**, **Enemy Race Manager** and **Enemy AI Enhancement**, because two controllers would give the same group different orders. With one of them active, Factorio turns the Director off and the other mod keeps running. Mods that only add enemy types, such as **Bob's Enemies** or **Armoured Biters**, are not blocked.

AI Enemy Director is a free, unofficial community mod. Its own code is supplied as is under MIT. Third-party terms and mandatory rights under applicable law remain in effect. [License](https://github.com/Peckerhacker10203/ai-enemy-director-WIP-/blob/main/LICENSE) · [Third-party notices](https://github.com/Peckerhacker10203/ai-enemy-director-WIP-/blob/main/packaging/legal/Third-party-components.txt)
