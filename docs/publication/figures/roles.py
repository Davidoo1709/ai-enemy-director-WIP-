"""The picture of the role units: the seven roles as the mod tints them, in their five tiers and true sizes."""
from .game import pictures
from .maps import quiet
from .sheet import HEAD, HEIGHT, LABEL, MARGIN, NOTE, SIZE, SOFT, WIDTH, Sheet
from .world import World

TIERS = ("Small", "Medium", "Big", "Behemoth", "Nightmare")
# The turret damage types of the mod's table, each with the icon of the thing that deals it.
DAMAGE = {"physical": "gun-turret", "laser": "laser-turret", "fire": "flamethrower-turret", "explosion": "grenade",
          "electric": "discharge-defense-equipment"}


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


def role_units(game):
    roles = game.roles
    low, high = (roles.row("artillery", tier).range for tier in (1, 4))
    rows = (("scout", "Scout", f"Sees turrets at {game.far_sight.guns} tiles, buildings at {game.far_sight.buildings}"), ("tank", "Tank", "Slow and tough, draws the fire"),
            ("runner", "Runner", "Fast and fragile"), ("swarm", "Swarm", "Small, cheap, many"),
            ("artillery", "Artillery", f"Spits {low} to {high} tiles far"), ("mirror", "Laser-resistant", "Goes where lasers stand"),
            ("ceramic", "Fire-resistant", "Goes where flames burn"))
    left, step = 236, (WIDTH - MARGIN - 236) / len(rows)
    step_of = lambda column, tier: (3 + 5 * tier + 3 * column) % 16
    # Each tier stands clear below the one before it, at the largest scale for which all five find room.
    ends = [[reach_of(game, roles.name(role, tier), step_of(column, tier)) for column, (role, _, _) in enumerate(rows)]
            for tier in range(1, 6)]
    spans = [(min(top for top, _ in tier), max(bottom for _, bottom in tier)) for tier in ends]
    top, room, gap = 282, 700, 12
    scale = (room - 4 * gap) / sum(bottom - above for above, bottom in spans)
    levels = []
    for above, bottom in spans:
        levels.append(top - above * scale)
        top += (bottom - above) * scale + gap
    world = World(game, 0, 0, WIDTH / scale, SIZE, seed=4)
    world.ground("grass-1")
    for name, share in (("green-carpet-grass", .01), ("green-hairy-grass", .02), ("small-rock", .004), ("tiny-rock", .008)):
        world.scatter(name, share)
    for column, (role, _, _) in enumerate(rows):
        for tier, level in enumerate(levels, 1):
            unit = roles.name(role, tier)
            world.unit(unit, (left + step * (column + .5)) / scale - .4, level / scale, HEADING, step_of(column, tier))
    sheet = Sheet(game, world.draw(lambda canvas, factor: quiet(canvas, .95, .6)))
    sheet.title("Seven roles, five tiers", "Off by default: only the scout is always there.")
    for tier, level, unlock in zip(TIERS, levels, game.roles.UNLOCK.values()):
        sheet.text(MARGIN, level, tier, LABEL, weight="SemiBold", halo=5)
        if tier != "Small":
            sheet.text(MARGIN, level + 38, f"evolution {unlock:g}", NOTE - 2, color="#e8e4de", halo=4)
    top, bottom, gap = 996, HEIGHT - MARGIN, 12
    for column, (role, name, does) in enumerate(rows):
        x = left + step * column
        box = (x + gap / 2, top, x + step - gap / 2, bottom)
        sheet.window(box)
        x += gap / 2 + 24
        sheet.text(x, top + 60, name, LABEL, weight="Bold", color=HEAD)
        for index, line in enumerate(sheet.lines(does, NOTE, step - 56)):
            sheet.text(x, top + 108 + 40 * index, line, NOTE)
        for index, (word, listed) in enumerate((("resists", roles.strong), ("weak to", roles.weak))):
            level = top + 204 + 90 * index
            sheet.text(x, level + 52, word, NOTE, color=SOFT)
            kinds = list(listed(role, 3).values())
            for seat, kind in enumerate(kinds):
                sheet.slot((x + 126 + 74 * seat, level + 4, x + 196 + 74 * seat, level + 74))
                sheet.icon(f"__base__/graphics/icons/{DAMAGE[kind]}.png", x + 161 + 74 * seat, level + 39, 56)
            if not kinds:
                sheet.text(x + 126, level + 52, "little" if word == "resists" else "any turret", NOTE)
    return sheet.image
