"""Compare arms of the war map: what one arm lets the enemy break and destroy more than another, with bounds.

python qa/compare_arms.py RESULTS [NAME=RESULTS ...] --pair base alone [--pair alone NAME/alone ...] [--json FILE]

RESULTS is an output folder of qa/war_runs.py. The arms of a folder with a name are called NAME/ARM, so the
same arm of two versions of the mod can be compared. Two arms are paired by seed: both started from one save.
Each pair is compared for every engine, and for all engines together when there are several.

For each of these the table gives the sum over the runs of both arms and the gain of the second arm, the ratio
of the sums minus one, with the 95 % interval of a bootstrap over the seeds (percentiles of 10,000 draws, always
the same). A gain from nothing is unbounded:
- runs in which the line of the main place broke (an enemy unit fought behind its turrets), and the median tick;
- groups that got behind that line after the first one of a run;
- the value of the buildings destroyed within the walls of the main place, turrets and walls not counted, and
  of its production and power;
- the same value within the walls of all places, outposts included;
- the whole value of the buildings the enemy destroyed, turrets included.
Walls and gates never count: an enemy that stands before a wall and chews it would seem the better one. Values are in solid raw resources. The draw is of seeds: for all engines together a seed brings its runs on
every engine, since the same seed on two engines is not two independent pairs.

Each base of the map (qa/war_runs.py --base) is compared by itself, in the same tables one after the other.

A further table tells for each arm how its enemy went about it, per run: the attacks that were sent, that hurt a
building and that got behind a line, the median tick of the first blow, the units lost before the first building
fell, the seconds that units stood still under a loaded turret without a fight, the packs of ten and more that stood
so for over five seconds, and the scouts of the mod that came home and were lost.

One more tells what became of the player's places and what the waves of the mod went for:
- places razed, per run: how often under a quarter of what a place is there for still stood (razed.lua);
- stands, per run: groups with an order that neither moved nor hurt a building for 3,600 ticks (stalled.lua), and the
  longest one in ticks; orders of its groups that failed, per run;
- the median tick of the first wave that left for an open target, and in how many runs one did; the waves without a
  target, those that left with a low chance and those at the busiest target, per run (aims.lua);
- the bases that know an open target at tick 20,000, of all bases that live then. Only a measuring package tells it
  (qa/measuring_package.py);
- the scouts that hatched, per run.

For an arm with a model a last table tells what the model was asked in all its runs, and how it answered.

Results written before the value inside was told by place lack this and are refused.
"""
import argparse
from collections import defaultdict
import json
import math
from pathlib import Path
import random
from statistics import fmean, median

from model_link import percentile

DRAWS, BOUNDS, SEED = 10000, (.025, .975), 20261204
CLASSIC = 'classic'


def results(folders):
    """Every run of the folders with its path and the name of its folder. A folder is given as its path or as name=path."""
    for given in folders:
        name, _, folder = given.rpartition('=')
        for path in sorted(Path(folder).glob('*.json')):
            row = json.loads(path.read_bytes())
            if 'run' in row:
                yield name, path, row


def bases(folders):
    """The bases that the folders hold runs of. A run that names none is of the classic one."""
    return sorted({row.get('base', CLASSIC) for _, _, row in results(folders)})


def load(folders, base=CLASSIC):
    """The runs on one base by engine and arm, then by seed."""
    runs = defaultdict(dict)
    for name, path, row in results(folders):
        if row.get('base', CLASSIC) == base:
            if not {'main', 'outposts'} <= row['run']['inside'].keys():
                raise ValueError(f'{path} was written before the value inside was told by place '
                                 '(inside.main and inside.outposts are missing); play the run again')
            rows = runs[row['engine'], f"{name}/{row['arm']}" if name else row['arm']]
            if row['seed'] in rows:
                raise ValueError(f'{path} is a second run of its arm and seed, give its folder a name')
            rows[row['seed']] = row
    return dict(runs)


