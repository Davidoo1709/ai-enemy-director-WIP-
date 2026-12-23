"""Does the mod do anything else after two failures? A check over stored wars, without an engine.

python -B qa/after_failures.py RESULTS [RESULTS ...] [--each]

RESULTS are output folders of qa/war_runs.py. Only the arms with the mod are read, from the wave log in their results.
It holds the 16 newest waves of a war, or 200 in a measuring package (qa/measuring_package.py): with the short log the
early waves of a war are missing, so the counts are of what the log still holds.

- A wave fails when it ended without breaking in, and the buildings it destroyed, walls not counted, are worth less
  than 200 in raw resources. A wave that joined another one is none of its own.
- A case is three waves of one base that left one after the other, of which the first two went for the same place and
  failed before the third left. Goals up to 48 tiles from each other are one place. Waves that had no target, and only
  followed the smoke, are left out. A run of failures gives a case at each further wave.
- The third wave then goes for another place, or for the same one: by another way (another kind of approach, or its
  staging point more than 16 tiles away), with another size (its slots differ by a quarter or more from the second's),
  or with nothing changed. What it did better or worse for that is told as well.
- Called waves go where the breach is. They are told apart from those that chose, and as they plan no way, only place
  and size are compared.
"""
import argparse
from collections import Counter, defaultdict
from math import dist
from pathlib import Path

from compare_arms import CLASSIC, results, table

LITTLE, PLACE, FAR, SIZE = 200, 48, 16, .25
WALLS = ('stone-wall', 'gate')
CHANGES = ('another place', 'another way', 'another size', 'nothing')


def worth(run):
    """The value that each wave of the log destroyed: by its own group and by those that a script made of it."""
    parents = {group['id']: group.get('part_of') for group in run['groups']}
    waves = {wave['id'] for wave in run['director']['wave_log']['waves'] or []}
    found = Counter()
    for _, name, _, _, group in run['losses'] or []:
        seen = set()
        while group is not None and group not in waves and group not in seen:
            seen.add(group)
            group = parents.get(group)
        if group in waves and name not in WALLS:
            found[group] += run['values'][name]
    return found


def failed(wave, value, tick):
    """Whether the wave had failed by the tick."""
    outcome = wave.get('outcome')
    return bool(outcome) and outcome['tick'] <= tick and not wave.get('broke_in') and value < LITTLE


def way(wave):
    plan = wave.get('plan') or {}
    staging = plan.get('staging')
    return plan.get('corridor') or plan.get('option'), staging and (staging['x'], staging['y'])


def goal(wave):
    """Where the wave went as it left, None for one that followed the smoke."""
    target = wave.get('target') or {}
    return (target['goal']['x'], target['goal']['y']) if target.get('goal') and target['kind'] != 'trail' else None


def change(second, third):
    """What the third wave does other than the second."""
    if dist(goal(second), goal(third)) > PLACE:
        return 'another place'
    (one, here), (other, there) = way(second), way(third)
    if one and other and one != other or here and there and dist(here, there) > FAR:
        return 'another way'
    if abs(third['slots'] - second['slots']) >= SIZE*second['slots']:
        return 'another size'
    return 'nothing'


def cases(run):
    """Every third wave after two failures of its base at one place: (wave, called, what changed, its value)."""
    value, by_base = worth(run), defaultdict(list)
    for wave in sorted(run['director']['wave_log']['waves'] or [], key=lambda wave: (wave['tick'], wave['id'])):
        if (wave.get('outcome') or {}).get('what') != 'joined' and wave.get('base') is not None and goal(wave):
            by_base[wave['base']].append(wave)
    for base in sorted(by_base):
        waves = by_base[base]
        for first, second, third in zip(waves, waves[1:], waves[2:]):
            if dist(goal(first), goal(second)) <= PLACE and all(failed(wave, value[wave['id']], third['tick']) for wave in (first, second)):
                yield third, third['target']['kind'] == 'breach', change(second, third), value[third['id']]


def summary(rows):
    """For each base of the map, chosen or called, and each change: how many cases, and what the third waves were worth."""
    result = defaultdict(lambda: dict(cases=0, value=0, animals=0, broke_in=0))
    for ground, wave, called, changed, value in rows:
        for name in (ground, 'all'):
            row = result[name, 'called' if called else 'chosen', changed]
            row['cases'] += 1
            row['value'] += value
            row['animals'] += wave['animals']
            row['broke_in'] += bool(wave.get('broke_in'))
    return dict(result)


def text(result):
    rows = []
    for name, how in sorted({key[:2] for key in result}, key=lambda key: (key[0] == 'all', *key)):
        whole = sum(row['cases'] for key, row in result.items() if key[:2] == (name, how))
        for changed in CHANGES:
            row = result.get((name, how, changed))
            if row:
                rows.append([name, how, changed, row['cases'], f"{100*row['cases']/whole:.0f} %",
                             f"{row['value']/row['animals']:.1f}" if row['animals'] else '-', row['broke_in']])
    return table(['Base', 'The third wave', 'What changed', 'Cases', 'Share', 'Value an animal', 'Broke in'], rows)


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('results', nargs='+')
    parser.add_argument('--each', action='store_true', help='Name every case in which nothing changed')
    args = parser.parse_args()
    rows, wars = [], 0
    for _, path, war in results(args.results):
        if 'director' in war['run']:
            wars += 1
            for wave, called, changed, value in cases(war['run']):
                rows.append((war.get('base', CLASSIC), wave, called, changed, value))
                if args.each and changed == 'nothing':
                    print(f"{Path(path).name}: base {wave['base']}, tick {wave['tick']}, {goal(wave)}, "
                          f"{wave['animals']} animals, value {value:.0f}, {'called' if called else 'chosen'}")
    print(f'{len(rows)} waves after two failures in {wars} wars\n')
    if rows:
        print(text(summary(rows)))


if __name__ == '__main__':
    main()
