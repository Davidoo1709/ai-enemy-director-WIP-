"""The picture of an attack from the first scout to the hole: a drawn scene, no recording."""
import random

from .factory import spots
from .maps import column, covered, meadow, quiet
from . import sheet as style
from .sheet import ENEMY, HEIGHT, INK, MARGIN, SIZE, WIDTH, Sheet
from .world import World

WALL, HOLE = 84, range(33, 38)
GUNS = [(88, y) for y in (4, 11, 18, 52, 59, 66)]
NESTS = (("biter-spawner", 9, 33), ("spitter-spawner", 18, 29), ("biter-spawner", 21, 39), ("biter-spawner", 11, 44))
SCOUT_OUT = [(23, 27), (34, 20), (50, 15), (60, 17), (62, 27), (63, 34)]
SCOUT_HOME = [(62.5, 37), (59, 46), (46, 51), (33, 48.5), (27, 45)]
WAVE = [(26, 37), (38, 34), (46, 34), (56, 35)]
STRIKE = [(68, 35), (76, 35), (90, 35)]
CALLED = [(46, 68), (56, 60), (66, 50), (77, 39)]


def attack(game):
    world = World(game, 0, 0, 116, SIZE, seed=21)
    meadow(world, clear=[(WALL, 0, 116, 66)])
    for y in range(-1, 67):
        if y in HOLE:
            world.wreck("stone-wall", WALL + .5, y + .5)
        else:
            world.add("stone-wall", WALL + .5, y + .5)
    for x, y in GUNS:
        world.add("gun-turret", x, y, "west")
    for y in (30, 41):
        world.wreck("gun-turret", 88, y)
        world.fire(88.4, y + .4)
    for x, y in ((98, 9), (98, 13), (98, 55), (98, 59)):
        world.add("electric-furnace", x, y)
        world.add("inserter", x + 2, y, "west")
        world.add("assembling-machine-2", x + 4, y)
    for x in range(98, 113, 3):
        for y in (29, 32, 35, 38):
            if x < 101:
                world.wreck("solar-panel", x, y)
            else:
                world.add("solar-panel", x, y)
    world.fire(98, 32)
    for x, y in ((94, 19.5), (94, 46), (110, 20), (110, 50)):
        world.add("substation", x, y)
    world.add("radar", 110, 11)
    world.add("roboport", 104, 46)
    for name, x, y in NESTS:
        world.add(name, x, y)
    world.add("medium-worm-turret", 28, 33)
    draw = random.Random(8)
    scout = game.roles.name("scout", 2)
    for way, share in ((SCOUT_OUT, .55), (SCOUT_OUT, 1), (SCOUT_HOME, .62)):
        (x, y), turn = style.along(way, style.length(way) * share)
        world.unit(scout, x, y, turn if share < 1 else .25)
    # The clutch around its nests, the wave in its place outside the reach, and the front at the hole.
    clear = lambda x, y: all(abs(x - nx) > 4 or abs(y - ny) > 3.4 for _, nx, ny in NESTS)
    for x, y, _ in spots([(9, 38), (28, 37)], 14, 6.5, clear, 6):
        world.unit(draw.choice(("medium-biter", "big-biter", "medium-biter", "medium-spitter")), x, y, draw.uniform(.15, .4))
    loose = random.Random(2)
    for index, (x, y, turn) in enumerate(column([(34, 34.5), (56, 35)], 24, wide=6, gap=2.9)):
        world.unit("big-biter" if index < 14 else "big-spitter", x + loose.uniform(-.9, .9), y + loose.uniform(-.5, .5), turn)
    for index, (x, y, turn) in enumerate(column([(72, 35), (87, 35)], 10, wide=2, gap=3)):
        world.unit("big-biter", x, y, turn, pose="attack" if index < 2 else "run")
    for x, y, turn in column(CALLED[:3], 14, wide=4, gap=2.8):
        world.unit("medium-biter", x, y, turn)

    def under(canvas, factor):
        sheet = Sheet(game, quiet(canvas), factor)
        covered(sheet, world, [(gun, 18) for gun in GUNS])
        ways = lambda points: [world.at(*point) for point in style.smooth(points, 3)]
        sheet.way(ways(SCOUT_OUT), 8, INK, dash=(20, 18))
        sheet.way(ways(SCOUT_HOME), 8, INK, dash=(20, 18))
        for way in (WAVE, STRIKE, CALLED):
            sheet.way(ways(way), 18)
        return sheet.image
    sheet = Sheet(game, world.draw(under))
    sheet.title("How an attack is made", "From the first scout to the hole in your wall.")
    for number, x, y, anchor, head, body in (
            (1, 505, 268, "left", "Scout", "walks along your line"),
            (2, 700, 1150, "left", "Report", "turrets, gaps and targets"),
            (3, MARGIN, 470, "left", "Bank", "pollution fills it"),
            (4, MARGIN, 1060, "left", "Clutch", "the nests hatch the wave"),
            (5, 905, 436, "left", "Form up", "outside known reach"),
            (6, WIDTH - MARGIN, 484, "right", "Strike", "at one point of the line"),
            (7, 1296, 1276, "left", "Call", "the hole brings more waves")):
        sheet.label(x, y, head, body, number=number, anchor=anchor)
    sheet.note("A drawn scene, not a recording.")
    return sheet.image
