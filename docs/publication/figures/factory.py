"""The picture of a breakthrough: the recorded factory of the war map with everything that fell in it."""
import math
import random

from . import sheet as style
from .game import ROOT, plain, runtime
from .maps import meadow, point_at, quiet
from .sheet import ENEMY, HEAD, HEIGHT, LABEL, MARGIN, NOTE, SIZE, SOFT, Sheet
from .world import World

LINE = {"stone-wall", "gun-turret", "laser-turret"}


def factory(sides):
    """The plan of the test factory with the given kind of defence on each side, as qa/scenarios/war-map lays it out."""
    plan = runtime().execute((ROOT / "qa/scenarios/war-map/plan.lua").read_text(encoding="utf-8"))
    for first in range(1, 5):
        for second in range(1, 4):
            for third in (1, 2):
                # The plan shuffles the kinds with its first three numbers; the rest moves only what lies outside.
                draws = iter((first, second, third))
                drawn = plan.draw(lambda low, high=None: next(draws, low if high is not None else 1))
                if dict(drawn.places[1].kinds) == sides:
                    rows = [plain(row) for row in drawn.buildings.values()]
                    return plan.MAIN, plain(plan.POND), [row for row in rows if max(abs(row["x"]), abs(row["y"])) < plan.MAIN + 3]
    raise ValueError(f"The plan has no such sides: {sides}")


def raids(losses, gap=1800):
    """What fell inside, in its order, as one list for each stretch of time without a longer pause."""
    parts = []
    for tick, x, y in losses:
        if not parts or tick - parts[-1][-1][0] > gap:
            parts.append([])
        parts[-1].append((tick, x, y))
    return parts


def route(raid, walls, half, step=7):
    """The way of a raid by what fell: the hole in the wall nearest to its first loss, then the losses in their order.

    Where no wall fell shortly before, it came in at the nearest side: the light one has an open road."""
    start, first = raid[0][0], raid[0][1:]
    holes = [(x + .5, y + .5) for tick, x, y in walls if start - 1500 < tick <= start] or [
        (side * (half + .5), first[1]) for side in (-1, 1)] + [(first[0], side * (half + .5)) for side in (-1, 1)]
    hole = min(holes, key=lambda place: math.dist(place, first))
    out = max(((1, 0), (-1, 0), (0, 1), (0, -1)), key=lambda side: side[0] * hole[0] + side[1] * hole[1])
    points = [(hole[0] + 5 * out[0], hole[1] + 5 * out[1]), hole]
    for _, x, y in raid:
        if math.dist(points[-1], (x, y)) >= step:
            points.append((x, y))
    return points


def spots(points, count, wide, free, seed):
    """Places for animals beside a way, each on free ground and clear of the others."""
    draw, places = random.Random(seed), []
    total = style.length(points)
    for _ in range(4000):
        if len(places) == count:
            break
        (x, y), turn = style.along(points, total * draw.random())
        x, y = x + draw.uniform(-wide, wide), y + draw.uniform(-wide, wide)
        if free(x, y) and all(math.dist((x, y), place[:2]) > 2.6 for place in places):
            places.append((x, y, turn + draw.uniform(-.08, .08)))
    return places


