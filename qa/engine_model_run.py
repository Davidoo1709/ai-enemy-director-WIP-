"""Exercise the production ZIP, the Windows host and its model in a private headless save.

The model decides two things, and each has its scene (qa/engine-model): `wave` asks it where a wave strikes, `defense`
what a group that defends a nest does. A scene passes once the answer is applied: the wave hits a building, or
the group is under the order that was chosen.

On Windows with an installed model cache:
python qa/engine_model_run.py --factorio FACTORIO_EXE --zip GAME_ZIP --host-exe HOST_DLL
    --installed-host MODEL_INSTALL --output PRIVATE_QA_DIRECTORY --scene wave
Run the command on one line. Set DIRECTOR_TEST_DOTNET if the host needs a private .NET runtime.
"""
import argparse
from collections import namedtuple
from contextlib import ExitStack
import hashlib
import json
from pathlib import Path
import re
import secrets
import shutil
import socket
import struct
import subprocess
import time
from uuid import uuid4
import zipfile

from live_model_game import ROOT, LOOPBACK, game, write_json


def prop_string(text):
    raw = text.encode('utf-8')
    return b'\0' + bytes([len(raw)]) + raw if raw else b'\1'


def prop_dict(fields):
    return b'\5\0' + struct.pack('<I', len(fields)) + b''.join(prop_string(k) + v for k, v in fields.items())


def runtime_settings(version, overrides, startup=None):
    def encode(value):
        if isinstance(value, bool):
            return b'\1\0' + bytes([value])
        if isinstance(value, int):
            return b'\2\0' + struct.pack('<d', value)
        return b'\3\0' + prop_string(value)
    def group(values):
        return prop_dict({k: prop_dict({'value': encode(v)}) for k, v in values.items()})
    major, minor, patch = map(int, version.split('.'))
    return struct.pack('<4H?', major, minor, patch, 0, False) + prop_dict(
        {'startup': group(startup or {}), 'runtime-global': group(overrides), 'runtime-per-user': prop_dict({})})


def stage(folder, archive, exe, ports=None, scene_name='wave', extra=None):
    data = exe.parents[2] / 'data'
    world = folder / 'world'
    mods = world / 'mods'
    scene = mods / 'engine-model-scene_1.0.0'
    scene.mkdir(parents=True)
    (world/'saves').mkdir()
    if ports is None:
        with ExitStack() as reservations:
            ports = []
            for _ in range(2):
                s = reservations.enter_context(socket.socket(socket.AF_INET, socket.SOCK_DGRAM))
                s.bind((LOOPBACK, 0))
                ports.append(s.getsockname()[1])
    host_port, game_port = ports
    shutil.copy2(archive, mods / archive.name)
    shutil.copy2(ROOT / f'qa/engine-model/{scene_name}.lua', scene / 'control.lua')
    shutil.copy2(ROOT / 'qa/engine-model/active-mods.lua', scene / 'active-mods.lua')
    version = json.loads((data / 'base/info.json').read_bytes())['version']
    console_reply = tuple(map(int,version.split('.'))) < (2,1,25)
    write_json(scene / 'info.json', dict(name='engine-model-scene', version='1.0.0',
        title='Private model measurement', author='QA', factorio_version=version.rsplit('.',1)[0],
        dependencies=['base = '+version, 'factorio-enemy-director >= 0.4.0']))
    disabled = [name for name in ('space-age','quality','elevated-rails','recycler') if (data/name).is_dir()]
    write_json(mods / 'mod-list.json', {'mods': [dict(name=n, enabled=n not in disabled)
        for n in ('base', 'factorio-enemy-director', 'engine-model-scene', *disabled)]})
    settings = {'fed-host-port': host_port, 'fed-game-port': game_port, 'fed-reference-mode': False,
        'fed-difficulty': 'nightmare', 'fed-dynamic-pauses': False, 'fed-wave-income': 20} | (extra or {})
    (mods/'mod-settings.dat').write_bytes(runtime_settings(version, settings))
    ini = folder/'config.ini'
    ini.write_text(f'[path]\nread-data={data.as_posix()}\nwrite-data={world.as_posix()}\n'
                   '[other]\nenable-crash-log-uploading=false\n', encoding='utf-8')
    configuration = json.loads((data / 'server-settings.example.json').read_bytes())
    configuration.update(name='Private model measurement', visibility={'public': False, 'lan': False},
        require_user_verification=False, auto_pause=False, autosave_interval=0, non_blocking_saving=False)
    write_json(folder/'server.json', configuration)
    config = dict(command=[str(exe), '--config', str(ini), '--mod-directory', str(mods)],
        host_port=host_port, game_port=game_port, game_version=version, map_seed=104729,
        archive=archive.name, archive_sha256=hashlib.sha256(archive.read_bytes()).hexdigest(), settings=settings,
        scene=scene_name, console_reply=console_reply)
    write_json(folder/'run.json', config)
    return config


# The role that answers in each scene, and the settings of the scene. A full bank sends a wave of its own at once.
Scene = namedtuple('Scene', 'role settings')
SCENES = dict(wave=Scene('operation', {'fed-wave-start': 180}), defense=Scene('tactic', {}))


def summarize(folder, raw):
    host_log = (folder/'host-data/host.log').read_text(encoding='utf-8')
    gpu = [line for line in host_log.splitlines() if 'gpu_offload_verified=True' in line]
    host_ms = [(role, int(ms)) for role, ms in re.findall(r'choice role=(\w+) latency_ms=(\d+)', host_log)]
    return dict(scene=raw, gpu=gpu, host_ms=host_ms)


