"""A piece of the game's world from above: ground, buildings, wrecks and animals from the installed sprites.

Positions are tiles, x east and y south, and an entity's position is its middle, as in the game. What stands farther
south covers what stands behind it. Shadows share one layer, so that they do not add up.
"""
import math
import random

from PIL import Image, ImageChops, ImageDraw, ImageFilter

from .game import channels, lay, pictures

TURN = {"north": 0, "east": .25, "south": .5, "west": .75}
# The layers from the ground up; within the one of the objects the southern one covers the northern one.
DECAL, ORE, FLOOR, WRECK, OBJECT, LIGHT = range(6)
SUPER = 2  # The world is drawn at twice the size, then reduced.
SHADOW = .5  # How dark the game's shadows lie on the ground.
LEAVES = .62  # How bright the leaves of a tree are.
DAYLIGHT = .86  # The exponent that lifts the finished world.


class World:
    def __init__(self, game, west, north, east, size, seed=7):
        self.game, self.size, self.random = game, size, random.Random(seed)
        self.west, self.north = west, north
        self.scale = size[0] / (east - west)
        self.east, self.south = east, north + size[1] / self.scale
        self.things, self.walls = [], set()

    def at(self, x, y):
        """The pixel of a tile position in the finished picture."""
        return (x - self.west) * self.scale, (y - self.north) * self.scale

    def seen(self, x, y, margin=6):
        return self.west - margin < x < self.east + margin and self.north - margin < y < self.south + margin

    def put(self, layer, sprites, x, y):
        if sprites and self.seen(x, y):
            self.things.append((layer, y if layer == OBJECT else 0, len(self.things), sprites, x, y))

    # Ground ---------------------------------------------------------------------------------------------------------

    def ground(self, tile="grass-1"):
        """The tile's own pictures of 4, 2 and 1 tiles in the shares its prototype gives them."""
        step = round(self.scale * SUPER)
        left, top = math.floor(self.west / 4) * 4, math.floor(self.north / 4) * 4
        across, down = math.ceil((self.east - left) / 4), math.ceil((self.south - top) / 4)
        canvas = Image.new("RGB", (across * 4 * step, down * 4 * step))
        main = {row["size"]: row for row in self.game.prototype("tile", tile)["variants"]["main"]}
        cut = {}

        def fill(size, x, y):
            row = main[size]
            index = self.random.choices(range(row["count"]), row.get("weights"))[0]
            if (size, index) not in cut:
                side = size * 64
                part = (index * side, row.get("y", 0), (index + 1) * side, row.get("y", 0) + side)
                cut[size, index] = self.game.sheet(row["picture"]).crop(part).convert("RGB").resize(
                    (size * step,) * 2, Image.Resampling.BICUBIC)
            canvas.paste(cut[size, index], (x * step, y * step))

        for y in range(down):
            for x in range(across):
                if self.random.random() < main[4].get("probability", 1):
                    fill(4, 4 * x, 4 * y)
                    continue
                for dx, dy in ((0, 0), (2, 0), (0, 2), (2, 2)):
                    if self.random.random() < main[2].get("probability", 1):
                        fill(2, 4 * x + dx, 4 * y + dy)
                    else:
                        for ox, oy in ((0, 0), (1, 0), (0, 1), (1, 1)):
                            fill(1, 4 * x + dx + ox, 4 * y + dy + oy)
        # The tiles are cut to whole pixels, then the sheet is brought to the exact scale.
        exact = self.scale * SUPER / step
        size = (self.size[0] * SUPER, self.size[1] * SUPER)
        corner = ((self.west - left) * step, (self.north - top) * step)
        box = (*corner, corner[0] + size[0] / exact, corner[1] + size[1] / exact)
        self.canvas = canvas.resize(size, Image.Resampling.BICUBIC, box=box)

    def scatter(self, name, share, clear=()):
        """Small plants and stones of the map, share of them to a tile, outside the areas (left, top, right, bottom) in clear."""
        variants = self.game.prototype("optimized-decorative", name)["pictures"]
        for _ in range(round((self.east - self.west) * (self.south - self.north) * share)):
            x, y = self.random.uniform(self.west, self.east), self.random.uniform(self.north, self.south)
            if not any(left < x < right and top < y < bottom for left, top, right, bottom in clear):
                self.put(DECAL, pictures(self.random.choice(variants)), x, y)

    def water(self, runs):
        """Lakes: the deep green of the game's water with a dark shore. runs: the rows of tiles as [y, first x, last x]."""
        scale = self.scale * SUPER
        shape = Image.new("L", self.canvas.size)
        draw = ImageDraw.Draw(shape)
        for y, first, last in runs:
            left, top, right, bottom = ((edge - start) * scale for edge, start in zip((first, y, last + 1, y + 1), (self.west, self.north) * 2))
            draw.rectangle((left, top, right, bottom), fill=255)
        # The corners of the tiles become a bank.
        shape = shape.filter(ImageFilter.GaussianBlur(.6 * scale)).point([255 * (value > 127) for value in range(256)])
        soft = max(1.5, .3 * scale)
        shore = shape.filter(ImageFilter.GaussianBlur(soft)).point([min(255, 2 * value) for value in range(256)])
        deep = shape.filter(ImageFilter.GaussianBlur(1.6 * scale)).point([max(0, 2 * value - 255) for value in range(256)])
        for color, cover in (("#1c170d", shore), ("#27474b", shape.filter(ImageFilter.GaussianBlur(1))), ("#1d3a40", deep)):
            self.canvas.paste(Image.new("RGB", cover.size, color), (0, 0), cover)

    # Entities -------------------------------------------------------------------------------------------------------

    def add(self, name, x, y, direction="north", out=False):
        """A standing building. Walls join their neighbours when the picture is drawn. out: the end of an underground belt."""
        turn = TURN[direction]
        if name == "stone-wall":
            self.walls.add((math.floor(x), math.floor(y)))
            return
        row = self.game.entity(name)
        kind = row["type"]
        frame = self.random.randrange(64)
        if kind in ("ammo-turret", "electric-turret", "fluid-turret"):
            self.put(FLOOR if kind != "fluid-turret" else OBJECT, pictures(row["graphics_set"]["base_visualisation"]["animation"], turn), x, y)
            self.put(OBJECT, pictures(row.get("prepared_animation") if kind != "fluid-turret" else
                                      row["prepared_animation"][direction], turn), x, y + .01)
        elif kind == "accumulator":
            self.put(OBJECT, pictures(row["chargable_graphics"]["picture"]), x, y)
        elif name in ("pumpjack", "burner-mining-drill"):
            self.put(OBJECT, pictures(row["graphics_set"]["animation"], turn, frame), x, y)
        elif kind == "mining-drill":
            graphics = row["graphics_set"]
            self.put(FLOOR, pictures(row["integration_patch"], turn), x, y)
            self.put(OBJECT, pictures(graphics["animation"], turn, frame), x, y)
            for visual in graphics["working_visualisations"]:
                if not visual.get("draw_as_light") and "apply_tint" not in visual and visual.get("always_draw"):
                    self.put(OBJECT, pictures(visual.get(f"{direction}_animation") or visual.get("animation"), turn, frame), x, y + .01)
        elif kind in ("furnace", "assembling-machine"):
            self.put(OBJECT, pictures(row["graphics_set"]["animation"], turn, frame), x, y)
        elif kind == "radar":
            self.put(FLOOR, pictures(row["integration_patch"]), x, y)
            self.put(OBJECT, pictures(row["pictures"], self.random.random()), x, y)
        elif kind == "roboport":
            for key in ("base", "base_patch", "door_animation_up", "door_animation_down", "base_animation"):
                self.put(OBJECT, pictures(row[key]), x, y)
        elif kind == "boiler":
            self.put(OBJECT, pictures(row["pictures"][direction]["structure"]), x, y)
        elif kind == "generator":
            self.put(OBJECT, pictures((row.get("pictures") or row)["north" if turn in (0, .5) else "east"]["animation"], 0, frame), x, y)
        elif kind == "transport-belt":
            order = ("east", "west", "north", "south").index(direction)
            self.put(FLOOR, pictures(row["belt_animation_set"]["animation_set"], order / 20), x, y)
        elif kind == "inserter":
            self.put(OBJECT, pictures(row["platform_picture"]["sheet"] | {"frames": 4, "line_length": 4},
                                      (turn + .5) % 1), x, y)
        elif kind == "splitter":
            self.put(OBJECT, pictures(row["structure"], turn, frame), x, y)
        elif kind == "underground-belt":
            self.put(OBJECT, pictures(row["structure"]["direction_out" if out else "direction_in"], turn), x, y)
        elif kind == "gate":
            self.put(OBJECT, pictures(row["vertical_animation" if turn in (0, .5) else "horizontal_animation"]), x, y)
        elif kind == "straight-rail":
            looks = row["pictures"][direction]
            for key in ("stone_path_background", "stone_path", "ties", "backplates", "metals"):
                self.put(FLOOR, pictures(looks.get(key), 0, frame), x, y)
        elif kind == "train-stop":
            for key in ("animations", "top_animations"):
                self.put(OBJECT, pictures(row[key], turn), x, y)
        elif kind in ("locomotive", "cargo-wagon"):
            self.put(OBJECT, pictures(row["pictures"]["rotated"], turn), x, y)
        elif kind == "lab":
            self.put(OBJECT, pictures(row["off_animation"]), x, y)
        elif kind == "storage-tank":
            self.put(OBJECT, pictures(row["pictures"]["picture"], turn), x, y)
        elif kind == "pipe-to-ground":
            self.put(OBJECT, pictures(row["pictures"], turn), x, y)
        elif kind == "pipe":
            self.put(OBJECT, pictures(row["pictures"]["straight_horizontal"]), x, y)
        elif kind == "offshore-pump":
            self.put(OBJECT, pictures(row["graphics_set"]["animation"][direction]), x, y)
        elif kind == "logistic-container":
            self.put(OBJECT, pictures(row["robot_door"]["animation"]), x, y)
        elif kind == "unit-spawner":
            self.put(OBJECT, pictures(self.random.choice(row["graphics_set"]["animations"]), 0, frame), x, y)
        elif kind == "turret":
            self.put(FLOOR, pictures(row["integration"]), x, y)
            self.put(OBJECT, pictures(row["prepared_animation"], 0, frame), x, y)
        else:
            self.put(OBJECT, pictures(row.get("picture") or row["pictures"], self.random.randrange(4) / 4), x, y)

    def ore(self, name, x, y):
        """A tile of rich ore."""
        self.put(ORE, pictures(self.game.prototype("resource", name)["stages"]["sheet"] | {"frame_count": 1},
                               0, self.random.randrange(8)), x, y)

    def tree(self, name, x, y):
        row = self.game.prototype("tree", name)
        if "variations" not in row:
            self.put(OBJECT, pictures(self.random.choice(row["pictures"])), x, y)
            return
        looks, leaves = self.random.choice(row["variations"]), channels(self.random.choice(row["colors"]))
        self.put(OBJECT, pictures(looks["trunk"]), x, y)
        # The game darkens the leaves again when it lights the map.
        self.put(OBJECT, pictures(looks["leaves"] | {"tint": [LEAVES * part for part in leaves[:3]] + [1]}), x, y + .01)

    def cliff(self, orientation, x, y):
        looks = self.game.prototype("cliff", "cliff")["orientations"][orientation.replace("-", "_")]
        self.put(OBJECT, pictures(self.random.choice(looks["pictures"])), x, y)

    def wreck(self, name, x, y, direction="north", burnt=True):
        """What the game leaves where a building fell, on a scorched patch."""
        corpse = self.game.entity(name)["corpse"]
        row = self.game.prototype("corpse", corpse if isinstance(corpse, str) else corpse[0])
        left, _, right, _ = self.box(name)
        if burnt and right - left > 1:
            scorch = self.game.prototype("corpse", ("small" if right - left < 3 else "medium") + "-scorchmark")
            self.put(DECAL, pictures(scorch["ground_patch"], 0, self.random.randrange(4)), x, y)
        looks = row["animation"]
        self.put(WRECK, pictures(self.random.choice(looks) if isinstance(looks, list) else looks, TURN[direction]), x, y)

    def fire(self, x, y):
        looks = self.game.prototype("fire", "fire-flame")["pictures"]
        self.put(OBJECT, pictures(self.random.choice(looks), 0, self.random.randrange(90)), x, y)

    def box(self, name):
        """The tiles that an entity covers around its middle: left, top, right, bottom."""
        (left, top), (right, bottom) = self.game.entity(name)["collision_box"][:2]
        return math.floor(left * 2) / 2, math.floor(top * 2) / 2, math.ceil(right * 2) / 2, math.ceil(bottom * 2) / 2

    def unit(self, name, x, y, heading, frame=None, pose="run"):
        """An animal that looks along heading, a share of a turn from north, clockwise."""
        row = self.game.prototype("unit", name)
        node = row["run_animation"] if pose == "run" else row["attack_parameters"]["animation"]
        self.put(OBJECT, pictures(node, heading, self.random.randrange(16) if frame is None else frame), x, y)

    def fence(self):
        """The wall pieces with the shapes that their neighbours give them."""
        shapes = self.game.prototype("wall", "stone-wall")["pictures"]
        for x, y in sorted(self.walls, key=lambda tile: tile[::-1]):
            left, right, down = ((x + dx, y + dy) in self.walls for dx, dy in ((-1, 0), (1, 0), (0, 1)))
            shape = {(1, 1, 1): "t_up", (1, 0, 1): "corner_left_down", (0, 1, 1): "corner_right_down", (0, 0, 1): "straight_vertical",
                     (1, 1, 0): "straight_horizontal", (1, 0, 0): "ending_left", (0, 1, 0): "ending_right",
                     (0, 0, 0): "single"}[left, right, down]
            pick = (x * 7 + y * 13) % 60
            self.put(OBJECT, pictures(shapes[shape], 0, pick), x + .5, y + .5)
            if right and down and (x + 1, y + 1) in self.walls:
                self.put(OBJECT, pictures(shapes["filling"], 0, pick), x + 1, y + 1.01)

    # The picture ----------------------------------------------------------------------------------------------------

    def draw(self, under=None, over=None):
        """The world at the size of the picture. under(canvas, factor) may draw on the ground, below everything, and
        over(canvas, factor) on the wrecks, below everything that stands."""
        self.fence()
        scale = self.scale * SUPER
        things = sorted(self.things, key=lambda thing: thing[:3])

        def place(sprite, x, y):
            light, cover = self.game.blended(sprite, scale)
            return light, cover, (round((x + sprite.shift[0] - self.west) * scale - light.width / 2),
                                  round((y + sprite.shift[1] - self.north) * scale - light.height / 2))

        def flat(layers):
            for layer, _, _, sprites, x, y in things:
                if layer in layers:
                    for sprite in sprites:
                        if not sprite.shadow:
                            light, cover, corner = place(sprite, x, y)
                            lay(self.canvas, light, cover, corner, sprite.additive)

        # The ground and its small plants are a little soft, so that everything else stands out from them.
        flat((DECAL,))
        self.canvas = self.canvas.filter(ImageFilter.GaussianBlur(1.1 * SUPER))
        flat((ORE,))
        if under:
            self.canvas = under(self.canvas, SUPER) or self.canvas
        flat((FLOOR,))
        shade = Image.new("L", self.canvas.size, 0)
        for _, _, _, sprites, x, y in things:
            for sprite in sprites:
                if sprite.shadow:
                    _, cover, (left, top) = place(sprite, x, y)
                    area = (left, top, left + cover.width, top + cover.height)
                    shade.paste(ImageChops.lighter(shade.crop(area), cover), area)
        self.canvas = Image.composite(Image.new("RGB", self.canvas.size), self.canvas, shade.point(lambda value: round(value * SHADOW)))
        flat((WRECK,))
        if over:
            self.canvas = over(self.canvas, SUPER)
        flat((OBJECT,))
        flat((LIGHT,))
        # The game's daylight on a screen of its own is brighter than a picture between others on a page.
        light = [round(255 * (value / 255) ** DAYLIGHT) for value in range(256)] * 3
        return self.canvas.resize(self.size, Image.Resampling.LANCZOS).point(light)
