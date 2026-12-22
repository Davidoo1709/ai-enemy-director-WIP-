"""The picture of who decides: four questions of a war, each with a drawn scene and the one that answers it."""
import random

from .factory import spots
from .maps import column, meadow, quiet
from . import sheet as style
from .sheet import DARK, HEAD, HEIGHT, INK, LABEL, LEAD, MARGIN, PLAYER, SIZE, WIDTH, Sheet
from .world import World


def strike(world):
    """A wave before a line, with two targets behind it."""
    for y in range(-1, 14):
        world.add("stone-wall", 21.5, y + .5)
    for y in (0.9, 5.6, 10.3):
        world.add("laser-turret", 24, y, "west")
    world.add("solar-panel", 30, 2.5)
    world.add("solar-panel", 33, 2.5)
    world.add("radar", 31.5, 9.5)
    for x, y, turn in column([(-6, 6.4), (11.5, 6.4)], 16, gap=2.9):
        world.unit("big-biter", x, y, turn)
    ways = [[(13.5, 5.6), (17, 4), (20, 2.8), (27.5, 2.6)], [(13.5, 7.2), (17, 8.6), (20, 9.6), (28.5, 9.6)]]
    return ways


def defend(world):
    """A nest under fire and the animals around it."""
    for name, x, y in (("biter-spawner", 7, 4.5), ("spitter-spawner", 14.5, 8.2)):
        world.add(name, x, y)
    for x, y in ((29, 2.4), (29, 6), (29, 9.6)):
        world.add("gun-turret", x, y, "west")
    world.fire(16, 8.2)
    for index, (x, y, turn) in enumerate(spots([(12, 4), (20, 6.5)], 11, 3.4, lambda x, y: abs(x - 14.5) > 3.4 or y < 5, 4)):
        world.unit("big-spitter" if index % 3 == 0 else "medium-biter", x, y, .25)
    return [[(20, 6.4), (26.5, 6.4)]]


def attack(world):
    """A wave at a hole in a wall."""
    for x in range(-1, 37):
        if 14 <= x <= 21:
            world.wreck("stone-wall", x + .5, 5.5)
        else:
            world.add("stone-wall", x + .5, 5.5)
    world.wreck("gun-turret", 20.5, 1.8)
    world.fire(20.9, 2.1)
    for x in (4, 10, 26, 31):
        world.add("gun-turret", x, 2.5, "south")
    for index, (x, y, turn) in enumerate(column([(18, 20), (18, 4.6)], 18, wide=3, gap=2.5)):
        world.unit("behemoth-biter" if index < 2 else "big-biter" if index < 10 else "big-spitter", x, y, turn, pose="attack" if index < 2 else "run")
    return []


def hatch(world):
    """Nests, a fresh clutch and a scout that leaves."""
    for name, x, y in (("biter-spawner", 6, 4), ("biter-spawner", 14, 8.2), ("spitter-spawner", 23, 4.5)):
        world.add(name, x, y)
    world.add("medium-worm-turret", 4.5, 9.8)
    draw = random.Random(4)
    clear = lambda x, y: all(abs(x - a) > 3.6 or abs(y - b) > 3 for a, b in ((6, 4), (14, 8.2), (23, 4.5), (4.5, 9.8)))
    for index, (x, y, _) in enumerate(spots([(9, 5), (27, 6.5)], 10, 3.6, clear, 5)):
        world.unit(("small-biter", "medium-biter", "small-spitter")[index % 3], x, y, draw.uniform(.2, .45))
    world.unit("fed-scout-biter-2", 31.5, 7.2, .27)
    return []


def who_decides(game):
    draw = World(game, 0, 0, 90, SIZE, seed=31)
    meadow(draw)
    sheet = Sheet(game, draw.draw(lambda canvas, factor: quiet(canvas, .5, .6)))
    sheet.title("Who decides?", "The mod's rules play the war. A small local model may answer two questions.")
    cards = ((strike, "Where does the wave strike?", True), (defend, "What do a nest's defenders do?", True),
             (attack, "How does a wave attack?", False), (hatch, "What does the colony hatch and scout?", False))
    gap, top, foot = 28, 284, 96
    wide = (WIDTH - 2 * MARGIN - gap) / 2
    high = (HEIGHT - MARGIN - foot - top - gap) / 2
    for index, (scene, question, asked) in enumerate(cards):
        left, upper = MARGIN + (wide + gap) * (index % 2), top + (high + gap) * (index // 2)
        box = tuple(map(round, (left, upper, left + wide, upper + high)))
        sheet.window(box)
        view = (box[0] + 14, box[1] + 14, box[2] - 14, box[3] - 112)
        world = World(game, 0, 0, 36, (view[2] - view[0], view[3] - view[1]), seed=index + 40)
        meadow(world)
        ways = scene(world)

        def under(canvas, factor):
            ground = Sheet(game, quiet(canvas, .85, .75), factor)
            for way in ways:
                ground.way([world.at(*point) for point in style.smooth(way, 3)], 14)
            return ground.image
        sheet.image.paste(world.draw(under), view[:2])
        sheet.slice(view, (183, 128), 8, scale=2, shadow=1)
        level = box[3] - 40
        sheet.text(box[0] + 32, level, question, LEAD, weight="SemiBold", color=HEAD)
        answers = ("rules", "or the model") if asked else ("rules",)
        right = box[2] - 28
        for answer in reversed(answers):
            width = sheet.wide(answer, LABEL, "SemiBold") + 40
            model = "model" in answer
            sheet.block((right - width, level - 46, right, level + 18), PLAYER if model else "#58534e", radius=8)
            sheet.text(right - width / 2, level - 1, answer, LABEL, weight="SemiBold", color=DARK if model else INK, anchor="ms")
            right -= width + 12
    sheet.text(WIDTH / 2, HEIGHT - 60, "The model is optional and runs on your PC. "
               "If it is off, late or wrong, the rule decides after five seconds at most.", LABEL, anchor="ms", halo=5)
    return sheet.image
