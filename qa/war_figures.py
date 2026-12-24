"""Write the measured figures of the three arms of the war map for the documents: docs/publication/results.json and the
markers [[name]] in the texts. qa/record_ways.py takes the war of the breakthrough picture from here, too.

python -B qa/war_figures.py --base FOLDER --alone FOLDER --model FOLDER [--fill] [--text NAME=VALUE ...]

Each folder is an output of qa/war_runs.py. The figures are of the seeds that every arm played on an engine, so all of
them come from the same start saves. The gains compare two arms over all seeds that both played.

--fill puts the figures into the texts in place of their markers. --text gives the ones that no series measures.
A marker without a value stays, and qa/test_publication.py names it.
"""
import argparse
from collections import defaultdict
import json
from math import isclose, isinf
from pathlib import Path
import random
import re
from statistics import fmean, median

import compare_arms as arms
from model_link import percentile

ROOT = Path(__file__).resolve().parents[1]
RESULTS = ROOT / 'docs/publication/results.json'
TEXTS = [ROOT / path for path in (
    'README.md', 'docs/How-the-director-works.md', 'docs/publication/Portal-description.md',
    'docs/publication/Portal-FAQ.md', 'docs/publication/Testing.md', 'docs/publication/gallery/Captions.md',
    'mod/changelog.txt')]
MARKER = re.compile(r'\[\[(\w+)\]\]')

# What makes up a line of defence.
LINE = ('stone-wall', 'gate', 'gun-turret', 'laser-turret', 'flamethrower-turret')
# A raid is over when nothing has fallen for so many ticks.
PAUSE = 1800

NAMES = dict(base='Base game', alone='Mod alone', model='Mod with the model')
PAIRS = (('base', 'alone'), ('base', 'model'), ('alone', 'model'))
# What the figure shows of a run, and whether of all runs together or as the mean of a run.
SHOWN = dict(
    broken=("Runs in which the factory's line was broken", arms.MEASURES['broken'][1], sum),
    later=('Groups that came in after the first one, all runs', arms.MEASURES['later'][1], sum),
    work=('Production and power destroyed inside the factory, per run',
          lambda run: sum(arms.MEASURES[name][1](run) for name in ('production', 'power')), fmean),
    inside=('Destroyed inside the walls, outposts included, per run', arms.MEASURES['inside'][1], fmean),
    value=('Destroyed in all, turrets included, walls not counted, per run', arms.MEASURES['value'][1], fmean),
)


def common(runs, names=tuple(NAMES)):
    """The runs of the seeds that each of these arms played: {arm: {(engine, seed): run}}."""
    engines = sorted({engine for engine, arm in runs if all((engine, other) in runs for other in names)})
    if not engines:
        raise ValueError(f"No engine has runs of all of these arms: {', '.join(names)}")
    chosen = {arm: {} for arm in names}
    for engine in engines:
        rows = {arm: runs[engine, arm] for arm in names}
        # The comparison's own check that two runs of a seed are a pair.
        for other in names[1:]:
            arms.pairing(rows[names[0]], rows[other])
        for seed in sorted(set.intersection(*(set(row) for row in rows.values()))):
            for arm in names:
                chosen[arm][engine, seed] = rows[arm][seed]['run']
    return engines, chosen


def spread(runs, of, total):
    """The 95 % interval of a bootstrap over the seeds, as in the comparison: a seed brings its runs on every engine."""
    seeds = defaultdict(list)
    for (_, seed), run in runs.items():
        seeds[seed].append(of(run))
    units, draws = list(seeds.values()), random.Random(arms.SEED)
    drawn = sorted(total([value for unit in draws.choices(units, k=len(units)) for value in unit]) for _ in range(arms.DRAWS))
    return [drawn[round(p*(arms.DRAWS-1))] for p in arms.BOUNDS]


def enclosed(corners, x, y):
    """Whether the outline of corners goes round the spot."""
    inside = False
    for (x1, y1), (x2, y2) in zip(corners[-1:]+corners, corners):
        if (y1 > y) != (y2 > y) and x < x1+(y-y1)*(x2-x1)/(y2-y1):
            inside = not inside
    return inside