def entered(run, place=None):
    """How many groups got behind the line of the place, or of any."""
    return sum('inside' in g and (not place or place in g['inside']) for g in run['groups'])


def destroyed(run):
    """The value of what the enemy destroyed, walls and gates not counted."""
    return run['value']['total'] - run['value']['class'].get('walls', 0)


# What a run has of the breakthrough and of the loss, in the order of the report.
MEASURES = dict(
    broken=('Runs with the main line broken', lambda run: int('main' in run['inside']['places'])),
    later=('Groups inside the main place after the first', lambda run: max(0, entered(run, 'main')-1)),
    main=('Value inside the main place', lambda run: run['inside']['main']['value']),
    production=('Production inside the main place', lambda run: run['inside']['main']['class'].get('production', 0)),
    power=('Power inside the main place', lambda run: run['inside']['main']['class'].get('power', 0)),
    inside=('Value inside all places', lambda run: run['inside']['value']),
    value=('Whole value, walls not counted', destroyed),
)


def pairing(one, other):
    """Two arms as {seed: row}: the seeds of both as {seed: (row of one, row of other)}."""
    seeds = sorted(one.keys() & other.keys())
    if len(seeds) < 3:
        raise ValueError('At least three seeds must be in both arms')
    for seed in seeds:
        a, b = one[seed], other[seed]
        different = [key for key in ('engine_sha256', 'scene_sha256', 'ticks', 'start_world_sha256') if a[key] != b[key]]
        if different:
            raise ValueError(f"Seed {seed} is no pair: {', '.join(different)}")
    return {seed: (one[seed], other[seed]) for seed in seeds}


def gain(first, second):
    """The ratio of sums minus one; from nothing it is unbounded, and nothing for nothing is no gain."""
    return second/first - 1 if first else (math.inf if second else 0)


def compare(units):
    """The gain of the second arm over the first. units: for each seed the pairs of runs it brings, one for each engine."""
    sums = [{name: (sum(of(a['run']) for a, _ in pairs), sum(of(b['run']) for _, b in pairs))
             for name, (_, of) in MEASURES.items()} for pairs in units]
    draws = random.Random(SEED)
    chosen = [[sums[i] for i in draws.choices(range(len(sums)), k=len(sums))] for _ in range(DRAWS)]
    result = {}
    for name in MEASURES:
        first, second = (sum(unit[name][side] for unit in sums) for side in (0, 1))
        around = sorted(gain(sum(unit[name][0] for unit in draw), sum(unit[name][1] for unit in draw)) for draw in chosen)
        lower, upper = (around[round(p*(DRAWS-1))] for p in BOUNDS)
        result[name] = dict(first=first, second=second, gain=gain(first, second), lower=lower, upper=upper)
    ticks = [[run['inside']['places']['main'] for pairs in units for run in (pair[side]['run'] for pair in pairs)
              if 'main' in run['inside']['places']] for side in (0, 1)]
    return dict(seeds=len(units), runs=sum(map(len, units)), measures=result,
                broken_at_median=[median(t) if t else None for t in ticks])


def report(runs, pairs):
    result = {}
    for one, other in pairs:
        both = [engine for engine in sorted({engine for engine, _ in runs}) if (engine, one) in runs and (engine, other) in runs]
        paired = {engine: pairing(runs[engine, one], runs[engine, other]) for engine in both}
        for engine in both:
            result[f'{engine} {one} -> {other}'] = compare([[pair] for pair in paired[engine].values()])
        if len(both) > 1:
            seeds = defaultdict(list)
            for engine in both:
                for seed, pair in paired[engine].items():
                    seeds[seed].append(pair)
            result[f'all {one} -> {other}'] = compare([seeds[seed] for seed in sorted(seeds)])
    return result


