"""Create disposable API 35 AVDs. Only the newly booted emulator receives ADB commands."""

import argparse
import json
import os
import socket
import subprocess
import tempfile
import time
from contextlib import contextmanager
from pathlib import Path

from build_capture import APK, ASSETS, WORK
from PIL import Image

SDK = Path(os.environ.get('ANDROID_HOME', str(Path.home() / 'Library/Android/sdk')))
ADB = SDK / 'platform-tools/adb'
EMU = SDK / 'emulator/emulator'
MANAGER = SDK / 'cmdline-tools/latest/bin/avdmanager'
IMAGE = 'system-images;android-35;google_apis_playstore;arm64-v8a'
APP = 'com.smartfamily.grocerylist.playcapture'
PROFILES = {
    'phone': ('Nexus 5X', 1080, 1920, 360),
    '7_inch': ('Nexus 7 2013', 1224, 2176, 320),
    '10_inch': ('Nexus 10', 1440, 2560, 300),
}
NAMES = ['dashboard', 'lists', 'shopping', 'favorites', 'family', 'budget', 'reports', 'reminders']
PORT = 'tcp:40962'


def capture_density(kind, name):
    # Two native Android display settings keep the last grocery row and
    # the dashboard chips readable. No resizing of the captured viewport.
    if kind == 'phone' and name in ('lists', 'shopping', 'budget', 'reports', 'reminders'):
        return 376
    return PROFILES[kind][3]


def check(ok, msg):
    if not ok:
        raise RuntimeError(msg)


def free_port():
    existing = subprocess.check_output([ADB, 'devices'], text=True)
    for port in range(5580, 5650, 2):
        if f'emulator-{port}' in existing:
            continue
        try:
            with socket.socket() as a, socket.socket() as b:
                a.bind(('127.0.0.1', port))
                b.bind(('127.0.0.1', port + 1))
                return port
        except OSError:
            continue
    raise RuntimeError('No free emulator port')


@contextmanager
def device(kind):
    model, width, height, dpi = PROFILES[kind]
    port = free_port()
    serial = f'emulator-{port}'
    name = 'SFGL_' + kind + '_' + str(os.getpid())
    with tempfile.TemporaryDirectory(dir=WORK, prefix='avd-') as avds:
        env = dict(os.environ, ANDROID_AVD_HOME=avds, ANDROID_HOME=str(SDK))
        log = WORK / (kind + '.log')
        with log.open('w') as out:
            subprocess.run(
                [MANAGER, 'create', 'avd', '-n', name, '-k', IMAGE, '-d', model],
                env=env,
                input='no\n',
                text=True,
                stdout=out,
                stderr=subprocess.STDOUT,
                check=True,
            )
            ini = Path(avds) / (name + '.avd/config.ini')
            cfg = {
                k.strip(): v.strip()
                for k, v in (l.split('=', 1) for l in ini.read_text().splitlines() if '=' in l)
            }
            cfg.update(
                {
                    'hw.lcd.width': width,
                    'hw.lcd.height': height,
                    'hw.lcd.density': dpi,
                    'hw.initialOrientation': 'portrait',
                    'skin.name': f'{width}x{height}',
                    'skin.path': f'{width}x{height}',
                    'skin.dynamic': 'yes',
                    'showDeviceFrame': 'no',
                    'hw.keyboard': 'yes',
                    'hw.gpu.enabled': 'yes',
                    'hw.ramSize': 3072,
                    'hw.camera.front': 'none',
                    'hw.camera.back': 'none',
                    'disk.dataPartition.size': '4G',
                }
            )
            ini.write_text(''.join(f'{k}={v}\n' for k, v in cfg.items()))
            proc = subprocess.Popen(
                [
                    EMU,
                    '-avd',
                    name,
                    '-port',
                    str(port),
                    '-no-snapshot',
                    '-no-window',
                    '-no-audio',
                    '-no-boot-anim',
                    '-gpu',
                    'swiftshader_indirect',
                    '-cores',
                    '2',
                ],
                env=env,
                stdout=out,
                stderr=subprocess.STDOUT,
            )

            def adb(*args, timeout=60):
                return subprocess.check_output(
                    [ADB, '-s', serial, *args], timeout=timeout, text=True, stderr=subprocess.STDOUT
                ).strip()

            mine = False
            try:
                start = time.monotonic()
                while True:
                    check(
                        proc.poll() is None and time.monotonic() - start < 160,
                        f'Boot failed. See {log}',
                    )
                    try:
                        if adb('shell', 'getprop', 'sys.boot_completed', timeout=4) == '1':
                            break
                    except subprocess.SubprocessError:
                        pass
                    time.sleep(1)
                check(
                    name in adb('emu', 'avd', 'name').splitlines(), 'Unexpected emulator identity'
                )
                mine = True
                for key in [
                    'window_animation_scale',
                    'transition_animation_scale',
                    'animator_duration_scale',
                ]:
                    adb('shell', 'settings', 'put', 'global', key, '0')
                adb('shell', 'settings', 'put', 'system', 'accelerometer_rotation', '0')
                adb('shell', 'settings', 'put', 'system', 'user_rotation', '0')
                adb(
                    'shell',
                    'settings',
                    'put',
                    'secure',
                    'immersive_mode_confirmations',
                    'confirmed',
                )
                adb(
                    'shell',
                    'settings',
                    'put',
                    'global',
                    'policy_control',
                    'immersive.preconfirms=*',
                )
                adb('shell', 'cmd', 'uimode', 'night', 'no')
                adb('shell', 'wm', 'dismiss-keyguard')
                adb('shell', 'input', 'keyevent', '82')
                check(f'{width}x{height}' in adb('shell', 'wm', 'size'), 'Invalid physical size')
                check(str(dpi) in adb('shell', 'wm', 'density'), 'Invalid AVD density')
                print('Booted', model, serial, width, height, dpi, flush=True)
                yield adb, serial
            finally:
                if mine and proc.poll() is None:
                    try:
                        adb('emu', 'kill', timeout=8)
                    except subprocess.SubprocessError:
                        pass
                if proc.poll() is None and not mine:
                    proc.terminate()
                try:
                    proc.wait(timeout=22)
                except subprocess.TimeoutExpired:
                    proc.kill()
                    proc.wait()