def within(run, x, y):
    """Whether a tile lies in a place: a square around its middle, or an outline."""
    return any(max(abs(x+.5-place['x']), abs(y+.5-place['y'])) < place['half'] if 'half' in place
               else enclosed(place['outline'], x+.5-place['x'], y+.5-place['y']) for place in run['places'])


def lost_inside(run):
    """The losses within the walls, turrets and walls not counted, as (tick, value, place in the list)."""
    rows = [(tick, run['values'][name]) for tick, name, x, y, _ in run['losses']
            if name not in LINE and within(run, x, y)]
    if not isclose(sum(value for _, value in rows), run['inside']['value'], abs_tol=1):
        raise ValueError(f"The losses of seed {run['seed']} do not add up to the value inside")
    return rows


def course(runs, ticks, step=600):
    """The mean value lost inside the walls up to each tick."""
    lost = [lost_inside(run) for run in runs.values()]
    return [round(sum(value for rows in lost for tick, value in rows if tick <= at)/len(lost), 1)
            for at in range(0, ticks+1, step)]


def edition(runs):
    """The version of the mod that played these runs, without its last number: that one tells the edition for 2.0 from 2.1."""
    versions = {'.'.join(run['mods']['factorio-enemy-director'].split('.')[:2]) for run in runs.values()}
    if len(versions) != 1:
        raise ValueError(f"The runs are of several versions of the mod: {', '.join(sorted(versions))}")
    return versions.pop()


def leaves(value, *place):
    """Every single value of a result with its place in it."""
    if not isinstance(value, (dict, list)):
        yield place, value
    for key, part in value.items() if isinstance(value, dict) else enumerate(value) if isinstance(value, list) else ():
        yield from leaves(part, *place, key)


def play(row):
    """All values of a war but those that name the package or the time that the engine took."""
    named = {('wall_seconds',), ('mod_sha256',), ('run', 'mods', 'factorio-enemy-director')}
    return {place: value for place, value in leaves(row) if place not in named}


def version(rows, release=None):
    """The version of the mod that the figures of these wars name. A build whose play is that of the version that goes out
    may have played them: `release` is a folder with wars of the package that goes out. Those that are among the rows, one
    at least, must be equal to them in every value, and the figures tell both packages."""
    played = edition(dict(enumerate(row['run'] for row in rows)))
    if not release:
        return dict(mod=played)
    which = lambda row: (row['engine'], row.get('base', arms.CLASSIC), row['arm'], row['seed'], difficulty({0: row}))
    before = {which(row): row for row in rows}
    pairs = [(before[which(row)], row) for _, _, row in arms.results([str(release)]) if which(row) in before]
    if not pairs:
        raise ValueError(f'{release} holds none of these wars')
    values = 0
    for old, new in pairs:
        one, two = play(old), play(new)
        if different := [place for place in one.keys() | two.keys() if place not in one or place not in two or one[place] != two[place]]:
            raise ValueError(f'The war {which(new)} of {release} goes another way: {len(different)} values differ')
        values += len(one)
    digests = [{row['mod_sha256'] for row in some} for some in (rows, [new for _, new in pairs])]
    if any(len(some) != 1 for some in digests):
        raise ValueError('The wars are of several packages')
    (package,), (outgoing,) = digests
    return dict(mod=edition(dict(enumerate(new['run'] for _, new in pairs))),
                played=dict(mod_sha256=package, release_sha256=outgoing, equal_wars=len(pairs), equal_values=values))


def difficulty(rows):
    """The difficulty that all rows of an arm with the mod were played on. qa/war_runs.py writes only what differs from the default."""
    levels = {row['settings'].get('fed-difficulty', 'medium') for row in rows.values()}
    if len(levels) != 1:
        raise ValueError(f"The runs are on several difficulties: {', '.join(sorted(levels))}")
    return levels.pop()


