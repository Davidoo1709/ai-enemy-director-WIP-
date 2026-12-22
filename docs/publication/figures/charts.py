"""The pictures with measured figures: versions of the mod against the base game, the three arms, the cost per tick.

gallery/versions.json, written by qa/war_versions.py, holds the runs that the first of them shows:

    {"engine": "2.1.25", "ticks": 60000, "seeds": 32,
     "arms": ["base", "0.33", "0.34"],
     "levels": {"medium": {"value": [ROW, ROW, ROW], "inside": [...], "turrets": [...]}, "hard": {...}, "nightmare": {...}}}

arms are the base game (if it was played) and versions of the mod, the old one first. A ROW is {"value": mean of a run,
"between": [low, high]} with the 95% interval, one for each arm in their order; null, or a measure left out, was not
measured and is not drawn. value is all that fell, inside what fell inside the walls of the factory, both in raw
resources; turrets are the turrets destroyed and lost the units that the enemy lost.
"""
import math

from .maps import column, meadow, quiet
from . import sheet as style
from .sheet import DARK, HEAD, HEIGHT, INK, LABEL, LEAD, MARGIN, NOTE, SIZE, SOFT, WIDTH, Sheet
from .world import World

# Told apart by every eye on the wells of the windows; the base game is the grey that the others are measured against.
BASE, OLD, NEW, MODEL = "#b8b2aa", "#a4551c", "#ec8410", "#2f80d8"
TOP = 284  # Where the windows below the title begin.
GAP = 28
MEASURES = {"value": "Destroyed per run, in raw resources", "inside": "Of that inside the factory", "turrets": "Turrets destroyed per run",
            "lost": "Units the enemy lost per run"}


def wall_scene(world):
    """A wave that comes through a wall, for the band beside the title."""
    for x in range(-1, 118):
        if 84 <= x <= 90:
            world.wreck("stone-wall", x + .5, 8.5)
        else:
            world.add("stone-wall", x + .5, 8.5)
    for x in (66, 73, 80, 95, 102, 109):
        world.add("gun-turret", x, 11.2, "north")
    world.wreck("gun-turret", 87, 11.4)
    world.fire(87.5, 11.8)
    for index, (x, y, turn) in enumerate(column([(108, -9), (98, 0), (87.5, 4), (87.5, 10)], 26, wide=3, gap=2.8)):
        world.unit("behemoth-biter" if index < 2 else "big-spitter" if index % 4 == 3 else "big-biter", x, y, turn)


def factory_scene(world):
    """Rows of machines, for the band beside the title."""
    for row, y in enumerate((2.5, 10)):
        for index, x in enumerate(range(65, 118, 8)):
            world.add("electric-furnace" if (index + row) % 2 else "assembling-machine-2", x, y)
            world.add("inserter", x + 2, y, "west")
            world.add("assembling-machine-2", x + 4, y)
            world.add("inserter", x + 6, y, "west")
    for y, direction in ((5.5, "east"), (6.5, "east")):
        for x in range(62, 118):
            world.add("fast-transport-belt", x + .5, y, direction)


def backdrop(game, scene):
    world = World(game, 0, 0, 116, SIZE, seed=12)
    meadow(world)
    scene(world)
    return Sheet(game, world.draw(lambda canvas, factor: quiet(canvas, .7, .65)))


def legend(sheet, right, y, entries):
    """The names of the colours, from the right edge."""
    for color, name in reversed(entries):
        right -= sheet.wide(name, LABEL - 4)
        sheet.text(right, y, name, LABEL - 4, color=SOFT)
        sheet.block((right - 40, y - 26, right - 14, y), color, radius=5)
        right -= 40 + 36


def bars(sheet, box, title, groups, colors, size=LABEL, widest=92):
    """A window with columns in groups. groups: [(name, [row or None for each colour])]."""
    sheet.window(box)
    sheet.text(box[0] + 32, box[1] + 60, title, LABEL, weight="SemiBold", color=HEAD)
    well = (box[0] + 18, box[1] + 92, box[2] - 18, box[3] - 18)
    sheet.well(well)
    groups = [(name, [(color, row) for color, row in zip(colors, rows) if row]) for name, rows in groups]
    groups = [(name, rows) for name, rows in groups if rows]
    most = max(row["between"][1] for _, rows in groups for _, row in rows) or 1
    base, height = well[3] - 94, well[3] - well[1] - 94 - 84
    room = (well[2] - well[0] - 40) / len(groups)
    thick = min(widest, room * .82 / max(len(rows) for _, rows in groups) - 14)
    for index, (name, rows) in enumerate(groups):
        middle = well[0] + 20 + room * (index + .5)
        left = middle - (len(rows) * (thick + 14) - 14) / 2
        for seat, (color, row) in enumerate(rows):
            x = left + seat * (thick + 14)
            top, low, high = (base - height * value / most for value in (row["value"], *row["between"]))
            if base - top >= 1:
                sheet.block((x, top, x + thick, base), color, radius=min(8, (base - top) / 2), corners=(True, True, False, False))
            centre = x + thick / 2
            for grow, ink in ((3, DARK), (0, INK)):
                sheet.block((centre - 2 - grow, high - grow, centre + 2 + grow, low + grow), ink)
                for level in (high, low):
                    sheet.block((centre - 12 - grow, level - 2 - grow, centre + 12 + grow, level + 2 + grow), ink)
            sheet.text(centre, high - 20, f"{row['value']:,.0f}", size, weight="Bold", anchor="ms")
        sheet.text(middle, base + 50, name, LABEL, anchor="ms", color="#e8e4de")
    sheet.block((well[0] + 20, base, well[2] - 20, base + 3), "#6b6660")


