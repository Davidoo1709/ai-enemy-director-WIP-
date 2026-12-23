"""The bases of the war map from above, as qa/gallery_ground.py wrote them down."""
import math

from .maps import meadow, quiet
from .sheet import DARK, HEAD, HEIGHT, LABEL, MARGIN, NOTE, PLAYER, SIZE, WIDTH, Sheet
from .world import World

SIDES = ("north", "east", "south", "west")
TURRETS = ("gun-turret", "laser-turret", "flamethrower-turret")


def buildings(ground):
    """Every building as (name, x, y, side, whether it is the end of an underground belt)."""
    for name, rows in ground["buildings"].items():
        for x, y, *more in rows:
            yield name, x, y, next((SIDES[side] for side in more if side != "out"), "north"), "out" in more


def nature(world, ground):
    """The land of a base: its water, ore, trees and cliffs, and the nests around it."""
    world.water(ground["water"])
    for name, rows in ground["ore"].items():
        if name != "crude-oil":
            for x, y in rows:
                world.ore(name, x, y)
    for name, rows in ground["trees"].items():
        for x, y in rows:
            world.tree(name, x, y)
    for orientation, rows in ground["cliffs"].items():
        for x, y in rows:
            world.cliff(orientation, x, y)
    for name, rows in ground["enemies"].items():
        for x, y in rows:
            world.add(name, x, y)


def outward(place, x, y):
    """The side of a place that a turret at x, y looks to: the nearest one."""
    if "outline" in place:
        xs, ys = zip(*place["outline"])
        far = {"north": y - min(ys), "south": max(ys) - y, "west": x - min(xs), "east": max(xs) - x}
    else:
        far = {"north": y, "south": -y, "west": x, "east": -x}
    return min(far, key=far.get)


# What the sheet shows of each base: its name, one line, and the tiles west, north, east and south of its picture where
# that is not all that the player built.
ROWS = ((("starter", "Lone guns, no wall", None),
         ("classic", "The base of earlier tests", (-54, -54, 54, 54)),
         ("corner", "The outer wall stops short", None),
         ("frontier", "Half a wall, and a mine outside it", None),
         ("woods", "Trees up to the wall", (-58, -54, 58, 54))),
        (("cliffs", "Cliffs for walls, and a gap in them", (-68, -50, 74, 50)),
         ("lakes", "Water on three sides, the power plant outside", None),
         ("outposts", "Four mines far from the factory", None),
         ("fortress", "Rows of walls, lasers, fire and robots", (-84, -74, 84, 74))))
AROUND = 5
TOP, GAP, RIM, NAMES = 284, 28, 10, 104
WALL = "#f4efe6"


def overview(game, ground, area, size):
    """A base with its line made plain: white where walls stand, blue for turrets."""
    west, north, east, _ = area
    world = World(game, west, north, east, size, seed=5)
    world.ground()
    nature(world, ground)
    line, turrets = [], []
    for name, x, y, side, out in buildings(ground):
        world.add(name, x, y, side, out)
        if name in ("stone-wall", "gate"):
            line.append((x, y))
        elif name in TURRETS:
            turrets.append((x, y))

    sheet = Sheet(game, world.draw(lambda canvas, factor: quiet(canvas, .9, .8)))
    for x, y in line:
        (left, top), (right, bottom) = world.at(x - .5, y - .5), world.at(x + .5, y + .5)
        # Whole pixels, so that the pieces of a wall join.
        sheet.image.paste(WALL, (math.floor(left), math.floor(top), math.ceil(right), math.ceil(bottom)))
    dot = max(5, .9 * world.scale)
    for x, y in turrets:
        sheet.disc(*world.at(x, y), dot + 2, DARK)
    for x, y in turrets:
        sheet.disc(*world.at(x, y), dot, PLAYER)
    return sheet.image


def nine_bases(game, grounds):
    world = World(game, 0, 0, 116, SIZE, seed=12)
    meadow(world)
    sheet = Sheet(game, world.draw(lambda canvas, factor: quiet(canvas, .7, .65)))
    sheet.title("Nine test bases", "From the first hours to a finished fortress.")
    x = WIDTH - MARGIN
    for name, paint in (("turrets", lambda x, y: (sheet.disc(x, y, 13, DARK), sheet.disc(x, y, 10, PLAYER))),
                        ("walls", lambda x, y: sheet.block((x - 26, y - 4, x + 14, y + 4), WALL))):
        x -= sheet.wide(name, LABEL)
        sheet.text(x, 236, name, LABEL, halo=5)
        paint(x - 30, 222)
        x -= 100
    top = TOP
    for row in ROWS:
        shown = []
        for name, line, area in row:
            ground = grounds[name]
            if not area:
                xs, ys = zip(*((x, y) for kind, x, y, _, _ in buildings(ground)))
                area = min(xs) - AROUND, min(ys) - AROUND, max(xs) + AROUND, max(ys) + AROUND
            shown.append((name, line, ground, area, (area[2] - area[0]) / (area[3] - area[1])))
        # The pictures of a row are equally high and fill its width.
        free = WIDTH - 2 * MARGIN - GAP * (len(row) - 1) - 2 * RIM * len(row)
        high = round(free / sum(shape for *_, shape in shown))
        left = MARGIN
        for name, line, ground, area, shape in shown:
            wide = round(high * shape)
            sheet.window((left, top, left + wide + 2 * RIM, top + high + RIM + NAMES))
            box = left + RIM, top + RIM, left + RIM + wide, top + RIM + high
            sheet.image.paste(overview(game, ground, area, (wide, high)), box[:2])
            sheet.slice(box, (183, 128), 8, scale=2, shadow=1)
            assert sheet.wide(line, NOTE - 2) <= wide, line
            sheet.text(box[0] + 4, box[3] + 46, name.capitalize(), LABEL, weight="SemiBold", color=HEAD)
            sheet.text(box[0] + 4, box[3] + 84, line, NOTE - 2, color="#e8e4de")
            left += wide + 2 * RIM + GAP
        top += high + RIM + NAMES + GAP
    sheet.note("The seed of a map decides how a base lies and where it is weak. Here: one seed.", x=WIDTH / 2, y=HEIGHT - 42, anchor="ms")
    return sheet.image