def asked(runs):
    """What the model did in each arm that has one, by engine."""
    result = {}
    for (engine, arm), rows in sorted(runs.items()):
        games = [row['decisions'] for row in rows.values() if 'decisions' in row]
        if not games:
            continue
        sums = {key: sum(game[key] for game in games) for key in ('asked', 'answered', 'late', 'invalid', 'defaulted', 'changed')}
        ticks = sorted(tick for game in games for tick in game['answer_ticks']['last'])
        result[f'{engine} {arm}'] = dict(games=len(games), **sums, faults=sum(len(game['faults']) for game in games),
                                         median=percentile(ticks, .5), p95=percentile(ticks, .95))
    return result


def conduct(runs):
    """How the enemy of each arm went about it, by engine: means of a run, and the median tick of the first blow.
    Results that were written before a run told this are left out."""
    result = {}
    for (engine, arm), rows in sorted(runs.items()):
        told = [row['run'] for row in rows.values() if 'idle' in row['run']]
        if not told:
            continue
        mean = lambda of: fmean(map(of, told))
        blows = [run['hits']['first'] for run in told if 'first' in run['hits']]
        row = dict(runs=len(told), sent=mean(lambda run: run['attacks']['sent']), hit=mean(lambda run: run['attacks']['hit']),
                   inside=mean(lambda run: run['attacks']['inside']), first=median(blows) if blows else None,
                   before=mean(lambda run: run['aliens']['before_first']), idle=mean(lambda run: run['idle']['seconds']),
                   packs=mean(lambda run: run['idle']['packs']))
        if all('scouts' in run for run in told):
            row |= dict(scouts_home=mean(lambda run: run['scouts'].get('home', 0)), scouts_lost=mean(lambda run: run['scouts'].get('lost', 0)))
        result[f'{engine} {arm}'] = row
    return result


def course(runs):
    """What became of the places and what the waves went for, by engine: means of a run, medians of the ticks.
    Results that were written before a run told this are left out, and what an arm does not tell is missing."""
    result = {}
    for (engine, arm), rows in sorted(runs.items()):
        told = [row['run'] for row in rows.values() if 'razed' in row['run']]
        if not told:
            continue
        mean = lambda of: fmean(map(of, told))
        # A list without rows is written as an empty object.
        stands = [stand['ticks'] for run in told for stand in run['stalled'] or []]
        row = dict(runs=len(told), razed=mean(lambda run: run['razed']['total']), stands=len(stands) / len(told),
                   longest=max(stands, default=None))
        if all('failed' in run for run in told):
            row['failed'] = mean(lambda run: run['failed'])
        if all('aims' in run for run in told):
            first = [run['aims']['first_open'] for run in told if 'first_open' in run['aims']]
            row |= dict(first_open=median(first) if first else None, opened=len(first), blind=mean(lambda run: run['aims']['blind']),
                        busiest=mean(lambda run: run['aims']['busiest']['waves']), hatched=mean(lambda run: run['scouts'].get('hatched', 0)))
        if all('low' in run.get('aims', {}) for run in told):
            row['low'] = mean(lambda run: run['aims']['low'])
        if all('kinds' in run.get('scouts', {}) for run in told):
            kinds = dict.fromkeys(kind for run in told for kind in run['scouts']['kinds'])
            row['launched'] = {kind: mean(lambda run: run['scouts']['kinds'].get(kind, 0)) for kind in kinds}
        if all('known' in run for run in told):
            row |= dict(knowing=sum(run['known']['open'] for run in told), bases=sum(run['known']['bases'] for run in told))
        result[f'{engine} {arm}'] = row
    return result


def percent(value):
    return 'unbounded' if math.isinf(value) else f'{100*value:+.0f} %'


def table(titles, rows):
    return '\n'.join('| ' + ' | '.join(map(str, row)) + ' |' for row in [titles, ['---']*len(titles), *rows])


