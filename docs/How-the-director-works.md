# How the Director works

In the base game, pollution raises attack groups, and each group walks at your factory on its own. The Director leaves the raising to the game and takes over what comes after: when a group leaves, where it strikes, what it attacks first and what the others do when it opens a hole. It uses only what the colony's own units have seen. A nest measures the pollution in the chunks around it, because a nest absorbs what reaches its own chunk, and nothing else is read from the map.

## A wave, step by step

**1. It gathers at home.** The game forms attack groups from pollution as always. On Nauvis the Director takes over each one, except the parties that go out to build new nests. A group smaller than about four fifths of its base's wave size waits at its nests, and the next groups and the units the colony hatched join it. The wave size grows with evolution, and never above the map's own limit for groups:

| | Easy | Medium | Hard | Nightmare |
| --- | ---: | ---: | ---: | ---: |
| Wave size at evolution 0 | 8 | 12 | 16 | 20 |
| Wave size at evolution 1 | 32 | 48 | 64 | 112 |
| Longest wait at home | 1.5 min | 3 min | 3 min | 2 min |

An open hole in reach ends the wait at once. [Waves](../mod/campaign/waves.lua)

**2. It chooses a target.** An open hole nearby comes first. Next come outposts that lie apart and have no turret cover. After that, the base looks at all areas it knows and takes the one with the fewest turrets seen on the way and the fewest recent losses. A known gap makes an area more attractive. A sighting counts for ten minutes. A base that has seen nothing sends its wave along the pollution. [Targets](../mod/campaign/wave_targets.lua)

**3. It strikes one point.** The wave walks to a place just outside the reach of the turrets it knows, round the others on its way. From there it goes straight, by the left or right flank, through a known gap, or round the end of a line. It attacks the turrets that cover its way one after another and leaves the rest alone. Tough units go in front, spitters follow behind them. [Order of targets](../mod/campaign/target_order.lua) · [Front and support](../mod/campaign/wave_chain.lua)

![A recorded wave on a test map: it walks from its nest round the open end of a wall with gun turrets, stays out of their reach and takes the target behind the line.](publication/gallery/round-the-end.png)

**Round the end of a line.** When its base has seen where a line of turrets ends, a wave walks round that end instead of along the outside of the line under fire. It searches a way on a grid of 16-tile cells and takes the one that enters the fewest turret reaches. A way that stays free of every reach is taken if it is no more than twice as long as the direct one. Otherwise the wave crosses where the fewest turrets fire. A wave that has set out re-plans when a turret it did not know comes into view. A hole that the base knows keeps its rank before such a way, unless the base has seen an open end of the line. [Route search](../mod/field/route.lua)

