// Debug-only entry point controlled by tool/test_sync_pair.py over adb reverse.
// Each emulator uses its own Android secure storage, SQLite file and real API.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grocerylist/app.dart';
import 'package:grocerylist/core/database.dart';
import 'package:grocerylist/core/domain.dart';
import 'package:grocerylist/core/repository.dart';
import 'package:grocerylist/core/sync.dart';
import 'package:sqflite/sqflite.dart';

void main() async {
  if (!kDebugMode ||
      !Cloud.configured ||
      Uri.parse(endpoint).host != '10.0.2.2' ||
      !const bool.fromEnvironment('SYNC_PAIR_TEST')) {
    throw StateError('Run with the paired-emulator test configuration.');
  }
  WidgetsFlutterBinding.ensureInitialized();
  final socket = await Socket.connect(InternetAddress.loopbackIPv4, 40771);
  final input = utf8.decoder.bind(socket).transform(const LineSplitter());
  final file = '${await getDatabasesPath()}/sync_test.db';
  final repo = Repository(await openStore(file: file));
  final service = SyncService(repo);
  final runner = Scenario(repo, service);
  Future<void> showApp(bool live) async {
    runApp(
      ProviderScope(
        key: UniqueKey(),
        overrides: [
          initial.overrideWithValue(await repo.read()),
          repository.overrideWithValue(repo),
          syncService.overrideWithValue(service),
        ],
        child: GroceryApp(platform: live),
      ),
    );
  }

  await showApp(false);
  socket.writeln(jsonEncode({'ready': true}));
  await for (final line in input) {
    try {
      final request = jsonDecode(line) as Data;
      if (request['op'] == 'live') {
        await showApp(request['enabled'] == true);
      }
      final result = await runner.perform(request);
      socket.writeln(
        jsonEncode({
          'ok': true,
          'result': result,
          'state': await runner.state(),
        }),
      );
    } on Object catch (e) {
      socket.writeln(
        jsonEncode({
          'ok': false,
          'error': e is Problem ? e.message : e.runtimeType.toString(),
          'state': await runner.state(),
        }),
      );
    }
    await socket.flush();
  }
  await socket.close();
}

class Scenario {
  final Repository repo;
  final SyncService sync;
  Scenario(this.repo, this.sync);
  Future<Data> state() async {
    final b = await repo.read();
    return {
      'role': b.link['role'],
      'pending': b.pending,
      'cursor': b.link['cursor'],
      'members': b.members.length,
      'lists': b.active.map((l) => l.name).toList(),
      'items': {
        for (final i in b.all('item'))
          i.name: {'q': i.q, 'price': i.n('price'), 'notes': i.s('notes')},
      },
      'receipts': b.expenses.map((t) => t.n('total')).toList(),
      'status': sync.status,
      'subscribed': sync.live.subscribed,
      'signals': sync.live.signals,
    };
  }

  Future<dynamic> perform(Data request) async {
    final op = request['op'];
    final b = await repo.read();
    Entry milk() => b.all('item').singleWhere((e) => e.name == 'Milk');
    Future<Data> rpc(String op, [Data fields = const {}]) =>
        sync.remote.call(op, {'house': b.home.id, ...fields});
    switch (op) {
      case 'register':
        final name = request['name'] as String;
        final password = request['password'] as String;
        final email = request['email'] as String;
        await sync.auth.signIn(email, password, request['create'] == true);
        await sync.auth.signOut();
        await sync.auth.signIn(email, password, false);
        await repo.setup(name, '$name groceries', 'INR', 200000);
        return await sync.remote.identity();
      case 'owner':
        final list = newList('Weekly groceries', 'INR');
        await repo.save(b, [
          list,
          newItem(list, 'Milk', b.cats[2].id, 1000, 'L', 5500),
        ]);
        await sync.enable(await repo.read());
        return b.home.id;
      case 'invite':
        return (await rpc('invite', {'role': request['role']}))['token'];
      case 'join':
        await sync.join(request['token'], 'Member');
      case 'sync':
        await sync.synchronize(resolve: request['resolve']);
      case 'edit':
        await repo.save(b, [milk().withData(request['fields'])]);
      case 'add':
        await repo.addItems(b, [
          newItem(b.active.single, 'Rice', b.cats[4].id, 2000, 'kg', 6500),
        ]);
      case 'delete':
        await repo.save(b, [
          removed(b.all('item').singleWhere((e) => e.name == 'Rice')),
        ]);
      case 'expense':
        final amount = request['amount'] as int;
        final entry = expense(
          {
            'name': 'Market',
            'date': day(DateTime.now()),
            'member': b.me,
            'method': 'Cash',
          },
          [
            {
              'name': 'Bread',
              'unit': 'pc',
              'q': 1000,
              'category': 'Bakery',
              'price': amount,
            },
          ],
          b.currency,
          original: b.expenses.firstOrNull,
        );
        await repo.save(b, [entry]);
      case 'permission':
        await rpc('permission', {
          'target': request['target'],
          'role': request['role'],
        });
      case 'remove':
        await rpc('remove', {'target': request['target']});
      case 'directList':
        await rpc('push', {
          'cursor': b.link['cursor'],
          'batch': uuid.v4(),
          'changes': [newList('Viewer test', 'INR').encode()],
        });
      case 'budget':
        await repo.save(b, [
          budgetFor(b.home.id, DateTime.now(), 'INR', 300000, 80),
        ]);
      case 'directBudget':
        await rpc('push', {
          'cursor': b.link['cursor'],
          'batch': uuid.v4(),
          'changes': [
            budgetFor(b.home.id, DateTime.now(), 'INR', 300000, 80).encode(),
          ],
        });
      case 'checkAccess':
        await sync.remote.call('pull', {
          'house': request['house'],
          'cursor': 0,
        });
      case 'live':
      case 'state':
        return null;
      default:
        throw const Problem('Unknown test operation.');
    }
    return null;
  }
}
