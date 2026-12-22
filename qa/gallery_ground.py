"""The ground of a base of the war map as the pictures of the gallery hold it, short enough to lie beside them.

python -B qa/gallery_ground.py EXPORTS [--seed 3] [--output docs/publication/gallery/bases.json]

EXPORTS is an output folder of qa/war_bases.py, whose NAME-SEED.json tells everything that stands in a base before the
first tick. The command writes the nine bases of the wars for the picture `bases`. qa/record_ways.py puts the base of
the recorded breakthrough into its file with ground().
"""
import argparse
from collections import defaultdict
import json
from pathlib import Path

OUTPUT = Path(__file__).resolve().parents[1] / 'docs/publication/gallery/bases.json'
# The bases of the comparison, from the first hours to the late game. `large` is there for the time that the mod costs.
BASES = ('starter', 'classic', 'corner', 'frontier', 'woods', 'cliffs', 'lakes', 'outposts', 'fortress')
# Tiles around the outermost building that the picture may still show.
MARGIN = 24
SIDES = ('north', 'east', 'south', 'west')


def grouped(rows):
    """Rows that begin with a name, as {name: [the rest of each row]}."""
    groups = defaultdict(list)
    for name, *rest in rows:
        groups[name].append(rest)
    return dict(sorted(groups.items()))


def ground(export, margin=MARGIN):
    """What a picture draws of an exported base. Positions are tiles from its middle; a building is [x, y] and then its
    side as 0 to 3 from north where it has one, and `out` for the end of an underground belt."""
    buildings = export['buildings']
    xs, ys = ([row[axis] for row in buildings] for axis in 'xy')
    west, north, east, south = min(xs) - margin, min(ys) - margin, max(xs) + margin, max(ys) + margin
    near = lambda x, y: west <= x <= east and north <= y <= south
    built = ([row['name'], row['x'], row['y'], *([SIDES.index(row['direction'])] if 'direction' in row else []),
              *(['out'] if row.get('type') == 'output' else [])] for row in buildings)
    # An empty table of Lua is an empty list in JSON.
    rows = {key: [row for row in export[key] or [] if near(*row[1:3])] for key in ('ore', 'trees', 'cliffs', 'enemies')}
    short = lambda key: ([row[0], round(row[1], 1), round(row[2], 1)] for row in rows[key])
    return dict(name=export['base'], seed=export['seed'], area=[west, north, east, south],
                places=[{key: place[key] for key in ('name', 'x', 'y', 'half', 'outline') if key in place} for place in export['places']],
                buildings=grouped(built), ore=grouped(row[:3] for row in rows['ore']), trees=grouped(short('trees')),
                cliffs=grouped(short('cliffs')), enemies=grouped(short('enemies')),
                water=[[y, max(first, west), min(last, east)] for y, first, last, _ in export['water'] or []
                       if north <= y <= south and first <= east and last >= west])


def text(value, deep=0):
    """JSON with one key on a line down to the given depth, so that a change shows where it is."""
    if not isinstance(value, dict) or not value:
        return json.dumps(value, separators=(',', ':'))
    inner = ',\n'.join(f'{json.dumps(key)}: {text(child, deep - 1) if deep > 0 else json.dumps(child, separators=(",", ":"))}'
                       for key, child in value.items())
    return f'{{\n{inner}\n}}'


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('exports', type=Path, help='An output folder of qa/war_bases.py')
    parser.add_argument('--seed', type=int, default=3)
    parser.add_argument('--output', type=Path, default=OUTPUT)
    args = parser.parse_args()
    drawn = {base: ground(json.loads((args.exports / f'{base}-{args.seed}.json').read_bytes())) for base in BASES}
    args.output.write_text(text(drawn, 1) + '\n', encoding='utf-8', newline='\n')
    print(args.output)


if __name__ == '__main__':
    main()