def fallen(run):
    """What fell within the outline of the main place, turrets and walls not counted, as [tick, x, y]."""
    main = dict(places=[place for place in run['places'] if place['name'] == 'main'])
    return [[tick, x, y] for tick, name, x, y, _ in run['losses'] if name not in LINE and within(main, x, y)]


def raids(losses, pause=PAUSE):
    """The losses in their order as one list for each stretch of time without a longer pause."""
    parts = []
    for loss in losses:
        if not parts or loss[0] - parts[-1][-1][0] > pause:
            parts.append([])
        parts[-1].append(loss)
    return parts


def strongest(base, alone, ground, release=None):
    """The war on a base of the map in which the mod destroyed the most inside the main place, of the seeds that both
    folders hold: what the picture of the breakthrough tells of it, and its result as qa/war_runs.py wrote it. release: as
    for version()."""
    runs = {arm: rows for folder, arm in ((base, 'base'), (alone, 'alone'))
            for (_, name), rows in arms.load([folder], ground).items() if name == arm}
    if len(runs) != 2:
        raise ValueError(f'{base} and {alone} do not hold wars of the base game and of the mod on {ground}')
    pairs = arms.pairing(runs['base'], runs['alone'])
    level = difficulty(runs['alone'])
    of = lambda row: row['run']['inside']['main']['value']
    seed = max(pairs, key=lambda seed: (of(pairs[seed][1]), -seed))
    other, row = pairs[seed]
    run, lost = row['run'], fallen(row['run'])
    if len(lost) != run['inside']['main']['buildings'] or not lost:
        raise ValueError(f'The losses of seed {seed} are not those inside the main place')
    entered = sorted(group['inside']['main'] for group in run['groups'] if 'main' in group.get('inside', {}))
    return dict(engine=row['engine'], **version(list(runs['alone'].values()), release), difficulty=level, base=ground, seed=seed, runs=len(pairs), ticks=run['ticks'],
                value=of(row), base_value=of(other), median_value=median(of(pair[1]) for pair in pairs.values()),
                base_median=median(of(pair[0]) for pair in pairs.values()), entered=entered,
                losses_inside=lost, losses=[loss[:4] for loss in run['losses']]), row


def signed(value):
    return 'more than nothing' if isinf(value) else f'{100*value:+.0f}%'.replace('-', '\N{MINUS SIGN}')


def number(value):
    return f'{value:,.0f}'


def gain(row):
    return f"{signed(row['gain'])} ({signed(row['lower'])} to {signed(row['upper'])})"


def direction(row, better, same, worse):
    return better if row['lower'] > 0 else worse if row['upper'] < 0 else same


def answers(games):
    """What became of the questions to the model, over all games of its arm, and how long it took to answer, in ms."""
    total = {field: sum(game[field] for game in games) for field in ('asked', 'answered', 'late', 'defaulted')}
    times = [question['ms'] for game in games for question in game['questions'] if 'ms' in question]
    return dict(total, p50=percentile(times, .5), p95=percentile(times, .95))


def share(part, whole):
    return f'{100*part/whole:.0f}%' if whole else 'none'