def verify(scene, result):
    """The model answered a real choice of the scene, and the answer was applied."""
    choice, applied = result['scene']['choice'], result['scene']['applied']
    if len(choice['options']) < 2 or choice['chosen'] not in choice['options'] or applied['tick'] < choice['taken']:
        raise AssertionError('No answer to a real choice was applied')
    if not any(role == SCENES[scene].role for role, _ in result['host_ms']):
        raise AssertionError(f'The host logged no answer of the {SCENES[scene].role} role')


def run(folder, cfg, bundle, device, host_exe=None):
    from HostChecks.runtime_fixture import app_command, installed_host, seed_runtime_fixture
    host_exe = (host_exe or installed_host(bundle)).resolve()
    seed_runtime_fixture(host_exe, folder/'host-data')
    with host_exe.open('rb') as binary:
        host_digest = hashlib.file_digest(binary, 'sha256').hexdigest()
    info = {'map_seed': cfg['map_seed'], 'archive_sha256':cfg['archive_sha256'], 'device':device,
            'host_sha256':host_digest}
    report_path = folder/'world/script-output/engine-model.json'
    secret_file = folder/'rcon-session.key'
    rcon_port = password = None
    result = {}
    try:
        host_cmd = [*app_command(host_exe), '--assets', str(bundle), '--device', device,
                    '--port', str(cfg['host_port']), '--data', str(folder/'host-data'), '--lease-seconds', '8']
        # The private console carries the 2.0 host's replies.
        if cfg['console_reply']:
            with socket.socket() as port:
                port.bind((LOOPBACK, 0))
                rcon_port = port.getsockname()[1]
            password = secrets.token_hex(24)
            secret_file.write_text(password, encoding='ascii')
            host_cmd.extend(['--legacy-rcon-port', str(rcon_port), '--legacy-rcon-password-file', str(secret_file)])
            info['reply_transport'] = 'authenticated loopback RCON'
        with (folder/'host-console.log').open('wb') as stream:
            host = subprocess.Popen(host_cmd, cwd=folder, stdin=subprocess.DEVNULL, stdout=stream,
                stderr=subprocess.STDOUT, creationflags=subprocess.CREATE_NO_WINDOW)
            try:
                with game(folder,cfg['command'],cfg['map_seed'],cfg['game_port'],info,
                          rcon_port=rcon_port,password=password) as engine:
                    timeout = time.monotonic()+600
                    while time.monotonic() < timeout:
                        if engine.poll() is not None or host.poll() is not None:
                            raise RuntimeError(f'Process exited early: engine {engine.poll()}, host {host.poll()}')
                        if report_path.exists():
                            try:
                                raw=json.loads(report_path.read_bytes())
                            except (UnicodeDecodeError, json.JSONDecodeError, PermissionError):
                                time.sleep(.05)
                                continue
                            if raw.get('phase')=='failed':
                                result['scene']=raw
                                raise AssertionError(raw['error'])
                            save=folder/'world/saves/engine-model-proof.zip'
                            if raw.get('phase')=='complete' and save.exists() and zipfile.is_zipfile(save):
                                break
                        time.sleep(.20)
                    else:
                        raise TimeoutError('Private engine measurement reached its wall-clock deadline')
            finally:
                host.terminate()
                host.wait(timeout=10)
        result=summarize(folder, raw)
        with zipfile.ZipFile(save) as checkpoint:
            if checkpoint.testzip():
                raise AssertionError('Final private proof save has a corrupt entry')
        info['save_sha256']=hashlib.sha256(save.read_bytes()).hexdigest()
        if info.get('game_exit') != 0 or not result['gpu']:
            raise AssertionError('Clean engine exit or GPU confirmation of the model missing')
        verify(cfg['scene'], result)
        result['result']='passed'
    except Exception as exc:
        result.update(result='failed', error=str(exc))
        raise
    finally:
        secret_file.unlink(missing_ok=True)
        write_json(folder/'result.json',dict(info, **result))


if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--zip', type=Path, required=True)
    parser.add_argument('--stage-only', action='store_true')
    parser.add_argument('--scene', choices=SCENES, default='wave', help='What the model is asked')
    parser.add_argument('--output', type=Path, default=ROOT/'out/engine-model', help='Parent directory for private QA runs')
    parser.add_argument('--factorio', type=Path)
    parser.add_argument('--host-exe', type=Path, help='Test the executable being shipped with an installed model cache')
    parser.add_argument('--installed-host', type=Path, default=ROOT/'out/Spieltest/Host',
                        help='Host installation containing active.json and the downloaded model bundle')
    args=parser.parse_args()
    folder=args.output.resolve()/uuid4().hex[:12]
    folder.mkdir(parents=True)
    print(folder,flush=True)
    exe=args.factorio or Path((ROOT/'out/Spieltest/game-path.txt').read_text().strip())
    cfg=stage(folder,args.zip.resolve(),exe.resolve(),scene_name=args.scene,extra=SCENES[args.scene].settings)
    if not args.stage_only:
        host_root=args.installed_host
        active=json.loads((host_root/'active.json').read_bytes())['Current']
        run(folder,cfg,(host_root/active['Directory']).resolve(),active['Device'],args.host_exe)
