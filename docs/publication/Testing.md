# Testing AI Enemy Director

A change goes through four layers: single Lua modules, small scenes in the real engine, whole wars against test bases, and the Windows host with the real model. Each layer answers a different question.

Use a separate mod folder and a disposable save for every run. The runners write their reports under `out/`. Private saves, logs and host profiles stay on your machine.

## The test wars

This test is behind the figures in the README. It asks how much more an enemy with the mod destroys than the enemy of the base game.

**The game.** [`qa/scenarios/war-map`](../../qa/scenarios/war-map) builds a base with what a player would have there, and lets the enemy come. Pollution, evolution and attack groups are the game's own. A script plays the defender: some time after an attack it repairs and rebuilds, and on every base but Fortress it adds gun turrets. A war lasts 60,000 ticks, about 17 minutes.

**A fair start.** For each seed, the base game alone makes the map and saves it. The base game and 0.35 both start from this one save.

### What is counted

We count the destroyed buildings by the raw resources they cost: ore, coal, stone and wood. Turrets count.

Walls and gates do not. We counted them until 0.34, and that was a mistake: waves of 0.34 stood before a closed wall and chewed at it, and every piece that fell counted as damage, though the factory behind it was unhurt.

We made this change after we had seen the first wars of 0.35, and it favors 0.35, whose waves tear down only one narrow way. These figures cannot be compared with those we published for older versions.

### The bases

Each base is a file in [`qa/scenarios/war-map/bases`](../../qa/scenarios/war-map/bases) and works as a factory: its machines have power and material, its turrets are loaded and its trains run. The seed moves the weak places, and it turns and mirrors every base but `classic`.

| Base | What it is | Where it is weak |
| --- | --- | --- |
| `classic` | A square factory with chemical science and two outposts, the only test base before 0.35 | One light side with a road through it |
| `starter` | The first hours: small mines, stone furnaces, first science | No wall, and only some lone gun turrets |
| `frontier` | A middling base, its defense half built | Walls that end in the open, no wall in the south, the iron mine outside |
| `corner` | A double wall whose outer line ends at a corner, with drills right behind it | Few turrets elsewhere, a gate, and on some maps an open road |
| `woods` | A base in a dense wood that reaches up to its wall | A gap behind trees |
| `cliffs` | A base in a bowl of cliffs with two passes | One pass has turrets but no wall, and there is a gap in the cliffs |
| `lakes` | A base on a tongue of land, with flamethrower turrets on the way in | The power plant stands outside the wall |
| `outposts` | A factory that lives from four mines far away, by belt and train | The mines are guarded very unevenly |
| `fortress` | A finished late base: a closed ring in depth with lasers, fire and robots | One side has a thinner wall and gun turrets only |
| `large` | More than 30,000 buildings behind one ring | Only for the cost of the mod, not for wars |

For each war the scene also records how long enemy units stood idle in the reach of a loaded turret, how many attacks hurt a building or came behind a line, and how the scouts fared. [`qa/compare_arms.py`](../../qa/compare_arms.py) reports each base by itself.

### 0.35 against the base game

Each number is the mean of 8 wars (seeds 17 to 24) on Nightmare and Factorio 2.1.28, without the model. The base game has no difficulty of this kind. The last column shows how much more 0.35 destroys, and in brackets the 95% interval of a bootstrap over the seeds. When the interval holds zero, the test cannot tell the two apart.

| Value destroyed | Base game | 0.35 | 0.35 against the base game |
| --- | ---: | ---: | --- |
| Starter | 1,776 | 2,341 | +32% (+14% to +60%) |
| Classic | 3,648 | 8,227 | +126% (+61% to +235%) |
| Corner | 620 | 5,800 | +835% (+691% to +1059%) |
| Frontier | 603 | 5,062 | +739% (+605% to +886%) |
| Woods | 445 | 3,301 | +642% (+257% to +1305%) |
| Cliffs | 1,490 | 5,596 | +276% (+112% to +668%) |
| Lakes | 1,070 | 7,858 | +634% (+335% to +1153%) |
| Outposts | 1,802 | 8,148 | +352% (+201% to +614%) |
| Fortress | 472 | 5,159 | +993% (+529% to +1608%) |

