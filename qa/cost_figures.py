"""Write what the mod costs for the gallery, from results of qa/mod_cost.py: docs/publication/gallery/performance.json.

python -B qa/cost_figures.py RESULT.json [RESULT.json]

One result for each engine, all of one version of the mod, one base, one difficulty and one length.
"""
import argparse
import json
from pathlib import Path

OUTPUT = Path(__file__).resolve().parents[1] / 'docs/publication/gallery/performance.json'
SHARED = ('mod', 'base', 'ticks', 'difficulty')


def collect(results):
    first = results[0]
    if different := [key for key in SHARED if any(result[key] != first[key] for result in results)]:
        raise ValueError(f"The results differ in {', '.join(different)}")
    if len({result['engine'] for result in results}) != len(results):
        raise ValueError('Two results are of the same engine')
    return dict({key: first[key] for key in SHARED}, engines=[dict(
        engine=result['engine'], update_ms={arm: [run['mean_ms'] for run in runs] for arm, runs in result['update']['runs'].items()},
        script_ms=dict(regular=result['script']['regular_ms_per_tick'], handlers=result['script']['handlers_ms_per_tick']),
        slot_ms={key: result['script']['slots'][f'{key}_ms'] for key in ('mean', 'p95', 'max')})
        for result in sorted(results, key=lambda result: result['engine'])])


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('results', type=Path, nargs='+', metavar='RESULT.json')
    parser.add_argument('--output', type=Path, default=OUTPUT)
    args = parser.parse_args()
    try:
        data = collect([json.loads(path.read_bytes()) for path in args.results])
    except ValueError as error:
        parser.exit(1, f'{parser.prog}: {error}\n')
    args.output.write_text(json.dumps(data, indent=1) + '\n', encoding='utf-8', newline='\n')
    print(args.output)


if __name__ == '__main__':
    main()
