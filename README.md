# AI Enemy Director (WIP)

<img align="right" width="112" height="112" src="mod/thumbnail.png" alt="AI Enemy Director emblem showing a rust-red armored alien with an amber eye">

**The aliens on Nauvis attack together.** They scout your factory, gather at home, strike one point with everything they have, and when a wall falls, the others come through the same hole.

Factorio 2.0 and 2.1 · Nauvis, with or without Space Age · works on its own, no AI model needed

![A drawn scene in eight steps: a scout walks along a turret line and reports to its nests, the colony saves and hatches a wave, the wave forms up out of reach, strikes at one point, tears a narrow way through the wall, and the hole calls another wave.](docs/publication/gallery/attack.png)
*How an attack is made: scout, report, bank, clutch, form up, strike, tear in, call.*

> **The mod is still in development.** It is complete without an AI model: its own rules play the enemy. One small local model, Liquid d1-2B, can be added on a Windows host. In 16 test wars with 0.35 it was asked at most four times a war, and we could not show that it makes the enemy more dangerous. It is there to be tested further.

## What is new in 0.35

- **Waves tear down their own way in.** A wave that stands before a closed line picks the fastest way through, tears it down and goes in. Before, it could stand under your guns for a long time. A row of solar panels or machines in the line is torn down like a wall.
- **Attacks have an end.** A wave whose second way in fails as well attacks what it can reach around its target. If that brings nothing, it takes another target or goes home. One that finds no way in and only stands under fire leaves after about three seconds.
- **Waves stand under your guns far less.** A front that waits for its support does not run at turrets it only sees, and goes at once when it is hit. Where a turret holds a wave, the wave attacks it before it takes an open way.
- **Bases ask each other.** On Hard and Nightmare, a base that finds guns on every way to its targets asks the nests around for an open one that their units saw.
- **Flamethrower turrets have a back.** The aliens see which way one faces, and waves choose their way and gather by the ground it can hit.
- **Scouts stay out of reach.** The game walks a scout round woods and cliffs on a way of its own, and that could lead under your turrets. The scout now breaks such a walk off. Messengers between bases and parties that found new nests go round the turrets their base knows, too.
- **Waves get through woods.** From Medium on, the mod had made a tree as dear as a wall for the game's path search, and whole waves stood before a wood. Now they cross it. They prefer glades and the side with fewer trees.
- **A colony no longer sits idle on its savings.** Smoke can lead every scout to the same empty spot. The base then knew no target and, on Hard and Nightmare, bought nothing. Now it remembers such trails and sends the next scout another way.
- **Turrets are enough to go by.** A base that knows your line but no building behind it now uses that for its next wave.
- **A new window.** The tab **Overview** says in words what the colonies do and how the last four attacks went. **Settings** and **Model and help** are the other two. The radar contacts are gone.
- **The 2.1 edition needs Factorio 2.1.28.**

[All changes](mod/changelog.txt)

## A breakthrough

1. **They gather at home.** Your pollution raises attack groups, as in the base game. The Director takes them over and lets a small group wait at its base, up to three minutes on Medium, until it has the size of a real wave.
2. **They come with mass and strike one point.** A wave goes where its base saw the weakest defense. It walks round the turrets it knows and round the end of a line it has seen, stops out of their reach and then takes down, one by one, the turrets that cover its way. Where a closed line stops it, it tears down one way in. It fights until it is dead or finds nothing more that it can attack.
3. **They recognize the hole.** When a turret or a wall falls in sight of a wave, the colony knows that spot as a way in.
4. **Reinforcements come.** Waves nearby, also those that still wait at home, are called to the hole. They widen it or go through.
5. **Inside, they go for what keeps you running.** Buildings without turret cover come first, and among them power and running production before the rest.
6. **They remember.** The hole stays a target for ten minutes, or until an alien sees it closed, so a later attack can use it again. A hole that only killed them is a trap. Their base avoids it until one of its units sees that the guns there are gone.

![A test factory from above: walls, turrets and buildings that fell lie as wrecks on red ground, and orange lines show the recorded ways of the animals that came in.](docs/publication/gallery/breakthrough.png)
*One recorded breakthrough, on the test base Corner. It is the strongest of 8 wars there, not a typical one.*

