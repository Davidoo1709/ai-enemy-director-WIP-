"""The picture of a breakthrough: a recorded raid on a base of the war map, with all that fell and every animal's way."""
import math

from PIL import Image, ImageDraw

from . import sheet as style
from .bases import TURRETS, buildings, nature, outward
from .maps import meadow, point_at, quiet
from .sheet import ENEMY, HEAD, HEIGHT, LABEL, MARGIN, NOTE, SIZE, SOFT, WIDTH, Sheet
from .world import World

LINE = {"stone-wall", "gate", *TURRETS}
# What fell is red, where the animals went is orange.
FELL = "#d2361c"
# The part of the picture that the base has to itself: left, top, right, bottom.
STAGE = 1210, 34, WIDTH - 34, HEIGHT - 34


def place_at(path, tick):
    """Where a unit was at a tick and the way it looked, from the steps [tick, x, y] of its way; None before and after."""
    if not path[0][0] <= tick <= path[-1][0]:
        return None
    later = next((index for index, step in enumerate(path) if step[0] >= tick), len(path) - 1) or 1
    if len(path) == 1:
        return *path[0][1:], 0
    (first, *one), (last, *other) = path[later - 1], path[later]
    share = (tick - first) / (last - first)
    return *(a + (b - a) * share for a, b in zip(one, other)), style.heading(one, other)


def flow(canvas, ways, width):
    """Lays the ways over the canvas, brighter where more animals went. ways: polylines in pixels of the canvas."""
    # So much of the ground a single way covers, and all of them together at most.
    share, most, cover = .12, .8, Image.new("L", canvas.size)
    for way in ways:
        left, top = (max(0, math.floor(min(axis) - width)) for axis in zip(*way))
        right, bottom = (min(end, math.ceil(max(axis) + width)) for axis, end in zip(zip(*way), canvas.size))
        if left >= right or top >= bottom:
            continue
        mask = Image.new("L", (right - left, bottom - top))
        ImageDraw.Draw(mask).line([(x - left, y - top) for x, y in way], fill=255, width=width, joint="curve")
        under = cover.crop((left, top, right, bottom))
        # What is left open of the ground is covered by the same share again.
        cover.paste(Image.composite(under.point([round(255 * most - (255 * most - value) * (1 - share)) for value in range(256)]), under,
                                    mask.point([255 * (value > 0) for value in range(256)])), (left, top))
    canvas.paste(Image.new("RGB", canvas.size, ENEMY), (0, 0), cover)
    return canvas


