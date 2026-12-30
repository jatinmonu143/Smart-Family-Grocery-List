"""Bring up a loopback-only Supabase project for Android emulator development.

The CLI's private settings, downloads and database stay in an ignored directory.
Do not export the raw CLI status document. It contains privileged credentials.
"""

import argparse
import json
import os
import shutil
import subprocess
import sys
from pathlib import Path
from urllib.parse import urlparse

ROOT = Path(__file__).resolve().parents[1]
DEV = ROOT / '.sync-lab'
TEST = ROOT / 'build' / 'sync-lab'
CLI_VERSION = '3.8.0'


def run(*cmd, **kwargs):
    subprocess.run(cmd, check=True, **kwargs)


def cli(directory, *args):
    binary = directory / 'node_modules/.bin/supabase'
    if not binary.exists():
        run(
            'npm',
            'install',
            '--prefix',
            directory,
            '--no-audit',
            '--no-fund',
            '--save-exact',
            'supabase@' + CLI_VERSION,
        )
    work = directory / 'work'
    # Never inherit a hosted auth token, project binding or API settings.
    env = {k: v for k, v in os.environ.items() if not k.startswith('SUPABASE_')}
    env.update(
        SUPABASE_HOME=str(directory / 'home'),
        SUPABASE_EXPERIMENTAL_STACK_ENABLED='1',
        SUPABASE_TELEMETRY_DISABLED='1',
    )
    return subprocess.check_output(
        [binary, *args, '--output-format', 'json'], text=True, cwd=work, env=env
    )


def start(directory):
    migrations = directory / 'work/supabase/migrations'
    migrations.mkdir(parents=True, exist_ok=True)
    for src in (ROOT / 'supabase/migrations').glob('*.sql'):
        target = migrations / src.name
        if target.exists() and src.read_bytes() != target.read_bytes():
            raise RuntimeError('Existing migration changed. Add a forward migration.')
        if not target.exists():
            shutil.copyfile(src, target)
    result = json.loads(
        cli(
            directory,
            'start',
            '--runtime',
            'native',
            '--exclude',
            'storage,functions,studio,mail,analytics,pooler',
            '--eager',
        )
    )
    env = result['env']
    local = urlparse(env['API_URL'])
    if local.hostname not in ('localhost', '127.0.0.1') or not local.port:
        raise RuntimeError('Expected a loopback Supabase API')
    cli(directory, 'migration', 'up')
    config = directory / 'emulator.json'
    config.write_text(
        json.dumps(
            {
                'SUPABASE_URL': f'http://10.0.2.2:{local.port}',
                'SUPABASE_ANON_KEY': env['PUBLISHABLE_KEY'],
                'SUPABASE_EMULATOR': 'true',
            }
        )
        + '\n'
    )
    print(
        f'Local Supabase ready on port {local.port}. '
        f'Use --dart-define-from-file={config.relative_to(ROOT)}'
    )
    return config


def run_test():
    config = start(TEST)
    try:
        env = dict(os.environ, ORG_GRADLE_PROJECT_grocerySyncPair='true')
        run(
            'flutter',
            'build',
            'apk',
            '--debug',
            '--target-platform',
            'android-arm64',
            '--target=tool/sync_device.dart',
            '--dart-define=SYNC_PAIR_TEST=true',
            f'--dart-define-from-file={config}',
            env=env,
        )
        apk = ROOT / 'build/app/outputs/flutter-apk/app-debug.apk'
        shutil.copyfile(apk, TEST / 'pair.apk')
        # Leave the standard application entry point at the regular APK path.
        run('flutter', 'build', 'apk', '--debug', '--no-pub')
        run(sys.executable, '-u', 'tool/test_sync_pair.py')
    finally:
        cli(TEST, 'stop')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('action', choices=['start', 'stop', 'test'])
    action = parser.parse_args().action
    os.chdir(ROOT)
    os.umask(0o077)
    if action == 'start':
        start(DEV)
    elif action == 'stop':
        if (DEV / 'home').exists():
            cli(DEV, 'stop')
    else:
        run_test()
