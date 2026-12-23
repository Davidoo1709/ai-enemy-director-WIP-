"""Check that the bases of the war map work, and write each as JSON for pictures.

Run under Linux or WSL with Python 3.12+, one call for each engine:
python3 qa/war_bases.py --engine HEADLESS.tar.xz --base all --seeds 1-8 --output RESULTS

A base plays ten minutes without enemies. In the second half every furnace and assembler has to make something, the
drills and labs have to be at work, no machine may lack power or coal, every turret has to be loaded and every train
has to run (qa/scenarios/war-map/works.lua). The seed turns and mirrors a base, so eight seeds and more see most of
the ways it can lie.

For each base and seed the output folder gets BASE-SEED.json, the base as it stands before the first tick with its
ground and its enemies (qa/scenarios/war-map/export.lua tells the fields), and BASE-SEED-works.json, the check.
"""
import argparse
from concurrent.futures import ThreadPoolExecutor, as_completed
import json
from pathlib import Path
import shutil
import sys
import tarfile
import tempfile

from compat20_scenarios import digest, logged, native_server, stage
from war_runs import BASES, ENGINES, chosen, install, numbers

TICKS = 36000


def check(engine, scratch, output, version, base, seed, ticks, timeout):
    work = scratch / f'{base}-{seed}'
    command, mods, world, server = stage(engine, work)
    install(mods, version.rpartition('.')[0], ticks, 1000, base=base, options=['peace'])
    save = world / 'saves/start.zip'
    try:
        logged([*command, '--create', save, '--map-gen-seed', str(seed)], work / 'create.log', timeout)
        native_server(command, save, server, work / 'run.log', 'WAR-BASE-CHECKED ', seconds=timeout)
    except Exception:
        for log in work.glob('*.log'):
            shutil.copyfile(log, output / f'{base}-{seed}-{log.name}')
        raise
    shutil.copyfile(world / 'script-output/base.json', output / f'{base}-{seed}.json')
    works = json.loads((world / 'script-output/works.json').read_bytes())
    (output / f'{base}-{seed}-works.json').write_text(json.dumps(works, indent=1), encoding='utf-8')
    shutil.rmtree(work)
    return works


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('--engine', type=Path, required=True, help='Official Linux headless archive')
    parser.add_argument('--base', action='append', choices=[*BASES, 'all'], required=True, help='all is every one but large')
    parser.add_argument('--seeds', type=numbers, required=True, help='One number or a range such as 1-8')
    parser.add_argument('--output', type=Path, required=True)
    parser.add_argument('--ticks', type=int, default=TICKS)
    parser.add_argument('--jobs', type=int, default=3, help='Bases side by side')
    parser.add_argument('--timeout', type=int, default=900, help='Seconds for one base')
    args = parser.parse_args()
    if not sys.platform.startswith('linux'):
        parser.error('The Linux headless engine requires Linux or WSL.')
    if args.ticks < 1200 or args.ticks % 1200:
        parser.error('--ticks must be a multiple of 1200')
    version = ENGINES.get(digest(args.engine))
    if not version:
        parser.error('The archive is none of the supported official engines.')
    output = args.output.resolve()
    output.mkdir(parents=True, exist_ok=True)
    failures = 0
    with tempfile.TemporaryDirectory(prefix='fed-bases-') as temp:
        scratch = Path(temp)
        with tarfile.open(args.engine) as files:
            files.extractall(scratch, filter='data')
        with ThreadPoolExecutor(args.jobs) as pool:
            jobs = {pool.submit(check, scratch / 'factorio', scratch, output, version, base, seed, args.ticks, args.timeout): f'{base} {seed}'
                    for base in chosen(args.base) for seed in args.seeds}
            for job in as_completed(jobs):
                try:
                    works = job.result()
                    # An empty table of Lua is an empty list in JSON.
                    faults = dict(works['faults'] or {})
                    print(f"{'WORKS' if works['ok'] else 'FAULTS'} {jobs[job]} on {version}: {works['buildings']} buildings"
                          + ''.join(f'\n  {place}: {fault}' for place, fault in sorted(faults.items())), flush=True)
                    failures += not works['ok']
                except Exception as error:
                    failures += 1
                    print(f'FAILED {jobs[job]}: {error}', flush=True)
    return int(bool(failures))


if __name__ == '__main__':
    raise SystemExit(main())