0.35 destroys more than the base game on all nine bases, and none of the intervals holds zero.

![Nine test bases from above, from a few machines with lone guns to a fortress behind rows of walls, with their walls and turrets marked.](gallery/bases.png)

![Bars for the base game and 0.35 on each of nine test bases: the value destroyed in a war, walls not counted.](gallery/comparison.png)

### The difficulties

The same wars on Easy, Medium and Hard, on two of the bases. The columns for the base game and Nightmare are those of the table above.

| Value destroyed | Base game | Easy | Medium | Hard | Nightmare |
| --- | ---: | ---: | ---: | ---: | ---: |
| Classic | 3,648 | 3,983 | 5,214 | 4,470 | 8,227 |
| Frontier | 603 | 1,121 | 1,199 | 2,380 | 5,062 |

On Frontier, the mean rises with every step, but Easy and Medium lie so near each other that 8 wars cannot tell them apart. On Classic, Medium and Hard destroy more than the base game, Easy may not, and 8 wars cannot put these three in an order. Nightmare stands out on both.

![Bars for the base game and for Easy, Medium, Hard and Nightmare on two test bases: the value destroyed in a war, walls not counted.](gallery/difficulties.png)

[`qa/war_comparison.py`](../../qa/war_comparison.py) writes the [data by base](gallery/comparison.json) and the [data by difficulty](gallery/difficulties.json) from the wars, also the value inside the walls, the turrets and the units lost.

### What the test does not show

