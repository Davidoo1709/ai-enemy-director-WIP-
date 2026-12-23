## Do I need the AI model?

No. The mod is complete without it: its own rules gather the waves, choose the targets, find the holes and send the scouts. The tab **Model and help** then says **No model connected**, and nothing is missing.

A host program for Windows adds one small model, Liquid d1-2B. It may answer two questions: where a wave strikes, and what a group that defends a nest does. In 16 test wars with 0.35 it was asked at most four times a war, and we could not show that it makes the enemy more dangerous. It stays in the mod so that it can be tested further.

## What is new in 0.35?

- **A way in.** A wave that stands before a closed line tears down one way through it, where that is fastest, and goes on to its target. Any building in the line counts, not only walls. Before, a wave could stand under your guns for a long time.
- **An end.** When two ways in have failed, the wave attacks what it can reach around its target. If that brings nothing, it takes another target or goes home. One that finds no way in and only stands under fire leaves after about three seconds.
- **Under fire.** A front that waits for its support stays out of fire and goes at once when it is hit. Where a turret holds a wave, the wave attacks it before it takes an open way.
- **Asking the neighbours.** On Hard and Nightmare, a base that finds guns on every way to its targets asks the nests around for an open one that their units saw.
- **Flamethrower turrets.** The aliens see which way one faces, and waves choose their way and gather by the ground it can hit.
- **Woods.** Waves cross them now. From Medium on, the mod had made a tree as dear as a wall for the game's path search, and whole waves stood before a wood. They prefer glades and the side with fewer trees.
- **Trails that lead nowhere.** Smoke can lead every scout to the same empty spot. The base then knew no target and, on Hard and Nightmare, saved credits for nothing. It now remembers such trails and sends the next scout another way.
- **Scouts** break off a walk on which the game leads them round a wood toward a turret they know. One that falls behind its group no longer loses its report. Messengers between bases and parties that found new nests go round known turrets as well.
- **Turrets without a building.** A base that knows your line but nothing behind it now uses that for its next wave: the wave goes for the turret where the least fire falls on it.
- **The window** is new. See the next question.
- **Large maps.** Of several waves ready to leave alone, one sets out at a time, a second apart, so that the game does not plan them all in one update.
- **Two more incompatible mods**: Hive Commander Evolved and Advanced Biters. Both steer attack groups of their own.
- **Factorio 2.1.28** is the oldest 2.1 version that the 2.1 edition runs on.

