"""The pictures of recorded trips: the wave round the wall, the scouting loop and the scout's way home."""
import math
import random

from PIL import ImageEnhance

from . import sheet as style
from .sheet import ENEMY, HEIGHT, INK, LABEL, MARGIN, PLAYER, SIZE, SOFT, WIDTH, Sheet
from .world import World

def meadow(world, clear=()):
    """The grass of the test maps, with the small plants of the game."""
    world.ground("grass-1")
    for name, share in (("green-carpet-grass", .004), ("green-hairy-grass", .012), ("green-small-grass", .006),
                        ("brown-hairy-grass", .004), ("small-rock", .0015), ("tiny-rock", .003)):
        world.scatter(name, share, clear)


def quiet(canvas, light=.8, color=.73):
    """The ground steps back behind what stands on it and what is drawn over it: darker and greyer."""
    return ImageEnhance.Brightness(ImageEnhance.Color(canvas).enhance(color)).enhance(light)


def covered(sheet, world, discs, color=PLAYER, share=.17, width=5):
    """The area that the discs cover together, with its outline."""
    spots = [(world.at(*middle), reach * world.scale) for middle, reach in discs]

    def paint(draw, at):
        for (x, y), reach in spots:
            draw.ellipse((*at((x - reach, y - reach)), *at((x + reach, y + reach))), fill=255)
    sheet.cover((0, 0, *world.size), paint, color, share)
    for run in edges(spots):
        sheet.line(run, width, color, share=.95)


def edges(discs, step=.5):
    """The outline of the discs together: the arcs of each that no other covers."""
    for middle, reach in discs:
        near = [(other, r) for other, r in discs if other != middle and math.dist(other, middle) < reach + r]
        run = []
        for index in range(round(360 / step) + 1):
            angle = math.radians(index * step)
            point = middle[0] + reach * math.cos(angle), middle[1] + reach * math.sin(angle)
            if any(math.dist(point, other) < r - 1e-6 for other, r in near):
                if len(run) > 1:
                    yield run
                run = []
            else:
                run.append(point)
        if len(run) > 1:
            yield run


def column(points, count, wide=4, gap=2.7, apart=None, seed=5):
    """Places for the animals of a wave along the last piece of its way, the first at the end of the points: loose rows
    with a gap along the way, the animals of a row so far apart."""
    draw, apart = random.Random(seed), apart or gap
    total, places = style.length(points), []
    for index in range(count):
        row, seat = divmod(index, wide)
        (x, y), turn = style.along(points, max(0, total - (row + draw.uniform(-.3, .3)) * gap))
        aside = (seat - (wide - 1) / 2 + (.25 if row % 2 else -.25) + draw.uniform(-.2, .2)) * apart
        angle = math.tau * turn
        places.append((x + math.cos(angle) * aside, y + math.sin(angle) * aside, turn + draw.uniform(-.03, .03)))
    return places


def spots(points, count, wide, free, seed, apart=2.6):
    """Places for animals beside a way, each on free ground and so far apart from the others."""
    draw, places = random.Random(seed), []
    total = style.length(points)
    for _ in range(4000):
        if len(places) == count:
            break
        (x, y), turn = style.along(points, total * draw.random())
        x, y = x + draw.uniform(-wide, wide), y + draw.uniform(-wide, wide)
        if free(x, y) and all(math.dist((x, y), place[:2]) > apart for place in places):
            places.append((x, y, turn + draw.uniform(-.08, .08)))
    return places


def point_at(sheet, world, box, close):
    """Frames the place that a camera window at the left shows, and joins the two."""
    left, top, right, bottom = (*world.at(close.west, close.north), *world.at(close.east, close.south))
    for y, corner in ((box[1] - 14, top), (box[3] + 14, bottom)):
        sheet.line([(box[2] + 14, y), (left, corner)], 3, INK, share=.45)
    sheet.line([(left, top), (right, top), (right, bottom), (left, bottom), (left, top)], 4, INK, share=.9)


