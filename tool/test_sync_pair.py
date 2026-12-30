"""Run the Android sync scenario against the local Supabase CLI backend.

The separate debug package is installed and removed on read-only emulators.
Test account credentials and invitation codes stay in memory.
"""

import json
import secrets
import socket
import subprocess
import time
from pathlib import Path

LAB = Path('build/sync-lab')
APP = 'com.smartfamily.grocerylist.synctest'
ACTIVITY = APP + '/com.smartfamily.grocerylist.MainActivity'
PORT = 'tcp:40771'


def check(condition, message):
    if not condition:
        raise AssertionError(message)


class Device:
    def __init__(self, port):
        self.serial = f'emulator-{port}'
        self.server = socket.socket()
        self.server.bind(('127.0.0.1', 0))
        self.server.listen(1)
        self.server.settimeout(45)
        self.offline = False
        self.installed = False
        self.connection = None

    def adb(self, *args):
        return subprocess.check_output(
            ['adb', '-s', self.serial, *args], text=True, timeout=90
        ).strip()

    def start(self):
        check(
            self.adb('shell', 'getprop', 'sys.boot_completed') == '1',
            f'{self.serial} is not ready',
        )
        check(
            not self.adb('shell', 'pm', 'list', 'packages', APP),
            f'Test package already on {self.serial}. Use fresh emulators.',
        )
        check(PORT not in self.adb('reverse', '--list'), 'Test port occupied')
        self.original_wifi = self.adb('shell', 'settings', 'get', 'global', 'wifi_on')
        check(
            self.adb('shell', 'cmd', 'connectivity', 'airplane-mode') == 'disabled',
            'Start with networking enabled',
        )
        print(f'Installing isolated test package on {self.serial}')
        self.adb('install', str(LAB / 'pair.apk'))
        self.installed = True
        self.adb('reverse', PORT, 'tcp:' + str(self.server.getsockname()[1]))
        self.launch()

    def launch(self):
        if self.connection:
            self.connection.close()
        self.adb('shell', 'am', 'start', '-S', '-W', '-n', ACTIVITY)
        stream, _ = self.server.accept()
        stream.settimeout(50)
        self.connection = stream.makefile('rwb')
        stream.close()
        check(json.loads(self.connection.readline())['ready'], 'Startup failed')

    def airplane(self, offline):
        if offline:
            self.offline = True
        mode = 'enable' if offline else 'disable'
        self.adb('shell', 'cmd', 'connectivity', 'airplane-mode', mode)
        wifi = 'enable' if not offline and self.original_wifi == '1' else 'disable'
        self.adb('shell', 'svc', 'wifi', wifi)
        time.sleep(2 if offline else 5)
        check(
            self.adb('shell', 'cmd', 'connectivity', 'airplane-mode') == mode + 'd',
            'Unexpected airplane mode',
        )
        if offline:
            check(
                self.adb('shell', 'settings', 'get', 'global', 'wifi_on') == '0',
                'Wi-Fi remained active',
            )
        self.offline = offline

    def close(self):
        if self.offline:
            self.airplane(False)
        if self.connection:
            self.connection.close()
        if self.installed:
            self.adb('reverse', '--remove', PORT)
            self.adb('uninstall', APP)
        self.server.close()

    def request(self, op, expect_error=None, **fields):
        self.connection.write(json.dumps(dict(op=op, **fields)).encode() + b'\n')
        self.connection.flush()
        line = self.connection.readline()
        check(line, f'{self.serial} closed its control channel during {op}')
        response = json.loads(line)
        error = response.get('error', '')
        if expect_error:
            check(
                not response['ok'] and expect_error in error,
                f'{self.serial} {op} expected {expect_error}, got {error or "success"}',
            )
        else:
            check(response['ok'], f'{self.serial} {op} failed: {error}')
        self.state = response['state']
        return response.get('result')

    def register(self, name):
        return self.request(
            'register',
            name=name,
            create=True,
            email=f'grocery-{secrets.token_hex(10)}@example.com',
            password=secrets.token_urlsafe(24) + '9aB!',
        )


def same(a, b):
    for key in ('lists', 'items', 'receipts', 'cursor', 'members'):
        check(a.state[key] == b.state[key], f'Divergent {key}')
    check(a.state['pending'] == b.state['pending'] == 0, 'Unsent data')


