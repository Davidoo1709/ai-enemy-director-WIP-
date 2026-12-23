"""Play the war map (qa/scenarios/war-map) in several arms and write one JSON for each run.

Run under Linux or WSL with Python 3.12+, one call for each engine:
python3 qa/war_runs.py --engine HEADLESS.tar.xz --package GAME_ZIP --output RESULTS --arm base --arm alone --seeds 1-12

For each seed the base game alone makes the map and saves it. Every arm starts from this one save,
so no arm can have other nests, defences or terrain. A run that is already in the output folder is
not played again, so a stopped call can be started once more. A run of other inputs stops the call.

The published figures are of the default difficulty (medium). --difficulty plays the arms with the mod on another
one, and --quiet plays the war of a clean factory: a thin haze at the nests, no attack group of the engine, and a
bank of 180 credits at the start. --nests N leaves N of the 24 nests of the base `classic`, for a small colony. Runs
of another difficulty or of the quiet war need an output folder of their own.

--base NAME plays another base of qa/scenarios/war-map/bases, and may be given several times: `all` is every one but
`large`, which is there for the time the mod costs. The published figures are of `classic`, the default. The results
of a base carry its name, so one folder may hold all; qa/compare_arms.py reports each base by itself. What each base
is there for stands at the head of its file, and qa/war_bases.py checks that it works.

The arm `model` is the mod with its real host and model on Windows, one host for each game as a player has it. It
runs only in WSL and needs --host, --runtime, --weights and --dotnet. Its JSON also tells what the model was asked
and how long it took, and the log of its host lies beside it.
"""
import argparse
from collections import namedtuple
from concurrent.futures import ThreadPoolExecutor, as_completed
from contextlib import nullcontext
import hashlib
import json
from pathlib import Path
import shutil
import sys
import tarfile
import tempfile
from threading import Condition
import time
from zipfile import ZipFile

import compat20_scenarios as engine20
import compat21_scenarios as engine21
from compat20_scenarios import PRODUCT, ROOT, digest, logged, native_server, stage, write_json
from engine_model_run import runtime_settings
from model_link import ModelLink, windows_path

SCENE = ROOT / 'qa/scenarios/war-map'
MOD = 'war-map'
CLASSIC, LARGE = 'classic', 'large'
BASES = sorted(path.stem for path in (SCENE / 'bases').glob('*.lua'))
# The mod that leaves only some nests of the map (--nests), and how many the map has.
FEW_NESTS, FEW_NESTS_SCRIPT = 'war-map-nests', ROOT / 'qa/war-map-nests.lua'
ALL_NESTS = 24
ENGINES = {engine.sha256: engine.version for engine in (engine20.ENGINE, engine21.ENGINE)}
TICKS = 60000
DIFFICULTIES = ('easy', 'medium', 'hard', 'nightmare')
# The quiet war starts with the bank of the default economy full.
FULL_BANK = {'fed-wave-start': 180}

# director: the mod is installed. settings: what differs from its defaults.
# speed: the game speed, with 1000 as fast as the machine can.
# model: the real host answers the mod. At speed 3 an answer takes some ticks longer than
# at speed 1, and a waiting wave looks for it only every 60: games at 1, 2 and 3 went alike.
Arm = namedtuple('Arm', 'director settings speed model', defaults=({}, 1000, False))
ARMS = dict(
    base=Arm(director=False),
    alone=Arm(director=True),
    model=Arm(director=True, speed=3, model=True),
)
# The command that starts the host on Windows, and the digests of what it runs.
Host = namedtuple('Host', 'command digests')


def numbers(text):
    first, _, last = text.partition('-')
    return list(range(int(first), int(last or first) + 1))


def folder_digest(folder, pattern):
    total = hashlib.sha256()
    for path in sorted(folder.glob(pattern)):
        total.update(path.name.encode() + b'\0' + path.read_bytes())
    return total.hexdigest()


def scene_digest(base):
    """The scene with this base alone, so that work at another base leaves its runs valid."""
    total = hashlib.sha256()
    for path in sorted(SCENE.rglob('*.lua')):
        if path.parent.name != 'bases' or path.stem == base:
            total.update(path.relative_to(SCENE).as_posix().encode() + b'\0' + path.read_bytes())
    return total.hexdigest()


def edition(package):
    """The version of a game ZIP without its last number, which only tells the edition for 2.0 from the one for 2.1."""
    return '.'.join(package.stem.rpartition('_')[2].split('.')[:2])


