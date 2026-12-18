import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:grocerylist/core/database/schema.dart';
import 'package:grocerylist/core/database/repository.dart';
import 'package:grocerylist/core/domain.dart';
import 'package:grocerylist/core/services/alerts.dart';
import 'package:grocerylist/features/backup/archive.dart';
import 'package:grocerylist/features/sync/sync.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  test('decimal validation and integer rounding', () {
    expect(parseFixed('1.205', 3), 1205);
    expect(parseFixed('1.205'), isNull);
    expect(parseFixed('-2'), isNull);
    expect(parseFixed('1e5'), isNull);
    expect(parseFixed(''), isNull);
    expect(parseFixed('12.'), isNull);
    expect(decimal(1200), '12');
    expect(decimal(0), '0');
    expect(lineTotal(1250, 102), 128);
    expect(lineTotal(500, 1), 1);
    expect(payable(128, 28, 20), 120);
    expect(() => payable(100, 200, 0), throwsA(isA<Problem>()));
    expect(
      allocate({
        'subtotal': 3,
        'total': 2,
      }, List.generate(3, (_) => {'total': 1})).sum((e) => e.i('total')),
      2,
    );
  });
  test('budget thresholds, zero and overspending', () {
    expect(const Balance(0, 200).ratio, 0);
    expect(const Balance(100, 80).status, 'Approaching limit');
    expect(const Balance(100, 100).status, 'Budget reached');
    expect(const Balance(100, 120).left, -20);
  });
  test('calendar recurrence crosses month and year boundaries', () {
    final start = DateTime(2025, 1, 31, 9);
    expect(nextDue(start, 'Monthly', start), DateTime(2025, 3, 31, 9));
    expect(nextDue(start, 'Once', start), isNull);
    expect(nextDue(start, 'Weekly', start), DateTime(2025, 2, 7, 9));
    expect(
      nextDue(start, 'Daily', DateTime(2025, 12, 31, 11)),
      DateTime(2026, 1, 1, 9),
    );
  });
  test('roles and conservative merge policy', () {
    expect(permitted('Viewer', 'items'), false);
    expect(permitted('Editor', 'budgets'), false);
    expect(permitted('Owner', 'budgets'), true);
    final base = {'qty': 1, 'price': 2},
        a = {'qty': 3, 'price': 2},
        b = {'qty': 1, 'price': 4};
    expect(mergeRecord('items', base, a, b), {'qty': 3, 'price': 4});
    expect(() => mergeRecord('expenses', base, a, b), throwsA(isA<Conflict>()));
    expect(
      () => mergeRecord('items', base, a, {'qty': 2, 'price': 2}),
      throwsA(isA<Conflict>()),
    );
  });
  group('SQLite', () {
    late GroceryStore r;
    late Directory dir;
    late String path;
    late Data list, item, payment;
    setUp(() async {
      dir = await Directory.systemTemp.createTemp('family-test-');
      path = '${dir.path}/test.db';
      r = GroceryStore(await openStore(databaseFactoryFfi, path));
      await r.load();
      await r.createHome('Sam', 'Family', 'INR', 10000);
      await r.save('lists', {'name': 'Sunday', 'currency': 'INR'});
      list = r.active.single;
      await r.saveItem({
        'lid': list.id,
        'category': r.cats.first.id,
        'name': 'Apples',
        'qty': 1250,
        'unit': 'kg',
        'price': 5000,
        'bought': 1,
      });
      item = r.items.single;
      payment = {
        'name': 'Shop',
        'date': day(DateTime.now()),
        'method': 'UPI',
        'member': r.members.first.id,
        'payer': 'Sam',
        'discount': 100,
        'extra': 50,
      };
    });
    tearDown(() async {
      await r.db.close();
      await dir.delete(recursive: true);
    });
    test(
      'checkout requires actual prices, is unique and preserves receipts',
      () async {
        expect(r.cats.length, 13);
        expect(r.balance(DateTime.now()).spent, 0);
        await expectLater(
          r.checkout(list, payment, {}, null, [item]),
          throwsA(isA<Problem>()),
        );
        expect(r.expenses, isEmpty);
        final id = await r.checkout(
          list,
          payment,
          {item.id: 4000},
          null,
          [item],
        );
        expect(r.balance(DateTime.now()).spent, 4950);
        await expectLater(
          r.checkout(list, payment, {item.id: 4000}, null, [item]),
          throwsA(isA<Problem>()),
        );
        await r.save('categories', {'id': r.cats.first.id, 'name': 'Renamed'});
        expect(r.receipt(id).single['category'], 'Fruits');
        await r.db.close();
        r = GroceryStore(await openStore(databaseFactoryFfi, path));
        await r.load();
        expect(r.expenses.single.i('total'), 4950);
        expect(r.trips(DateTime.now(), 'USD'), isEmpty);
        expect(r.trips(shift(DateTime.now(), -1)), isEmpty);
        await r.trash('expenses', r.expenses.single);
        expect(r.balance(DateTime.now()).spent, 0);
      },
    );
    test(
      'pending groceries retained, stale checkout aborts atomically',
      () async {
        await r.saveItem(
          {...item}
            ..remove('id')
            ..addAll({'name': 'Oranges', 'bought': 0}),
        );
        await expectLater(
          r.checkout(list, payment, {item.id: 1000}, null, [item]),
          throwsA(isA<Problem>()),
        );
        await expectLater(
          r.checkout(list, payment, {item.id: 1000}, list.id, r.items),
          throwsA(isA<Problem>()),
        );
        expect(await r.db.query('expenses'), isEmpty);
        await r.checkout(list, payment, {item.id: 1000}, null, r.items);
        expect(r.contents(r.active.single.id).single.name, 'Oranges');
      },
    );
    test('expense edits, deduplicated alerts and foreign keys', () async {
      final category = r.cats.first;
      final data = {
        ...payment,
        'currency': 'INR',
        'total': 8100,
        'subtotal': 8100,
        'discount': 0,
        'extra': 0,
      };
      await r.manualExpense(data, category);
      final alarms = Alerts(r, (_) {});
      await alarms.budgetAlert();
      await alarms.budgetAlert();
      expect(r.rows('notices').length, 1);
      await r.manualExpense({
        ...r.expenses.single,
        'total': 900,
        'subtotal': 900,
      }, category);
      expect(r.balance(DateTime.now()).spent, 900);
      expect(r.rows('lines').single.i('total'), 900);
      await expectLater(
        r.db.update('items', {'category': 'missing'}),
        throwsA(isA<DatabaseException>()),
      );
    });
    test(
      'restore validates before replacement and preserves original on error',
      () async {
        final archive = Archive(r);
        final raw = await archive.create();
        final doc = await decodeArchive((raw, ''));
        await r.trash('lists', list);
        await archive.restore(doc);
        expect((await r.db.query('lists')).first.i('deleted'), 1);
        await archive.restore(doc, preview: false);
        expect(r.active.single.name, 'Sunday');
        doc['items'][0]['lid'] = 'missing';
        await expectLater(
          archive.restore(doc, preview: false),
          throwsA(isA<Problem>()),
        );
        expect((await r.db.query('items')).single['lid'], list.id);
        await expectLater(
          decodeArchive((Uint8List(2), '')),
          throwsA(isA<Problem>()),
        );
      },
    );
    test(
      'isolated households, bulk moves, undo and category reassignment',
      () async {
        final home = r.hid;
        final cat = await r.save('categories', {
          'name': 'Custom',
          'rank': 13,
          'icon': 2,
          'color': 3,
        });
        final other = await r.save('lists', {
          'name': 'Other Store',
          'currency': 'INR',
        });
        final member = await r.save('members', {
          'name': 'Kim',
          'role': 'Viewer',
        });
        await r.saveItem({
          ...item,
          'category': cat,
          'member': member,
          'price': 4400,
        });
        expect(r.rows('templates').single.i('price'), 4400);
        await r.reassign(r.cats.byId(cat), r.cats.first.id);
        expect(r.items.single['category'], r.cats.first.id);
        await r.bulk(r.items, {'lid': other});
        expect(r.contents(other).single.id, item.id);
        await r.memberRemove(r.members.byId(member));
        expect(r.items.single['member'], isNull);
        await r.trash('lists', r.lists.byId(other));
        expect(r.items, isEmpty);
        await r.trash('lists', {'id': other}, undo: true);
        await r.createHome('Sam', 'Independent', 'USD', 0);
        expect(r.items, isEmpty);
        await expectLater(
          r.save('items', {'id': item.id, 'bought': 0}),
          throwsA(isA<Problem>()),
        );
        await r.settings({'home': home});
        expect(r.items.single.i('price'), 4400);
      },
    );
    test('encrypted backup round trip and wrong password', () async {
      final file = await Archive(r).create('testing-phrase');
      final parsed = await decodeArchive((file, 'testing-phrase'));
      expect(parsed['items'][0]['name'], 'Apples');
      await expectLater(
        decodeArchive((file, 'different')),
        throwsA(isA<Problem>()),
      );
    }, timeout: const Timeout(Duration(minutes: 2)));
    test(
      'two SQLite stores pull incremental changes and resolve a conflict',
      () async {
        final api = ReplicaTransport();
        final first = SyncService(r, remote: api);
        await first.connect();
        final other = GroceryStore(
          await openStore(databaseFactoryFfi, '${dir.path}/other.db'),
        );
        try {
          await other.load();
          await other.createHome('Alex', 'Original', 'INR', 0);
          final second = SyncService(other, remote: api);
          await second.connect(existing: r.hid);
          expect(other.items.single.name, 'Apples');
          await r.save('items', {'id': item.id, 'price': 5500});
          await other.save('items', {'id': item.id, 'qty': 2000});
          await first.run();
          await second.run();
          await first.run();
          expect(r.items.single.i('qty'), 2000);
          expect(other.items.single.i('price'), 5500);
          await r.save('items', {'id': item.id, 'price': 4500});
          await other.save('items', {'id': item.id, 'price': 4000});
          await first.run();
          await second.run();
          expect(second.conflictHome, other.hid);
          expect(other.rows('outbox'), isNotEmpty);
          await second.resolve(false);
          expect(other.items.single.i('price'), 4500);
          expect(other.rows('outbox'), isEmpty);
          await r.trash('items', item);
          await first.run();
          await second.run();
          expect(other.items, isEmpty);
        } finally {
          await other.db.close();
        }
      },
    );
    test('a reminder edit keeps the same Android alarm identity', () async {
      final id = await r.save('reminders', {
        'name': 'Collect',
        'alarm': 123,
        'due': DateTime.now().add(const Duration(hours: 2)).toIso8601String(),
        'recurrence': 'Once',
      });
      final old = r.rows('reminders').single;
      await r.write((w) async {
        await w.put('reminders', {...old, 'name': 'Changed'});
        await w.put('notices', {'kind': 'Shopping', 'name': 'Changed'});
      });
      expect(r.rows('reminders').byId(id).name, 'Changed');
      expect(r.rows('reminders').single.i('alarm'), 123);
      await r.trash('reminders', old);
      expect(r.rows('reminders'), isEmpty);
    });
    test('v1 migrates forward with data', () async {
      final p = '${dir.path}/v1.db';
      final db = await databaseFactoryFfi.openDatabase(
        p,
        options: OpenDatabaseOptions(
          version: 1,
          onCreate: (db, v) => migrate(db, 0, v),
        ),
      );
      await db.insert('settings', {'id': 'theme', 'value': 'Dark'});
      await db.close();
      final second = await openStore(databaseFactoryFfi, p);
      expect(await second.getVersion(), 2);
      expect(await second.query('outbox'), isEmpty);
      expect((await second.query('settings')).single['value'], 'Dark');
      await second.close();
    });
    test('outbox survives remote failure and restart, retry uploads only new changes', () async {
      final api = FakeRemote();
      final service = SyncService(r, remote: api);
      await service.connect();
      expect(r.rows('outbox'), isEmpty);
      api.offline = true;
      await r.save('items', {'id': item.id, 'qty': 1500});
      await service.run();
      expect(r.rows('outbox').single.i('retries'), 1);
      await r.db.close();
      r = GroceryStore(await openStore(databaseFactoryFfi, path));
      await r.load();
      expect(r.rows('outbox'), isNotEmpty);
      api.offline = false;
      await SyncService(r, remote: api).run();
      expect(r.rows('outbox'), isEmpty);
      expect(api.latest.single['body']['qty'], 1500);
    });
  });
}

class FakeRemote implements Transport {
  @override
  String user = 'test';
  bool offline = false;
  int revision = 0;
  Rows latest = [];
  @override
  Future<Data> call(Data request) async {
    if (offline) throw const SocketException('offline');
    if (request['action'] == 'push') {
      latest = request['batch'];
      revision++;
    }
    return {
      'hid': request['hid'],
      'role': 'Owner',
      'cursor': revision,
      'changes': request['action'] == 'push'
          ? latest.map((e) => {...e, 'revision': revision}).toList()
          : <Data>[],
    };
  }
}

class ReplicaTransport implements Transport {
  @override
  String user = 'test-account';
  int revision = 0;
  final Map<String, Data> documents = {};
  @override
  Future<Data> call(Data request) async {
    if (request['action'] == 'push') {
      if (request.i('cursor') != revision) throw Conflict('stale');
      for (final e in request['batch'] as Rows) {
        documents[e.s('target')] = {...e, 'revision': ++revision};
      }
    }
    return {
      'hid': request['hid'],
      'role': 'Owner',
      'cursor': revision,
      'changes': documents.values
          .where((e) => e.i('revision') > request.i('cursor'))
          .toList(),
    };
  }
}