def round_the_end(game, trace):
    wave, wall, guns, rows = (trace[key] for key in ("wave", "wall", "guns", "ways"))
    assert wave["living"] == wave["units"] and not wave["damaged"] and wave["nearest_gun"] > guns["reach"]
    way = [tuple(row["group"]) for row in rows]
    target = trace["target"]["at"]
    past = next(index for index, (x, _) in enumerate(way) if x > wall["x"]) + 2
    formed = next(index for index, row in enumerate(rows) if row["phase"] == "dispatched")

    def animals(index):
        """The wave in one of its rows. A unit that stands looks along the way of the wave."""
        before, now = rows[index - 1]["units"], rows[index]["units"]
        ahead = style.heading(way[index], way[index + 1])
        return [(x, y, style.heading(old, (x, y)) if math.dist(old, (x, y)) > .5 else ahead) for old, (x, y) in zip(before, now)]

    def view(west, north, east, size, width, every=0):
        """The recorded place from above, with the wave at the moments that the picture names."""
        world = World(game, west, north, east, size)
        meadow(world)
        for y in range(max(wall["from"], math.floor(world.north) - 3), wall["to"]):
            world.add("stone-wall", wall["x"], y + .5)
        for x, y in guns["at"]:
            world.add("gun-turret", x, y, "west")
        world.add("biter-spawner", *trace["nest"])
        world.add(trace["target"]["name"], *target)
        for index in (12, formed, past, len(way) - 8):
            for x, y, turn in animals(index):
                world.unit(wave["name"], x, y, turn)

        def under(canvas, factor):
            sheet = Sheet(game, quiet(canvas), factor)
            covered(sheet, world, [(tuple(gun), guns["reach"]) for gun in guns["at"] if gun[1] > world.north - 20])
            sheet.line([world.at(12, 0), world.at(target[0] - 6, 0)], 5, INK, share=.6, dash=(22, 20))
            sheet.way([world.at(*point) for point in style.smooth([(8, 0), *way])], width, every=every)
            return sheet.image
        return world, world.draw(under)

    world, ground = view(-15, -39, 247, SIZE, 13, 420)
    sheet = Sheet(game, ground)
    near = 790, 410
    box = (MARGIN + 14, HEIGHT - MARGIN - 44 - near[1], MARGIN + 14 + near[0], HEIGHT - MARGIN - 44)
    x, y = way[past]
    close, picture = view(x - 21, y - 6, x + 4.5, near, 26)
    point_at(sheet, world, box, close)
    sheet.camera(box, picture)
    sheet.title("Round the end of the wall", f"A recorded wave of {wave['units']} walks where no gun can reach it.")
    seconds = lambda tick: f"{tick / 60:.0f} s"
    x, y = world.at(*target)
    sheet.brackets((x - 34, y - 34, x + 34, y + 34), ENEMY)
    sheet.text(*world.at(wall["x"] / 2 + 12, -1.6), "the straight way", LABEL, color=SOFT, anchor="ms", halo=4)
    x, y = world.at(wall["x"] - guns["reach"], 12)
    sheet.text(x + 10, y, "Gun turrets", LABEL, weight="SemiBold", anchor="rs", halo=5)
    sheet.text(x + 10, y + 46, f"reach {guns['reach']} tiles", LABEL, anchor="rs", halo=5)
    x, y = world.at(66, 17)
    sheet.label(x, y, f"{wave['units']} medium biters set out", number=1)
    x, y = world.at(way[formed][0] - 8, way[formed][1])
    sheet.label(x, y - 265, "They form up", f"out of reach, at {seconds(rows[formed]['tick'])}", number=2, anchor="right")
    sheet.label(WIDTH - MARGIN, HEIGHT - 180, "Past the last gun", f"never within {math.floor(wave['nearest_gun'])} tiles", number=3, anchor="right")
    x, y = world.at(*target)
    sheet.label(WIDTH - MARGIN, y - 190, "The target falls", f"at {seconds(wave['ended'])}, no biter lost", number=4, anchor="right")
    sheet.note(f"Recorded on Factorio {trace['game']}, every biter in its place. The line: the way of the leading group.", x=MARGIN, anchor="ls")
    return sheet.image


