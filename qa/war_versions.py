"""Write the figures of the mod against the base game on the war map: docs/publication/gallery/versions.json.

python3 -B qa/war_versions.py --base FOLDER --medium OLD NEW --hard OLD NEW --nightmare OLD NEW

Each folder is an output of qa/war_runs.py. OLD and NEW hold the arm `alone` of two versions of the mod on that
difficulty, the old version first. FOLDER holds the arm `base`: the difficulty is a setting of the mod, so the base
game has one series, and the picture shows it as one line across all difficulties. It may be a folder that holds
other arms too.

--map NAME takes the runs on another base of the map than the classic one (qa/war_runs.py --base).

All series must have played the same seeds from the same start saves, with one engine, one scene and one length. The
intervals are those of qa/war_figures.py. docs/publication/figures/charts.py draws the picture from the file.
"""
import argparse
import json
from pathlib import Path
from statistics import fmean

import compare_arms as arms
import war_figures as figures

OUTPUT = Path(__file__).resolve().parents[1] / 'docs/publication/gallery/versions.json'
LEVELS = ('medium', 'hard', 'nightmare')
MEASURES = dict(
    value=lambda run: run['value']['total'],
    inside=lambda run: run['inside']['value'],
    turrets=lambda run: run['destroyed']['class'].get('turrets', 0),
    lost=lambda run: run['aliens']['lost'],
)


def series(folder, arm, level=None, ground=arms.CLASSIC):
    """The engine of a folder and the rows of its arm on that base by seed. A series of the mod must be on the level."""
    found = [(engine, rows) for (engine, name), rows in arms.load([folder], ground).items() if name == arm]
    if len(found) != 1:
        raise ValueError(f'{folder} must hold runs of the arm {arm} on one engine, not on {len(found)}')
    (engine, rows), = found
    if any(row.get('quiet') for row in rows.values()):
        raise ValueError(f'{folder} is a series of the quiet war')
    if level and figures.difficulty(rows) != level:
        raise ValueError(f'{folder} is not a series on {level}')
    return engine, rows


def measure(engine, rows):
    runs = {(engine, seed): row['run'] for seed, row in rows.items()}
    return {name: dict(value=round(fmean(map(of, runs.values())), 2),
                       between=[round(end, 2) for end in figures.spread(runs, of, fmean)]) for name, of in MEASURES.items()}


def collect(base, folders, ground=arms.CLASSIC):
    """base: the folder of the base game. folders: {level: (old, new)}. ground: the base of the map."""
    engine, first = series(base, 'base', ground=ground)
    ticks, = {row['ticks'] for row in first.values()}
    levels, versions = {}, set()
    for level, pair in folders.items():
        both = [series(folder, 'alone', level, ground) for folder in pair]
        for folder, (_, rows) in zip(pair, both):
            if rows.keys() != first.keys():
                raise ValueError(f'{folder} and {base} differ in their seeds')
            try:
                arms.pairing(first, rows)
            except ValueError as error:
                raise ValueError(f'{folder} and {base} differ. {error}') from error
        versions.add(tuple(figures.edition({seed: row['run'] for seed, row in rows.items()}) for _, rows in both))
        measured = [measure(*one) for one in both]
        levels[level] = {name: [row[name] for row in measured] for name in MEASURES}
    if len(versions) != 1:
        raise ValueError(f'The difficulties compare different versions: {sorted(versions)}')
    return dict(engine=engine, ticks=ticks, seeds=len(first), base=measure(engine, first), versions=list(*versions), levels=levels)


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('--base', required=True, metavar='FOLDER')
    for level in LEVELS:
        parser.add_argument(f'--{level}', nargs=2, required=True, metavar=('OLD', 'NEW'))
    parser.add_argument('--map', default=arms.CLASSIC, metavar='NAME', help='The base of the map whose runs are taken')
    parser.add_argument('--output', type=Path, default=OUTPUT)
    args = parser.parse_args()
    try:
        result = collect(args.base, {level: getattr(args, level) for level in LEVELS}, args.map)
    except ValueError as error:
        parser.exit(1, f'{parser.prog}: {error}\n')
    args.output.write_text(json.dumps(result, indent=1) + '\n', encoding='utf-8', newline='\n')
    print(args.output)


if __name__ == '__main__':
    main()
