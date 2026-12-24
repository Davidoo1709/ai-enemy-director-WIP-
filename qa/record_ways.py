"""Record the ways that the pictures of the gallery show, each in one run of the engine (Linux or WSL).

python3 qa/record_ways.py --engine HEADLESS.tar.xz --package GAME_ZIP round-the-end scouting-loop scout-way-home
python3 qa/record_ways.py --engine HEADLESS.tar.xz --package GAME_ZIP breakthrough --base FOLDER --alone FOLDER --map NAME

The first three are scenarios of qa/scenarios, played with the file of qa/ways that has the picture's name: it stands
behind the scenario, writes where the animals are, and changes nothing. A scenario that does not pass gives no picture.

`breakthrough` takes the war in which the mod destroyed the most inside the main place, of all seeds that both folders
of qa/war_runs.py hold on that base of the map, and plays it once more from the same start save with the same package
up to the end of its greatest raid. A mod beside the map writes where every enemy unit is. The buildings that fall must
be those of the first run in the same ticks, else the recording is refused. --release: as in qa/war_comparison.py.

The files go to --output, docs/publication/gallery by default, and docs/publication/draw_figures.py draws them.
"""
import argparse
import json
import math
from pathlib import Path
import shutil
import sys
import tarfile
import tempfile

import compat21_scenarios as scenes
import gallery_ground
import war_figures as figures
import war_runs
from compat20_scenarios import PRODUCT, ROOT, digest, native_server, stage, write_json

GALLERY = ROOT / 'docs/publication/gallery'
WAYS = ROOT / 'qa/ways'
# The picture's scenario and variant.
SCENES = {'round-the-end': ('engine-calls', 'round'), 'scouting-loop': ('scout-loop', 'gap-wave'),
          'scout-way-home': ('scout-loop', 'trail-home')}
BREAKTHROUGH = 'breakthrough'
WAR_WAYS = 'war-map-ways'
# Of the war: ticks before the first loss of the raid and after its last, how far from the middle units are written and
# how far the ground is, in tiles; and the ticks from one place of a unit to the next that the file keeps.
BEFORE, AFTER, NEAR, GROUND, STEP = 1500, 120, 140, 352, 1.5


def record_scene(engine, scratch, package, name):
    """One run of the picture's scenario with its recorder: what the recorder wrote."""
    case, variant = SCENES[name]
    directory = scratch / 'scenes' / name / case
    shutil.copytree(ROOT / 'qa/scenarios' / case, directory)
    with (directory / 'control.lua').open('a', encoding='utf-8') as control:
        control.write('\n' + (WAYS / f'{name}.lua').read_text(encoding='utf-8'))
    row, = (row for row in json.loads((directory / 'run.json').read_bytes()) if row['name'] == variant)
    logs = scratch / 'logs' / name
    try:
        scenes.run_variant(engine, scratch / 'maps', logs, package, directory, row)
    except Exception:
        for log in logs.rglob('test-*.log'):
            print(log.read_text(errors='replace')[-3000:], file=sys.stderr)
        raise
    ways, = logs.rglob('ways.json')
    return dict(scenario=f'{case}/{variant}', **json.loads(ways.read_bytes()))


def steps(path):
    """The places of a way that tell where the unit was at every tick: where it had moved, and where it stood until then."""
    kept = path[:1]
    for before, step in zip(path, path[1:]):
        if math.dist(step[1:], kept[-1][1:]) >= STEP:
            if before is not kept[-1] and math.dist(before[1:], kept[-1][1:]) < STEP / 2:
                kept.append(before)
            kept.append(step)
    return kept if kept[-1] is path[-1] else [*kept, path[-1]]


def tracks(rows, places, first, last):
    """The way of every unit that came into the main place between two ticks: [name, [tick, x, y] of each step], from the
    rows of the recorder. A way begins BEFORE the unit came in and ends where it died, or at the last tick."""
    ways, entered = {}, {}
    main = dict(places=[place for place in places if place['name'] == 'main'])
    for row in rows:
        for number, name, x, y in row['units']:
            ways.setdefault(number, (name, []))[1].append([row['tick'], x, y])
            if first <= row['tick'] <= last and figures.within(main, x - .5, y - .5):
                entered.setdefault(number, row['tick'])
    return [[ways[number][0], steps([step for step in ways[number][1] if tick - BEFORE <= step[0] <= last + AFTER])]
            for number, tick in sorted(entered.items(), key=lambda item: (item[1], item[0]))]