def exercise(a, b):
    denied = 'access was removed'
    owner = a.register('Owner')
    member = b.register('Member')
    check(owner and member and owner != member, 'Expected two distinct users')
    house = a.request('owner')
    b.request('checkAccess', denied, house=house)
    print('PASS  Two Auth identities and pre-invitation access denial')
    token = a.request('invite', role='Viewer')
    b.request('join', token=token)
    a.request('sync')
    same(a, b)
    check(b.state['role'] == 'Viewer' and b.state['members'] == 2, 'Viewer join')
    b.request('join', 'Invitation invalid', token=token)
    b.request('edit', 'role cannot', fields={'q': 4000})
    b.request('directList', 'Viewers can only read')
    b.request('invite', 'Only the household owner', role='Editor')
    print('PASS  One-use invitation, viewer read, local and server write denial')
    a.request('permission', target=member, role='Editor')
    b.request('sync')
    check(b.state['role'] == 'Editor', 'Promotion did not propagate')
    b.request('budget', 'role cannot')
    b.request('directBudget', 'server rejected')
    b.request('invite', 'Only the household owner', role='Viewer')
    b.request('add')
    b.request('sync')
    a.request('sync')
    same(a, b)
    check('Rice' in a.state['items'], 'Missing item')
    print('PASS  Editor list edits allowed, budget and invitations owner-only')
    b.airplane(True)
    b.request('edit', fields={'q': 2500})
    b.request('sync', 'Offline')
    check(b.state['pending'] == 1, 'Offline edit missing')
    b.launch()
    b.request('state')
    check(
        b.state['pending'] == 1 and b.state['items']['Milk']['q'] == 2500,
        'Outbox lost on process restart',
    )
    a.request('edit', fields={'notes': 'Low fat'})
    a.request('sync')
    check(a.state['items']['Milk']['q'] == 1000, 'Offline edit leaked')
    print('PASS  Airplane mode, failed network request, SQLite outbox after cold restart')
    b.airplane(False)
    b.request('sync')
    a.request('sync')
    same(a, b)
    check(
        a.state['items']['Milk'] == {'q': 2500, 'price': 5500, 'notes': 'Low fat'},
        'Disjoint changes lost',
    )
    print('PASS  Reconnection and automatic disjoint-field merge')
    b.request('edit', fields={'price': 6000})
    a.request('edit', fields={'price': 6300})
    a.request('sync')
    b.request('sync', 'Conflict requires attention')
    check(
        b.state['pending'] == 1 and b.state['items']['Milk']['price'] == 6000,
        'Conflict overwrote pending price',
    )
    b.request('sync', resolve='local')
    a.request('sync')
    same(a, b)
    check(a.state['items']['Milk']['price'] == 6000, 'Local choice lost')
    print('PASS  Same-field price conflict, explicit keep-local and convergence')
    a.request('expense', amount=1700)
    a.request('sync')
    b.request('sync')
    b.request('expense', amount=1950)
    a.request('expense', amount=2100)
    a.request('sync')
    b.request('sync', 'Conflict requires attention')
    check(b.state['receipts'] == [1950], 'Receipt silently changed')
    b.request('sync', resolve='remote')
    b.request('sync')
    a.request('sync')
    same(a, b)
    check(b.state['receipts'] == [2100], 'Duplicate or wrong financial record')
    print('PASS  Conflicting receipt edits, explicit keep-remote, one receipt after retry')
    b.request('delete')
    b.request('sync')
    a.request('sync')
    same(a, b)
    check('Rice' not in a.state['items'], 'Deletion did not propagate')
    # Exercise the real foreground subscription without issuing sync commands.
    a.request('live', enabled=True)
    b.request('live', enabled=True)
    limit = time.monotonic() + 20
    while time.monotonic() < limit:
        a.request('state')
        b.request('state')
        if a.state['subscribed'] and b.state['subscribed']:
            break
        time.sleep(0.5)
    check(a.state['subscribed'] and b.state['subscribed'], 'Realtime subscription failed')
    time.sleep(2)
    before = a.state['signals']
    b.request('edit', fields={'notes': 'Automatic sync'})
    start = time.monotonic()
    while time.monotonic() - start < 20:
        a.request('state')
        b.request('state')
        if a.state['items']['Milk']['notes'] == 'Automatic sync' and b.state['pending'] == 0:
            break
        time.sleep(0.2)
    check(a.state['signals'] > before, 'Expected a Supabase Realtime notification')
    same(a, b)
    check(a.state['items']['Milk']['notes'] == 'Automatic sync', 'Foreground sync timed out')
    print(
        f'PASS  Supabase Realtime automatic foreground sync in {time.monotonic() - start:.1f}s'
    )
    for device in (a, b):
        device.request('live', enabled=False)
    time.sleep(1)
    b.airplane(True)
    b.request('edit', fields={'notes': 'Waiting for permission'})
    a.request('permission', target=member, role='Viewer')
    b.airplane(False)
    b.request('sync', 'Your role changed')
    check(b.state['role'] == 'Viewer', 'Downgrade not applied')
    check(b.state['pending'] == 1, 'Offline change discarded on downgrade')
    b.request('directList', 'Viewers can only read')
    a.request('sync')
    check(a.state['items']['Milk']['notes'] == 'Automatic sync', 'Viewer changed shared data')
    a.request('permission', target=member, role='Editor')
    b.request('sync')
    a.request('sync')
    same(a, b)
    check(a.state['items']['Milk']['notes'] == 'Waiting for permission', 'Queued change lost')
    print('PASS  Offline edit held through demotion, delivered only after promotion')
    a.request('remove', target=member)
    b.request('checkAccess', denied, house=house)
    b.request('directList', denied)
    b.request('sync', denied)
    check(b.state['role'] == 'Removed', 'Removed member still has an active role')
    b.launch()
    b.request('edit', 'role cannot', fields={'q': 9999})
    check(b.state['pending'] == 0, 'Revoked write reached outbox')
    print('PASS  Deletion, server removal and persistent local lock after restart')


if __name__ == '__main__':
    a, b = Device(5554), Device(5556)
    try:
        a.start()
        b.start()
        exercise(a, b)
    finally:
        try:
            b.close()
        finally:
            a.close()
