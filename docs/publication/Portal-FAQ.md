## Do I need the AI model?

No. The mod is complete without it: its own rules gather the waves, choose the targets, find the holes and send the scouts. The tab **Model and help** then says **No model connected**, and nothing is missing.

A host program for Windows adds one small model, Liquid d1-2B. It may answer two questions: where a wave strikes, and what a group that defends a nest does. In 16 test wars with 0.40 it was asked at most five times a war, and we could not show that it makes the enemy more dangerous. It stays in the mod so that it can be tested further.

## What is new in 0.41?

- **The enemy adapts to your weapons.** What kills its waves teaches a base. Every animal of its next waves resists the damage that your defense there deals: up to 90% on Nightmare, 80% on Hard, 50% on Medium and 25% on Easy, and less the more types of damage you use. See "How does the enemy adapt to my weapons?".
- **It grows with your factory.** From 30 chunks with buildings on, more land means more waves, more scouts and more animals. There is no upper end: at 2,500 chunks the enemy is 25 times as strong on Nightmare and 3 times on Easy. See "How does the enemy grow with my factory?".
- **Biters and spitters in five sizes, and the scout.** The Nightmare biter is new. The special units of before (tank, runner, swarm, artillery, laser- and fire-resistant) and their startup setting are gone.
- **Waiting animals do not stand in a block.** They spread out around their nests, and waiting waves walk about. A few animals wait for company before they go at a line they cannot beat.
- **Commands for admins.** `/enemy-director` tells the state and gives orders: attack a place, hunt a player, send a scout, pause, give credits and more. See "Which commands do admins have?".
- **Space Age, Quality and Elevated Rails** are named as optional mods. The Director plays on Nauvis with each of them.
- **New settings.** **Adapt to your weapons** and **Enemy grows with your factory**, both on. The new tab **Resistances** also lets you set the highest resistance for each difficulty.