def windows_host(dotnet, host, runtime, weights, device):
    command = [windows_path(dotnet), windows_path(host), '--accept-project-notice', '--device', device,
               '--server', windows_path(runtime/'llama-server.exe'), '--weights', windows_path(weights)]
    model, = weights.glob('*.gguf')
    return Host(command, dict(device=device, host_sha256=digest(host), runtime_sha256=folder_digest(runtime, '*'),
                              weights=model.name, weights_sha256=digest(model)))


class Places:
    """At most `jobs` games at once, and one while the file `quiet` exists."""
    def __init__(self, jobs, quiet=None):
        self.jobs, self.quiet, self.taken, self.change = jobs, quiet, 0, Condition()

    def limit(self):
        return 1 if self.quiet and self.quiet.exists() else self.jobs

    def __enter__(self):
        with self.change:
            while self.taken >= self.limit():
                self.change.wait(5)
            self.taken += 1

    def __exit__(self, *_):
        with self.change:
            self.taken -= 1
            self.change.notify_all()


def play_settings(arm, difficulty, quiet):
    """What an arm's settings differ in from the mod's defaults. The base game alone has none."""
    if not arm.director:
        return arm.settings
    return arm.settings | ({} if difficulty == 'medium' else {'fed-difficulty': difficulty}) | (FULL_BANK if quiet else {})


def install(mods, series, ticks, speed, package=None, settings=None, version=None, nests=None, base=CLASSIC, options=()):
    """The scene as a mod, and the Director only where a package is given. Nothing else but the base game loads.
    options: what is on in the scene's config.lua, `quiet` or `peace`."""
    scene = mods / f'{MOD}_1.0.0'
    shutil.copytree(SCENE, scene, ignore=shutil.ignore_patterns('run.json'))
    write_json(scene / 'info.json', dict(name=MOD, version='1.0.0', title='War map', author='QA',
        factorio_version=series, dependencies=['base', '? ' + PRODUCT]))
    on = ''.join(f',{option}=true' for option in options)
    (scene / 'config.lua').write_text(f"return {{base='{base}',ticks={ticks},speed={speed}{on}}}\n")
    names = {'base': True, MOD: True, 'space-age': False, 'quality': False, 'elevated-rails': False, 'recycler': False}
    if nests:
        few = mods / f'{FEW_NESTS}_1.0.0'
        few.mkdir()
        # It runs after the map, which builds all nests.
        write_json(few / 'info.json', dict(name=FEW_NESTS, version='1.0.0', title='War map with fewer nests', author='QA',
            factorio_version=series, dependencies=['base', MOD]))
        (few / 'config.lua').write_text(f'return {{nests={nests}}}\n')
        shutil.copyfile(FEW_NESTS_SCRIPT, few / 'control.lua')
        names[FEW_NESTS] = True
    if package:
        shutil.copyfile(package, mods / package.name)
        names[PRODUCT] = True
    if settings:
        (mods / 'mod-settings.dat').write_bytes(runtime_settings(version, settings))
    write_json(mods / 'mod-list.json', dict(mods=[dict(name=n, enabled=on) for n, on in names.items()]))


def start_save(engine, work, series, ticks, seed, nests=None, base=CLASSIC):
    command, mods, world, _ = stage(engine, work)
    install(mods, series, ticks, 1, nests=nests, base=base)
    save = world / 'saves/start.zip'
    logged([*command, '--create', save, '--map-gen-seed', str(seed)], work / 'create.log')
    return save


def world_digest(save):
    """The saved world without the dates of the archive."""
    total = hashlib.sha256()
    with ZipFile(save) as archive:
        for name in sorted(archive.namelist()):
            if Path(name).name.startswith('level.dat'):
                total.update(Path(name).name.encode() + archive.read(name))
    return total.hexdigest()


