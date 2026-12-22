# AI Enemy Director gallery

The first eight images are for the mod portal, in this order. `results.json` and `breakthrough.json` are written by `qa/war_figures.py`, `versions.json` by `qa/war_versions.py`.

**How an attack is made.** A drawn scene, not a recording. A scout walks along your line, outside the reach of every turret it sees, and carries its report home: turrets, gaps and targets. The colony saves credits, more of them where your pollution reaches its nests, and hatches units to fill up the wave. The wave forms up outside the reach of the turrets its base knows and strikes at one point. When the line breaks there, the hole calls the other waves nearby.

**A breakthrough.** The test run of 0.30 in which the mod alone destroyed the most inside the factory. It is the strongest of 100 runs, not a typical one: in half of them the factory lost nothing inside. The map shows the test factory as its plan lays it out. Orange ground marks every building, turret and piece of wall that fell in the run, and the orange ways follow what fell inside, in its order. The animals are drawn in; their places were not recorded. The base game, from the same start save, destroyed nothing inside this factory. [Plotted data](breakthrough.json)

**Round the end of the wall.** One wave, recorded on a test map in Factorio 2.1.25. The wall with its gun turrets ends 49 tiles south of the straight way, and the test gives the base the sightings of every gun. The wave of 24 medium biters walks round the end, never comes within 25 tiles of a gun and takes the target behind the line. No unit died, and nothing of the line was damaged. A wave whose base has not seen the end attacks head-on. The orange way is the recorded middle of the wave; the place of each biter around it is drawn in. [Plotted data](round-the-end.json)

**The mod against the base game.** {{WAR_RUNS}} test wars of 17 minutes for each bar, on Factorio {{WAR_ENGINE}} from the same start saves, without the model. Shown are the value destroyed, the part of it inside the factory, and the turrets destroyed. The grey line is the base game: the difficulty is a setting of the mod, so the base game has one value for all three. Value is counted in raw resources. The thin lines are 95% intervals. [Plotted data](versions.json)

**The scouting loop.** One scout's trip, recorded on a test map in Factorio 2.1.25. The scout leaves its nest along the rising pollution, shown as red ground, and meets a line of gun, flamethrower and laser turrets. The blue area is the reach of all of them together. It walks along the line without ever entering it, finds a gap of 30 tiles, sees a solar panel through it and walks home along its own trail, the dashed line. Its report ties the panel to the gap, so a wave on the panel goes through the gap. To stop this, close every gap of 24 tiles or more and the open ends of the line, and keep buildings out of a scout's sight. [Plotted data](scouting-loop.json)

**Seven roles, five tiers.** Off by default; only the scout is always there. Each role has its color, and the animals stand in their true sizes, from the Small tier to the Nightmare tier. The colors, sizes, reaches and resistances come from the mod's own table; what a role resists by 30% or more and what hurts it extra are those of the Big tier. The scout has neither, and any turret kills it. The icons stand for bullets, lasers, fire, explosions and electricity. No unit is immune to a turret, and none outranges a laser turret. [Source](../../../mod/campaign/roles.lua)

**Who decides?** The mod's rules decide everything. With the Windows host, the small local model Liquid d1-2B may answer two questions: where a wave strikes, and what a group that defends a nest does. The rules apply when it is off, late or wrong. The four scenes are drawn, not recorded.

**What it costs a megabase.** Measured with 0.30 and not again since. On the left, the regular work of the Director's script over 30,000 ticks, without its event handlers. On the right, the time of one whole update on a community megabase that makes about 3,000 science packs a minute, without the host: four runs of 3,600 ticks each without and with the mod, taken by turns, on Factorio 2.0.77 and 2.1.25. The mod with the model was not measured on this factory. [Plotted data](performance.json)

## Only in the documents

**The way home.** One scout's way home, recorded on a test map in Factorio 2.1.25. The test places an unarmed gun turret 20.7 tiles from the scout, inside the 26 tiles it keeps from a gun. The scout backs out along its trail. The test then puts it back where it started, as a scout that lags behind its group would stand, and the picture begins there. It walks on, goes around the gun at least 27.8 tiles away and delivers its report. [Plotted data](scout-way-home.json)

**Three ways to play.** Measured with 0.30: base game, mod alone and mod with the model, 50 runs of each on Factorio 2.0.77 and 2.1.25, all from the same start saves. Shown are the value destroyed inside all walls and in all, the runs in which the factory's line was broken, and the value lost inside the walls over time. Value is counted in raw resources. The thin lines are 95% intervals. The test is one kind of factory in 25 layouts, at one stage of the game. [Plotted data](../results.json)

## Drawing them again

Install Pillow and [`lupa`](https://pypi.org/project/lupa/) for Python and run `python docs/publication/draw_figures.py --game-dir "PATH/TO/Factorio/data"`. The ground, the buildings, the animals, the font and the window frames are Wube Software's and come from the installed game, which is only read. The ways, places and figures come from the data files here and from the mod's own tables. [Figure source](../draw_figures.py)