def breakthrough(game, trace):
    half, pond, plan = factory(trace["sides"])
    ticks = {}
    for tick, _, x, y in trace["losses"]:
        ticks.setdefault((x, y), tick)
    size = World(game, 0, 0, 1, (1, 1)).box
    things = []
    for row in plan:
        left, top, right, bottom = size(row["name"])
        if row.get("direction") in ("east", "west"):
            left, top, right, bottom = top, left, bottom, right
        area = row["x"] + left, row["y"] + top, row["x"] + right, row["y"] + bottom
        tiles = [(i, j) for i in range(math.floor(area[0]), math.ceil(area[2])) for j in range(math.floor(area[1]), math.ceil(area[3]))]
        things.append((row, area, tiles, min((ticks[tile] for tile in tiles if tile in ticks), default=None)))
    inside = sorted((fell, row["x"], row["y"]) for row, _, _, fell in things if fell and row["name"] not in LINE)
    walls = [(tick, x, y) for tick, name, x, y in trace["losses"] if name == "stone-wall"]
    parts = raids(inside)
    routes = [route(part, walls, half) for part in parts]
    taken = {(i + dx, j + dy) for row, _, tiles, fell in things if not fell for i, j in tiles for dx in (-1, 0, 1) for dy in (-1, 0, 1)}
    free = lambda x, y: (math.floor(x), math.floor(y)) not in taken
    animals = [place for index, way in enumerate(routes) for place in spots(way, 12 + len(parts[index]), 4.5, free, index + 2)]

    def view(west, north, east, size, width):
        world = World(game, west, north, east, size, seed=11)
        meadow(world, clear=[(-half - 2, -half - 2, half + 2, half + 2)])
        world.water(*pond[0], *pond[1])
        draw = random.Random(3)
        for row, _, _, fell in things:
            name, x, y = row["name"], row["x"], row["y"]
            if name == "electric-mining-drill":
                for i in range(-2, 3):
                    for j in range(-2, 3):
                        world.ore(row["ore"], x + i, y + j)
            burns = fell and name not in LINE and draw.random() < .4
            if fell:
                world.wreck(name, x, y, row.get("direction", "north"))
                if burns:
                    world.fire(x + draw.uniform(-.8, .8), y + draw.uniform(-.8, .8))
            elif name.endswith("turret"):
                world.add(name, x, y, max(("north", "south", "west", "east"), key=lambda side: (
                    {"north": -y, "south": y, "west": -x, "east": x}[side])))
            else:
                world.add(name, x, y, row.get("direction", "north"))
        for index, (x, y, turn) in enumerate(animals):
            world.unit(("big-biter", "medium-biter", "big-biter", "big-spitter")[index % 4], x, y, turn)

        def under(canvas, factor):
            sheet = Sheet(game, quiet(canvas, .84, .72), factor)
            for row, (left, top, right, bottom), _, fell in things:
                if fell:
                    grow = .5 if row["name"] == "stone-wall" else .35
                    sheet.block((*world.at(left - grow, top - grow), *world.at(right + grow, bottom + grow)), ENEMY, .5, 5)
            for way in routes:
                sheet.way([world.at(*point) for point in style.smooth(way, 3)], width)
            return sheet.image
        return world, world.draw(under)

    world, ground = view(-147, -54.5, 53, SIZE, 12)
    sheet = Sheet(game, ground)
    sheet.title("A breakthrough", f"The strongest of {trace['runs']} test runs.")
    # The nearer look goes where the most fell.
    near = 1064, 520
    wide, high = 26.6, 26.6 * near[1] / near[0]
    count = lambda x, y: sum(1 for _, i, j in inside if abs(i - x) < wide / 2 - 2 and abs(j - y) < high / 2 - 1.5)
    x, y = max(((x, y) for _, x, y in inside), key=lambda place: (count(*place), place))
    box = (MARGIN + 14, 300, MARGIN + 14 + near[0], 300 + near[1])
    close, picture = view(x - wide / 2, y - high / 2, x + wide / 2, near, 24)
    point_at(sheet, world, box, close)
    sheet.camera(box, picture)

    panel = (MARGIN, 868, MARGIN + near[0] + 28, HEIGHT - MARGIN)
    sheet.window(panel)
    left, right = panel[0] + 36, panel[2] - 36
    sheet.text(left, panel[1] + 58, "Lost inside the factory, in raw resources", LABEL, color=HEAD, weight="SemiBold")
    for x, value, name, color in ((left, trace["value"], f"with mod {trace['mod']} on {trace['difficulty'].capitalize()}", ENEMY),
                                  (left + 470, trace["base_value"], "base game, same start", "#a8a29a")):
        sheet.block((x, panel[1] + 84, x + 10, panel[1] + 214), color, radius=4)
        sheet.text(x + 34, panel[1] + 164, f"{value:,.0f}", 108, weight="Bold")
        sheet.text(x + 34, panel[1] + 212, name, NOTE, color=SOFT)
    events = [("The line of the factory breaks", trace["broken"], routes[0][1])]
    if (hit := trace["hit"]) and hit["tick"] < trace["broken"]:
        place, _, side = hit["at"].partition("-")
        spot = next((x + .5, y + .5) for tick, _, x, y in trace["losses"] if tick >= hit["tick"]) if place == "main" else None
        where = f"the {side} side" if spot else "an outpost first"
        events.insert(0, (f"A wave of {trace['units']} hits {where}", hit["tick"], spot))
    begin = events[0][1]
    clock = lambda tick: f"{(tick - begin) // 3600}:{(tick - begin) // 60 % 60:02d}"
    if len(parts) > 1:
        second = parts[1][0][0]
        entry = next((tick for tick in trace["entered"][1:] if tick > second - 1500), second)
        events.append(("Another group comes in", entry, routes[1][1]))
    for index, (what, tick, spot) in enumerate(events, 1):
        level = panel[1] + 274 + 70 * (index - 1)
        sheet.number(left + 26, level, index, 26)
        sheet.text(left + 84, level + 14, what, LABEL)
        sheet.text(right, level + 14, clock(tick), LABEL, weight="SemiBold", anchor="rs")
        if not spot:
            continue
        x, y = spot
        out = max(((1, 0), (-1, 0), (0, 1), (0, -1)), key=lambda way: way[0] * x + way[1] * y)
        px, py = world.at(x, y)
        sheet.number(px + (0 if out[0] else 58), py + (0 if out[1] else 58), index, 28)
    median = trace["median_value"]
    lost = f"{median:,.0f} or less" if median else "nothing"
    sheet.text(left, panel[3] - 24, f"In half of the runs the factory lost {lost} inside.", NOTE, color=SOFT)
    sheet.note("Orange: what fell. The animals are drawn in.", x=panel[2] + 60, anchor="ls")
    return sheet.image