def text(result):
    def number(value):
        return '-' if value is None else f'{value:,.0f}'
    tables = []
    for name, pair in result.items():
        one, other = name.partition(' ')[2].split(' -> ')
        rows = []
        for measure, (title, _) in MEASURES.items():
            m = pair['measures'][measure]
            rows.append([title, number(m['first']), number(m['second']), percent(m['gain']),
                         f"{percent(m['lower'])} to {percent(m['upper'])}"])
            if measure == 'broken':
                rows.append(['Median tick of the break', *map(number, pair['broken_at_median']), '-', '-'])
        tables.append(f"{name}: {pair['seeds']} seeds, {pair['runs']} pairs of runs\n\n"
                      + table(['', one, other, 'Gain', '95 % interval'], rows))
    return '\n\n'.join(tables)


def conduct_text(result):
    titles = ['Per run', 'Runs', 'Attacks sent', 'Hurt a building', 'Behind a line', 'First blow, median tick',
              'Units lost before a building fell', 'Seconds idle under a loaded turret', 'Packs that stood so', 'Scouts home', 'Scouts lost']
    keys = ('sent', 'hit', 'inside', 'first', 'before', 'idle', 'packs', 'scouts_home', 'scouts_lost')
    return table(titles, [[name, m['runs'], *('-' if m.get(key) is None else f'{m[key]:,.0f}' if key == 'first' else f'{m[key]:,.1f}'
                                              for key in keys)] for name, m in result.items()])


def course_text(result):
    titles = ['Per run', 'Runs', 'Places razed', 'Stands under an order', 'Longest stand, ticks', 'Orders that failed', 'First wave at an open target, median tick',
              'Runs with one', 'Waves without a target', 'Waves with a low chance', 'Waves at the busiest target', 'Bases that know an open target at 20,000',
              'Scouts hatched', 'Scouting trips by kind']
    def shown(m, key, form):
        return '-' if m.get(key) is None else format(m[key], form)
    return table(titles, [[name, m['runs'], shown(m, 'razed', '.2f'), shown(m, 'stands', '.2f'), shown(m, 'longest', ',.0f'), shown(m, 'failed', ',.1f'),
                           shown(m, 'first_open', ',.0f'), shown(m, 'opened', 'd'), shown(m, 'blind', '.1f'), shown(m, 'low', '.1f'), shown(m, 'busiest', '.1f'),
                           f"{m['knowing']} of {m['bases']}" if 'knowing' in m else '-', shown(m, 'hatched', '.1f'),
                           ', '.join(f'{kind} {count:.1f}' for kind, count in m.get('launched', {}).items()) or '-']
                          for name, m in result.items()])


def asked_text(result):
    titles = ['Model', 'Games', 'Questions', 'Answered in time', 'Late', 'Invalid', 'Waves decided by it', 'Other than the rule',
              'Answer in ticks, median (p95)', 'Faults of the host']
    return table(titles, [[name, m['games'], m['asked'], m['answered'], m['late'], m['invalid'],
                           f"{m['answered']} of {m['answered']+m['defaulted']}", m['changed'], f"{m['median']} ({m['p95']})", m['faults']]
                          for name, m in result.items()])


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('results', nargs='+', metavar='[NAME=]RESULTS')
    parser.add_argument('--pair', nargs=2, action='append', metavar=('ONE', 'OTHER'), default=[])
    parser.add_argument('--json', type=Path)
    args = parser.parse_args()
    written = {}
    for base in bases(args.results):
        try:
            runs = load(args.results, base)
            result = report(runs, args.pair or [('base', 'alone')])
        except ValueError as error:
            parser.exit(1, f'{parser.prog}: base {base}: {error}\n')
        ways, went, models = conduct(runs), course(runs), asked(runs)
        parts = [text(result), *([conduct_text(ways)] if ways else []), *([course_text(went)] if went else []),
                 *([asked_text(models)] if models else [])]
        print(f'## {base}\n\n' + '\n\n'.join(parts) + '\n')
        written[base] = result | (dict(conduct=ways) if ways else {}) | (dict(course=went) if went else {}) | (dict(models=models) if models else {})
    if args.json:
        args.json.write_text(json.dumps(written, indent=1), encoding='utf-8')


if __name__ == '__main__':
    main()
