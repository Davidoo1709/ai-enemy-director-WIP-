"""The picture of the enemies: the biter, the spitter and the scout in their five sizes, and how much of the damage every one
of a wave resists against a defense of one, two and three types."""
from .game import pictures
from .maps import quiet
from .sheet import HEAD, HEIGHT, LABEL, MARGIN, NOTE, SIZE, WIDTH, Sheet
from .world import World

TIERS = ("Small", "Medium", "Big", "Behemoth", "Nightmare")
DIFFICULTIES = ("Easy", "Medium", "Hard", "Nightmare")
# A defense of one, two and three types of damage, by the turrets of the base game that deal them.
DEFENSES = (("One type", ("gun-turret",)), ("Two types", ("gun-turret", "laser-turret")),
            ("Three and more", ("gun-turret", "laser-turret", "flamethrower-turret")))
HEADING = .4  # The animals look south-east.
TABLE = 1190  # Where the table begins.


def reach_of(game, unit, frame):
    """How far an animal is drawn above and below its place, in tiles, its shadow left out."""
    ends = []
    for sprite in pictures(game.prototype("unit", unit)["run_animation"], HEADING, frame):
        if not sprite.shadow:
            _, cover = game.blended(sprite, 64)
            _, top, _, bottom = cover.point([0] * 40 + [255] * 216).getbbox() or (0, 0, 0, 0)
            ends.append((sprite.shift[1] + (top - cover.height / 2) / 64, sprite.shift[1] + (bottom - cover.height / 2) / 64))
    return min(top for top, _ in ends), max(bottom for _, bottom in ends)


def table(sheet, game, left, top, right, bottom):
    """What an animal resists at most: a row for each difficulty, a column for each defense."""
    sheet.window((left, top, right, bottom))
    sheet.text(left + 34, top + 62, "Every animal of a wave resists", LABEL, weight="Bold", color=HEAD)
    sheet.text(left + 34, top + 108, "all the damage your defense deals, at most", NOTE)
    first, icon = left + 250, 60
    room = (right - 24 - first) / len(DEFENSES)
    head, line = top + 262, (bottom - 40 - top - 290) / len(DIFFICULTIES)
    for column, (name, turrets) in enumerate(DEFENSES):
        middle = first + room * (column + .5)
        for seat, turret in enumerate(turrets):
            x = middle + (seat - (len(turrets) - 1) / 2) * (icon + 12)
            sheet.slot((x - icon / 2 - 4, head - 104, x + icon / 2 + 4, head - 36))
            sheet.icon(f"__base__/graphics/icons/{turret}.png", x, head - 70, icon - 10)
        sheet.text(middle, head + 6, name, NOTE, weight="SemiBold", anchor="ms")
    for row, difficulty in enumerate(DIFFICULTIES):
        upper = head + 34 + line * row
        sheet.well((left + 24, upper, right - 24, upper + line - 14))
        base = upper + (line - 14) / 2
        sheet.text(left + 50, base, difficulty, LABEL, weight="SemiBold", anchor="lm")
        for column, percent in enumerate(game.highest[difficulty.lower()]):
            sheet.text(first + room * (column + .5), base, f"{percent}%", 62, weight="Bold", color=HEAD, anchor="mm")


def enemies(game):
    unit = game.roles.name
    columns = (("Biter", "biter"), ("Spitter", "spitter"), ("Scout", "scout"))
    left, top, foot, gap = 270, 350, HEIGHT - 110, 14
    room = (TABLE - 40 - left) / len(columns)
    step_of = lambda column, tier: (3 + 5 * tier + 7 * column) % 16
    # Each tier stands clear below the one before it, at the largest scale for which all five find room.
    ends = [[reach_of(game, unit(role, tier), step_of(column, tier)) for column, (_, role) in enumerate(columns)] for tier in range(1, 6)]
    spans = [(min(above for above, _ in tier), max(bottom for _, bottom in tier)) for tier in ends]
    scale = (foot - top - 4 * gap) / sum(bottom - above for above, bottom in spans)
    levels = []
    for above, bottom in spans:
        levels.append(top - above * scale)
        top += (bottom - above) * scale + gap
    world = World(game, 0, 0, WIDTH / scale, SIZE, seed=4)
    world.ground("grass-1")
    for name, share in (("green-carpet-grass", .01), ("green-hairy-grass", .02), ("small-rock", .004), ("tiny-rock", .008)):
        world.scatter(name, share)
    for tier, level in enumerate(levels, 1):
        for column, (_, role) in enumerate(columns):
            world.unit(unit(role, tier), (left + room * (column + .5)) / scale - .3, level / scale, HEADING, step_of(column, tier))
    sheet = Sheet(game, world.draw(lambda canvas, factor: quiet(canvas, .95, .6)))
    most = max(max(row) for row in game.highest.values())
    sheet.title("They resist what kills them", f"Biters and spitters learn the damage your defense deals, up to {most}% on Nightmare.")
    for column, (name, _) in enumerate(columns):
        sheet.text(left + room * (column + .5), 322, name, LABEL, weight="Bold", color=HEAD, anchor="ms", halo=5)
    for tier, level, unlock in zip(TIERS, levels, game.roles.UNLOCK.values()):
        sheet.text(MARGIN, level, tier, LABEL, weight="SemiBold", halo=5)
        if tier != "Small":
            sheet.text(MARGIN, level + 38, f"evolution {unlock:g}", NOTE - 2, color="#e8e4de", halo=4)
    table(sheet, game, TABLE, 300, WIDTH - MARGIN, HEIGHT - 240)
    for index, value in enumerate(("Against one or two types, a new weapon works in full until they learn it.",
                                   "Small animals stop at 50%. The scout learns nothing.",
                                   "The Nightmare size comes on Nightmare only.")):
        sheet.text(TABLE, HEIGHT - 170 + 44 * index, value, NOTE, halo=5)
    return sheet.image