def breakthrough(game, trace):
    ground, (begin, end) = trace["ground"], trace["raid"]
    main = next(place for place in ground["places"] if place["name"] == "main")
    corners = main.get("outline") or [[side * main["half"], other * main["half"]] for side, other in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    west, north, east, south = (pick(axis) for pick in (min, max) for axis in zip(*corners))
    # The first loss at each spot: the player puts some buildings up again.
    ticks = {}
    for tick, name, x, y in trace["losses"]:
        ticks.setdefault((name, x, y), tick)
    raid = [loss for loss in trace["losses_inside"] if begin <= loss[0] <= end]
    half = raid[len(raid) // 2]
    scale = min((STAGE[2] - STAGE[0]) / (east - west + 8), (STAGE[3] - STAGE[1]) / (south - north + 8))
    left = (west + east) / 2 - (STAGE[0] + STAGE[2]) / 2 / scale
    top = (north + south) / 2 - (STAGE[1] + STAGE[3]) / 2 / scale
    animals = [(name, *spot) for name, path in trace["units"] if (spot := place_at(path, half[0]))]

    def view(west, north, east, size, width):
        world = World(game, west, north, east, size, seed=11)
        meadow(world, clear=[(ground["area"][0], ground["area"][1], ground["area"][2], ground["area"][3])])
        nature(world, ground)
        fell = []
        for name, x, y, side, out in buildings(ground):
            look = outward(main, x, y) if name in TURRETS else side
            if (name, math.floor(x), math.floor(y)) not in ticks:
                world.add(name, x, y, look, out)
                continue
            box = world.box(name)
            fell.append((x, y, box if side in ("north", "south") else (box[1], box[0], box[3], box[2])))
            world.wreck(name, x, y, side)
            if name not in LINE and world.random.random() < .06:
                world.fire(x, y)
        for name, x, y, turn in animals:
            world.unit(name, x, y, turn)

        def under(canvas, factor):
            sheet = Sheet(game, quiet(canvas, .8, .72), factor)
            for x, y, (left, top, right, bottom) in fell:
                sheet.block((*world.at(x + left - .2, y + top - .2), *world.at(x + right + .2, y + bottom + .2)), FELL, .55, 3)
            return sheet.image

        def over(canvas, factor):
            ways = [[tuple(factor * value for value in world.at(x, y)) for _, x, y in path] for _, path in trace["units"] if len(path) > 1]
            return flow(canvas, ways, width * factor)
        return world, world.draw(under, over)

    world, picture = view(left, top, left + WIDTH / scale, SIZE, 4)
    sheet = Sheet(game, picture)
    # The nearer look goes where many animals stand among much that fell.
    near = 1064, 500
    wide, high = 30, 30 * near[1] / near[0]
    near_by = lambda spots, x, y: sum(abs(i - x) < wide / 2 - 2 and abs(j - y) < high / 2 - 1.5 for i, j in spots)
    stand, down = [spot[1:3] for spot in animals], [loss[1:] for loss in raid]
    count = lambda x, y: near_by(stand, x, y) * near_by(down, x, y)
    x, y = max(stand, key=lambda spot: (count(*spot), spot))
    box = (MARGIN + 14, 298, MARGIN + 14 + near[0], 298 + near[1])
    close, picture = view(x - wide / 2, y - high / 2, x + wide / 2, near, 9)
    point_at(sheet, world, box, close)
    sheet.camera(box, picture)
    sheet.title("A breakthrough", f"The strongest of {trace['runs']} test wars on the base {trace['base'].capitalize()}.")

    panel = (MARGIN, 840, MARGIN + near[0] + 28, HEIGHT - MARGIN)
    sheet.window(panel)
    left, right = panel[0] + 36, panel[2] - 36
    sheet.text(left, panel[1] + 58, "Lost inside the factory, in raw resources", LABEL, color=HEAD, weight="SemiBold")
    for x, value, name, color in ((left, trace["value"], f"with mod {trace['mod']} on {trace['difficulty'].capitalize()}", ENEMY),
                                  (left + 520, trace["base_value"], "base game, same start", "#a8a29a")):
        sheet.block((x, panel[1] + 84, x + 10, panel[1] + 214), color, radius=4)
        sheet.text(x + 34, panel[1] + 164, f"{value:,.0f}", 108, weight="Bold")
        sheet.text(x + 34, panel[1] + 212, name, NOTE, color=SOFT)
    clock = lambda tick: f"{(tick - begin) // 3600}:{(tick - begin) // 60 % 60:02d}"
    events = ((f"The raid begins, minute {begin / 3600:.0f} of the war", raid[0]),
              (f"Half of its {len(raid)} buildings are down", half), ("The last one falls", raid[-1]))
    for index, (what, (tick, x, y)) in enumerate(events, 1):
        level = panel[1] + 268 + 70 * (index - 1)
        sheet.number(left + 26, level, index, 26)
        sheet.text(left + 84, level + 14, what, LABEL)
        sheet.text(right, level + 14, clock(tick), LABEL, weight="SemiBold", anchor="rs")
        sheet.number(*world.at(x + .5, y + .5), index, 28)
    usual = [f"{value:,.0f} or more" if value else "nothing" for value in (trace["median_value"], trace["base_median"])]
    sheet.text(left, panel[3] - 64, f"In half of the wars: {usual[0]}, in the base game {usual[1]}.", NOTE, color=SOFT)
    sheet.text(left, panel[3] - 24, "Walls and turrets not counted.", NOTE, color=SOFT)
    sheet.note(f"Recorded on Factorio {trace['engine']}. Red: what fell. Orange: the ways of the raiders.")
    return sheet.image