def play(engine, work, save, arm, inputs, package, timeout, host=None):
    command, mods, world, server = stage(engine, work)
    series = inputs['engine'].rpartition('.')[0]
    start = world / 'saves/start.zip'
    shutil.copyfile(save, start)
    # On 2.0 a server takes the answers through its console.
    link = ModelLink(host.command, series == '2.0', work / 'host.log') if arm.model else None
    with link or nullcontext():
        settings, arguments = (inputs['settings'] | link.settings, link.arguments) if link else (inputs['settings'], [])
        install(mods, series, inputs['ticks'], arm.speed, package if arm.director else None, settings, inputs['engine'],
                inputs.get('nests'), inputs.get('base', CLASSIC), ['quiet'] if inputs.get('quiet') else [])
        began = time.monotonic()
        native_server([*command, *arguments], start, server, work / 'run.log', 'WAR-RUN-FINISHED ', seconds=timeout)
        seconds = round(time.monotonic() - began, 1)
    record = json.loads((world / 'script-output/war.json').read_bytes())
    loaded = {name for name in record['mods'] if name != 'base'}
    if loaded != {MOD} | ({PRODUCT} if arm.director else set()) | ({FEW_NESTS} if 'nests' in inputs else set()):
        raise RuntimeError(f'Unexpected mods in the run: {sorted(loaded)}')
    asked = dict(decisions=link.record(record['director'])) if link else {}
    return dict(**inputs, wall_seconds=seconds, start_world_sha256=world_digest(save), **asked, run=record)


def run_name(inputs, arm, seed):
    """The name of a run's result, which tells another base than the classic one and the nests of a smaller colony."""
    base = f"-{inputs['base']}" if 'base' in inputs else ''
    few = f"-{inputs['nests']}-nests" if 'nests' in inputs else ''
    return f"{inputs['engine']}{base}-{arm}{few}-{seed:04d}"


def play_seed(engine, scratch, output, seed, names, places, inputs, package, timeout, host=None, difficulty='medium'):
    """Every arm of one seed that the output folder does not hold yet."""
    played, save = [], None
    ground = f"{inputs.get('base', CLASSIC)}-{seed}"
    for name in names:
        arm = ARMS[name]
        wanted = dict(**inputs, arm=name, seed=seed, mod_sha256=digest(package) if arm.director else None,
                      settings=play_settings(arm, difficulty, inputs.get('quiet', False)))
        if arm.model:
            wanted['model'] = dict(host.digests, speed=arm.speed)
        target = output / f'{run_name(inputs, name, seed)}.json'
        if target.exists():
            done = json.loads(target.read_bytes())
            if any(done.get(key) != value for key, value in wanted.items()):
                raise ValueError(f'{target.name} is a run of other inputs, choose a new output folder')
            continue
        work = scratch / f'{ground}-{name}'
        try:
            with places:
                save = save or start_save(engine, scratch / f'{ground}-start', inputs['engine'].rpartition('.')[0],
                                          inputs['ticks'], seed, inputs.get('nests'), inputs.get('base', CLASSIC))
                result = play(engine, work, save, arm, wanted, package, timeout, host)
        except Exception:
            for log in (scratch / f'{ground}-start/create.log', work / 'run.log', work / 'host.log'):
                if log.exists():
                    (output / 'failed').mkdir(exist_ok=True)
                    shutil.copyfile(log, output / 'failed' / f'{run_name(inputs, name, seed)}-{log.name}')
            raise
        else:
            if arm.model:
                shutil.copyfile(work / 'host.log', target.with_suffix('.host.log'))
        finally:
            shutil.rmtree(work, ignore_errors=True)
        partial = target.with_suffix('.part')
        partial.write_text(json.dumps(result, separators=(',', ':')), encoding='utf-8')
        partial.replace(target)
        run = result['run']
        print(f"{target.stem}: {run['destroyed']['total']} buildings, value {run['value']['total']:.0f}, "
              f"{run['inside']['main']['value']:.0f} of it inside the main place, {run['inside']['outposts']['value']:.0f} inside outposts, "
              f"{run['aliens']['lost']} units lost, {result['wall_seconds']:.0f} s", flush=True)
        if arm.model:
            asked = result['decisions']
            print(f"{target.stem}: {asked['asked']} questions, {asked['answered']} answered, {asked['late']} late, "
                  f"{asked['invalid']} invalid, answer in {asked['answer_ticks']['median']} ticks "
                  f"(p95 {asked['answer_ticks']['p95']}), {len(asked['faults'])} faults in the host's log", flush=True)
        played.append(target)
    shutil.rmtree(scratch / f'{ground}-start', ignore_errors=True)
    return played


