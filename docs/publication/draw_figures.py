"""Draw the pictures of the gallery with the sprites, the font and the window frames of an installed Factorio.

python docs/publication/draw_figures.py --game-dir "PATH/TO/Factorio/data" [NAME ...]

It needs Pillow and lupa for Python. The game's files are only read, and nothing of them is copied beside the finished
pictures. Without a name it draws all of them, each in a process of its own.
"""
import argparse
from concurrent.futures import ProcessPoolExecutor
import json
from pathlib import Path

from figures import attack, bases, breakthrough, charts, decisions, enemies, maps, window
from figures.game import Game

HERE = Path(__file__).resolve().parent
GALLERY = HERE / "gallery"
# Each picture with its drawing and the recorded or measured data in it.
PICTURES = {
    "attack": (attack.attack, None),
    "breakthrough": (breakthrough.breakthrough, GALLERY / "breakthrough.json"),
    "bases": (bases.nine_bases, GALLERY / "bases.json"),
    "comparison": (charts.comparison, GALLERY / "comparison.json"),
    "difficulties": (charts.difficulties, GALLERY / "difficulties.json"),
    "round-the-end": (maps.round_the_end, GALLERY / "round-the-end.json"),
    "scouting-loop": (maps.scouting_loop, GALLERY / "scouting-loop.json"),
    "enemies": (enemies.enemies, None),
    "growth": (charts.growth, None),
    "window": (window.window, None),
    "decision-roles": (decisions.who_decides, None),
    "performance": (charts.performance, GALLERY / "performance.json"),
    "scout-way-home": (maps.way_home, GALLERY / "scout-way-home.json"),
}
# Colours in steps of 3 of 255: no eye sees them, and the files are a third smaller.
STEPS = [min(255, 3 * round(value / 3)) for value in range(256)] * 3


def draw(name, game_dir, folder):
    drawing, data = PICTURES[name]
    game = Game(game_dir)
    image = drawing(game, json.loads(data.read_bytes())) if data else drawing(game)
    path = folder / f"{name}.png"
    image.point(STEPS).save(path, optimize=True)
    return path


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("names", nargs="*", metavar="NAME", help=f"Of these: {', '.join(PICTURES)}")
    parser.add_argument("--game-dir", type=Path, required=True, help="The data folder of a Factorio installation")
    parser.add_argument("--gallery", type=Path, default=GALLERY, help="Folder for the pictures")
    options = parser.parse_args()
    if unknown := set(options.names) - PICTURES.keys():
        parser.error(f"no picture named {', '.join(sorted(unknown))}")
    options.gallery.mkdir(parents=True, exist_ok=True)
    names = options.names or list(PICTURES)
    with ProcessPoolExecutor() as pool:
        for path in pool.map(draw, names, [options.game_dir] * len(names), [options.gallery] * len(names)):
            print(f"{path} {path.stat().st_size / 1e6:.1f} MB")


if __name__ == "__main__":
    main()