def smog(sheet, world, chunks):
    """The pollution of the map's chunks, low to high in four steps of the game's own colour for it."""
    values = [value for *_, value in chunks]
    low, high = min(values), max(values)
    for x, y, value in chunks:
        step = min(3, int(4 * (value - low) / (high - low)))
        sheet.block((*world.at(x, y), *world.at(x + 32, y + 32)), "#c2361f", (.02, .08, .14, .2)[step])


def scouting_loop(game, trace):
    path, rows, gap, objective, trip = (trace[key] for key in ("path", "turrets", "gap", "objective", "trip"))
    assert trip["ended"] == "objective" and not trip["entered_reach"] and objective["tied_to"] == gap["at"]
    home = next(index for index, row in enumerate(path) if row[3] != "out")
    # It turns where it sees the objective: both ways share that place.
    out, back = ([(x, y) for _, x, y, _ in part] for part in (path[:home + 1], path[home:]))
    assert math.dist(out[-1], objective["seen"]["at"]) < 2
    scout = game.roles.name("scout", 1)
    # Both ways end clear of the animal that stands between them.
    share = 1 - 2.6 / math.dist(*out[-2:]) if math.dist(*out[-2:]) > 2.6 else 0
    short = tuple(a + (b - a) * share for a, b in zip(*out[-2:]))
    # Where it walks along the line, for the nearer look.
    beside = min(range(1, home), key=lambda index: abs(out[index][0] + 28) + (out[index][1] > -60) * 99)

    def view(west, north, east, size, width, every=0):
        world = World(game, west, north, east, size)
        meadow(world)
        for row in rows:
            for x, y in row["positions"]:
                world.add(row["type"], x, y, "south")
        world.add(objective["name"], *objective["at"])
        world.add("biter-spawner", *trace["nest"])
        for index in (10, beside, home):
            world.unit(scout, *out[index], style.heading(out[index - 1], out[index]))

        def under(canvas, factor):
            sheet = Sheet(game, quiet(canvas), factor)
            smog(sheet, world, trace["pollution_chunks"])
            covered(sheet, world, [(tuple(p), row["reach"]) for row in rows for p in row["positions"]])
            sheet.way([world.at(*p) for p in style.smooth(back)], width * .55, INK, dash=(width * 1.6, width * 1.5), every=0)
            sheet.way([world.at(*p) for p in style.smooth([*out[:-1], short])], width, every=every)
            return sheet.image
        return world, world.draw(under)

    world, ground = view(-190, -178, 132, SIZE, 13, 420)
    sheet = Sheet(game, ground)
    at = world.at
    # What it sees: the panel through the gap.
    sheet.line([at(out[-1][0], out[-1][1] - 3), at(objective["at"][0], objective["at"][1] + 4)], 5, INK, share=.85, dash=(6, 18))
    x, y = at(*objective["at"])
    sheet.brackets((x - 38, y - 38, x + 38, y + 38), ENEMY)
    left, right = (at(gap["at"][0] + side * gap["span"] / 2, gap["at"][1]) for side in (-1, 1))
    sheet.line([left, right], 6, INK, casing=4)
    for x, y in (left, right):
        sheet.line([(x, y - 20), (x, y + 20)], 6, INK, casing=4)
    x, y = at(*gap["at"])
    sheet.text(x - 14, y - 26, f"{gap['span']} tiles", LABEL, weight="Bold", anchor="rs", halo=5)
    for name, x, y in (("Gun turrets", -94, -117), ("Laser turrets", 25, -103), ("Flamethrowers", 54, -119), ("Gun turrets", 80, -24)):
        sheet.text(*at(x, y), name, LABEL - 4, anchor="ms", halo=4)
    sheet.title("The scouting loop", "One recorded scout walks along the line and finds its gap.")
    sheet.label(*at(6, -27), "Out along the pollution", "from its nest", number=1, anchor="right")
    sheet.label(*at(-52, -70), "Along the line", f"{math.floor(min(trip['clear'].values()))} tiles clear of every reach", number=2)
    sheet.label(*at(4, -164), "Looks through the gap", f"and sees a solar panel, {objective['seen']['distance']:.0f} tiles away", number=3)
    sheet.label(*at(6, -49), "Home by its own trail", "It reports the panel and the gap", number=4, anchor="right")
    near = 660, 400
    box = (MARGIN + 14, 730, MARGIN + 14 + near[0], 730 + near[1])
    x, y = out[beside]
    close, picture = view(x - 3.6, y - 2.4, x + 3.6, near, 26)
    sheet.camera(box, picture)
    left, top = at(close.west, close.north)
    right, bottom = at(close.east, close.south)
    sheet.line([(left, top), (right, top), (right, bottom), (left, bottom), (left, top)], 4, INK, share=.9)
    sheet.line([(left, (top + bottom) / 2), (box[2] + 14, (box[1] + box[3]) / 2)], 3, INK, share=.6)
    sheet.note(f"Factorio {trace['game']}. The way is recorded, the red ground is the pollution by chunk.", x=MARGIN, anchor="ls")
    return sheet.image