def chosen(names):
    """The bases that --base names, each once."""
    return list(dict.fromkeys(base for name in names or [CLASSIC]
                              for base in ([one for one in BASES if one != LARGE] if name == 'all' else [name])))


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('--engine', type=Path, required=True, help='Official Linux headless archive')
    parser.add_argument('--package', type=Path, help='Built game ZIP of the same series, for arms with the mod')
    parser.add_argument('--host', type=Path, help='EnemyDirector.Host.dll, for an arm with the model')
    parser.add_argument('--runtime', type=Path, help='Folder of the Windows llama-server.exe and its libraries')
    parser.add_argument('--weights', type=Path, help='Folder of the model file')
    parser.add_argument('--dotnet', type=Path, help='Windows dotnet.exe that runs the host')
    parser.add_argument('--device', default='CUDA0', help='Device of the model, as llama-server names it')
    parser.add_argument('--output', type=Path, required=True)
    parser.add_argument('--arm', action='append', choices=ARMS, required=True)
    parser.add_argument('--seeds', type=numbers, required=True, help='One number or a range such as 1-12')
    parser.add_argument('--base', action='append', choices=[*BASES, 'all'], help='Repeat to select bases; classic without it')
    parser.add_argument('--ticks', type=int, default=TICKS)
    parser.add_argument('--difficulty', choices=DIFFICULTIES, default='medium', help='Of the arms with the mod')
    parser.add_argument('--quiet', action='store_true', help='The war of a clean factory, with a full bank')
    parser.add_argument('--nests', type=int, help=f'How many of the {ALL_NESTS} nests stay, instead of all')
    parser.add_argument('--jobs', type=int, default=3, help='Games side by side')
    parser.add_argument('--quiet-file', type=Path, help='While this path exists, only one game runs')
    parser.add_argument('--timeout', type=int, default=3600, help='Seconds for one run')
    args = parser.parse_args()
    if not sys.platform.startswith('linux'):
        parser.error('The Linux headless engine requires Linux or WSL.')
    if args.ticks < 600 or args.ticks % 600:
        parser.error('--ticks must be a multiple of 600, the interval of the samples')
    if args.nests is not None and not 0 < args.nests < ALL_NESTS:
        parser.error(f'--nests must be between 1 and {ALL_NESTS - 1}; without it the map has all {ALL_NESTS}')
    bases = chosen(args.base)
    if args.nests and bases != [CLASSIC]:
        parser.error(f'--nests is only for the base {CLASSIC}')
    archive = digest(args.engine)
    if archive not in ENGINES:
        parser.error('The archive is none of the supported official engines.')
    if any(ARMS[name].director for name in args.arm) and not args.package:
        parser.error('An arm with the mod needs --package')
    modelled = any(ARMS[name].model for name in args.arm)
    if modelled and not all((args.host, args.runtime, args.weights, args.dotnet)):
        parser.error('An arm with the model needs --host, --runtime, --weights and --dotnet')
    output = args.output.resolve()
    output.mkdir(parents=True, exist_ok=True)
    inputs = {}
    for base in bases:
        inputs[base] = dict(engine=ENGINES[archive], engine_sha256=archive, scene_sha256=scene_digest(base), ticks=args.ticks)
        if base != CLASSIC:
            inputs[base]['base'] = base
        if args.quiet:
            inputs[base]['quiet'] = True
        if args.nests:
            inputs[base] |= dict(nests=args.nests, nests_sha256=digest(FEW_NESTS_SCRIPT))
    host = windows_host(args.dotnet, args.host, args.runtime, args.weights, args.device) if modelled else None
    failures = 0
    with tempfile.TemporaryDirectory(prefix='fed-war-') as temp:
        scratch = Path(temp)
        package = scratch / args.package.name if args.package else None
        if package:
            # A rebuild must not change the package between two runs.
            shutil.copyfile(args.package, package)
        with tarfile.open(args.engine) as files:
            files.extractall(scratch, filter='data')
        places = Places(args.jobs, args.quiet_file)
        with ThreadPoolExecutor(args.jobs) as pool:
            jobs = {pool.submit(play_seed, scratch / 'factorio', scratch, output, seed, args.arm, places, inputs[base], package,
                                args.timeout, host, args.difficulty): f'{base} {seed}' for seed in args.seeds for base in bases}
            for job in as_completed(jobs):
                try:
                    job.result()
                except Exception as error:
                    failures += 1
                    print(f'FAILED seed {jobs[job]}: {error}', flush=True)
    return int(bool(failures))


if __name__ == '__main__':
    raise SystemExit(main())
