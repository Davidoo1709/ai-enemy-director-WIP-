"""The sheet of a picture: type, lines, areas and the game's own window frames over a world or a plain ground.

All sizes are pixels of the finished picture, 2560 by 1440. Lines and areas are drawn as covers at four times the size
and reduced, so that every edge is smooth.
"""
import math

from PIL import Image, ImageDraw, ImageFilter

from .game import ROOT

SIZE = WIDTH, HEIGHT = 2560, 1440
MARGIN = 56
FINE = 4
# Type sizes: a picture's title, a statement, a label, a note.
TITLE, LEAD, LABEL, NOTE = 92, 46, 40, 32
INK, HEAD, SOFT, DARK = "#ffffff", "#ffe6c0", "#c9c4bd", "#141312"
# Two sides, two colours that every eye tells apart: the enemy with its ways, and the player's defence with its reach.
ENEMY, PLAYER = "#ff9a1f", "#5cc0ff"


def smooth(points, turns=2):
    """The polyline with its corners cut (Chaikin), for the bends of a recorded way."""
    for _ in range(turns):
        cut = [points[0]]
        for (ax, ay), (bx, by) in zip(points, points[1:]):
            cut += [(.75 * ax + .25 * bx, .75 * ay + .25 * by), (.25 * ax + .75 * bx, .25 * ay + .75 * by)]
        points = [*cut, points[-1]]
    return points


def along(points, distance):
    """The point and the heading (a share of a turn from north, clockwise) at a distance along a polyline."""
    for a, b in zip(points, points[1:]):
        length = math.dist(a, b)
        if length and distance <= length:
            share = distance / length
            return ((a[0] + (b[0] - a[0]) * share, a[1] + (b[1] - a[1]) * share), heading(a, b))
        distance -= length
    a, b = next((a, b) for a, b in zip(points[-2::-1], points[::-1]) if a != b)
    return points[-1], heading(a, b)


def heading(a, b):
    return (math.atan2(b[0] - a[0], a[1] - b[1]) / math.tau) % 1


def length(points):
    return sum(map(math.dist, points, points[1:]))


def dashes(points, on, off):
    """The pieces of a dashed polyline; the rhythm goes on round its corners."""
    pieces, piece, left, drawing = [], [points[0]], on, True
    for a, b in zip(points, points[1:]):
        span, done = math.dist(a, b), 0
        while span - done > 1e-6:
            step = min(left, span - done)
            done, left = done + step, left - step
            piece.append((a[0] + (b[0] - a[0]) * done / span, a[1] + (b[1] - a[1]) * done / span))
            if left <= 1e-6:
                if drawing:
                    pieces.append(piece)
                piece, drawing = [piece[-1]], not drawing
                left = on if drawing else off
    return pieces + ([piece] if drawing and len(piece) > 1 else [])