def marks(result):
    """The text of every marker that the series decide."""
    gains = {pair: row['measures'] for pair, row in result['gains'].items()}
    model, runs = result['model'], result['runs']
    rows = [['', *NAMES.values()], ['---', *['---:']*len(NAMES)]]
    for name, (title, _, total) in SHOWN.items():
        rows.append([title, *(number(result['arms'][arm][name]['value']) + (f' of {runs}' if name == 'broken' else '')
                              for arm in NAMES)])
    proof = [['', *(f'{NAMES[one]} \N{RIGHTWARDS ARROW} {NAMES[other].lower()}' for one, other in PAIRS)], ['---']*(len(PAIRS)+1)]
    for name, (title, _) in arms.MEASURES.items():
        proof.append([title, *(gain(gains[f'{one} -> {other}'][name]) for one, other in PAIRS)])
    table = lambda lines: '\n'.join('| ' + ' | '.join(line) + ' |' for line in lines)
    text = dict(
        runs=str(runs), seeds=str(result['seeds']), engines=' and '.join(result['engines']),
        pairs_alone=str(result['gains']['base -> alone']['runs']), pairs_model=str(result['gains']['alone -> model']['runs']),
        table_arms=table(rows), table_gains=table(proof),
        line_often=direction(gains['base -> alone']['broken'], 'more often than', 'about as often as', 'less often than'),
        model_verdict=direction(gains['alone -> model']['inside'],
                                'With the model, the waves destroyed more inside the walls than the mod alone',
                                'The model made no difference that stands out from the spread of the runs',
                                'With the model, the waves destroyed less inside the walls than the mod alone'),
        model_asked=number(model['asked']), model_answered=number(model['answered']),
        model_share=share(model['answered'], model['answered']+model['defaulted']),
        model_p50=number(model['p50']) if model['p50'] is not None else 'no')
    for arm in NAMES:
        text.update({f'{name}_{arm}': number(result['arms'][arm][name]['value']) for name in SHOWN})
    for other in ('alone', 'model'):
        for name in ('inside', 'value'):
            text[f'gain_{name}_{other}'] = signed(gains[f'base -> {other}'][name]['gain'])
            text[f'range_{name}_{other}'] = gain(gains[f'base -> {other}'][name])
    return text


def collect(runs):
    engines, chosen = common(runs)
    ticks = {run['ticks'] for rows in chosen.values() for run in rows.values()}
    if len(ticks) != 1:
        raise ValueError('The runs are not equally long')
    ticks, = ticks
    report = arms.report(runs, PAIRS)
    # All engines together where there are several, else the one there is.
    gains = {}
    for pair in (' -> '.join(pair) for pair in PAIRS):
        gains[pair] = report.get(f'all {pair}') or next(row for name, row in report.items() if name.endswith(f' {pair}'))
    return dict(
        engines=engines, mod=edition(chosen['alone'] | chosen['model']), runs=len(chosen['base']), seeds=len({seed for _, seed in chosen['base']}), ticks=ticks,
        arms={arm: {name: dict(value=total([of(run) for run in rows.values()]), between=spread(rows, of, total))
                    for name, (_, of, total) in SHOWN.items()} for arm, rows in chosen.items()},
        course={arm: course(rows, ticks) for arm, rows in chosen.items()},
        gains=gains, model=answers([runs[engine, 'model'][seed]['decisions'] for engine, seed in chosen['model']])
    )


def fill(text, values):
    """The text with the figures in place of their markers."""
    return MARKER.sub(lambda match: values.get(match[1], match[0]), text)


def named(text):
    name, _, value = text.partition('=')
    return name, value


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    for arm in NAMES:
        parser.add_argument(f'--{arm}', type=Path, required=True, help=f'Results of the arm: {NAMES[arm].lower()}')
    parser.add_argument('--results', type=Path, default=RESULTS)
    parser.add_argument('--fill', action='store_true', help='Put the figures into the texts')
    parser.add_argument('--text', type=named, action='append', default=[], metavar='NAME=VALUE')
    args = parser.parse_args()
    try:
        # A folder may hold other arms too: each option takes its own.
        result = collect({key: rows for arm in NAMES for key, rows in arms.load([str(getattr(args, arm))]).items() if key[1] == arm})
    except ValueError as error:
        parser.exit(1, f'{parser.prog}: {error}\n')
    # One key on a line, so that a change shows where it is.
    lines = ',\n'.join(f' {json.dumps(key)}: {json.dumps(value)}' for key, value in result.items())
    args.results.write_text(f'{{\n{lines}\n}}\n', encoding='utf-8', newline='\n')
    values = {**marks(result), **dict(args.text)}
    for name, value in values.items():
        print(f'{name}: {value}')
    if args.fill:
        for path in TEXTS:
            # Bytes, because the changelog has CRLF ends.
            path.write_bytes(fill(path.read_bytes().decode('utf-8'), values).encode('utf-8'))


if __name__ == '__main__':
    main()
