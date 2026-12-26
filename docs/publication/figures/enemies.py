"""The picture of the enemies: the biters and spitters in their five sizes, plain and in the colors of what they resist,
and the scout."""
from .game import pictures
from .maps import quiet
from .sheet import HEAD, HEIGHT, LABEL, MARGIN, NOTE, SIZE, WIDTH, Sheet
from .world import World

TIERS = ("Small", "Medium", "Big", "Behemoth", "Nightmare")
# The damage types that turrets and ammunition of the base game deal, each with its name for a player and the icon of a thing
# that deals it.
DAMAGE = {"physical": ("Bullets", "gun-turret"), "laser": ("Lasers", "laser-turret"), "fire": ("Fire", "flamethrower-turret"),
          "explosion": ("Explosions", "grenade")}
HEADING = .4  # The animals look south-east.


def reach_of(game, unit, frame):
    """How far an animal is drawn above and below its place, in tiles, its shadow left out."""
    ends = []
    for sprite in pictures(game.prototype("unit", unit)["run_animation"], HEADING, frame):
        if not sprite.shadow:
            _, cover = game.blended(sprite, 64)
            _, top, _, bottom = cover.point([0] * 40 + [255] * 216).getbbox() or (0, 0, 0, 0)
            ends.append((sprite.shift[1] + (top - cover.height / 2) / 64, sprite.shift[1] + (bottom - cover.height / 2) / 64))
    return min(top for top, _ in ends), max(bottom for _, bottom in ends)


def resisting(game, parent, kind):
    """The unit that resists the damage type most, among those that descend from the parent."""
    return max((row["step"], name) for name, row in game.adapted.items() if (row["parent"], row["against"]) == (parent, kind))[1]


def enemies(game):
    unit = game.roles.name
    # A column is a kind of enemy: its name, its icon if it has one, what it does, and its animals for a tier.
    pair = lambda tier: [unit("biter", tier), unit("spitter", tier)]
    most = max(row["step"] for row in game.adapted.values())
    columns = [("Plain", None, "Small to Behemoth as in the base game", pair)]
    for kind, (name, icon) in DAMAGE.items():
        columns.append((name, icon, f"Resist {kind} damage", lambda tier, kind=kind: [resisting(game, parent, kind) for parent in pair(tier)]))
    columns.append(("Scout", None, f"Sees turrets at {game.far_sight.guns} tiles",
                    lambda tier: [unit("scout", tier)]))
    left, top, foot, gap = 236, 282, 1136, 12
    # The scout stands alone and needs less room.
    room = (WIDTH - MARGIN - left) / (len(columns) - .3)
    step_of = lambda column, seat, tier: (3 + 5 * tier + 3 * column + 7 * seat) % 16
    # Each tier stands clear below the one before it, at the largest scale for which all five find room.
    ends = [[reach_of(game, name, step_of(column, seat, tier)) for column, (*_, names) in enumerate(columns) for seat, name in enumerate(names(tier))]
            for tier in range(1, 6)]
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
    wide = lambda column: room * (.7 if column == len(columns) - 1 else 1)
    for tier, level in enumerate(levels, 1):
        for column, (*_, names) in enumerate(columns):
            animals = names(tier)
            for seat, name in enumerate(animals):
                x = left + room * column + wide(column) * (seat + .5) / len(animals)
                world.unit(name, x / scale - .3, level / scale, HEADING, step_of(column, seat, tier))
    sheet = Sheet(game, world.draw(lambda canvas, factor: quiet(canvas, .95, .6)))
    sheet.title("They resist what kills them", f"Biters and spitters adapt to the damage your defenses deal, up to {most}% on Nightmare.")
    for tier, level, unlock in zip(TIERS, levels, game.roles.UNLOCK.values()):
        sheet.text(MARGIN, level, tier, LABEL, weight="SemiBold", halo=5)
        if tier != "Small":
            sheet.text(MARGIN, level + 38, f"evolution {unlock:g}", NOTE - 2, color="#e8e4de", halo=4)
    for column, (name, icon, does, _) in enumerate(columns):
        x = left + room * column
        sheet.window((x + 6, 1168, x + wide(column) - 6, HEIGHT - 100))
        x += 30
        sheet.text(x, 1222, name, LABEL, weight="Bold", color=HEAD)
        wrap = wide(column) - 48
        if icon:
            sheet.slot((x + wide(column) - 118, 1180, x + wide(column) - 48, 1250))
            sheet.icon(f"__base__/graphics/icons/{icon}.png", x + wide(column) - 83, 1215, 56)
        for index, line in enumerate(sheet.lines(does, NOTE, wrap)):
            sheet.text(x, 1282 + 38 * index, line, NOTE)
    sheet.note("The Nightmare size comes on Nightmare only. Colors at the highest step. A damage type of another mod gets a color of its own.",
               x=WIDTH / 2, y=HEIGHT - 42, anchor="ms")
    return sheet.image
