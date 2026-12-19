"""Write the figures of two versions of the mod on the war map: docs/publication/gallery/versions.json.

python -B qa/war_versions.py --nightmare OLD NEW --hard OLD NEW --medium OLD NEW --quiet OLD NEW

Each folder is an output of qa/war_runs.py with --arm alone, the old version first. The quiet pair comes from runs on
Nightmare with --quiet. Both versions must have played the same seeds. The intervals are those of qa/war_figures.py.
"""
import argparse
import json
from pathlib import Path
from statistics import fmean

import compare_arms as arms
import war_figures as figures

OUTPUT = Path(__file__).resolve().parents[1] / 'docs/publication/gallery/versions.json'
LEVELS = ('medium', 'hard', 'nightmare')


def attacks(run):
    """The groups that hit the factory or an outpost. The parts a group split into count as that group."""
    known = {group['id'] for group in run['groups']}
    return sum('hit' in group and group.get('part_of') not in known for group in run['groups'])


def pair(folders, level):
    """The runs of the old and the new version, as {(engine, seed): run}, and their rows."""
    rows = []
    for folder in folders:
        (engine, _), played = next(iter(arms.load([folder]).items()))
        # qa/war_runs.py writes only the settings that differ from the default.
        if {row['settings'].get('fed-difficulty', 'medium') for row in played.values()} != {level}:
            raise ValueError(f'{folder} is not a series on {level}')
        rows.append({(engine, seed): row['run'] for seed, row in played.items()})
    old, new = rows
    if old.keys() != new.keys() or {run['ticks'] for run in old.values()} != {run['ticks'] for run in new.values()}:
        raise ValueError(f"The series of {' and '.join(folders)} differ in their engine, seeds or length")
    return rows


def measure(rows, of):
    return [dict(value=round(fmean(map(of, runs.values())), 2), between=[round(end, 2) for end in figures.spread(runs, of, fmean)])
            for runs in rows]


def collect(folders):
    series = {name: pair(given, 'nightmare' if name == 'quiet' else name) for name, given in folders.items()}
    versions = {tuple(map(figures.edition, rows)) for rows in series.values()}
    shapes = {tuple((engine, len(rows[0]), run['ticks']) for (engine, _), run in list(rows[0].items())[:1])
              for name, rows in series.items() if name != 'quiet'}
    if len(versions) != 1 or len(shapes) != 1:
        raise ValueError('The series are not of the same versions, engine, length and number of seeds')
    ((engine, seeds, ticks),), = shapes
    nightmare, quiet = series['nightmare'], series['quiet']
    return dict(
        versions=list(*versions), engine=engine, seeds=seeds, ticks=ticks,
        value={level: measure(series[level], lambda run: run['value']['total']) for level in LEVELS},
        turrets=measure(nightmare, lambda run: run['destroyed']['class'].get('turrets', 0)),
        lost=measure(nightmare, lambda run: run['aliens']['lost']),
        quiet=dict(seeds=len(quiet[0]), ticks=next(iter(quiet[0].values()))['ticks'], attacks=measure(quiet, attacks)))


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    for name in (*LEVELS, 'quiet'):
        parser.add_argument(f'--{name}', nargs=2, required=True, metavar=('OLD', 'NEW'))
    parser.add_argument('--output', type=Path, default=OUTPUT)
    args = parser.parse_args()
    try:
        result = collect({name: getattr(args, name) for name in (*LEVELS, 'quiet')})
    except ValueError as error:
        raise SystemExit(str(error)) from error
    args.output.write_text(json.dumps(result, indent=1) + '\n', encoding='utf-8', newline='\n')
    print(args.output)


if __name__ == '__main__':
    main()