def capture(kind):
    model, w, h, dpi = PROFILES[kind]
    dest = ASSETS / ('screenshots/raw' if kind == 'phone' else f'tablet/{kind}')
    dest.mkdir(parents=True, exist_ok=True)
    info = {'profile': model, 'sdk': 35, 'size': [w, h], 'density': dpi, 'frames': {}}
    with device(kind) as (adb, serial), socket.socket() as server:
        server.bind(('127.0.0.1', 0))
        server.listen(1)
        server.settimeout(55)
        check('Success' in adb('install', str(APK), timeout=140), 'APK install failed')
        adb('reverse', PORT, 'tcp:' + str(server.getsockname()[1]))
        adb('shell', 'am', 'start', '-W', '-n', APP + '/com.smartfamily.grocerylist.MainActivity')
        try:
            with server.accept()[0] as sock, sock.makefile('rwb') as stream:
                sock.settimeout(50)
                reply = stream.readline().decode().strip()
                check(reply == 'ready', 'Seed failed ' + reply)
                time.sleep(1)
                focus = adb('shell', 'dumpsys', 'window', 'windows')
                if 'ImmersiveModeConfirmation' in focus:
                    import re

                    tree = adb('exec-out', 'uiautomator', 'dump', '/dev/tty')
                    target = re.search(
                        r'text="Got it"[^>]+bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',
                        tree,
                        re.IGNORECASE,
                    )
                    if target:
                        x1, y1, x2, y2 = map(int, target.groups())
                        adb('shell', 'input', 'tap', str((x1 + x2) // 2), str((y1 + y2) // 2))
                        time.sleep(1)
                density = dpi
                for pos, name in enumerate(NAMES, 1):
                    desired = capture_density(kind, name)
                    if desired != density:
                        adb('shell', 'wm', 'density', str(desired))
                        time.sleep(1.4)
                        density = desired
                    stream.write((name + '\n').encode())
                    stream.flush()
                    reply = stream.readline().decode().strip()
                    check(reply.startswith('ok ' + name + ' '), 'Capture failed ' + reply)
                    info['frames'][name] = reply.split()[-1]
                    output = dest / f'{pos:02d}_{name}.png'
                    frame = WORK / (kind + '-frame.png')
                    time.sleep(0.3)
                    focus = adb('shell', 'dumpsys', 'window')
                    check(
                        any('mCurrentFocus' in line and APP in line for line in focus.splitlines()),
                        'System overlay detected',
                    )
                    with frame.open('wb') as file:
                        subprocess.run(
                            [ADB, '-s', serial, 'exec-out', 'screencap', '-p'],
                            stdout=file,
                            check=True,
                            timeout=20,
                        )
                    with Image.open(frame) as img:
                        check(img.size == (w, h), f'Unexpected screenshot size {img.size}')
                        img.convert('RGB').save(output, compress_level=8)
                    print(kind, reply, flush=True)
                stream.write(b'done\n')
                stream.flush()
        except BaseException:
            (WORK / (kind + '-flutter.log')).write_text(
                adb('logcat', '-d', '-t', '200', 'flutter:I', 'AndroidRuntime:E', '*:S')
            )
            raise
    (ASSETS / 'design_source').mkdir(exist_ok=True)
    (ASSETS / 'design_source' / (kind + '.json')).write_text(json.dumps(info, indent=2) + '\n')


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('profile', nargs='*')
    for kind in parser.parse_args().profile or list(PROFILES):
        capture(kind)