def record_war(archive, engine, scratch, package, trace, run):
    """The war of the trace once more, with its units: the trace with the ground, the ways and the raid's ticks."""
    raid = max(figures.raids(trace['losses_inside']), key=len)
    first, last = raid[0][0], raid[-1][0]
    series = war_runs.ENGINES[archive].rpartition('.')[0]
    save = war_runs.start_save(engine, scratch / 'start', series, run['ticks'], trace['seed'], base=trace['base'])
    if war_runs.world_digest(save) != run['start_world_sha256']:
        raise ValueError('The start save is not the one of the war: the scene or the engine has changed since')
    if digest(package) != run['mod_sha256']:
        raise ValueError('The package is not the one that played the war')
    command, mods, world, server = stage(engine, scratch / 'war')
    war_runs.install(mods, series, run['ticks'], 1000, package, run['settings'], run['engine'], base=trace['base'])
    ways = mods / f'{WAR_WAYS}_1.0.0'
    ways.mkdir()
    write_json(ways / 'info.json', dict(name=WAR_WAYS, version='1.0.0', title='War map with ways', author='QA',
        factorio_version=series, dependencies=['base', war_runs.MOD]))
    (ways / 'config.lua').write_text(f"return {{base='{trace['base']}',ground={GROUND},near={NEAR},"
                                     f"from={max(0, first - 2 * BEFORE)},to={last + AFTER}}}\n")
    shutil.copyfile(WAYS / f'{BREAKTHROUGH}.lua', ways / 'control.lua')
    listing = json.loads((mods / 'mod-list.json').read_bytes())
    listing['mods'].append(dict(name=WAR_WAYS, enabled=True))
    write_json(mods / 'mod-list.json', listing)
    start = world / 'saves/start.zip'
    shutil.copyfile(save, start)
    native_server(command, start, server, scratch / 'war.log', 'WAYS-RECORDED', seconds=3600)
    told = json.loads((world / 'script-output/ways.json').read_bytes())
    end = told['ways'][-1]['tick']
    if told['losses'] != [row[:4] for row in run['run']['losses'] if row[0] <= end]:
        raise ValueError('The war did not go as it went before: other buildings fell, or in other ticks')
    export = json.loads((world / 'script-output/base.json').read_bytes())
    return dict(trace, raid=[first, last], ground=gallery_ground.ground(dict(export, places=run['run']['places'])),
                units=tracks(told['ways'], run['run']['places'], first, last))


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('names', nargs='+', choices=[*SCENES, BREAKTHROUGH], metavar='NAME', help=f"Of these: {', '.join([*SCENES, BREAKTHROUGH])}")
    parser.add_argument('--engine', type=Path, required=True, help="Official Linux headless archive of qa/engines.py's Factorio 2.1")
    parser.add_argument('--package', type=Path, required=True, help='Built game ZIP for Factorio 2.1')
    parser.add_argument('--base', metavar='FOLDER', help='The wars of the base game, for the breakthrough')
    parser.add_argument('--alone', metavar='FOLDER', help='The wars of the mod, for the breakthrough')
    parser.add_argument('--release', metavar='FOLDER', help='Some of these wars, played by the package that goes out')
    parser.add_argument('--map', default=war_runs.CLASSIC, choices=gallery_ground.BASES, help='The base of the map that the breakthrough is on')
    parser.add_argument('--output', type=Path, default=GALLERY)
    args = parser.parse_args()
    if not sys.platform.startswith('linux'):
        parser.error('The Linux headless engine requires Linux or WSL.')
    if BREAKTHROUGH in args.names and not (args.base and args.alone):
        parser.error('The breakthrough needs --base and --alone')
    archive = digest(args.engine)
    if archive != scenes.ENGINE.sha256:
        parser.error(f'The archive is not the headless engine {scenes.ENGINE.version}.')
    with tempfile.TemporaryDirectory(prefix='fed-ways-') as temp:
        scratch = Path(temp)
        package = scratch / args.package.name
        shutil.copyfile(args.package, package)
        with tarfile.open(args.engine) as files:
            files.extractall(scratch, filter='data')
        told = dict(game=scenes.ENGINE.version, mod=war_runs.edition(package), mod_sha256=digest(package))
        for name in args.names:
            if name == BREAKTHROUGH:
                trace, run = figures.strongest(args.base, args.alone, args.map, args.release)
                data = record_war(archive, scratch / 'factorio', scratch, package, trace, run)
            else:
                data = told | record_scene(scratch / 'factorio', scratch, package, name)
            target = args.output / f'{name}.json'
            target.write_text(gallery_ground.text(data, 1) + '\n', encoding='utf-8', newline='\n')
            print(target, flush=True)


if __name__ == '__main__':
    main()
