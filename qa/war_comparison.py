"""Write the figures of the mod against the base game on the war map for the gallery.

python -B qa/war_comparison.py bases --base FOLDER --mod FOLDER --seeds 17-24
python -B qa/war_comparison.py difficulties --base FOLDER --easy FOLDER --medium FOLDER --hard FOLDER --nightmare FOLDER --seeds 17-24

Each folder is an output of qa/war_runs.py and may hold other arms, bases and seeds too. --base takes the arm `base`,
every other option the arm `alone`.

`bases` compares the mod with the base game on each of the nine bases, on one difficulty, and writes
comparison.json. `difficulties` compares the difficulties of one version with the base game on the bases that --map names,
and writes difficulties.json. The difficulty is a setting of the mod, so the base game has one series for all.

All series must hold every seed, played from the same start saves, with one engine, one scene and one length. Walls
and gates are not counted (compare_arms.destroyed). The bases differ much in what can be lost, so each is compared with itself and
nothing is added up over them. --release names a folder with some of the same wars, played by the package that goes out: the
figures then bear its version, if these wars are equal to those of the package that played all (war_figures.version). The intervals are those of qa/war_figures.py, and docs/publication/figures/charts.py draws the pictures.
"""
import argparse
import json
from pathlib import Path
from statistics import fmean

import compare_arms as arms
import war_figures as figures
from gallery_ground import BASES
from war_runs import DIFFICULTIES, numbers

GALLERY = Path(__file__).resolve().parents[1] / 'docs/publication/gallery'
MAPS = ('classic', 'frontier')
MEASURES = dict(
    value=arms.destroyed,
    inside=lambda run: run['inside']['value'],
    turrets=lambda run: run['destroyed']['class'].get('turrets', 0),
    lost=lambda run: run['aliens']['lost'],
)


def series(folder, arm, seeds, ground):
    """The rows of these seeds of an arm on a base of the map."""
    found = [rows for (_, name), rows in arms.load([folder], ground).items() if name == arm]
    if len(found) != 1:
        raise ValueError(f'{folder} must hold runs of the arm {arm} on {ground} and one engine, not on {len(found)}')
    rows, = found
    if missing := [seed for seed in seeds if seed not in rows]:
        raise ValueError(f'{folder} lacks the seeds {missing} of the arm {arm} on {ground}')
    rows = {seed: rows[seed] for seed in seeds}
    if any(row.get('quiet') for row in rows.values()):
        raise ValueError(f'{folder} is a series of the quiet war')
    return rows


def measure(rows):
    runs = {(row['engine'], seed): row['run'] for seed, row in rows.items()}
    return {name: dict(value=round(fmean(map(of, runs.values())), 2),
                       between=[round(end, 2) for end in figures.spread(runs, of, fmean)]) for name, of in MEASURES.items()}


def only(values, what):
    """The one value that all series share."""
    if len(set(values)) != 1:
        raise ValueError(f'The series are of several {what}: {sorted(set(values))}')
    return values[0]


def collect(base, folders, seeds, grounds):
    """The base game and the series of the mod on each base of the map. folders: {name: folder}. Returns what all runs
    share, the difficulty of each series, the measures as {ground: {name: measures}} and all rows of the mod."""
    maps, told, played = {}, {name: [] for name in folders}, []
    shared = lambda rows: [(row['engine'], row['ticks']) for row in rows.values()]
    every = []
    for ground in grounds:
        plain = series(base, 'base', seeds, ground)
        every += shared(plain)
        maps[ground] = dict(base=measure(plain))
        for name, folder in folders.items():
            rows = series(folder, 'alone', seeds, ground)
            try:
                arms.pairing(plain, rows)
            except ValueError as error:
                raise ValueError(f'{folder} and {base} differ on {ground}. {error}') from error
            told[name].append(figures.difficulty(rows))
            played += rows.values()
            maps[ground][name] = measure(rows)
    engine, ticks = only(every, 'engines or lengths')
    return dict(engine=engine, ticks=ticks, seeds=len(seeds)), {name: only(levels, f'difficulties in {name}')
                                                                for name, levels in told.items()}, maps, played


def by_base(base, mod, seeds, grounds=BASES, release=None):
    head, told, maps, played = collect(base, dict(mod=mod), seeds, grounds)
    return dict(head, difficulty=told['mod'], **figures.version(played, release), maps=maps)


def by_difficulty(base, folders, seeds, grounds=MAPS, release=None):
    head, told, maps, played = collect(base, folders, seeds, grounds)
    for name, level in told.items():
        if level != name:
            raise ValueError(f'{folders[name]} is a series on {level}, not on {name}')
    return dict(head, **figures.version(played, release), maps=maps)


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    pictures = parser.add_subparsers(dest='picture', required=True)
    for name, options, file in (('bases', ('mod',), 'comparison.json'), ('difficulties', DIFFICULTIES, 'difficulties.json')):
        picture = pictures.add_parser(name)
        for option in ('base', *options):
            picture.add_argument(f'--{option}', required=True, metavar='FOLDER')
        picture.add_argument('--seeds', type=numbers, required=True, help='A range such as 17-24')
        picture.add_argument('--release', metavar='FOLDER', help='Some of these wars, played by the package that goes out')
        picture.add_argument('--output', type=Path, default=GALLERY / file)
    pictures.choices['difficulties'].add_argument('--map', action='append', choices=BASES, help=f"Repeat to select bases; {' and '.join(MAPS)} without it")
    args = parser.parse_args()
    try:
        if args.picture == 'bases':
            result = by_base(args.base, args.mod, args.seeds, release=args.release)
        else:
            result = by_difficulty(args.base, {level: getattr(args, level) for level in DIFFICULTIES}, args.seeds, args.map or MAPS, args.release)
    except ValueError as error:
        parser.exit(1, f'{parser.prog}: {error}\n')
    args.output.write_text(json.dumps(result, indent=1) + '\n', encoding='utf-8', newline='\n')
    print(args.output)


if __name__ == '__main__':
    main()
