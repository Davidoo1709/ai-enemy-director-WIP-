"""Write the figures of the mod against the base game on the war map for the gallery.

python -B qa/war_versions.py bases --base FOLDER --old FOLDER --new FOLDER --seeds 1-16
python -B qa/war_versions.py difficulties --base FOLDER --easy FOLDER --medium FOLDER --hard FOLDER --nightmare FOLDER --seeds 1-16

Each folder is an output of qa/war_runs.py and may hold other arms, bases and seeds too. --base takes the arm `base`,
every other option the arm `alone`.

`bases` compares two versions of the mod with the base game on each of the nine bases, on one difficulty, and writes
versions.json. `difficulties` compares the difficulties of one version with the base game on the bases that --map names,
and writes difficulties.json. The difficulty is a setting of the mod, so the base game has one series for all.

All series must hold every seed, played from the same start saves, with one engine, one scene and one length. Walls
and gates are not counted (compare_arms.destroyed). The bases differ much in what can be lost, so each is compared with itself and
nothing is added up over them. The intervals are those of qa/war_figures.py, and docs/publication/figures/charts.py draws the pictures.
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
    share, the version and the difficulty of each series, and the measures as {ground: {name: measures}}."""
    maps, told = {}, {name: [] for name in folders}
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
            told[name].append((figures.edition({seed: row['run'] for seed, row in rows.items()}), figures.difficulty(rows)))
            maps[ground][name] = measure(rows)
    engine, ticks = only(every, 'engines or lengths')
    return dict(engine=engine, ticks=ticks, seeds=len(seeds)), {name: only(rows, f'versions or difficulties in {name}')
                                                                for name, rows in told.items()}, maps


def by_base(base, old, new, seeds, grounds=BASES):
    head, told, maps = collect(base, dict(old=old, new=new), seeds, grounds)
    level = only([level for _, level in told.values()], 'difficulties')
    return dict(head, difficulty=level, versions=[told['old'][0], told['new'][0]], maps=maps)


def by_difficulty(base, folders, seeds, grounds=MAPS):
    head, told, maps = collect(base, folders, seeds, grounds)
    for name, (_, level) in told.items():
        if level != name:
            raise ValueError(f'{folders[name]} is a series on {level}, not on {name}')
    return dict(head, mod=only([version for version, _ in told.values()], 'versions'), maps=maps)


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    pictures = parser.add_subparsers(dest='picture', required=True)
    for name, options, file in (('bases', ('old', 'new'), 'versions.json'), ('difficulties', DIFFICULTIES, 'difficulties.json')):
        picture = pictures.add_parser(name)
        for option in ('base', *options):
            picture.add_argument(f'--{option}', required=True, metavar='FOLDER')
        picture.add_argument('--seeds', type=numbers, required=True, help='A range such as 1-16')
        picture.add_argument('--output', type=Path, default=GALLERY / file)
    pictures.choices['difficulties'].add_argument('--map', action='append', choices=BASES, help=f"Repeat to select bases; {' and '.join(MAPS)} without it")
    args = parser.parse_args()
    try:
        if args.picture == 'bases':
            result = by_base(args.base, args.old, args.new, args.seeds)
        else:
            result = by_difficulty(args.base, {level: getattr(args, level) for level in DIFFICULTIES}, args.seeds, args.map or MAPS)
    except ValueError as error:
        parser.exit(1, f'{parser.prog}: {error}\n')
    args.output.write_text(json.dumps(result, indent=1) + '\n', encoding='utf-8', newline='\n')
    print(args.output)


if __name__ == '__main__':
    main()