def versions(game, data):
    """Versions of the mod on each difficulty, against the base game where it was played."""
    arms, levels = data["arms"], data["levels"]
    name = {arm: "Base game" if arm == "base" else f"Mod {arm}" for arm in arms}
    colors = [BASE, OLD, NEW] if len(arms) == 3 else [BASE if arms[0] == "base" else OLD, NEW]
    sheet = backdrop(game, wall_scene)
    title = "Against the base game" if arms[0] == "base" else f"{arms[-1]} against {arms[0]}"
    sheet.title(title, f"{data['seeds']} test wars of {data['ticks'] / 3600:.0f} minutes for each bar.")
    shown = [measure for measure in MEASURES if any(any(row for row in level.get(measure, [])) for level in levels.values())][:3]
    halfway = MARGIN + (WIDTH - 2 * MARGIN) * (.62 if len(shown) > 1 else 1) - (GAP / 2 if len(shown) > 1 else 0)
    foot = HEIGHT - 96
    boxes = [(MARGIN, TOP, round(halfway), foot)]
    if len(shown) > 1:
        high = (foot - TOP - GAP * (len(shown) - 2)) / (len(shown) - 1)
        boxes += [(round(halfway + GAP), round(TOP + (high + GAP) * k), WIDTH - MARGIN, round(TOP + (high + GAP) * k + high)) for k in range(len(shown) - 1)]
    for index, (measure, box) in enumerate(zip(shown, boxes)):
        bars(sheet, box, MEASURES[measure], [(level.capitalize(), rows.get(measure, [])) for level, rows in levels.items()], colors,
             *((46, 118) if index == 0 else (LABEL, 92)))
    legend(sheet, boxes[0][2] - 32, TOP + 60, [(color, name[arm]) for color, arm in zip(colors, arms)])
    sheet.note(f"Factorio {data['engine']}, same start saves, a script plays the defender. Thin lines: 95% intervals, the reach of chance.",
               x=WIDTH / 2, y=HEIGHT - 42, anchor="ms")
    return sheet.image


def comparison(game, data):
    """The base game, the mod alone and the mod with the model."""
    arms, colors = data["arms"], (BASE, NEW, MODEL)
    order = ("base", "alone", "model")
    rows = lambda measure: [arms[arm][measure] for arm in order]
    sheet = backdrop(game, wall_scene)
    sheet.title("Three ways to play", f"{data['runs']} test wars of {data['ticks'] / 3600:.0f} minutes each, mod {data['mod']}.")
    foot, middle = HEIGHT - 96, MARGIN + round((WIDTH - 2 * MARGIN) * .58)
    box = (MARGIN, TOP, middle, foot)
    bars(sheet, box, "Destroyed per run, in raw resources", [("Inside the walls", rows("inside")), ("Everything", rows("value"))], colors, 46, 118)
    right, half = middle + GAP, (TOP + foot - GAP) // 2
    bars(sheet, (right, TOP, WIDTH - MARGIN, half), "The line of the factory was broken",
         [(f"runs of {data['runs']}", rows("broken"))], colors)
    box = (right, half + GAP, WIDTH - MARGIN, foot)
    sheet.window(box)
    sheet.text(box[0] + 32, box[1] + 60, "Lost inside the walls, over time", LABEL, weight="SemiBold", color=HEAD)
    well = (box[0] + 18, box[1] + 92, box[2] - 18, box[3] - 18)
    sheet.well(well)
    left, base, wide, high = well[0] + 44, well[3] - 84, well[2] - well[0] - 214, well[3] - well[1] - 84 - 66
    peak, minutes = max(max(row) for row in data["course"].values()), data["ticks"] / 3600
    for minute in range(0, int(minutes) + 1, 5):
        x = left + wide * minute / minutes
        sheet.block((x - 1, base - high, x + 1, base), "#3a3835")
        sheet.text(x, base + 46, f"{minute} min", NOTE, color=SOFT, anchor="ms" if minute else "ls")
    sheet.block((left, base, left + wide, base + 3), "#6b6660")
    for arm, color in zip(order, colors):
        course = data["course"][arm]
        sheet.line([(left + wide * i / (len(course) - 1), base - high * value / peak) for i, value in enumerate(course)], 7, color)
        sheet.disc(left + wide, base - high * course[-1] / peak, 13, "#1c1b1a")
        sheet.disc(left + wide, base - high * course[-1] / peak, 9, color)
    ends = {arm: data["course"][arm][-1] for arm in order}
    sheet.text(left + wide + 28, base - high + 14, f"{max(ends.values()):,.0f}", LABEL, weight="Bold")
    sheet.text(left + wide + 28, base - high * ends["base"] / peak + 14, f"{ends['base']:,.0f}", LABEL, weight="Bold")
    legend(sheet, middle - 32, TOP + 60, [(BASE, "Base game"), (NEW, "Mod"), (MODEL, "Mod and model")])
    sheet.note(f"Factorio {' and '.join(data['engines'])}, Medium, same start saves. Thin lines: 95% intervals, the reach of chance.",
               x=WIDTH / 2, y=HEIGHT - 42, anchor="ms")
    return sheet.image