[Full changelog](https://github.com/Davidoo1709/ai-enemy-director-WIP-/blob/main/mod/changelog.txt)

## What does the window show?

The button with the mod's symbol opens it. It has three tabs.

- **Overview**: what the colonies do now, how much they have saved for the next attack, how many waves and scouts are out, how many animals grow in the nests, and the last four attacks with their target and how they went. Only admins see this. Other players see whether the Director is on, the difficulty and the state of the model.
- **Settings**: the difficulty, exploring, and four options with a line on what each does. Only admins can change them.
- **Model and help**: the state of the model, the steps to add it, the combat test and the support report.

Up to 0.34 the window also listed radar contacts that players could claim, with marks on the map. They are gone. The Swarm sensor stays.

## What does an attack look like?

A small group waits at its base until it is a real wave. The wave goes where its base saw the weakest defense, stops out of its reach and takes down the turrets that cover its way, the front row first. If its base has seen the end of a line of turrets on the way, the wave walks round that end, up to twice the direct way, instead of along the outside of the line under fire.

Where a closed line stops the wave, it looks for the fastest way in and tears down what stands there, one building after another. If that brings no headway, it tries once more at another place. If the second way fails too, it attacks what it can reach around its target. If that brings nothing, it takes another target or goes home.

When a wall or turret falls in sight of a wave, waves nearby are called to the hole. They widen it or go through, and inside they go for buildings without turret cover, power and running production first. The hole stays a target for ten minutes, or until an alien sees it closed. A hole that only killed them is a trap, and their base avoids it until one of its units sees that the guns there are gone. [The steps in detail](https://github.com/Davidoo1709/ai-enemy-director-WIP-/blob/main/docs/How-the-director-works.md#a-wave-step-by-step)

## How do I hold the waves off?

- Strengthen your weakest side first. That is where the waves go.
- Close the end of a line. A line of turrets that stops in the open is a way round for every wave whose base has seen the end, and units walk round a short bare wall by themselves.
- Cover every part of the wall with turrets. A closed wall alone only costs a wave time.
- Repair a hole at once. Until then, every wave nearby is on its way to it.
- Put turrets behind the wall too. Waves that get in go for uncovered buildings first.
- Cover your outposts. One that stands apart without turrets is an early target.
- A few chests or poles as a decoy hold them off for one wave. After that, sites of up to three buildings come last for ten minutes.
- Guard the sides and the back of your flamethrower turrets. They fire only to the side they face, and the aliens see which side that is.
- Catch the scouts. The colony attacks what its units have seen.

## How do I stop the scouts?

The pale **scout biter** is fast, does no damage and sees 40 tiles. On Medium and above it can follow your pollution for up to about 380 tiles. Where your pollution reaches no nest, it walks out in one direction after another instead, as far as the difficulty table says. It stays at least 8 tiles outside the reach of every turret it has seen, or 16 when its base has lost scouts in every direction lately and it has not met a line yet. Behind a complete line it sees:

- about 14 tiles behind gun turrets,
- about 8 tiles behind laser turrets,
- about 2 tiles behind flamethrower turrets,
- nothing behind rocket turrets.

A scout that meets a line follows it to its end, past trees, rocks and cliffs and over several trips if the end is far, and its base remembers the end. In our tests it found the ends of lines up to about 200 tiles from a nest, in up to five trips. Two limits: a line that a lake cuts, and a line more than about 200 tiles from every nest, are not found. A wave whose base knows nothing of a line still attacks it head-on.

Close the gaps: a scout needs a stretch of at least 24 tiles that stays 8 tiles outside every turret's reach, so gun turrets more than about 76 tiles apart, or laser turrets more than about 88. Robots, vehicles, spidertrons and you can catch a scout, and a dead scout reports nothing. Its base avoids that direction for five minutes. On Hard and Nightmare a messenger carries each fresh report to the bases around, and you can catch it, too. That does not cut a base off: when it finds guns on every way to its targets, it asks the nests around directly for an open one, as far as its messengers go. After two losses, the next scout can come with up to four escorts. [Scouts in detail](https://github.com/Davidoo1709/ai-enemy-director-WIP-/blob/main/docs/How-the-director-works.md#scouts)

## When do the first scouts come?

On Medium and above, the colony sends scouts along your pollution once it reaches one of its nests. While it reaches none, the colony sends one out anyway, from minute 15 of the map on Nightmare, 30 on Hard and 60 on Medium. On Easy no scout follows your pollution or walks out like this.

So nests farther away give you more time, but only up to a point. In our own test on Nightmare, on open grass with growing pollution, the first scout reached the factory after about 7 minutes with nests 100 tiles away. With nests 250 or 500 tiles away it took 21 to 22 minutes: no pollution had reached them by minute 15, and the scouts walked out without it. We played one map for each distance, so take the times as a rough guide. In woods, pollution spreads less far and reaches the nests later.

If you want no scouts without pollution, set **Exploring beyond your pollution** to **Off**.

## What do the difficulty settings change?

You can change the difficulty during play.

| | Easy | Medium | Hard | Nightmare |
| --- | --- | --- | --- | --- |
| Wave size in places, from evolution 0 to 1 | 8 to 32 | 12 to 48 | 16 to 64 | 20 to 112 |
| Animals at evolution 1, Factorio 2.1 | about 14 | about 21 | about 28 | about 50 |
| Animals at evolution 1, Factorio 2.0 | 32 | 48 | 64 | 112 |
| Longest wait at home | 1.5 min | 3 min | 3 min | 2 min |
| A hole calls waves within | 96 tiles | 128 tiles | 160 tiles | 192 tiles |
| Scouting missions at once | 1 | 2 | 2 | 3 |
| Scouts on the pollution trail | no | yes | yes | yes |
| Nests that help an attacked nest | none | its own base | bases within 96 tiles | bases within 160 tiles |
| Units that help, at most | - | 8 | 16 | 32 |
| Bases that hear of a fresh report | the scout's own | the scout's own | within 144 tiles | within 320 tiles |
| A base under fire on every way asks for an open target | no | no | within 144 tiles | within 320 tiles |
| Scouts walk out where no nest smells smoke | no | after 60 min, up to 192 tiles | after 30 min, up to 288 tiles | after 15 min, up to 384 tiles |
| Attacks where your pollution reaches no nest | no | no | yes | yes |
| Bases strike together | no | no | no | yes |
| Walks round up to this much wall | vanilla | about 64 tiles | about 160 tiles | about 300 tiles |

**Places.** The size of a wave counts places. On Factorio 2.1 a small or medium animal takes one, a big one two and a behemoth three, as in the game's own groups. On Factorio 2.0 every animal takes one, so the same difficulty sends about twice as many large animals there.

**Hard and Nightmare in short.** On Hard a colony attacks a factory that its scouts found, whether your pollution reaches a nest or not. Two fronts can run at once, bases tell each other what they found and ask each other for open targets, and nests of other bases come to help. Nightmare does all this faster, farther and with larger waves. It earns the most, saves for whole waves, and several bases can strike at about the same time, each from its own side.

**Shared nest defence.** When a fight at a nest lasts, the nests around send their spare units, and a wave that gathers near the fight comes too. The nests also answer a turret that shells them from out of sight. No nest sends its units past turrets that the bases know on the way there; only those at the fight itself do not hold them back. All this costs the colony no credits. The units come from nests of the same base on Medium and from farther bases on Hard and Nightmare. It is slow over long ways, and a nest that falls within seconds is often gone before help comes.

**Economy.** On Hard and Nightmare the colony earns and saves more: income, pollution income and bank are 1.5 times the map's values on Hard, and on Nightmare 4, 3 and 2 times, from the start. While a nest lives, the bank has room for the price of one wave, so a small colony stays dangerous. Both difficulties buy a clutch of units only for a target their base knows. A base that knows one attacks without a native group, so it no longer waits for your pollution to raise one. After a joint strike on Nightmare the colony rests for a minute. Below evolution 0.2 the waves of Nightmare are smaller, and on both a colony waits longer before it attacks without a native group, so the first hour is not flooded. On Hard and Nightmare, colonies also found new nests and set a worm beside a nest that is hit again and again from one side. The worm follows evolution, as in the base game.

Five more settings change the native enemies and the map. The first three start at the values of the base game, the last two are on by default.

- **Also speed up the game's own attacks** (map setting, admins) changes what an attack costs in pollution and how long the enemy waits between expansions: Easy 125% of the save's own values, Medium 100%, Hard 80%, Nightmare 60%. Turn it off and save before you remove the mod.
- **Native biter and spitter hatching interval (startup)**: the same percentages for how often nests hatch.
- **Role units (startup)**: see "What are the role units, and how do I turn them on?".
- **Walk round rocks and walls** (map setting, admins, on by default): the pathfinder pays more for going through a rock or a building, so units walk round short walls and rocks. A closed ring is still attacked. While a party of the Director looks for its way through woods, or has found no way for 10 seconds, the old price is back for up to 20 seconds at a time. The setting applies to every enemy unit, also those of other mods. Switch it off before you remove the mod.
- **Exploring beyond your pollution** (map setting, admins): **Scouts and attacks** (default), **Scouts** or **Off**. It is a ceiling above the difficulty. With **Scouts**, a colony needs a group that your pollution raised before it begins to attack. With **Off**, scouts stay with the pollution as before.

## How do I update, and what happens to my save?

Back up the save first. It goes on in 0.35, but it cannot go back to an older version. Update the game mod in the Mods menu, and the Windows host with the new ZIP if you use it: mod and host must have the same version.

**From 0.30 to 0.34.** Scouts, credits and everything the bases know stay: buildings, turrets, gaps, ends of lines and traps. Waves under way go on.

**Later updates.** An update of Factorio, of this mod or of another mod does not wipe what the bases know. Only when turrets, the enemy's units, walls or the startup settings of this mod have changed do they forget the turrets, gaps and line ends, because these were measured with the old weapons. The buildings they have seen stay known.

**From 0.20.** Attacks that were under way end, and their units join the next wave. The old special units become units that fit them. The bases forget the turrets they knew, once.

- If the game still runs 0.20 afterwards, the old `Start.cmd` had fixed that version: pick the newest one under **Active version** in the Mods menu.
- The old Windows host does not work any more. Close Factorio, extract the new ZIP into a fresh folder and run `Start.cmd`. It keeps the Liquid file you already have. If you chose custom folders, run `Install-and-Play.ps1` with the same `-HostDirectory` and `-ModDirectory`. The old installation with the second model, Laya, stays on your disk as the way back, and setup removes it after a later update. Files of Mother Brain are neither read nor deleted. The [host guide](https://github.com/Davidoo1709/ai-enemy-director-WIP-/blob/main/packaging/Windows-Host-Guide.txt) says how to delete them.

When you change the Factorio series, open a copy of the save.

## Can I remove the mod from a save?

Yes. Back up the save. If **Also speed up the game's own attacks** is on, turn it off and save. Do the same with **Walk round rocks and walls**: it is on by default, and the higher price of going through a building stays in the map when the mod is removed while the setting is on. Switching it off first gives the saved price back. Then remove the mod. Its scouts disappear with it, the attack groups on the way finish their orders, and the base game forms new ones as always.

One known limit: a small group of spitters can stay where its last order ended. It attacks what comes near, but it does not go home.

## Which download do I need?

**Joining a game, or playing without the model?** Install **AI Enemy Director** from Factorio's Mods menu, on Windows or Linux. In a multiplayer game, match the host's Factorio patch, mod versions, startup settings and DLC.

**Playing solo or hosting with the model?** Use the Windows x64 host package for your Factorio series. It includes the matching game mod.

- **Factorio 2.0.77** · [Game mod 0.35.20](https://github.com/Davidoo1709/ai-enemy-director-WIP-/releases/download/v0.35.20/factorio-enemy-director_0.35.20.zip) · [Windows host 0.35.20](https://github.com/Davidoo1709/ai-enemy-director-WIP-/releases/download/v0.35.20/factorio-enemy-director-host_0.35.20.zip)
- **Factorio 2.1.28 and later 2.1 patches** · [Game mod 0.35.21](https://github.com/Davidoo1709/ai-enemy-director-WIP-/releases/download/v0.35.21/factorio-enemy-director_0.35.21.zip) · [Windows host 0.35.21](https://github.com/Davidoo1709/ai-enemy-director-WIP-/releases/download/v0.35.21/factorio-enemy-director-host_0.35.21.zip)

## How do I set up the model?

1. Back up your save and close Factorio.
2. Install Microsoft's [.NET 10 Desktop Runtime x64](https://dotnet.microsoft.com/en-us/download/dotnet/10.0) if you do not have it. Most PCs already have the [Visual C++ runtime x64](https://aka.ms/vc14/vc_redist.x64.exe). Setup tells you if it is missing.
3. Extract the whole host ZIP and run `Start.cmd`. It downloads the model (1.1 GB) and the llama.cpp runtime: 26 MB for the CPU, 39 MB for Vulkan, 660 to 770 MB for NVIDIA cards. Then it installs the game mod and starts Factorio through Steam. A download that stopped goes on where it was.
4. Load a map with hostile nests on Nauvis, open the mod's window and wait for **The model is ready** on the tab **Model and help**. Leave **Combat test without models** off.

The model needs about 1.5 GB of graphics memory beside the game. If a start fails, the window says why, and the text stays in `data\last-error.txt` of the installation. The host uses the UDP port 61344 and the game 61345, on Factorio 2.0 also TCP 61346.

With a card below 4,000 MiB, play with the mod alone, or run the model on the CPU with `.\Install-and-Play.ps1 -Action Install -Backend cpu`. [Windows host guide](https://github.com/Davidoo1709/ai-enemy-director-WIP-/blob/main/packaging/Windows-Host-Guide.txt)

## Why does the window say "No model connected"?

No host program answers. If you play without the model, that is how it should be, and the enemy follows the rules of the mod.

If you want the model, close Factorio on the hosting PC, start it through the extracted `Start.cmd` and load the save again. As an admin, select **Check connection** on the tab **Model and help**. **The model is loading** means that the host has answered. **The model is not available** means that the host answers, but its model does not run. The host report says why, see the last question. **The UDP ports clash** means that the game and the host are set to the same port.

## Why does nothing happen on my map?

Open the mod's window. The tab **Overview** says when the Director is off or paused on this map, or when the aliens are peaceful. The game records **AI Enemy Director for new maps** and **Recruitment on new maps** when it first meets the mod on a map, also on an existing save. To change them, set them before you create a map, or load a backup from before the mod was added. The Director needs hostile nests on Nauvis and peaceful mode off. If a mod replaces the nests of the base game, it finds none; see the question about other mods.

## What should I expect on Default or Death world?

The preset sets up the world, and the Director's **Difficulty** sets its tactics. It is Medium by default on both. Death world has more and larger enemy bases and faster evolution, so the same Director has more units to work with.

## What are the role units, and how do I turn them on?

Units with a job and a weakness of their own. They are **off**, because in our own test on 24 factories the attacks with them destroyed about as much as those of vanilla units alone. Only the scout biter, which sees far and never attacks, is always there. To try the others, set **Role units** to **On** under Settings > Mod settings > Startup. Factorio restarts for it. Then the colonies choose a mix of them for their attacks, and ordinary nests hatch them too. **Reduced** halves their share in ordinary nests.

Each role comes in five tiers that follow evolution. The last tier exists only on Nightmare difficulty.

- **Tank biter**: slow and tough. Strong against bullets and explosions, weak to lasers and Tesla turrets.
- **Runner biter**: fast and fragile.
- **Swarm biter**: cheap mass, weak to fire and explosions.
- **Artillery spitter**: reaches 16 to 22 tiles and has low health.
- **Laser-resistant biter** and **fire-resistant biter**: each is weak to something else.

No unit is immune to a turret, and none outranges a laser turret. A ranged unit comes only when your force can build a turret that outranges it by two tiles.

A turret with a manual target list may pass over the scouts and the role units. Select it and run `/enemy-director-target-families`, or bind **Include enemy variants in selected turret priorities**. It adds them behind your own priorities.

## Does the Director work with other mods?

Built for clean vanilla Factorio. There is no support for other mods for now; other enemy-AI mods are incompatible. The Director runs on Nauvis with base Factorio or Space Age and gives the enemy groups their orders, and a second enemy AI would give the same group different orders. Both editions therefore declare 51 enemy-AI mods incompatible, among them **Rampant, fixed**, **Enemy Race Manager**, **Enemy AI Enhancement**, **Intelligent Enemy**, **More Enemies** and **Zombie Horde**. If one of them is active, Factorio turns the Director off and the other mod keeps running. The mod portal lists all 51 as conflicts on the Director's dependencies page.

Mods that only add enemy types, such as **Bob's Enemies** or **Armoured Biters**, are not blocked. Buildings from other mods can still be targets. Back up your save before you change its mod list.

**Mods that replace the vanilla nests** (Factorio+, for example) are a limit. The Director knows the two nests of the base game by name. On a map whose nests are another mod's, it finds none: there are no scouts, no bases and no nest defence. It then leads only the attack groups that your pollution raises, and they march along the pollution to what they find. The window looks healthy all the same. We do not support such maps, and we have not tested the Director with them.

## What does it cost in UPS?

We measured it on our largest test base: more than 30,000 buildings and twelve enemy bases, on Nightmare and without the model.

| ms | Factorio 2.0.77 | Factorio 2.1.28 |
| --- | ---: | ---: |
| Script of the mod, per tick | 0.25 | 0.24 |
| Longest step of the script | 23 | 26 |
| Whole update without the mod | 2.1 | 1.9 |
| Whole update with the mod | 2.7 | 2.3 |

At 60 UPS a tick has 16.7 ms. The script does its regular work in one step every 15 ticks, and the longest step is one of these.

The mod's own work, the groups and their pathfinding use part of the time of each tick. To measure it on your factory, compare two copies of the same save with and without the Director.

The model runs in a separate process on the host. It uses system memory, and your graphics card or CPU. The game does not wait for it. [Measurements](https://github.com/Davidoo1709/ai-enemy-director-WIP-/blob/main/docs/publication/Testing.md#cost-per-tick)

## Does every player need a GPU or an AI account?

No. Only the Windows host runs the model, on a supported graphics card or the CPU. It needs no account and no service.

## What data leaves the computer?

None of your game. Setup downloads the model and its runtime from their publishers. After that, the model works with what the colony sees, on the host PC.

## Why does Active version show older releases?

**Active version** lists the game ZIPs installed in your Factorio profile. Server sync may install an older version a particular save needs. With the game closed, keep the matching game ZIP in the mods directory and move spare versions out of it. The defaults are `%APPDATA%\Factorio\mods` on Windows and `~/.factorio/mods` on Linux. The host setup moves superseded ZIPs beside the mod folder, normally to `mods.enemy-director-archive`.

## How do I report a problem?

Open the affected map, select **Save support report** on the tab **Model and help** of the mod's window, and find `enemy-director-support.json` in Factorio's `script-output` folder. The report of an admin also shows the questions to the model, the scouting trips, and the newest 16 waves with the target each took, the way it walked and why it ended, and the newest 16 trips with where they went and why they turned. For problems with the installation or the model, run `.\Install-and-Play.ps1 -Action Diagnostics` in the extracted host folder. It prints where the host report is. The report names the newest errors with their reasons.

Add the game and mod versions, the difficulty, the rough time and what you saw. The support report holds no player names. Look through the files all the same before you share them. [Report a problem](https://github.com/Davidoo1709/ai-enemy-director-WIP-/issues)
