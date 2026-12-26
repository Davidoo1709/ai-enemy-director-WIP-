# Commands for admins

One command gives orders to the AI Enemy Director: `/enemy-director`. Only admins can use it, and the console of a server. Every admin in the game reads each order that was carried out, but not who gave it: the mod reads no player names. The answer to `status`, and why an order was refused, only the one who asked reads.

The orders use the normal rules of the mod. A strike needs credits and time to hatch, a scout needs a free place, and walls and turrets count as always. The orders work on Nauvis only, also with Space Age.

A place is one of these:

- a map tag, as Ctrl+Alt+click on the map writes it: `[gps=100,-50]`
- two numbers: `100 -50`
- nothing: the place where you are, or where you look on the map

| Command | What it does | Example |
|---|---|---|
| `status` | Tells the difficulty, what the colonies do, the credits, the waves that are out and how many enemy bases know a target. | `/enemy-director status` |
| `credits N` | Gives the colonies N credits. A number below 0 takes them away. The bank never holds more than its room. | `/enemy-director credits 200` |
| `attack [place]` | The building nearest to the place, at most 32 tiles away, is the first target of the next wave of the nearest bases. Machines go before poles, and poles before pipes and chests. Walls, turrets and belts are no goal: where nothing else stands, the order is refused. The bases strike now if they have a wave ready or the bank can pay one. The answer says how many can at most: the first base may spend the credits of the next. A gap that another wave tore into a wall nearby still goes before the building. | `/enemy-director attack [gps=100,-50]` |
| `hunt PLAYER` | For 10 minutes every wave that is out hunts this player on sight, and the nearest bases strike where he stands. He must be on foot on Nauvis. On Easy no wave hunts a player. | `/enemy-director hunt Anna` |
| `scout [place]` | The next free scout looks at the place. If none is free for 5 minutes, the order ends. | `/enemy-director scout 100 -50` |
| `pause MINUTES` | No own attack and no scout leaves for so many minutes, 1 to 1440, also not for a gap in a wall. Waves that are out go on, nests defend themselves, and the attack groups of the game keep coming. Such a group takes along what waits at its nest. | `/enemy-director pause 30` |
| `resume` | Ends the pause. | `/enemy-director resume` |
| `calm` | The colonies forget their targets and what killed them, so also the resistances they learned, and the bank is empty. Animals that live keep what they resist. Waves that are out go on, and what they and the scouts see is learned again. | `/enemy-director calm` |

`/enemy-director` alone lists the orders. If something is wrong with an order, one line says what, and nothing changes. One order can be carried out in part: `hunt` marks the player also when the strike beside him cannot come, as in a pause. The answer says both.

An attack cannot leave in a pause, before the first own attack of the map may come, or by day when the setting "Attack at night only" is on. The answer says which.

If the bank cannot pay a strike, the building stays the next target. To strike now, give credits and then order the attack again. On Easy and Medium credits alone start no strike.

`attack` works on every difficulty. On Easy and Medium a base that never attacks without pollution does so for this one order only.

## For other mods

The same orders are functions of the remote interface `factorio-enemy-director`. They need no admin. The admins read them as orders of "A mod".

| Function | Argument |
|---|---|
| `credits` | a whole number, not 0 |
| `attack` | a place: `{x=100, y=-50}`, `{100, -50}` or a map tag |
| `hunt` | the name of a player |
| `scout` | a place |
| `pause` | whole minutes from 1 to 1440 |
| `resume` | none |
| `calm` | none |

Before the Director has set itself up on a map, as in the `on_init` of a mod that runs earlier, every order returns `false` and changes nothing.

Each returns two values: `true` or `false`, and a localised text with the answer.

```lua
local given, answer = remote.call("factorio-enemy-director", "attack", {x = 100, y = -50})
if not given then game.print(answer) end
```

`remote.call("factorio-enemy-director", "status")` returns a table with the state of the Director. Its fields can change between versions.