Two limits. A wave whose base knows nothing of a line still attacks it head-on, and the next wave then knows it. The search reads turrets, not walls: a wall without turrets can still stand on the way. The pathfinder then leads the units round it or through it, whichever costs less (see [Rocks and walls](#rocks-and-walls)).

**4. It does not turn back.** A wave fights until it is dead or nothing is left around it that it can attack. If your repairs outrun its damage, it gives that target up and takes the next one.

## When the line breaks

**The hole.** When a turret, a wall or a gate falls in sight of a wave, the spot is recorded as a breach. The wave that opened it goes in if at least half of it is left, it has two units for each turret seen at the hole, and no more than one of them covers the way through. Otherwise it widens the hole first, towards the side with fewer turrets.

**Through the hole.** A wave crosses a hole in a wall where the wall is open, and a gap between turrets at its middle. It forms up out from your line, on ground its biggest unit can stand on, with every unit 8 tiles outside the reach of the turrets it knows around the hole, or 48 tiles out if no place is that clear, and crosses from there. If its way along your line runs through turret fire, it first goes farther out. The group walks its centre all the way to each of these places, so its spread does not eat into the margin.

**The call.** Waves of any base nearby are called to the hole, also those that wait at home. The radius is 96 tiles on Easy, 128 on Medium, 160 on Hard and 192 on Nightmare. Each base calls at most once every ten seconds. The called waves widen the hole or go through it.

**Inside.** A wave that is behind your line answers no more calls. It goes from building to building: those without turret cover first, and among them power, then factories that make ammunition, weapons or turret fuel, then other running machines. When nothing is left that it can take, it walks home.

![A factory map from a test run: the line falls on one side, and the buildings behind it fall in the order in which the waves reached them.](publication/gallery/breakthrough.png)

**Afterwards.** The hole stays a weak point in the base's notes for ten minutes. A wave that comes home alive through it keeps it there longer. A turret rebuilt in it or a wall seen closed ends it. [Breaches](../mod/field/breach.lua)

## What a base remembers

- **Deaths.** The colony counts where its units die, in squares of 32 tiles. Half of the count fades every five minutes, so a killing ground is avoided for a while.
- **Traps.** A hole where a wave lost at least half of its units and destroyed nothing behind it is a trap. So is a hole from which a second wave did not come back. No wave is sent there any more. The base forgets a trap only when a wave comes back alive after destroying something there, or when a unit sees that its turrets are gone. [Traps](../mod/field/traps.lua)
- **Failed mixes.** When one kind of wave fails twice in a row at a place, the base sends another kind there. [Composition](../mod/campaign/composition.lua)
- **A second look.** On Medium and above, a scout can look again at a place where a wave was lost.
- **Shared notes.** Nests within 32 tiles of the first one form a base, up to 16 nests. They share one notebook, so a report survives the nest that sent the scout. [Bases](../mod/field/bases.lua)

With **Use past experience** on, a base also looks for new sites where power lines led to one before, comes back at the time of day when a machine had no power and stops searching for single radars.

## Scouts

![A scout's recorded trip on a test map: it follows the pollution to a turret line, walks along it out of reach, looks through a 30-tile gap at a solar panel and walks home.](publication/gallery/scouting-loop.png)

**A stock of scouts.** The pale scout biter sees 40 tiles, is fast, does no damage and never joins an attack. Scouts hatch, two at a time, at the nest that your pollution reaches most, and that nest keeps a small stock of its own. Where no nest smells any pollution, scouts hatch at the nest they roam from (see below). [Scout stock](../mod/campaign/brood.lua)

**Along the pollution.** On Medium and above, scouts walk in legs of 32 tiles towards more pollution, for up to 12 legs or about 380 tiles. Easy has short trips only. [Trail scouting](../mod/field/trail.lua)

**Along your walls.** A scout plans every leg at least 8 tiles outside the reach of each turret it has seen. When no way forward is safe, it has found a defended line. It follows the line and looks for a weak point: a stretch of at least 24 tiles that no seen turret's reach comes within 8 tiles of, or a building that no seen turret covers. Between two gun turrets that means more than about 76 tiles; between two laser turrets, about 88. A scout that sees 64 turrets or more at once cannot tell where the line ends and turns home.

**To the end of the line.** Where a line ends, the scout goes round it, sees the open ground behind it and files the end in its base's notes. A far end can take several trips: a trip that ran out of time notes where it stopped, and the next one goes on from there. The scouts of our tests found the ends of lines up to about 200 tiles from a nest in up to five trips. Not found: a line that a lake cuts, and a line more than about 200 tiles from every nest. A filed end expires after ten minutes, like a gap.

**Where there is no pollution.** When no nest of the map smells any pollution, one scout at a time walks straight out from a nest, in each of eight directions in turn. Where a scout reads pollution on the way, it becomes a normal trail scout from there. It starts after 60 minutes of the map on Medium, 30 on Hard and 15 on Nightmare, and walks out 192, 288 and 384 tiles. Easy does not do it. On Hard and Nightmare, a base that learns of a factory this way attacks it. Medium only scouts. The map setting **Exploring beyond your pollution** is a ceiling above this: **Scouts and attacks** (default), **Scouts** or **Off**.

**Home again.** The scout turns home when its time runs short, when it is hit or when it has seen an unguarded building worth an attack. A single cheap building does not send it home early. It reports at the nearest living nest of its base. [Scout reports](../mod/field/intelligence.lua)

**Lost scouts.** A base that loses a scout avoids the direction it was sent in for five minutes. After two losses in similar directions, the next scout can come with up to four escorts.

<details>
<summary>Trail scouting in detail</summary>

- **Start.** The most polluted nests with a scout in stock take turns. A nest on an island or on a shore that water closes sends no trail scouts.
- **Direction.** At each stop the scout compares the pollution where it stands with five points 32 tiles ahead, all within its sight. Two legs without a rise end the way out. At water it follows the shore.
- **Caution.** The scout checks its walk from where it really stands, out and home. When a new turret comes into sight, it stops and plans again. When every direction has a recent loss, it keeps 16 tiles from turret reach instead of 8.
- **Searching a line.** It moves in steps of 16 tiles, up to eight to each side, towards more pollution first.

![A scout's recorded way home: a gun turret appears 20.7 tiles from it, inside its 26-tile margin. It backs out, goes around the gun at least 27.8 tiles away and reaches its base.](publication/gallery/scout-way-home.png)

</details>

## Nests help each other

A nest that is attacked defends itself with its own units. When the fight lasts, the nests around help. A fight at a base counts once its hits span two seconds, and a single shot in passing calls nobody. Each nest around that is not under attack itself sends the units it has above its garrison, the nearest to the fight first, as a party of its own. The units of a clutch that was bought for an attack stay. The party walks to the fight, attacks around it as long as it goes on, and then walks home. Its units are free units of their nest again.

| | Easy | Medium | Hard | Nightmare |
| --- | ---: | ---: | ---: | ---: |
| Bases that help | none | its own | within 96 tiles | within 160 tiles |
| Nests that send units, at most | - | 2 | 4 | 6 |
| Units, at most | - | 8 | 16 | 32 |

A wave that gathers at a base in this radius comes too, and walks back afterwards. A nest also answers a turret, artillery turret or artillery wagon that shells it from more than 36 tiles away, even though no unit sees it: that turret becomes a target of the base, one at a time for each base, for a minute after its last shot. Nobody is sent into a sector where half as many as would come have died lately. Helping costs no credits and no front. [Nest help](../mod/campaign/nest_help.lua)

Help from far away is slow: a party from 160 tiles needs well over 1,600 ticks, and a nest that falls within seconds is gone by then.

## Rocks and walls

The map setting **Let enemies walk round rocks and walls** (on by default, Medium and above) raises the price that the game's pathfinder pays for going through a rock or a building. A unit then walks round them when the way round is not too long, instead of chewing through. The price is 30, 100 and 300 on Factorio 2.1 for Medium, Hard and Nightmare, and 100, 300 and 1,000 on 2.0, which needs about three times as much for the same detour; Easy keeps the map's own price, 10 in the base game. With these prices units walk round up to about 64, 160 and 300 tiles of wall. A closed ring of walls is still attacked.

The price is a value of the map, and it applies to every enemy unit, those of other mods too. The Director never goes below the value that the map had, and it yields to another mod or an admin who changes it. Switching the setting off, turning the map rules off or playing on Easy gives the saved value back. If you remove the Director while the setting is on, the price stays in the map; switch it off first. [Native economy](../mod/campaign/native_economy.lua)

## Role units

A colony hatches units to fill up its waves, paid from its wave credits. They are what its nests hatch anyway: the biters and spitters of the base game at the current evolution. Only the scout is a unit of this mod.

Six more role units are ready but **off**. In our own test on 24 factories, the attacks with role units destroyed about as much as those without them. If you set **Role units** to **On** in the startup settings, the colony picks a mix for the place: against a line of turrets, for an open site, against lasers, against flamethrowers or along a shore. After two failures there it takes another one. Ordinary nests then hatch role units too, at half the share with **Reduced**.

![The seven role units with their colors in five tiers, what each one does, and which damage each is strong or weak to.](publication/gallery/roles.png)

- Each role has five tiers: Small, Medium, Big, Behemoth and Nightmare. They come with evolution 0, 0.2, 0.5, 0.9 and 0.95. The Nightmare tier exists only on Nightmare difficulty.
- No resistance is above 70%, so every turret hurts every unit.
- The artillery spitter reaches 16 to 22 tiles, less than a laser turret with its 24. A ranged unit comes only when your force can build a turret that outranges it by two tiles.

[Roles](../mod/campaign/roles.lua)

## Budgets

The colony pays for the units it hatches and recruits with wave credits. Scouting has slots and credits of its own, so it never takes the place of an attack. The colony gains one recon credit every 30 seconds. A scouting trip costs one, and a clutch of two scouts costs two.

| | Easy | Medium | Hard | Nightmare |
| --- | ---: | ---: | ---: | ---: |
| Fronts at once, defending nests included | 1 | 1 | 2 | 3 |
| Scouting missions at once | 1 | 2 | 2 | 3 |
| Recon credits held at most | 4 | 6 | 8 | 10 |
| Smallest scout stock | 1 | 2 | 2 | 3 |
| Scouts on the pollution trail | no | yes | yes | yes |
| Rest after a heavy attack of its own units | 120 s | 90 s | 60 s | 30 s |

The groups that your pollution raises cost no credits and are not limited by fronts. A defence of a nest takes a front but costs no credits. The Director leads it from Medium up; on Easy the units of an attacked nest fight on their own. [Wave budget](../mod/campaign/wave_budget.lua)

**The economy by difficulty.** The map settings `fed-wave-*` hold the base values, and the difficulty scales them. The table shows the factors and the result at the default settings. A colony below evolution 0.2 grows into the factors, so that the first hour is not flooded.

| | Easy | Medium | Hard | Nightmare |
| --- | ---: | ---: | ---: | ---: |
| Credit income per half minute | 2 | 2 | 3 | 8 |
| Most that pollution adds | 12 | 12 | 18 | 36 |
| Bank | 180 | 180 | 270 | 360 |
| Units hatched at most / clutches | 96 / 8 | 96 / 8 | 144 / 12 | 180 / 16 |
| Least clutch, share of the target wave | 1/2 | 1/2 | 3/4 | all |
| A ready clutch goes without a native group after | 10 min | 10 min | 1 min | 20 s |
| A base buys only for a target it knows | no | no | yes | yes |

On Hard and Nightmare, a base that knows a target starts a cycle of its own, saves for it and attacks without waiting for a group that your pollution raised. On Nightmare the colony saves for two bases when both wait for a clutch. Bases that are ready together set out so that they strike at about the same time, each from its own side, as many as fronts are allowed. After such a strike the colony rests for a minute instead of 30 seconds. A base that knows no target buys nothing, and its clutches stay at its nests as a reserve. On Medium and Easy nothing of this changes. [Economy](../mod/campaign/wave_budget.lua)

## Rules and the model

![A table of four questions: the mod's rules answer all of them, and with the host the model d1-2B may answer two.](publication/gallery/decision-roles.png)

The rules of the mod play the whole game. The Windows host adds one model, Liquid d1-2B, which is asked two questions:

1. **Where does this wave strike, or does it wait?** The game asks once, when the wave stands before your defense. The list of answers holds only targets that its base has seen. Another target is on it only if the base knows of no more turrets and losses there than at the one the rule chose. A wave can wait only while another wave is on its way to it. [Wave questions](../mod/campaign/wave_decisions.lua)
2. **What does a group that defends a nest do?** It can go on, wait outside the fire or bring its wounded home.

A wave waits five seconds for its answer at most. When an answer is late or no longer fits the situation, the rule decides. How a wave attacks, what it does at a hole, what the colony hatches, where scouts go: all of that is rules. [Reply checks](../mod/inference/map_session.lua)

Why so little? Earlier versions gave models more to decide, and our tests did not show a more dangerous enemy for it. Today's models are not yet good enough to replace very well written scripts. The one that stays is there so that it can be tested further. [What the test shows](publication/Testing.md#the-war-map-three-ways-to-play-the-same-game)

<details>
<summary>Where the model runs and what is shared</summary>

The host runs the model on your PC and sends its choices into the shared game, so all players see the same groups and orders. Observations of the game stay on the host PC. An admin can choose **Save support report** to see the questions asked, answered and late and the scouting trips. The report also lists the newest 16 waves with the target each took, the other targets it weighed, the way it walked, what happened on the way and why it ended, and the newest 16 trail trips with where they went and why they turned. Coordinates are rounded to tiles. [FAQ: data](publication/Portal-FAQ.md#what-data-leaves-the-computer)

</details>