def performance(game, data):
    """The time of the mod's script and of a whole update on a large factory."""
    engines = data["engines"]
    scripts = [engine["script"] for engine in engines]
    mean = lambda values: sum(values) / len(values)
    tick, budget = mean([script["per_tick_ms"] for script in scripts]), 1000 / 60
    sheet = backdrop(game, factory_scene)
    sheet.title("What it costs a megabase", "About 3,000 science packs a minute, without the model.")
    foot, middle = HEIGHT - 96, MARGIN + 1190
    box = (MARGIN, TOP, middle, foot)
    sheet.window(box)
    left, right = box[0] + 44, box[2] - 44
    sheet.text(left, TOP + 60, "The regular work of the mod's script", LABEL, weight="SemiBold", color=HEAD)
    sheet.text(left - 8, TOP + 300, f"{tick:.1f} ms", 230, weight="Bold")
    sheet.text(left, TOP + 366, "a tick, on average", LEAD, color="#e8e4de")
    level = TOP + 430
    sheet.block((left, level, right, level + 44), "#171615", radius=8)
    sheet.block((left, level, left + (right - left) * tick / budget, level + 44), NEW, radius=8)
    sheet.text(right, level + 92, f"{budget:.1f} ms: the whole tick at 60 UPS", NOTE, color=SOFT, anchor="rs")
    slots = [script["slot_ms"] for script in scripts]
    stats = ((f"{mean([slot['mean'] for slot in slots]):.0f} ms", f"when it works, once every {scripts[0]['slot_ticks']} ticks"),
             (f"{max(slot['p95'] for slot in slots):.0f} ms", "or more in one of twenty of those"),
             (f"{max(slot['max'] for slot in slots):.0f} ms", f"the longest step in {scripts[0]['ticks']:,} ticks"))
    for index, (value, meaning) in enumerate(stats):
        y = TOP + 672 + 126 * index
        sheet.block((left, y - 86, right, y - 84), "#45413d")
        sheet.text(left + 210, y, value, 64, weight="Bold", anchor="rs")
        sheet.text(left + 246, y - 4, meaning, LABEL, color="#e8e4de")

    box = (middle + GAP, TOP, WIDTH - MARGIN, foot)
    sheet.window(box)
    sheet.text(box[0] + 32, TOP + 60, "One whole update of the game", LABEL, weight="SemiBold", color=HEAD)
    legend(sheet, box[2] - 32, TOP + 60, [(BASE, "without"), (NEW, "with the mod")])
    well = (box[0] + 18, TOP + 92, box[2] - 18, foot - 18)
    sheet.well(well)
    zero, end, base = well[0] + 44, well[2] - 60, well[3] - 92
    most = 5 * math.ceil(max(max(e["update_ms"]["mod"] + e["update_ms"]["base"]) for e in engines) / 5)
    at = lambda value: zero + (end - zero) * value / most
    for value in range(0, most + 1, 10):
        sheet.block((at(value) - 1, well[1] + 60, at(value) + 1, base), "#3a3835")
        sheet.text(at(value), base + 48, f"{value} ms" if value else "0", NOTE, color=SOFT, anchor="ms")
    space = (base - well[1] - 60) / len(engines)
    for index, engine in enumerate(engines):
        y = well[1] + 60 + space * index
        sheet.text(zero + 4, y + 66, f"Factorio {engine['engine']}", LABEL, weight="SemiBold")
        for seat, (key, color) in enumerate((("base", BASE), ("mod", NEW))):
            runs, level = engine["update_ms"][key], y + 98 + 106 * seat
            sheet.block((zero, level, at(mean(runs)), level + 84), color, radius=8, corners=(False, True, True, False))
            sheet.text(zero + 24, level + 58, f"{mean(runs):.1f} ms", 48, weight="Bold", color=DARK)
            for run in runs:
                sheet.disc(at(run), level + 42, 13, DARK)
                sheet.disc(at(run), level + 42, 9, INK)
    sheet.line([(at(budget), well[1] + 56), (at(budget), base)], 4, INK, dash=(16, 12), share=.8)
    sheet.text(at(budget) + 14, well[1] + 52, "60 UPS", NOTE, color=SOFT)
    sheet.note(f"Mod {data['mod']}. Dots: the runs of {engines[0]['ticks_per_run']:,} ticks. Without the mod, too, our test PC runs this factory below 60 UPS.",
               x=WIDTH / 2, y=HEIGHT - 42, anchor="ms")
    return sheet.image