- **We built the bases ourselves.** We tried to build them as players do, but they are nine bases and not yours.
- **We used the bases while we built 0.35.** We tried changes on them with seeds 1 to 16 and kept those that did well. The figures here come from seeds 17 to 24. We had played these seeds before the last changes as well, and looked for weak points of the mod in those wars, but we tried no change on them. The bases themselves are the same, and that may still favor 0.35 a little.
- **A script is no human player.** It does not hunt scouts, fight in person or change its plan.
- **Single wars swing widely.** On the same base one war can end with almost nothing lost and the next with thousands. Only the mean of many wars says something, and 8 are few: a small difference stays hidden.
- **One version of the game.** The wars of 0.35 ran on Factorio 2.1.28 only. On 2.0.77 we ran the scenes below and measured the cost, but no wars.
- **One change came after the wars.** A party that finds no way for 10 seconds now gets the map's own path price for a while. The wars, those with the model, the recorded pictures and the scenes in the engine are from the code just before it, the cost per tick is from the code after it. Where no party waits that long, the mod does the same as before. How many of these wars had such a wait we did not count.
- **One stage at a time.** Each war starts with a finished base and lasts 17 minutes. The test says nothing about games of many hours, Space Age or very large factories.
- **No model.** The model did not play in these wars. [With the model](#with-the-model) has wars of their own.

### With the model

We played the wars on Classic and Corner once more with Liquid d1-2B on the Windows host, on Nightmare and Factorio 2.1.28, from the same start saves (seeds 17 to 24).

| Value destroyed | Without the model | With the model | Difference |
| --- | ---: | ---: | --- |
| Classic | 8,227 | 7,624 | -7% (-16% to +1%) |
| Corner | 5,800 | 5,617 | -3% (-19% to +13%) |

**We could not show that the model makes the enemy more dangerous.** Both intervals hold zero. The host asked the model at most four times in a war, and in 13 of the 16 wars an answer changed what the rules would have done. Six of these 13 ended better for the enemy and seven worse. In two others the model chose what the rules would have chosen, and still these wars ended up to about 900 apart from those without it, because an answer comes a few ticks later than a rule. In the last one it was never asked, and it ended exactly as without it. With so few questions, 16 wars cannot tell its choices from chance.

No answer was late or invalid.

### A recorded war

![A test factory from above: walls, turrets and buildings that fell lie as wrecks on red ground, and orange lines show the recorded ways of the animals that came in.](gallery/breakthrough.png)

Of the 8 wars of 0.35 on Corner, this is the one in which the mod destroyed the most inside the factory. It is no typical one. [`qa/record_ways.py`](../../qa/record_ways.py) played it once more from the same save and wrote down where every animal went; it takes the recording only when the same buildings fall in the same ticks.

<details>
<summary>Run it yourself</summary>

Use Python 3.12 or later on Linux or WSL, with the official headless archive of the engine and the built game ZIP:

```sh
python3 qa/war_runs.py --engine factorio-headless_linux_2.1.28.tar.xz --package factorio-enemy-director_0.35.21.zip --output out/war-map --base all --arm base --arm alone --difficulty nightmare --seeds 17-24
```

- Keep the output folder. [`qa/compare_arms.py`](../../qa/compare_arms.py) sets the next version against it, on the same bases and seeds, and no war of the older version is played again: `python3 qa/compare_arms.py old=out/war-map new=out/war-next --pair old/alone new/alone`.
- `--base corner` plays one base. The option can be repeated, and `--base all` plays every one but `large`. Without it `classic` is played.
- `--difficulty nightmare` sets the difficulty of the mod. Without it that is Medium.
- `--nests 8` leaves 8 of the 24 nests of `classic`, spread over its four enemy bases: the war of a small colony.
- `--quiet` plays the war of a clean factory: no native group forms, and the colony has a full bank.

[`qa/war_bases.py`](../../qa/war_bases.py) checks that the bases work. Each one plays ten minutes without enemies:

```sh
python3 qa/war_bases.py --engine factorio-headless_linux_2.1.28.tar.xz --base all --seeds 1-8 --output out/war-bases
```

[`qa/war_comparison.py`](../../qa/war_comparison.py) compares the mod and its difficulties with the base game for the pictures, and [`qa/compare_arms.py`](../../qa/compare_arms.py) gives the gains with their intervals. [`qa/war_figures.py`](../../qa/war_figures.py) compares the mod with and without the model. [`draw_figures.py`](draw_figures.py) draws the images. [Which script writes which data](gallery/Captions.md#drawing-them-again)

</details>

## Cost per tick

We measured 0.35 on our test base Large, on Nightmare and without the model. Large has more than 30,000 buildings and twelve enemy bases around it. One save was played four times without and four times with the mod, by turns, for 30,000 ticks each. The table shows the means of these runs. The script was then timed in a run of its own. The PC was not idle meanwhile, so all times may be a little high.

| ms | Factorio 2.0.77 | Factorio 2.1.28 |
| --- | ---: | ---: |
| Whole update without the mod | 2.1 | 1.9 |
| Whole update with the mod | 2.7 | 2.3 |
| Regular work of the script, per tick | 0.23 | 0.22 |
| Its event handlers, per tick | 0.03 | 0.03 |
| One step of the regular work, mean | 3.4 | 3.3 |
| One step in twenty takes at least | 9.5 | 9.1 |
| Longest step | 23 | 26 |

The script does its regular work in one step every 15 ticks. The first row of the script spreads it over all ticks. The handlers answer the game's events, such as hits, deaths and births. The whole update holds all that the mod brings: its script, the units it leads with their paths, and what they do to the factory. At 60 UPS a tick has 16.7 ms.

![The time of the mod's script on a large test factory, and bars for the time of a whole update without and with the mod on two versions of Factorio.](gallery/performance.png)

[`qa/mod_cost.py`](../../qa/mod_cost.py) measures the cost on a base of the war map, `large` unless `--base` names another. Run it on a quiet machine:

```sh
python3 qa/mod_cost.py --engine factorio-headless_linux_2.1.28.tar.xz --package factorio-enemy-director_0.35.21.zip --seed 1 --difficulty nightmare --output out/mod-cost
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
| `stock_looks`, `joint_strike` | When the clutches leave: of those that go alone one in each update, and those of several bases for a joint strike. |
| `wave_targets`, `outpost`, `target_order` | Where a wave goes and what it attacks first. |
| `woods` | What a wood costs a wave, and the barer way through it. |
| `wave_staging`, `attack_chain`, `focus_fire` | The place before the defense, front and support, one turret after another. Also what a front does that stands or waits under fire. |
| `fire_arc`, `turret_cover` | Which ground a turret covers: a flamethrower turret only the side it faces, a gun or laser turret all around. |
| `dig` | The way in through a closed line: the fastest one, how wide it must be, and what is closed. |
| `route` | The way round the end of a line: the least exposed way, the cap of twice the direct way, the crossing where the fewest turrets fire. |
| `focus_way`, `killing_ground`, `fire_weight` | The front row first, the dead behind the same turrets, a turret counted by its damage. |
| `breach`, `line_crossing` | The hole, the call, and the way inside. |
| `traps`, `probe` | What a base avoids, and how it looks again. |
| `composition`, `role_table`, `role_fairness`, `role_spawners` | The optional role units, their mixes, their limits and the startup setting. |
| `wave_questions` | What the model is asked, and the rule when no answer comes. |
| `nest_defense` | How a nest is defended, and how a fight that lasts calls the nests around: who comes, how many, and who stays. |
| `native_economy` | The pathfinder price by difficulty and engine, that the map's own value comes back, and how long it holds for a party in woods. |
| `wave_log`, `wave_log_waves` | The wave and trail log of the support report: bounds, order and size. |
| `trail`, `perimeter`, `wall_walk`, `way_home`, `lost_routes` | The scout on the pollution trail, along a line, past trees and rocks, on its way home, after losses and after trails that led nowhere. |
| `scout_report`, `vanished_cards`, `lure` | What scouts and waves report as gone, and the decoys. |
| `led_astray` | A scout that the game leads round a wood toward a turret, and one that falls behind its group. |
| `ask_neighbours` | When a base asks the bases around for an open target, who answers, what comes along and what stays out. |
| `messenger`, `relay`, `book_turrets`, `compat_rules` | How a messenger walks and what it carries, which turrets a base keeps, and which updates let it forget. |
| `recon_ledger`, `scout_stock`, `wave_economy`, `difficulty_order` | Budgets for scouting, scouts and waves, and that a harder colony is never the poorer one. |
| `colonies` | The jobs of the colonies, the way of their parties round known turrets, and supplies when one way is closed. |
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
| `engine-calls` (`priors`, `arcs`) | The damage a wave expects from each turret against what the turret does, and the side to which units see a flamethrower turret face against where it really fires. |
| `takeover-probe` | Taking over a native attack group works as the mod needs it. |
| `scout-loop` | A scout follows the trail, searches a line, finds a gap of 30 tiles, goes round a new turret on its way home and reports. |
| `real-pollution` | Coal boilers pollute the air on their own, with no pollution put on the map by the scene. The nests that the plume reaches become scent origins, hatch their own scouts and send one on the trail, and the base learns of the boilers. |
| `nest`, `wounded-escort` | Groups defend a nest and bring the wounded home. |
| `target-choice`, `purpose-targets` | Which building a group attacks first. |
| `tech-progression`, `roles` | Role units hatch only when they are on, and only when your force can build a turret against them. |
| `migration-030`, `mod-removed` | A save of 0.20, 0.32, 0.33 and 0.34 goes on in this version, with 0.34 also from a wave at a closed wall, and a save goes on without the mod. |
| `engine-calls` (`round`, `half`, `blind`, `aside`) | A wave goes round the end of a line its base knows, and what it does with a line its base knows half or not at all. |
| `engine-calls` (`corner`, `corner_blind`, `corner_stage`, `corner_march`) | A closed double wall with drills behind it. A wave digs its way in, whether its base knows the turrets, only the drills or nothing at all. The drills and the turrets have to fall. |
| `engine-calls` (`corner_panels`, `corner_solid`) | The same with solar panels in the line, and as the line. |
| `engine-calls` (`woods`) | A wave comes through a wood to a mine behind it, with enough of its units left. |
| `engine-calls` (`works`, `works_walled`, `works_panels`) | A wave inside an open factory razes on. Where a closed ring stands round its target, it digs. |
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
