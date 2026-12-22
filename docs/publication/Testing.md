# Testing AI Enemy Director

A change goes through four layers: single Lua modules, small scenes in the real engine, whole wars against test bases, and the Windows host with the real model. Each layer answers a different question.

Use a separate mod folder and a disposable save for every run. The runners write their reports under `out/`. Private saves, logs and host profiles stay on your machine.

## The war map: three ways to play the same game

This is the test behind the figures in the README. It asks what the mod changes for a player, and what the model adds. The figures of 0.34 come first. Those with the model were measured with 0.30.

**The game.** [`qa/scenarios/war-map`](../../qa/scenarios/war-map) builds a base with everything a player would have there, and lets the enemy come. It has ten bases, see [The bases](#the-bases). All figures below were played on the first one, `classic`. That is a factory of 96 by 96 tiles with 48 drills, 15 boilers, 30 steam engines, 24 furnaces and 24 assemblers. Walls and turrets surround it, with two firm sides, one light and one heavy. It has two outposts, and four enemy bases lie 170 to 200 tiles away. The player has just reached chemical science, evolution starts at 0.7. The difficulty is set for each series. Pollution, evolution and attack groups are the game's own. A script plays the defender: it repairs, rebuilds and adds up to 12 gun turrets a side. A run lasts 60,000 ticks, about 17 minutes. Every seed has its own layout: which side is weak, where the outposts and the enemy bases lie, and the ground.

**What is counted.** Above all the value of the destroyed buildings, in the raw resources they cost: ore, coal, stone and wood.

### The bases

Each base is a file in [`qa/scenarios/war-map/bases`](../../qa/scenarios/war-map/bases) and works as a factory: its machines have power and material, its turrets are loaded and its trains run. The seed moves the weak places, and it turns and mirrors every base but `classic`.

| Base | What it is | Where it is weak |
| --- | --- | --- |
| `classic` | The square factory of all figures so far, with two outposts | One light side with a road through it |
| `starter` | The first hours: small mines, stone furnaces, first science | No wall, and only some lone gun turrets |
| `frontier` | A middling base, its defense half built | Walls that end in the open, no wall in the south, the iron mine outside |
| `corner` | A double wall whose outer line ends at a corner, with drills right behind it | Few turrets elsewhere, a gate, and on some maps an open road |
| `woods` | A base in a dense wood that reaches up to its wall | A gap behind trees |
| `cliffs` | A base in a bowl of cliffs with two passes | One pass has turrets but no wall, and there is a gap in the cliffs |
| `lakes` | A base on a tongue of land, with flamethrower turrets on the way in | The power plant stands outside the wall |
| `outposts` | A factory that lives from four mines far away, by belt and train | The mines are guarded very unevenly |
| `fortress` | A finished late base: a closed ring in depth with lasers, fire and robots | One side has a thinner wall and gun turrets only |
| `large` | More than 30,000 buildings behind one ring | Only for the cost of the mod, not for wars |

For each run the scene also records how long enemy units stood idle in the reach of a loaded turret, how many attacks hurt a building or came behind a line, and how the scouts fared. [`qa/compare_arms.py`](../../qa/compare_arms.py) reports each base by itself.

### 0.34 against 0.33 and the base game

Each number is the mean of 32 wars (seeds 57 to 88) on Factorio 2.1.25, without the model. All versions start from the same saves. The base game has no difficulty of this kind, so it has one row of wars and stands in every table with the same numbers.

| Medium | Base game | Mod 0.33 | Mod 0.34 |
| --- | ---: | ---: | ---: |
| Value destroyed | 3,942 | 4,320 | 4,650 |
| Of it inside the walls, outposts included | 1,183 | 1,966 | 2,067 |
| Turrets destroyed | 35 | 31 | 33 |
| Units the enemy lost | 450 | 559 | 539 |

| Hard | Base game | Mod 0.33 | Mod 0.34 |
| --- | ---: | ---: | ---: |
| Value destroyed | 3,942 | 4,538 | 5,029 |
| Of it inside the walls, outposts included | 1,183 | 1,958 | 2,345 |
| Turrets destroyed | 35 | 36 | 36 |
| Units the enemy lost | 450 | 653 | 671 |

| Nightmare | Base game | Mod 0.33 | Mod 0.34 |
| --- | ---: | ---: | ---: |
| Value destroyed | 3,942 | 6,515 | 8,189 |
| Of it inside the walls, outposts included | 1,183 | 3,059 | 3,778 |
| Turrets destroyed | 35 | 49 | 60 |
| Units the enemy lost | 450 | 927 | 932 |

The next table shows how much more value 0.34 destroys in a war, as the 95% interval of a bootstrap over the pairs of the same seed. When the interval holds zero, the test cannot tell the two apart.

| Value destroyed, 0.34 against | Medium | Hard | Nightmare |
| --- | --- | --- | --- |
| the base game | −123 to +1,578 | +186 to +1,973 | +3,159 to +5,404 |
| 0.33 | −439 to +1,162 | −386 to +1,390 | +504 to +2,787 |

![Nine test bases from above, from a few machines with lone guns to a fortress behind rows of walls, with their walls and turrets marked.](gallery/bases.png)

![Bars for the base game, 0.34 and 0.35 on each of nine test bases: the value destroyed in a war, walls not counted.](gallery/versions.png)

![Bars for the base game and for Easy, Medium, Hard and Nightmare on two test bases: the value destroyed in a war, walls not counted.](gallery/difficulties.png)

[`qa/war_versions.py`](../../qa/war_versions.py) writes the [data by base](gallery/versions.json) and the [data by difficulty](gallery/difficulties.json) from the runs.

### The model, measured with 0.30

**The three arms.** For each seed, the base game alone makes the map and saves it. Then the base game, the mod alone and the mod with its model all start from this one save.

**The size.** 25 seeds on Factorio 2.0.77 and 2.1.25 on Medium, which makes 50 runs of each arm. The base game and the mod alone played 25 more seeds on each engine, and the gains between these two use all 100 pairs.

|  | Base game | Mod alone | Mod with the model |
| --- | ---: | ---: | ---: |
| Runs in which the factory's line was broken | 34 of 50 | 30 of 50 | 29 of 50 |
| Groups that came in after the first one, all runs | 14 | 6 | 9 |
| Production and power destroyed inside the factory, per run | 78 | 123 | 78 |
| Destroyed inside the walls, outposts included, per run | 1,071 | 2,501 | 2,506 |
| Destroyed in all, walls and turrets included, per run | 3,702 | 4,826 | 4,832 |

The next table compares the arms in pairs of the same seed. Each field shows the gain of the second arm over the first, and in brackets the 95% interval of a bootstrap over the seeds. When the interval holds zero, the test cannot tell the two apart.

|  | Base game → mod alone | Base game → mod with the model | Mod alone → mod with the model |
| --- | --- | --- | --- |
| Runs with the main line broken | −13% (−28% to +4%) | −15% (−32% to +6%) | −3% (−21% to +14%) |
| Groups inside the main place after the first | −19% (−53% to +32%) | −36% (−74% to +42%) | +50% (−17% to +200%) |
| Value inside the main place | +307% (+73% to +1497%) | +35% (−53% to +692%) | −32% (−64% to +10%) |
| Production inside the main place | +214% (+13% to +1886%) | −43% (−89% to more than nothing) | −68% (−93% to −12%) |
| Power inside the main place | +161% (+17% to +1204%) | +43% (−28% to +1048%) | +2% (−31% to +57%) |
| Value inside all places | +140% (+99% to +194%) | +134% (+90% to +198%) | +0% (−12% to +14%) |
| Whole value | +27% (+17% to +39%) | +31% (+16% to +47%) | +0% (−9% to +10%) |

In one row the model stands out: less production was destroyed inside the factory with it. That row rests on the 8 runs of 50 in which the two arms differ there at all, so it is weak evidence. The value inside all walls and the whole value are equal.

**The model in these runs.** Waves asked it 72 times, and 70 answers came in time. A typical answer took 126 ms on our test PC. An earlier version of the question offered every target the base knew. The model then sent one wave in five to a better defended place, and the mod destroyed 12% less with it than alone (interval -23% to -2%, 25 other seeds on each engine). That is why it now chooses only among targets that are no better defended than the one of the rule.

### 0.33 against 0.32

The release test of 0.33 played seeds 57 to 88 on Factorio 2.1.25 for both versions. Compare its numbers only with each other, not with the tables above.

| Value destroyed per run, mean of 32 | 0.32.21 | 0.33 | Difference, 95% interval |
| --- | ---: | ---: | ---: |
| Nightmare | 5,026 | 6,515 | +578 to +2,402 |
| Hard | 4,309 | 4,538 | −444 to +881 |
| Medium | 4,998 | 4,320 | −1,833 to +435 |

On Nightmare the value destroyed is about 30% higher, and the turrets destroyed went from 31 to 49 a run. The colony pays for it: it lost 927 units a run instead of 554. On Hard and Medium the intervals hold zero, so we see no sure difference in value there. Fewer walls fall on both, 26 instead of 48 a run on Hard and 33 instead of 69 on Medium, and on Medium slightly fewer attacks reach the factory, 13.3 instead of 14.7.

In a second test on Nightmare, no native group forms and almost no pollution reaches a nest, for 30 minutes and with 16 seeds. With 0.32.21, one of the 16 factories was attacked at all, and nothing was destroyed. With 0.33 all 16 were attacked, about ten times each, and lost 3,488 in value on average.

### What the test does not show

All figures above come from one kind of factory at one stage of the game. They say nothing about the first hours, very large factories, Space Age weapons or games of many hours. A script is no human player. The figures are sums over many runs, and single runs differ a lot.

![A test factory from above: walls, turrets and buildings that fell lie as wrecks on red ground, and orange lines show the recorded ways of the animals that came in.](gallery/breakthrough.png)

The picture shows the war on one base in which the mod destroyed the most inside the factory. It is no typical one. [`qa/record_ways.py`](../../qa/record_ways.py) played it once more from the same save and wrote down where every animal went; it takes the recording only when the same buildings fall in the same ticks.

<details>
<summary>Run it yourself</summary>

Use Python 3.12 or later on Linux or WSL, with the official headless archive of the engine and the built game ZIP:

```sh
python3 qa/war_runs.py --engine factorio-headless_linux_2.1.28.tar.xz --package factorio-enemy-director_0.35.21.zip --output out/war-map --arm base --arm alone --seeds 57-72
```

- `--base corner` plays another base. The option can be repeated, and `--base all` plays every one but `large`.
- `--difficulty nightmare` sets the difficulty of the mod.
- `--nests 8` leaves 8 of the 24 nests of `classic`, spread over its four enemy bases: the war of a small colony.
- `--quiet` plays the war of a clean factory: no native group forms, and the colony has a full bank.

[`qa/war_bases.py`](../../qa/war_bases.py) checks that the bases work. Each one plays ten minutes without enemies:

```sh
python3 qa/war_bases.py --engine factorio-headless_linux_2.1.28.tar.xz --base all --seeds 1-8 --output out/war-bases
```

[`qa/war_versions.py`](../../qa/war_versions.py) compares versions and difficulties for the pictures, and [`qa/war_figures.py`](../../qa/war_figures.py) the three arms with the model. [`draw_figures.py`](draw_figures.py) draws the images. [Which script writes which data](gallery/Captions.md#drawing-them-again)

</details>

## Cost per tick

**On the war map, 0.34 against 0.33.** The script works every 15 ticks. The first row is the time of this regular work, spread over all ticks. The handlers of the game's events, for hits, deaths and births, run beside it, and only 0.34 can measure them. Each figure is the mean of three games of 60,000 ticks on Factorio 2.1.25, and the longest step is the longest of the three. Single games differ by up to a half, so this shows that 0.34 costs no more, not that it costs less.

| ms | Medium, 0.33 | Medium, 0.34 | Nightmare, 0.33 | Nightmare, 0.34 |
| --- | ---: | ---: | ---: | ---: |
| Regular work, per tick | 0.19 | 0.18 | 0.32 | 0.31 |
| Event handlers, per tick | not measured | 0.02 | not measured | 0.03 |
| Longest single step | 31 | 24 | 51 | 39 |

**On a megabase, measured with 0.30 and not since.**

![The time of the mod's script on a large test factory, and bars for the time of a whole update without and with the mod on two versions of Factorio.](gallery/performance.png)

It is a community megabase that makes about 3,000 science packs a minute, without the host. An update took 28.2 ms without the mod and 29.3 ms with it on Factorio 2.1, and 20.5 ms and 20.8 ms on Factorio 2.0 (means of four runs of 3,600 ticks each, taken by turns; the runs of one kind differ by 2 to 3 ms). The regular work of the script, without its event handlers, took 0.4 ms a tick on average: about 6 ms every 15 ticks, and in one of twenty cases more than 12 to 17 ms. The longest step in 30,000 ticks took 61 ms. The time of the whole update contains the handlers. Our test PC ran this factory below 60 UPS even without the mod.

[`qa/mod_cost.py`](../../qa/mod_cost.py) measures the cost on a base of the war map, `large` unless `--base` names another. It plays one save by turns without and with the mod and compares the time of a whole update. Then it measures the script time of the Director itself, slot by slot, and that of its event handlers. Run it on a quiet machine:

```sh
python3 qa/mod_cost.py --engine factorio-headless_linux_2.1.28.tar.xz --package factorio-enemy-director_0.35.21.zip --seed 57 --output out/mod-cost
```

It keeps the save as `start.zip`. With `--save` in place of `--seed`, another version of the mod is measured on the same base.

## 1. Lua specs

The more than 100 specs in [`qa/lua`](../../qa/lua) load the modules from `mod/` into Lua 5.2 and drive them through game fixtures, without starting Factorio. They cover each rule on its own: waves, holes, traps, targets, role units, scouts, budgets and the saves of earlier releases. Install [`lupa`](https://pypi.org/project/lupa/) for Python, then run from the repository root:

```powershell
python qa/lua/check_swarm.py
python qa/lua/test_replicas.py
```

`check_swarm.py` gives every spec a process of its own, as many at a time as there are cores, and reports every spec that fails. With the path of one spec it runs only that one.

`test_replicas.py` runs a host and a guest in two separate Lua machines and checks that their game state stays the same. Multiplayer depends on it.

<details>
<summary>Which spec checks what</summary>

| Spec | Rule |
| --- | --- |
| `wave_adoption`, `waves_lifecycle`, `wave_cycle` | The Director takes over the game's attack groups, gathers them and fills them up. |
| `wave_targets`, `outpost`, `target_order` | Where a wave goes and what it attacks first. |
| `wave_staging`, `attack_chain`, `focus_fire` | The place before the defense, front and support, one turret after another. |
| `dig` | The way in through a closed line: the fastest one, how wide it must be, and what is closed. |
| `route` | The way round the end of a line: the least exposed way, the cap of twice the direct way, the crossing where the fewest turrets fire. |
| `focus_way`, `killing_ground`, `fire_weight` | The front row first, the dead behind the same turrets, a turret counted by its damage. |
| `breach`, `line_crossing` | The hole, the call, and the way inside. |
| `traps`, `probe` | What a base avoids, and how it looks again. |
| `composition`, `role_table`, `role_fairness`, `role_spawners` | The optional role units, their mixes, their limits and the startup setting. |
| `wave_questions` | What the model is asked, and the rule when no answer comes. |
| `nest_defense` | How a nest is defended, and how a fight that lasts calls the nests around: who comes, how many, and who stays. |
| `native_economy` | The pathfinder price by difficulty and engine, and that the map's own value comes back. |
| `wave_log`, `wave_log_waves` | The wave and trail log of the support report: bounds, order and size. |
| `trail`, `perimeter`, `wall_walk`, `way_home`, `lost_routes` | The scout on the pollution trail, along a line, past trees and rocks, on its way home, and after losses. |
| `scout_report`, `vanished_cards`, `lure` | What scouts and waves report as gone, and the decoys. |
| `led_astray` | A scout that the game leads round a wood toward a turret, and one that falls behind its group. |
| `messenger`, `relay`, `book_turrets`, `compat_rules` | How a messenger walks and what it carries, which turrets a base keeps, and which updates let it forget. |
| `recon_ledger`, `scout_stock`, `wave_economy`, `difficulty_order` | Budgets for scouting, scouts and waves, and that a harder colony is never the poorer one. |
| `colonies` | The jobs of the colonies, and the way of their parties round known turrets. |
| `panel_lines`, `control` | The words and numbers of the window, and what its buttons do. |
| `war_map`, `war_bases`, `war_idle` | The plans of the test bases, and what counts as standing idle. |
| `migration_011`, `migration_020` | Saves from 0.11 and 0.20. |
| `silent_deaths` | A whole game in which units, groups and a nest vanish without an event, as when another mod removes them. |

</details>

## 2. Scenes in both engines

The scenes in [`qa/scenarios`](../../qa/scenarios) build a small situation on a real Nauvis map and run it in Wube's headless engines. **Every test runs on the last Factorio 2.0 (2.0.77) and on the newest 2.1 (now 2.1.28), and on no older one.** [`qa/engines.py`](../../qa/engines.py) holds the two, and its 2.1 entry moves on with each new release of the game. The 2.1 package needs the version it is tested on. A fixture answers in place of the Windows host where a scene needs one. A scene passes only when every assertion holds.

```sh
python3 qa/compat21_scenarios.py --headless-archive factorio-headless_linux_2.1.28.tar.xz --package factorio-enemy-director_0.35.21.zip --previous-package factorio-enemy-director_0.34.21.zip --previous-package factorio-enemy-director_0.33.21.zip --previous-package factorio-enemy-director_0.32.21.zip --previous-package factorio-enemy-director_0.20.21.zip --previous-package factorio-enemy-director_0.11.21.zip
python3 qa/compat20_scenarios.py --engine factorio-headless_linux_2.0.77.tar.xz --package factorio-enemy-director_0.35.20.zip --previous-package factorio-enemy-director_0.34.20.zip --previous-package factorio-enemy-director_0.33.20.zip --previous-package factorio-enemy-director_0.32.20.zip --previous-package factorio-enemy-director_0.20.20.zip --previous-package factorio-enemy-director_0.11.20.zip
```

Add `--case scout-loop` to run one scene. The `--previous-package` files are older releases of the same edition: `migration-030` writes saves with 0.20, 0.32, 0.33 and 0.34 and `scout-loop` one with 0.11, and the new version loads them.

<details>
<summary>Examples</summary>

| Scene | What it shows |
| --- | --- |
| `engine-calls` | The engine's commands do what the wave rules expect of them. |
| `takeover-probe` | Taking over a native attack group works as the mod needs it. |
| `scout-loop` | A scout follows the trail, searches a line, finds a gap of 30 tiles, goes round a new turret on its way home and reports. |
| `real-pollution` | Coal boilers pollute the air on their own, with no pollution put on the map by the scene. The nests that the plume reaches become scent origins, hatch their own scouts and send one on the trail, and the base learns of the boilers. |
| `nest`, `wounded-escort` | Groups defend a nest and bring the wounded home. |
| `target-choice`, `purpose-targets` | Which building a group attacks first. |
| `tech-progression`, `roles` | Role units hatch only when they are on, and only when your force can build a turret against them. |
| `migration-030`, `mod-removed` | A save of 0.20, 0.32, 0.33 and 0.34 goes on in this version, with 0.34 also from a wave at a closed wall, and a save goes on without the mod. |
| `engine-calls` (`round`, `half`, `blind`, `aside`) | A wave goes round the end of a line its base knows, and what it does with a line its base knows half or not at all. |
| `engine-calls` (`corner`, `corner_blind`, `corner_stage`, `corner_march`) | A closed double wall with drills behind it. A wave digs its way in, whether its base knows the turrets, only the drills or nothing at all. |
| `engine-calls` (`corner_panels`, `corner_solid`) | The same with solar panels in the line, and as the line. |
| `scout-loop` (`wood-walk`) | A scout beside a walled factory in the woods stays out of the reach of every turret it knows. |
| `scout-loop` (`messenger`) | A messenger walks round the same factory, delivers its report and comes home. |
| `scout-loop` (`line-end`) | A scout follows a turret line to its end and files it. |
| `scout-loop` (`line-woods`) | The same past trees, rocks and a cliff. |
| `scout-loop` (`closed-wall`) | A scout that a closed wall holds gives the way up and comes home in time. |
| `nest-help` | A car shoots at a nest, and the units of another base come, fight and walk home. A wave that gathers there answers too. An artillery turret shells a nest from out of sight, and the next wave attacks it. |
| `clean-factory` | Without any smoke, a scout roams, sees a factory 240 tiles away and walks home. The base attacks it on Hard and Nightmare. With **Scouts** it only knows the factory, with **Off** no scout hatches. When the player destroys the base while a scout stands at it, the scout goes too. |
| `idle-bank` | A full bank on a map without pollution: when Nightmare and Hard send their waves, and that on Medium a bought clutch waits ten minutes for a group of the game before it leaves alone. |
| `pathing` | A wall dropped before a target, the end of a wall line and a closed ring of walls, with the path price on and off. |
| `director-panel` | The window opens in every state of its three tabs, for an admin and for another player. |
| `pacing`, `settings`, `live-difficulty` | The settings do what they say, also during play. |

</details>

## 3. The Windows host and the real model

[`qa/engine_model_run.py`](../../qa/engine_model_run.py) runs the game ZIP against the packaged host with Liquid d1-2B on a private headless server. The model decides two things, and each has its scene: `wave` asks it where a wave strikes, `defense` what a group that defends a nest does. A scene passes once the answer is applied.

```powershell
python qa/engine_model_run.py --factorio $factorioExe --zip $gameZip --host-exe $hostDll --installed-host $modelInstall --scene wave --output $privateOutput
```

`qa/HostChecks/check_models.py` checks the host and its model server without the game. The scripts in [`qa/model-value`](../../qa/model-value) compare the model's answers with the rules on recorded situations.

The host has its own .NET 10 checks for the connection to the game, the watchdog, setup and recovery after a broken installation:

```powershell
dotnet run --project qa/HostChecks/Bridge/BridgeChecks.csproj
dotnet run --project qa/SetupChecks/SetupChecks.csproj
```

## 4. Texts and release archives

`python -B -m unittest discover -s qa -p "test_*.py"` runs the checks of the tools, the incompatible mods, the changelog format and these documents: links, images and the length of the portal summary.

`python -B qa/publication_archives.py --factorio-series 2.1` checks a staged release: archive names, checksums, the game ZIP inside the host download, the host's files and the gallery. The release workflow runs it for both editions.