![A recorded wave on a test map: 24 biters walk from their nest round the open end of a wall with gun turrets, stay out of their reach and take the target behind the line.](docs/publication/gallery/round-the-end.png)
*One recorded wave. Its base has seen where the line ends.*

## How strong the waves are

The size of a wave follows evolution and the difficulty, and it counts places. On Factorio 2.1 a small or medium animal takes one place, a big one two and a behemoth three. On Factorio 2.0 every animal takes one.

| | Easy | Medium | Hard | Nightmare |
| --- | ---: | ---: | ---: | ---: |
| Places at evolution 0 | 8 | 12 | 16 | 20 |
| Places at evolution 1 | 32 | 48 | 64 | 112 |
| Animals at evolution 1, Factorio 2.1 | about 14 | about 21 | about 28 | about 50 |
| Animals at evolution 1, Factorio 2.0 | 32 | 48 | 64 | 112 |

Hard and Nightmare differ in more than size: their colonies earn more, attack a factory they found even without your pollution, and send help from nest to nest. [What the difficulty changes](docs/publication/Portal-FAQ.md#what-do-the-difficulty-settings-change)

## What it changes, measured

We built nine test bases, from the first hours to a late fortress, and let the enemy attack each of them for 17 minutes. A script plays the defender: it repairs and rebuilds, and on most bases it adds gun turrets. We count what the destroyed buildings cost in raw resources, without walls. Each bar is the mean of 8 wars from the same start saves.

![Nine test bases from above, from a few machines with lone guns to a fortress behind rows of walls, with their walls and turrets marked.](docs/publication/gallery/bases.png)
*The nine test bases.*

![Bars for the base game and 0.35 on each of nine test bases: the value destroyed in a war, walls not counted.](docs/publication/gallery/comparison.png)
*The mod against the base game on each base, on Nightmare.*

On Nightmare, 0.35 destroys more than the base game on all nine bases, and on none of them is chance enough to explain it.

![Bars for the base game and for Easy, Medium, Hard and Nightmare on two test bases: the value destroyed in a war, walls not counted.](docs/publication/gallery/difficulties.png)
*The difficulties of the mod against the base game, on two of the bases.*

**What the test cannot tell.** We built the bases ourselves, and a script is no human player. Single wars on the same base differ by thousands. Each war starts with a finished base and lasts 17 minutes, so the test says nothing about long games or your own defenses. The wars ran on Factorio 2.1.28 only. [How we test, with all figures](docs/publication/Testing.md#the-test-wars)

**What it costs.** On our largest test base, with more than 30,000 buildings and on Nightmare, the mod's script takes 0.24 ms a tick on Factorio 2.1.28 and 0.25 ms on 2.0.77. At 60 UPS a tick has 16.7 ms. [Cost per tick](docs/publication/Testing.md#cost-per-tick)

![The time of the mod's script on a large test factory, and bars for the time of a whole update without and with the mod on two versions of Factorio.](docs/publication/gallery/performance.png)
*What the mod costs our largest test base, without the model.*

## Scouts come first

- **Scouts find the factory.** On Medium and above, a pale scout can follow your pollution from its nest, up to about 380 tiles. It sees 40 tiles, does no damage and keeps clear of every turret it has seen.
- **They search your walls.** A scout that meets a turret line walks along it, out of reach, and looks for a gap: a stretch of at least 24 tiles that stays 8 tiles outside the reach of every turret it has seen, or a building that no turret covers.
- **What they bring home counts.** What no alien saw, no wave is sent to. Without any sighting, a wave follows the pollution. If its base knows turrets but no building, the wave keeps clear of them on its way and in the end attacks the one where the least fire falls on it.
- **They find the end of your line.** A scout follows a line to its end, past trees, rocks and cliffs and over several trips if the end is far, and its base remembers it. It finds ends up to about 200 tiles from a nest, but not behind a lake.
- **They tell what is gone.** When a building or a turret that the base knew no longer stands, a scout that looks there reports it.
- **Bases talk.** On Hard and Nightmare a messenger carries a fresh report to the bases around, together with the turrets it knows there. It walks round turrets like a scout. A base that finds guns on every way to its targets also asks the nests around for an open one, as far as its messengers go. That question needs no messenger.
- **They look beyond your pollution.** Where no nest smells your smoke, scouts walk out in every direction: Medium after 60 minutes of the map, Hard after 30, Nightmare after 15. On Hard and Nightmare a colony that finds a factory this way attacks it, even without pollution.
- **Losses teach them.** A base avoids the direction in which it lost a scout for five minutes. After two losses, the next scout can come with up to four escorts.

![A scout's recorded trip on a test map: it follows the pollution to a turret line, walks along it out of reach, looks through a 30-tile gap at a solar panel and walks home.](docs/publication/gallery/scouting-loop.png)
*A scout finds a gap in a turret line and carries it home.*

![A scout's recorded way home: a gun turret stands beside its trail, and the scout goes round it, about 26 tiles away.](docs/publication/gallery/scout-way-home.png)
*A turret placed on its way home does not stop a scout. It goes around.*

## How to defend yourself

**Keep them blind.** A scout on the pollution trail stays at least 8 tiles outside the reach of every turret it has seen. A complete line therefore hides what lies behind it:

| Turret line | What a scout sees behind it |
| --- | --- |
| Gun turret | about 14 tiles |
| Laser turret | about 8 tiles |
| Flamethrower turret | about 2 tiles |
| Rocket turret (Space Age) | nothing |

- **Close the gaps**, and cover your outposts: one that lies apart without turrets is an early target. In a line of gun turrets, a gap opens where two turrets stand more than about 76 tiles apart; with laser turrets, about 88.
- **Hunt the scouts** with robots, vehicles, spidertrons or your own gun. A dead scout reports nothing. On Hard and Nightmare this holds for messengers, too.
- **Strengthen your weakest side first.** That is where the waves go.
- **Close the end of a line, too.** A line of turrets that stops in the open is a way round for every wave whose base has seen the end, and units walk round a short bare wall by themselves.
- **Cover every part of the wall with turrets.** A closed wall alone only costs a wave time: it tears down a way through where that is fastest.
- **Repair a hole at once.** Every wave nearby is on its way to it. Once an alien sees it closed, it is no target any more.
- **Put turrets behind the wall too.** Waves that get in go for uncovered buildings first.
- A powered **Swarm sensor** puts enemies within 12 tiles on your circuit network.

<details>
<summary>Where these numbers come from</summary>

A scout sees 40 tiles. The base game's turrets reach 18 tiles (gun), 24 (laser), 30 (flamethrower) and 36 (rocket), and 40 − (reach + 8) is how far a scout sees past the line. When a base has lost a scout in every direction lately, its scouts keep 16 tiles away instead of 8 until they meet a line. A small scout has 15 health, and later tiers have more.

</details>

## Role units, if you want them

The attackers are the biters and spitters of the base game. Only the scout is a unit of this mod. Six more role units are ready, each with a job and a weakness: tanks go in front, artillery spitters stay behind. **They are off**, because in our tests they made the attacks no more dangerous. They bring variety.

![The seven roles as animals in their colors and true sizes, from the Small to the Nightmare tier, with what each one does and what it resists or is weak to.](docs/publication/gallery/roles.png)
*The optional role units, their colors and what stops them. The scout is always there.*

To try them, set **Role units** to **On** under Settings > Mod settings > Startup. No role unit is immune to a turret, and none outranges a laser turret.

## Who decides

![Four drawn scenes with a question each: the mod's rules answer all of them, and the local model may answer two.](docs/publication/gallery/decision-roles.png)
*The mod's rules decide. The model may answer two questions.*

Without the host program the rules answer everything. With it, Liquid d1-2B runs on your own PC and may choose where a wave strikes and what a group that defends a nest does. The game checks every answer. If one is late or wrong, the rule applies. No game data goes to the Internet.

## Editions and requirements

| Your Factorio | Mod release |
| --- | --- |
| 2.0.77 | [AI Enemy Director 0.35.20](https://github.com/Davidoo1709/ai-enemy-director-WIP-/releases/tag/v0.35.20) |
| 2.1.28 and later 2.1 patches | [AI Enemy Director 0.35.21](https://github.com/Davidoo1709/ai-enemy-director-WIP-/releases/tag/v0.35.21) |

- **Every player** needs the game mod, on Windows or Linux. Guests get it by syncing with the server.
- **The map** needs hostile nests on Nauvis and peaceful mode off. Base Factorio and Space Age both work.
- **The model is optional.** It needs **Windows x64**, the **.NET 10 Desktop Runtime x64** and about 1.5 GB of graphics memory beside the game. Setup downloads 1.1 GB for the model and 26 to 770 MB for the program that runs it, depending on your hardware. Only the host of a multiplayer game needs it.
- **Other mods.** Built for clean vanilla Factorio. There is no support for other mods for now; other enemy-AI mods are incompatible. Both editions declare 51 of them incompatible, among them **Rampant, fixed**, **Enemy Race Manager** and **Enemy AI Enhancement**. Mods that only add enemy types are not blocked.

## Quick start

**Without the model:** back up your save, install **AI Enemy Director** from Factorio's Mods menu and play. The tab **Model and help** of its window then says **No model connected**. That is how it should be.

**With the model, on Windows:**

1. Back up your save and close Factorio.
2. Extract the whole matching `-host_` ZIP from the release and run `Start.cmd`. It installs the game mod, downloads the model and starts Factorio through Steam.
3. Load the map, open the window with the mod's symbol at the top left and wait for **The model is ready** on the tab **Model and help**.

**Updating?** Back up your save. It goes on in 0.35, but it cannot go back to an older version. Coming from 0.30 or later, the bases keep what they know, and waves under way go on. If you use the host, take the new host ZIP: mod and host belong together. [Details, also for 0.20](docs/publication/Portal-FAQ.md#how-do-i-update-and-what-happens-to-my-save)

[Mod Portal](https://mods.factorio.com/mod/factorio-enemy-director) · [Windows host guide](packaging/Windows-Host-Guide.txt) · [FAQ](docs/publication/Portal-FAQ.md)

## Learn more

- [How the Director works](docs/How-the-director-works.md): waves, holes, traps, scouts, the economy, role units and the model.
- [FAQ](docs/publication/Portal-FAQ.md): setup, difficulty, other mods, data and troubleshooting.
- [Testing](docs/publication/Testing.md): how every change is checked, on the last Factorio 2.0 and the newest 2.1 only, the bases our test wars are played on, and all measured figures.
- [Changelog](mod/changelog.txt)

## Feedback and development

If a group surprises you, open the affected map, select **Save support report** on the tab **Model and help** and attach it to an issue with your Factorio version, mod list and what you saw. Ideas and pull requests are welcome. I used AI assistance to develop, document and test this mod. [Open an issue](https://github.com/Davidoo1709/ai-enemy-director-WIP-/issues/new) · [Pull requests](https://github.com/Davidoo1709/ai-enemy-director-WIP-/pulls)

<details>
<summary>Build and verify the release archives on Windows</summary>

Use PowerShell 7 and the .NET 10 SDK. The game ZIP build uses Windows PowerShell 5.1 to match the release compression. This example builds the 2.1 edition. Set `$series = '2.0'` for the 2.0 edition.

```powershell
$series = '2.1'
. ./packaging/Windows-Payload.ps1
$version = Get-DirectorReleaseVersion (Get-Location).Path $series
powershell.exe -NoProfile -File ./packaging/Build-Mod.ps1 -FactorioSeries $series -OutputDirectory "out/publication/$version/portal"
./packaging/Build-Windows.ps1 -FactorioSeries $series
./packaging/Build-PublicWindows.ps1 -FactorioSeries $series
python -B qa/publication_archives.py --factorio-series $series
```

The archive check verifies the game ZIP included in the host download. [Release workflow](.github/workflows/release.yml)

</details>

AI Enemy Director is a free, unofficial community mod. The project's original code and documentation are provided as is under MIT. Mandatory rights and remedies under applicable law remain available. The game, third-party mods, libraries and models retain their own terms. [MIT license](LICENSE) · [Third-party notices](packaging/legal/Third-party-components.txt) · [Player notice](mod/Player-notice.txt)