class Sheet:
    def __init__(self, game, ground, factor=1):
        """A sheet over a ground: an image or a colour. The image may be drawn factor times larger than the sheet."""
        self.game, self.factor = game, factor
        self.image = ground.convert("RGB") if isinstance(ground, Image.Image) else Image.new("RGB", SIZE, ground)

    # Shapes ---------------------------------------------------------------------------------------------------------

    def cover(self, box, paint, color, share=1.0):
        """Lays color through the cover that paint(draw, at) makes; at turns a point of the sheet into one of the cover."""
        factor, fine = self.factor, FINE // self.factor
        left, top = max(0, math.floor(box[0] * factor)), max(0, math.floor(box[1] * factor))
        right, bottom = min(self.image.width, math.ceil(box[2] * factor)), min(self.image.height, math.ceil(box[3] * factor))
        if left >= right or top >= bottom:
            return
        mask = Image.new("L", ((right - left) * fine, (bottom - top) * fine))
        paint(ImageDraw.Draw(mask), lambda point: (point[0] * FINE - left * fine, point[1] * FINE - top * fine))
        mask = mask.resize((right - left, bottom - top), Image.Resampling.BOX)
        if share < 1:
            mask = mask.point([round(value * share) for value in range(256)])
        self.image.paste(Image.new("RGB", mask.size, color), (left, top), mask)

    def line(self, points, width, color, *, share=1.0, dash=None, casing=0):
        """A polyline with round ends and joints, over a dark casing if one is given."""
        if casing:
            self.line(points, width + 2 * casing, DARK, share=.75 * share, dash=dash and (dash[0], dash[1]))
        pieces = dashes(points, *dash) if dash else [points]
        half = width / 2
        xs, ys = zip(*points)

        def paint(draw, at):
            for piece in pieces:
                spots = [at(point) for point in piece]
                draw.line(spots, fill=255, width=round(width * FINE))
                for x, y in spots:
                    draw.ellipse((x - half * FINE, y - half * FINE, x + half * FINE, y + half * FINE), fill=255)
        self.cover((min(xs) - width, min(ys) - width, max(xs) + width, max(ys) + width), paint, color, share)

    def polygon(self, points, color, share=1.0):
        xs, ys = zip(*points)
        self.cover((min(xs), min(ys), max(xs) + 1, max(ys) + 1), lambda draw, at: draw.polygon([at(p) for p in points], fill=255), color, share)

    def disc(self, x, y, radius, color, share=1.0):
        self.cover((x - radius, y - radius, x + radius + 1, y + radius + 1),
                   lambda draw, at: draw.ellipse((*at((x - radius, y - radius)), *at((x + radius, y + radius))), fill=255), color, share)

    def ring(self, x, y, radius, width, color, share=1.0):
        def paint(draw, at):
            draw.ellipse((*at((x - radius, y - radius)), *at((x + radius, y + radius))), fill=255)
            inner = radius - width
            draw.ellipse((*at((x - inner, y - inner)), *at((x + inner, y + inner))), fill=0)
        self.cover((x - radius, y - radius, x + radius + 1, y + radius + 1), paint, color, share)

    def block(self, box, color, share=1.0, radius=0, corners=(True,) * 4):
        self.cover((*box[:2], box[2] + 1, box[3] + 1),
                   lambda draw, at: draw.rounded_rectangle((*at(box[:2]), at(box[2:])[0] - 1, at(box[2:])[1] - 1),
                                                           radius * FINE, fill=255, corners=corners), color, share)

    def chevron(self, point, turn, size, color):
        """A small arrow head whose tip is at the point and looks along the turn."""
        angle = math.tau * turn
        ahead, aside = (math.sin(angle), -math.cos(angle)), (math.cos(angle), math.sin(angle))
        spot = lambda a, s: (point[0] + size * (a * ahead[0] + s * aside[0]), point[1] + size * (a * ahead[1] + s * aside[1]))
        self.polygon([spot(0, 0), spot(-1, .62), spot(-.72, 0), spot(-1, -.62)], color)

    def way(self, points, width=14, color=ENEMY, *, dash=None, every=0, tip=True):
        """A recorded way: a cased line, an arrow head at its end and, if asked, more of them on the way."""
        size = width * 3.4
        total = length(points)
        if tip:
            # The line stops inside its own arrow head.
            short = []
            left = total - size * .7
            for a, b in zip(points, points[1:]):
                short.append(a)
                if math.dist(a, b) >= left:
                    share = left / math.dist(a, b)
                    short.append((a[0] + (b[0] - a[0]) * share, a[1] + (b[1] - a[1]) * share))
                    break
                left -= math.dist(a, b)
            drawn = short
        else:
            drawn = points
        self.line(drawn, width, color, dash=dash, casing=5)
        heads = [distance for distance in range(every, int(total - size), every)] if every else []
        for distance in heads + ([total] if tip else []):
            point, turn = along(points, distance)
            angle = math.tau * turn
            ahead = point[0] + 6 * math.sin(angle), point[1] - 6 * math.cos(angle)
            self.chevron(ahead, turn, size + 14, DARK)
            self.chevron(point, turn, size, color)

    # Type -----------------------------------------------------------------------------------------------------------

    def wide(self, value, size, weight="Regular"):
        return self.game.font(size, weight).getlength(value)

    def text(self, x, y, value, size, *, color=INK, weight="Regular", anchor="ls", halo=0):
        """A line of text. A halo keeps it readable on the ground of a map."""
        font = self.game.font(size, weight)
        if halo:
            box = [round(v) for v in font.getbbox(value, anchor=anchor, stroke_width=halo)]
            grow = 3 * halo
            area = (round(x) + box[0] - grow, round(y) + box[1] - grow, round(x) + box[2] + grow, round(y) + box[3] + grow)
            mask = Image.new("L", (area[2] - area[0], area[3] - area[1]))
            ImageDraw.Draw(mask).text((round(x) - area[0], round(y) - area[1]), value, font=font, fill=255, anchor=anchor, stroke_width=halo)
            mask = mask.filter(ImageFilter.GaussianBlur(halo * .8)).point([round(min(255, value * 1.4) * .8) for value in range(256)])
            self.image.paste(Image.new("RGB", mask.size, DARK), area[:2], mask)
        ImageDraw.Draw(self.image).text((round(x), round(y)), value, font=font, fill=color, anchor=anchor)

    def lines(self, value, size, width, weight="Regular"):
        rows = [""]
        for word in value.split():
            trial = f"{rows[-1]} {word}".strip()
            if rows[-1] and self.wide(trial, size, weight) > width:
                rows.append(word)
            else:
                rows[-1] = trial
        return rows

    # The game's windows ---------------------------------------------------------------------------------------------

    def slice(self, box, corner, side, *, scale=2, centre=None, outer=False, shadow=None):
        """A frame of gui-new.png: its corners as they are, its edges and its middle stretched.

        corner is the place of the frame on the file, side the size of a corner there. An outer frame lies round the box."""
        sheet = self.game.sheet("__core__/graphics/gui-new.png")
        left, top, right, bottom = map(round, box)
        grown = side * scale
        if outer:
            left, top, right, bottom = left - grown, top - grown, right + grown, bottom + grown
        size = right - left, bottom - top
        frame = Image.new("RGBA", size)
        xs = (corner[0], side, 0, grown), (corner[0] + side, 1, grown, size[0] - 2 * grown), (corner[0] + side + 1, side, size[0] - grown, grown)
        ys = (corner[1], side, 0, grown), (corner[1] + side, 1, grown, size[1] - 2 * grown), (corner[1] + side + 1, side, size[1] - grown, grown)
        for column, (sx, sw, dx, dw) in enumerate(xs):
            for row, (sy, sh, dy, dh) in enumerate(ys):
                if column == row == 1:
                    if outer:
                        continue
                    part = sheet.crop((*centre, centre[0] + 1, centre[1] + 1)) if centre else sheet.crop((sx, sy, sx + 1, sy + 1))
                else:
                    part = sheet.crop((sx, sy, sx + sw, sy + sh))
                frame.paste(part.resize((dw, dh), Image.Resampling.BICUBIC), (dx, dy))
        cover = frame.getchannel("A")
        if shadow is not None:
            # The file holds its shadows in white; the styles tint them black.
            frame, cover = Image.new("RGB", size), cover.point([round(value * shadow) for value in range(256)])
        self.image.paste(frame, (left, top), cover)

    def window(self, box):
        """The frame of a window with its shadow."""
        self.slice(box, (200, 128), 8, scale=3, outer=True, shadow=.7)
        self.slice(box, (0, 0), 8)

    def well(self, box, deep=True):
        """The recessed part of a window: deep for content, else shallow for text."""
        self.slice(box, (17, 0), 8, centre=(42, 8) if deep else (76, 8))
        self.slice(box, (183, 128), 8, scale=2, shadow=.9)

    def raised(self, box):
        """A raised row in a window."""
        self.slice(box, (68, 0), 8)

    def slot(self, box):
        sheet = self.game.sheet("__core__/graphics/gui-new.png").crop((0, 736, 80, 816))
        left, top, right, bottom = map(round, box)
        sheet = sheet.resize((right - left, bottom - top), Image.Resampling.BICUBIC)
        self.image.paste(sheet, (left, top), sheet)

    def emblem(self, x, y, side):
        """The symbol of the mod in a slot."""
        self.slot((x, y, x + side, y + side))
        rim = round(side * .07)
        inner = side - 2 * rim
        symbol = Image.open(ROOT / "mod/thumbnail.png").convert("RGB").resize((inner, inner), Image.Resampling.LANCZOS)
        self.image.paste(symbol, (round(x + rim), round(y + rim)))

    def icon(self, name, x, y, side):
        """An icon of the game, its middle at x, y."""
        image = self.game.sheet(name)
        if image.width > image.height:
            image = image.crop((0, 0, image.height, image.height))
        image = image.convert("RGBa").resize((side, side), Image.Resampling.LANCZOS).convert("RGBA")
        self.image.paste(image, (round(x - side / 2), round(y - side / 2)), image)

    def brackets(self, box, color, width=7, arm=.28):
        """The corners of the game's selection box around a thing."""
        left, top, right, bottom = box
        reach = min(right - left, bottom - top) * arm
        for x, sx in ((left, 1), (right, -1)):
            for y, sy in ((top, 1), (bottom, -1)):
                self.line([(x + sx * reach, y), (x, y), (x, y + sy * reach)], width, color, casing=4)

    def camera(self, box, picture):
        """A window that shows a place of the map from nearer."""
        rim = 14
        self.window((box[0] - rim, box[1] - rim, box[2] + rim, box[3] + rim))
        self.image.paste(picture, box[:2])
        self.slice(box, (183, 128), 8, scale=2, shadow=1)

    def title(self, title, lead, corner="left"):
        """The window with the picture's name and its one statement. Returns its box."""
        side, gap = 132, 32
        rows = lead if isinstance(lead, (list, tuple)) else [lead]
        wide = max(self.wide(title, TITLE, "Bold"), *(self.wide(row, LEAD) for row in rows))
        width = round(gap + side + gap + wide + 1.4 * gap)
        height = 2 * 28 + side + 58 * (len(rows) - 1)
        left = MARGIN if corner == "left" else WIDTH - MARGIN - width
        box = (left, MARGIN, left + width, MARGIN + height)
        self.window(box)
        self.emblem(left + gap, MARGIN + 28, side)
        x = left + gap + side + gap
        self.text(x, MARGIN + 28 + 70, title, TITLE, color=HEAD, weight="Bold")
        for index, row in enumerate(rows):
            self.text(x, MARGIN + 28 + 128 + 58 * index, row, LEAD)
        return box

    def number(self, x, y, value, radius=32):
        self.disc(x, y, radius + 5, DARK, .8)
        self.disc(x, y, radius, INK)
        self.text(x, y + radius * .5, str(value), round(radius * 1.42), color=DARK, weight="Bold", anchor="ms")

    def label(self, x, y, head, body=(), *, number=None, anchor="left"):
        """What happens at a place of a map: a dark plate as the game's tooltips have it."""
        body = [body] if isinstance(body, str) else list(body)
        pad = 22
        wide = max([self.wide(head, LABEL, "SemiBold")] + [self.wide(row, NOTE) for row in body])
        side = 78 if number else 0
        width, height = wide + side + 2 * pad, 2 * pad + 32 + 44 * len(body)
        left = {"left": x, "right": x - width, "middle": x - width / 2}[anchor]
        box = tuple(map(round, (left, y, left + width, y + height)))
        self.slice(box, (200, 128), 8, scale=2, outer=True, shadow=.6)
        self.block(box, "#1b1a19", .86, 6)
        if number:
            self.number(left + pad + 28, y + pad + 17, number, 28)
        self.text(left + pad + side, y + pad + 30, head, LABEL, weight="SemiBold", color=HEAD)
        for index, row in enumerate(body):
            self.text(left + pad + side, y + pad + 30 + 44 * (index + 1), row, NOTE, color="#e8e4de")
        return box

    def leader(self, start, end):
        """A thin line from a label to its place."""
        self.line([start, end], 3, INK, casing=2)
        self.disc(*end, 9, DARK)
        self.disc(*end, 6, INK)

    def note(self, value, *, x=None, y=None, anchor="rs"):
        """The small line at the foot of a picture: where the data comes from and what is only drawn in."""
        self.text(WIDTH - MARGIN if x is None else x, HEIGHT - 34 if y is None else y, value, NOTE, color="#ece8e2", anchor=anchor, halo=5)