[Full changelog](https://github.com/Davidoo1709/ai-enemy-director-WIP-/blob/main/mod/changelog.txt)

## What does the window show?

The button with the mod's symbol opens it. It has four tabs.

- **Overview**: what the colonies do now, how much they have saved for the next attack, how many waves and scouts are out, how many animals grow in the nests, and the last four attacks with their target and how they went. Only admins see this. Other players see whether the Director is on, the difficulty and the state of the model.
- **Settings**: the difficulty, exploring, the minute of the first attack and seven options. Only admins can change them.
- **Resistances**: the tick that turns the adapted enemies on and off, and a table with the highest resistance for each difficulty, against one, two, and three or more types of damage. A green light marks the difficulty in use. Only admins can change them.
- **Model and help**: the state of the model, the steps to add it, the combat test and the support report.

## What does an attack look like?

A small group waits at its base until it is a real wave. The wave goes where its base saw the weakest defense, stops out of its reach and takes down the turrets that cover its way, the front row first. If its base has seen the end of a line of turrets on the way, the wave walks round that end. A few hits on the way do not turn it. When it loses too much, all of it attacks what holds it.

Where a closed line stops the wave, it looks for the fastest way in and tears a gap into the wall. If that brings no headway, it tries once more at another place. If the second way fails too, it attacks what it can reach around its target. If that brings nothing, it takes another target or goes home.

When a wall or turret falls in sight of a wave, or the turrets go dark because it cut their power, waves nearby are called there. Inside they go for buildings without turret cover, power and running production first, and search on when nothing is left around them. The hole stays a target for ten minutes, or until an alien sees it closed. A hole that only killed them is a trap, and their base avoids it until one of its units sees that the guns there are gone. [The steps in detail](https://github.com/Davidoo1709/ai-enemy-director-WIP-/blob/main/docs/How-the-director-works.md#a-wave-step-by-step)

## Do the aliens come after me?

From Medium on, yes. When a wave meets you on foot and can reach you, some of its animals go after you: up to 8 on Medium, up to 24 on Hard and Nightmare. The others go on with the attack. No wave is sent out for you, and once you are in a vehicle or have got away, the hunters go back to their wave. On Easy no wave hunts players. In all difficulties the animals still bite what shoots at them, as in the base game.

On Hard and Nightmare the colony also notices when you attack a nest for longer. Bases farther away that know a target can then strike at your factory while you are gone, at most once in five minutes.

## How do I hold the waves off?

- Mix your defenses. Against one type of damage the enemy resists the most.
- Guard every side. The waves go where their base saw the weakest defense, and a line that stops in the open is a way round.
- Back your walls with turrets, and put some behind the wall, too. A closed wall alone only costs a wave time.
- Keep power and ammunition flowing. Turrets that cannot fire stop nobody.
- Repair a hole at once. Until then, every wave nearby is on its way to it.
- Cover your outposts.
- Catch the scouts. The colony attacks what its units have seen.
- Build on no more land than you need, if the growth of the enemy is on.

## How does the enemy adapt to my weapons?

When a wave is beaten, its base learns which type of damage killed it: from the survivors, or, when nobody came back, from the turrets it knows on the way. Every animal of its next waves resists what your defense there deals, more with each step: 25, 50, 70, 75, 80 and 90%. If you use guns and lasers, each animal resists both. The rest of it is as before: look, health, speed and damage. Its name says what it resists, such as "Big biter (resists physical 80%, laser 80%)" or "Big biter (resists all damage 75%)".

| | Easy | Medium | Hard | Nightmare |
| --- | ---: | ---: | ---: | ---: |
| Highest step against one type of damage | 25% | 50% | 80% | 90% |
| Against two types | 25% | 50% | 70% | 80% |
| Against three or more | 25% | 25% | 50% | 75% |
| Beaten waves until the first step | 6 | 3 | 2 | 2 |
| Beaten waves until the highest step | 6 | 6 | 6 | 7 |

- **Every step takes fewer beaten waves than the one before,** so a defense of one kind fails faster and faster. But a base climbs one step after the other, so you see it coming: the highest step takes almost four minutes on Nightmare and almost ten on Hard, at the least. On Hard and Nightmare the bases that a messenger reaches learn from each other, so there it goes quicker still.
- **A new weapon works in full at first.** The base has to learn it from beaten waves: when it does 15% of the killing at a place, the base begins with it, and from 50% on (or the highest step, if that is lower) its waves resist it as well. The one exception: against three types and more the animals resist all damage, so also a fourth type that is new.
- **It goes by damage types and not by names.** In the base game these are physical, laser, fire and explosion, and Space Age adds electric. Types that a mod adds count as well, if a turret or ammunition deals them. Against a rare pair of types from mods the animals resist all damage instead of the two.
- **It is bounded.** The table holds for every wave that hatches or sets out. An animal that already resists more keeps it until it dies. Small animals never resist more than 50%. More than 50% comes only while you can build a turret that deals another type.
- **Bullets and lasers** also lose a small fixed part of each hit, except at the highest steps.
- **A base remembers** the last eight beaten waves, however long ago they were. A changed defense is answered anew once new waves have died at it.

A turret with a manual target list that ignores everything else does not fire at the adapted animals. Select it and run `/enemy-director-target-families`, or bind **Include enemy variants in selected turret priorities**. It adds them behind your own priorities.

## How do I beat adapted enemies?

Mix your defenses. A second kind of turret at the same place works in full until the base has learned it. After that every animal resists both, but less: on Hard and Nightmare the highest step falls from one type to two and again to three, on Medium with the third. On Nightmare a quarter of the damage gets through at three types, a tenth at one. A type counts from 15% of the dead at that place on, so a few turrets of another kind that hardly hit anything change nothing. Research on damage still helps, because the resistance takes a share of the damage after your bonuses.

## How does the enemy grow with my factory?

The mod counts the chunks of Nauvis, 32 by 32 tiles each, with at least one building of yours. Every building counts, also a single rail or pole. Vehicles, robots and blueprints do not. The count goes round the map all the time, on a large map in a few minutes.

| Chunks built on | Easy | Medium | Hard | Nightmare |
| ---: | ---: | ---: | ---: | ---: |
| 30 or fewer | 1 | 1 | 1 | 1 |
| 100 | 1.4 | 1.7 | 2.0 | 2.4 |
| 300 | 1.8 | 2.6 | 3.8 | 5.3 |
| 1,000 | 2.4 | 4.4 | 7.6 | 13 |
| 2,500 | 3.0 | 6.4 | 13 | 25 |
| 5,000 | 3.6 | 8.6 | 19 | 41 |

So many times as much the colonies earn and save, and so many times as many animals, clutches, fronts and scouts they may have. It goes on in the same way beyond 5,000 chunks. The size of one wave stays as it is. What you hold grows with your land, but the line around it grows more slowly, so on Hard and Nightmare each piece of your line is pressed harder the more land you take.

From twice the strength on, the bases of Hard also strike together, and those of Hard and Nightmare strike one place with one plan. The rest after a heavy attack comes later and is shorter.

**Where it ends in practice.** The rule has no upper end, but the map has: the colonies need nests, targets they know and time to send the waves out. We played it on one large factory and not on every size. See "What does it cost in UPS?".

## Can I change the resistances or turn them off?

Yes, an admin can do both during play, on the tab **Resistances** of the mod's window.

- **Turn them off:** take away the tick at **Adapt to your weapons**. No new adapted animals come, and those that live stay as they are.
- **Change them:** the table has a field for each difficulty and for one, two, and three or more types of damage. Choose 0, 25, 50, 70, 75, 80 or 90%. There is nothing between these steps. With 0% nothing resists in that case. The tooltip of a field tells its default.

Only the row of the difficulty in use counts, and the green light marks it. The same twelve values stand in Factorio's Mod settings for the map.

## How do I turn the growth off?

Switch off **Enemy grows with your factory** on the tab **Settings** of the mod's window. An admin can do that during play. The enemy goes back to the strength of the difficulty, and animals that have already hatched stay.

## Which commands do admins have?

`/enemy-director` alone lists them.

| Command | What it does |
| --- | --- |
| `status` | Tells what the colonies do, their credits and the waves that are out |
| `credits N` | Gives the colonies credits, or takes them away with a number below 0 |
| `attack [place]` | Makes the building nearest to the place the first target of the nearest bases |
| `hunt PLAYER` | Marks a player on foot for 10 minutes and lets the nearest bases strike where he stands |
| `scout [place]` | Sends the next free scout to look at the place |
| `pause MINUTES`, `resume` | Holds back the Director's own attacks and scouts, and ends that |
| `calm` | Lets the colonies forget their targets and what killed them, and empties the bank |

A place is a map tag, two numbers, or nothing for where you are. All admins read each order that was carried out. The groups that your pollution raises keep coming in a pause. [All details, and the functions for other mods](https://github.com/Davidoo1709/ai-enemy-director-WIP-/blob/main/docs/Commands.md)

## What do the scouts see?

The pale **scout biter** is fast and never joins an attack. It has a small bite, so that it can free itself where walls shut it in. It sees turrets from 100 tiles away, the machines, power plants, labs, roboports and large poles of a factory from 80, and everything else from 40. It keeps at least 8 tiles outside the reach of every turret it has seen. So it comes closer to a gun turret than to a rocket turret. Turrets with a very long reach, artillery above all, do not keep it away, as nobody could walk round them.

On Medium and above it can follow your pollution for up to about 380 tiles. Where your pollution reaches no nest, it walks out in one direction after another instead, as far as the difficulty table says. A scout that meets a line follows it to its end, past trees, rocks and cliffs and over several trips if the end is far, and its base remembers the end. In our tests it found the ends of lines up to about 200 tiles from a nest, but none behind a lake.

Robots, vehicles, spidertrons and you can catch a scout, and a dead scout reports nothing. Its base avoids that direction for five minutes. After two losses, the next scout can come with up to four escorts. On Hard and Nightmare a messenger carries each fresh report to the bases around, and you can catch it, too. Bases also ask each other directly for open targets and for the turrets on their ways. [Scouts in detail](https://github.com/Davidoo1709/ai-enemy-director-WIP-/blob/main/docs/How-the-director-works.md#scouts)

## When do the first scouts come?

On Medium and above, the colony sends scouts along your pollution once it reaches one of its nests. While it reaches none, the colony sends one out anyway, from minute 15 of the map on Nightmare, 30 on Hard and 60 on Medium. On Easy no scout follows your pollution or walks out like this.

So nests farther away give you more time, but only up to a point. In our own test with 0.35 on Nightmare, on open grass with growing pollution, the first scout reached the factory after about 7 minutes with nests 100 tiles away. With nests 250 or 500 tiles away it took 21 to 22 minutes: no pollution had reached them by minute 15, and the scouts walked out without it. We played one map for each distance, so take the times as a rough guide. In woods, pollution spreads less far and reaches the nests later.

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
| Bases strike together | no | no | with a large factory | yes |
| Highest resistance against one type of damage | 25% | 50% | 80% | 90% |
| Strength at 2,500 chunks built on | 3 times | 6.4 times | 13 times | 25 times |
| A wave hunts a player on foot | no | up to 8 animals | up to 24 animals | up to 24 animals |
| Attacks while you are away at a nest | no | no | yes | yes |
| Nests at won outposts | no | no | yes | yes |
| Rest after an attack that cost you many machines | 10 min | 6 min | as after any heavy attack | as after any heavy attack |
| Walks round up to this much wall | vanilla | about 64 tiles | about 160 tiles | about 300 tiles |

**Places.** The size of a wave counts places. On Factorio 2.1 a small or medium animal takes one, a big one two and a behemoth three, as in the game's own groups. On Factorio 2.0 every animal takes one, so the same difficulty sends about twice as many large animals there.

**Hard and Nightmare in short.** On Hard a colony attacks a factory that its scouts found, whether your pollution reaches a nest or not. Two fronts can run at once, bases tell each other what they found and ask each other for open targets and for turrets on the way, and nests of other bases come to help. Nightmare does all this faster, farther and with larger waves. It earns the most, saves for whole waves, and several bases can strike at about the same time, each from its own side.

**Shared nest defence.** When a fight at a nest lasts, the nests around send their spare units, and a wave that gathers near the fight comes too. The nests also answer a turret that shells them from out of sight. No nest sends its units past turrets that the bases know on the way there; only those at the fight itself do not hold them back. All this costs the colony no credits. The units come from nests of the same base on Medium and from farther bases on Hard and Nightmare. It is slow over long ways, and a nest that falls within seconds is often gone before help comes.

**Economy.** On Hard and Nightmare the colony earns and saves more: income, pollution income and bank are 1.5 times the map's values on Hard, and on Nightmare 4, 3 and 2 times, from the start. While a nest lives, the bank has room for the price of one wave, so a small colony stays dangerous. Both difficulties buy a clutch of units only for a target their base knows. A base that knows one attacks without a native group, so it no longer waits for your pollution to raise one. After a joint strike on Nightmare the colony rests for a minute. Below evolution 0.2 the waves of Nightmare are smaller, and on both a colony waits longer before it attacks without a native group, so the first hour is not flooded. On a new map, on every difficulty, the first attack of the Director itself also waits until you can build a turret, until a scout has seen one, or until an hour after the scouts begin to roam. On Hard and Nightmare, colonies also found new nests and set a worm beside a nest that is hit again and again from one side. The worm follows evolution, as in the base game. Where a wave destroyed an outpost, they may found a nest: at most three such nests stand on the map at a time, with 20 minutes between two, and none beside turrets or a factory that still stand.

More settings change the native enemies and the map. The first two start at the values of the base game.

- **Also speed up the game's own attacks** (map setting, admins) changes what an attack costs in pollution and how long the enemy waits between expansions: Easy 125% of the save's own values, Medium 100%, Hard 80%, Nightmare 60%. Turn it off and save before you remove the mod.
- **Native biter and spitter hatching interval (startup)**: the same percentages for how often nests hatch. With Nightmare chosen here, ordinary nests hatch the Nightmare sizes, too.
- **Walk round rocks and walls** (map setting, admins, on by default): the pathfinder pays more for going through a rock or a building, so units walk round short walls and rocks. A closed ring is still attacked. While a party of the Director looks for its way through woods, or has found no way for 10 seconds, the old price is back for up to 20 seconds at a time. The setting applies to every enemy unit, also those of other mods. Switch it off before you remove the mod.
- **Exploring beyond your pollution** (map setting, admins): **Scouts and attacks** (default), **Scouts** or **Off**. It is a ceiling above the difficulty. With **Scouts**, a colony needs a group that your pollution raised before it begins to attack. With **Off**, scouts stay with the pollution as before.
- **First own attack not before minute** (map setting, admins, 0 by default): the Director sends no attack of its own before that minute of the map.
- **Attack at night only** (map setting, admins, off by default): waves set out in the dark only, and by day they gather. An open hole still draws them out by day, and those that are out fight on. Expect fewer attacks: in our test wars with 0.40 the enemy destroyed less with it on one of two bases, and about as much on the other. It does nothing where night never comes.
- **Adapt to your weapons** and **Enemy grows with your factory** (map settings, admins, on by default): see the questions above.
- **Nests at won outposts** (map setting, admins, on by default): see above. It needs enemy expansion on the map.
- **Rest after a heavy attack** (map setting, admins, on by default): the pauses of the difficulty after a heavy attack, and the longer ones on Easy and Medium.

## How do I update, and what happens to my save?

Back up the save first. It goes on in 0.41, but it cannot go back to an older version. Update the game mod in the Mods menu, and the Windows host with the new ZIP if you use it: mod and host must have the same version.

**From 0.40.** Everything the bases know stays, waves under way go on, and scouts and credits stay, too.

- **Role units** become biters and spitters of the same size, also those that wait in the nests or walk in a wave. The startup setting **Role units** is gone.
- **The enemy grows with your factory** from now on. The count starts at nothing and climbs to your real size within a few minutes. With a large factory the attacks then get much heavier. To avoid that, load the save and switch the setting off.
- **The enemy adapts.** It starts without lessons and learns from the first beaten waves on.
- **Animals that had come home** and stood at their nests go out again. So attacks can be a little stronger, also with both settings off.

**From 0.30 to 0.35.** Scouts, credits and everything the bases know stay: buildings, turrets, gaps, ends of lines and traps. Waves under way go on. The wait for your first turret holds on new maps only.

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

- **Factorio 2.0.77** · [Game mod 0.41.20](https://github.com/Davidoo1709/ai-enemy-director-WIP-/releases/download/v0.41.20/factorio-enemy-director_0.41.20.zip) · [Windows host 0.41.20](https://github.com/Davidoo1709/ai-enemy-director-WIP-/releases/download/v0.41.20/factorio-enemy-director-host_0.41.20.zip)
- **Factorio 2.1.28 and later 2.1 patches** · [Game mod 0.41.21](https://github.com/Davidoo1709/ai-enemy-director-WIP-/releases/download/v0.41.21/factorio-enemy-director_0.41.21.zip) · [Windows host 0.41.21](https://github.com/Davidoo1709/ai-enemy-director-WIP-/releases/download/v0.41.21/factorio-enemy-director-host_0.41.21.zip)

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

## Does it work with Space Age, Quality and Elevated Rails?

Yes, on Nauvis. All three are named as optional mods, on Factorio 2.1 also Recycler, and none is needed. We ran the Director with each of them alone and with all together in short scenes in both engines, and not in a long game.

- **Quality:** a turret of higher quality reaches farther, and the enemy keeps its distance from the real reach.
- **Turrets of Space Age:** rocket, Tesla and railgun turrets are judged by their damage and reach.
- **Elevated rails** are railways to the enemy like others.
- **Captive nests** are yours. They are a target and never a base of the enemy.
- **Other planets** are left to the game. The Director counts only what you build on Nauvis.

## Does the Director work with other mods?

Works on Nauvis with the base game, and with Space Age, Quality and Elevated Rails. Adapted to mods for industry, logistics, terrain and weapons: checked with synthetic tests, not played together with them. Mods with enemies or enemy AI of their own are not supported.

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

We know nothing of other mods from their code or from play, but the rules look at what a thing does. We looked above all at hidden helper parts, very long turret ranges, fences, turrets that only heal, trees that units walk through and shallow water. If something goes wrong with a mod, please report it with your mod list. Back up your save before you change that list.

**Incompatible mods.** Both editions declare 53 mods incompatible. 51 of them control the enemy, among them **Rampant, fixed**, **Enemy Race Manager**, **Enemy AI Enhancement**, **Intelligent Enemy**, **More Enemies** and **Zombie Horde**: a second enemy AI would give the same group different orders. The other two, **Bob's Enemies** and **Factorio+**, replace the nests of the base game. The Director knows those two nests by name and would find none. If one of the 53 is active, Factorio turns the Director off and the other mod keeps running. The mod portal lists all of them as conflicts on the Director's dependencies page.

**Mods with enemies of their own** that are not on the list, such as **Armoured Biters**, are not blocked and not supported. The same holds for any other mod that replaces the nests: the Director then leads only the attack groups that your pollution raises, without scouts, bases or nest defence, and its window looks healthy all the same.

## What does it cost in UPS?

We measured it on our largest test base: more than 30,000 buildings and twelve enemy bases, on Nightmare and without the model.

| ms | Factorio 2.0.77 | Factorio 2.1.28 |
| --- | ---: | ---: |
| Script of the mod, per tick | @@C20_SCRIPT@@ | @@C21_SCRIPT@@ |
| Longest step of its regular work | @@C20_SLOT_MAX@@ | @@C21_SLOT_MAX@@ |
| Whole update without the mod | @@C20_BASE@@ | @@C21_BASE@@ |
| Whole update with the mod | @@C20_MOD@@ | @@C21_MOD@@ |

At 60 UPS a tick has 16.7 ms. The script does its regular work in steps, one every 15 ticks. With a large factory it spreads a step over more ticks.

**A very large factory costs more,** because the enemy sends more waves at it. On a large player-built factory of about @@GROWN_CHUNKS@@ chunks, on Nightmare and Factorio 2.1.28, the enemy was @@GROWN_FACTOR@@ times as strong, and the script took @@GROWN_SCRIPT@@ ms a tick on average and @@GROWN_LONGEST@@ ms in its longest tick. That was a server without a player. A long tick can show as a short stutter. If your game falls below 60 UPS, switch **Enemy grows with your factory** off or choose a lower difficulty.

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