def way_home(game, trace):
    gun, events, path = (trace[key] for key in ("gun", "events", "path"))
    margin = gun["reach"] + gun["margin"]
    between = lambda first, last: [(x, y) for tick, x, y, _ in path if first <= tick <= last]
    before, around = between(0, events["gun_seen"]), between(events["left_the_spot"], events["delivered"])
    away = [math.dist(point, gun["at"]) for point in around]
    clear = next(index for index, far in enumerate(away) if far >= margin)
    nearest = min(away[clear:])
    scout = game.roles.name("scout", 1)
    x, y = events["seen_at"]

    def view(west, north, east, size, width, every=0):
        world = World(game, west, north, east, size)
        meadow(world)
        world.add("gun-turret", *gun["at"], "north")
        world.unit(scout, x, y, .5, 4)
        for share in (.3, .5, .7):
            index = round(share * len(around))
            world.unit(scout, *around[index], style.heading(around[index - 2], around[index]))

        def under(canvas, factor):
            sheet = Sheet(game, quiet(canvas), factor)
            covered(sheet, world, [(tuple(gun["at"]), gun["reach"])])
            middle, far = world.at(*gun["at"]), margin * world.scale
            circle = [(middle[0] + far * math.cos(math.radians(a)), middle[1] + far * math.sin(math.radians(a))) for a in range(-180, 181)]
            sheet.line(circle, 5, PLAYER, dash=(20, 18))
            sheet.way([world.at(*p) for p in style.smooth(before)], 8, SOFT, tip=False)
            sheet.way([world.at(*p) for p in style.smooth(around)], width, every=every)
            return sheet.image
        return world, world.draw(under)

    world, ground = view(-65, -98, 60, SIZE, 15, 470)
    sheet = Sheet(game, ground)
    sheet.title("The way home", "A new gun beside its trail: the scout goes round it.")
    gx, gy = world.at(*gun["at"])
    sheet.text(gx, gy + 100, f"reach {gun['reach']} tiles", LABEL, weight="SemiBold", anchor="ms", halo=5)
    far = margin * world.scale * .7071
    sheet.text(gx + far + 26, gy - far - 14, f"its margin, {margin} tiles", LABEL, halo=5)
    px, py = world.at(*min(before, key=lambda point: abs(point[1] + 32)))
    sheet.text(px + 30, py + 30, "its trail", LABEL, color=SOFT, halo=5)
    left, top, right, bottom = sheet.label(1810, 250, "Sees a gun that was not there", f"{events['gun_seen_distance']:.1f} tiles away, too near", number=1)
    sheet.leader((left, (top + bottom) / 2), world.at(x + 1.6, y - 1))
    sheet.label(870, 560, "Goes round it", f"{nearest:.1f} tiles away or more", number=2, anchor="right")
    sheet.label(1000, HEIGHT - 220, "Home", "to report", number=3, anchor="right")
    near = 560, 380
    box = (MARGIN + 14, HEIGHT - MARGIN - 44 - near[1], MARGIN + 14 + near[0], HEIGHT - MARGIN - 44)
    _, picture = view(x - 2.9, y - 2.5, x + 2.9, near, 30)
    sheet.camera(box, picture)
    sheet.note(f"Factorio {trace['game']}. The test has put the scout back at 1.", x=MARGIN, anchor="ls")
    return sheet.image
