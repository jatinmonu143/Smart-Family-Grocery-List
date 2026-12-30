import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:grocerylist/core/database.dart';
import 'package:grocerylist/core/domain.dart';
import 'package:grocerylist/core/repository.dart';
import 'package:grocerylist/core/transfer.dart';
import 'package:grocerylist/core/sync.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class FakeServer implements Transport {
  final Map<String, Data> rows = {};
  final Map<String, int> batches = {};
  var offline = false;
  var revoked = false;
  var failAck = false;
  var failBeforeCommit = false;
  var role = 'Owner';
  int revision = 0;
  @override
  Future<String?> identity() async => 'account';
  @override
  Future<Data> call(String op, Data args) async {
    if (offline) throw const SocketException('offline');
    if (revoked) throw const MembershipRevoked();
    if (op == 'create') return {'role': role};
    if (op == 'pull') {
      return {
        'cursor': revision,
        'role': role,
        'changes': args['cursor'] == revision ? [] : rows.values.toList(),
      };
    }
    if (op == 'push') {
      if (failBeforeCommit) throw const SocketException('connection lost');
      final id = args['batch'] as String;
      if (batches.containsKey(id)) return {'cursor': batches[id]};
      if (args['cursor'] != revision) return {'stale': true};
      if (role == 'Viewer') throw const ViewerWriteDenied();
      for (final e in args['changes']) {
        rows[e['id']] = e;
      }
      batches[id] = ++revision;
      if (failAck) {
        failAck = false;
        throw const SocketException('lost acknowledgement');
      }
      return {'cursor': revision};
    }
    throw UnsupportedError(op);
  }
}

void main() {
  sqfliteFfiInit();
  late Repository r;
  late Book b;
  late Entry list;
  late Directory temp;
  late String file;
  final now = DateTime.now();
  Data payment() => {
    'name': 'Market',
    'date': day(now),
    'method': 'Cash',
    'member': b.me,
    'discount': 10,
    'extra': 15,
  };
  Entry milk() => newItem(list, 'Milk', b.cats[2].id, 1250, 'L', 102);
  Entry manual(int price, {String code = 'INR'}) => expense(payment(), [
    {
      'name': 'Milk',
      'category': 'Dairy',
      'q': 1000,
      'unit': 'L',
      'price': price,
    },
  ], code);
  setUp(() async {
    temp = await Directory.systemTemp.createTemp('groceries-test-');
    file = '${temp.path}/test.db';
    r = Repository(await openStore(file: file, factory: databaseFactoryFfi));
    await r.setup('Test', 'Household', 'INR', 150);
    b = await r.read();
    list = newList('Weekly', 'INR');
    await r.save(b, [list]);
    b = await r.read();
  });
  tearDown(() async {
    await r.db.close();
    await temp.delete(recursive: true);
  });
  test('fixed precision, formatting and bounded validation', () {
    expect(quantity('1.025'), 1025);
    expect(cost(1250, 102), 128);
    expect(fixed('20.1'), 2010);
    expect(decimal(1010, 3), '1.01');
    expect(money(12345678, 'INR'), contains('1,23,456.78'));
    for (final value in ['0', '-2', '0.0001', 'Infinity', 'NaN', '200000000']) {
      expect(() => quantity(value), throwsA(isA<Problem>()));
    }
    expect(() => requiredText('  '), throwsA(isA<Problem>()));
    expect(() => fixed('1.005'), throwsA(isA<Problem>()));
  });
  test('month end and weekly recurrence', () {
    expect(
      occurrence(DateTime(2024, 1, 31, 9), 'Monthly', DateTime(2024, 2, 2)),
      DateTime(2024, 2, 29, 9),
    );
    expect(
      occurrence(DateTime(2024, 1, 31, 9), 'Monthly', DateTime(2024, 3, 1)),
      DateTime(2024, 3, 31, 9),
    );
    expect(
      occurrence(DateTime(2026, 1, 1), 'Weekly', DateTime(2026, 1, 2)),
      DateTime(2026, 1, 8),
    );
    expect(
      occurrence(DateTime(2026, 1, 1), 'Once', DateTime(2026, 1, 2)),
      isNull,
    );
  });
  test('v1 migration retains records and enforces foreign keys', () async {
    final path = '${temp.path}/old.db';
    final old = await openStore(
      file: path,
      factory: databaseFactoryFfi,
      version: 1,
    );
    await Store(old).preference('theme', 'Dark');
    await old.close();
    final db = await openStore(file: path, factory: databaseFactoryFfi);
    expect((await Store(db).read()).pref('theme'), 'Dark');
    expect(await db.getVersion(), schema);
    expect((await db.rawQuery('PRAGMA foreign_keys')).single.values.single, 1);
    await db.close();
  });
  test(
    'setup, CRUD, stale edits, snapshots, reopen and duplicate checkout',
    () async {
      expect(b.cats.length, 13);
      final item = milk().withData({'done': true});
      await r.addItems(b, [item, milk()]);
      b = await r.read();
      expect(b.stats(now).spent, 0);
      await r.checkout(b, list, payment());
      await expectLater(
        r.checkout(b, list, payment()),
        throwsA(isA<Problem>()),
      );
      await r.db.close();
      r = Repository(await openStore(file: file, factory: databaseFactoryFfi));
      b = await r.read();
      expect(b.expenses.single.n('total'), 133);
      expect(b.stats(now).left, 17);
      expect(b.stats(now).status, 'Approaching limit');
      expect(b.all('notice').length, 1);
      expect(b.active.single.name, 'Remaining groceries');
      expect(b.items(list.id).single.done, true);
      final cat = b.cats[2];
      await r.save(b, [
        cat.withData({'name': 'New name'}),
      ]);
      await expectLater(r.save(b, [cat]), throwsA(isA<Problem>()));
      b = await r.read();
      expect(b.expenses.single.lines.single['category'], 'Dairy & Eggs');
      final copy = await r.copyList(b, b.expenses.single);
      b = await r.read();
      expect(b.items(copy).single.name, 'Milk');
      await r.deleteList(b, b.get(copy)!);
      b = await r.read();
      expect(b.get(copy), isNull);
      expect(b.items(copy), isEmpty);
    },
  );
  test('atomic rejection, household scope and foreign keys', () async {
    final broken = milk().withData({'member': uuid.v4()});
    await expectLater(r.addItems(b, [milk(), broken]), throwsA(anything));
    expect((await r.read()).items(list.id), isEmpty);
    await r.setup('Other', 'Second', 'USD', 0);
    expect((await r.read()).active, isEmpty);
    await expectLater(r.save(b, [milk()]), throwsA(isA<Problem>()));
  });
  test('recurring inbox notices are not duplicated', () async {
    final alarm = Entry.create('alarm', {
      'name': 'Test',
      'rule': 'Daily',
      'enabled': true,
      'start': DateTime(2026, 1, 1).toIso8601String(),
    });
    await r.save(b, [alarm]);
    await r.due(await r.read(), DateTime(2026, 1, 1, 2));
    await r.due(await r.read(), DateTime(2026, 1, 1, 3));
    expect((await r.read()).all('notice').length, 1);
    await r.due(await r.read(), DateTime(2026, 1, 2, 2));
    expect((await r.read()).all('notice').length, 2);
  });
  test('mixed currency isolation, budget deduplication, edits, deletes and month boundary', () async {
    final t = manual(120);
    await r.save(b, [t, manual(200, code: 'USD')]);
    b = await r.read();
    expect(b.stats(now).spent, 125);
    expect(b.stats(now, 'USD').spent, 205);
    await r.save(b, [manual(5)]);
    b = await r.read();
    expect(b.all('notice').length, 1);
    await r.save(b, [manual(75)]);
    b = await r.read();
    expect(b.stats(now).left, -65);
    expect(b.all('notice').length, 2);
    await r.save(b, [
      t.withData({'date': day(shift(now, -1))}),
    ]);
    b = await r.read();
    expect(b.stats(now).spent, 90);
    expect(b.stats(shift(now, -1)).spent, 125);
    await r.save(b, [removed(b.get(t.id)!)]);
    expect((await r.read()).stats(shift(now, -1)).spent, 0);
  });
  test('CSV, encrypted backup, rollback and explicit restore', () async {
    await r.addItems(b, [milk()]);
    b = await r.read();
    final csv = listCsv(b, list.id);
    expect(parseCsv(b, csv, list).single.q, 1250);
    expect(
      () => parseCsv(b, csv.replaceAll('1.25', '-2'), list),
      throwsA(isA<Problem>()),
    );
    final archive = await Archive.snapshot(r);
    final bytes = await archive.encode('test-secret');
    expect(utf8.decode(bytes), isNot(contains('Milk')));
    final decoded = await Archive.decode(bytes, 'test-secret');
    final plain = jsonDecode(utf8.decode(await archive.encode()));
    plain['schema'] = 99;
    await expectLater(
      Archive.decode(utf8.encode(jsonEncode(plain))),
      throwsA(isA<Problem>()),
    );
    await expectLater(
      Archive.decode(bytes, 'wrong password'),
      throwsA(isA<Problem>()),
    );
    await r.resetLocal();
    expect((await r.read()).ready, false);
    await decoded.restore(r);
    b = await r.read();
    expect(b.items(list.id).single.name, 'Milk');
    final invalid = Archive({}, {
      b.home.id: [
        ...b.records.values,
        Entry.create('category', b.cats.first.fields),
      ],
    });
    await expectLater(invalid.restore(r), throwsA(anything));
    expect((await r.read()).items(list.id).single.name, 'Milk');
  });
  test(
    'safe disjoint merge rejects conflicting prices and financial changes',
    () {
      final item = milk();
      expect(
        merge(
          item,
          item.withData({'name': 'New'}),
          item.withData({'price': 50}),
        )?.n('price'),
        50,
      );
      expect(
        merge(item, item.withData({'price': 60}), item.withData({'price': 50})),
        isNull,
      );
      final t = manual(125);
      expect(
        merge(t, t.withData({'name': 'a'}), t.withData({'notes': 'b'})),
        isNull,
      );
    },
  );
  test(
    'offline outbox, lost acknowledgement, conflict and viewer denial',
    () async {
      final server = FakeServer();
      final service = SyncService(r, transport: server);
      await service.enable(b);
      b = await r.read();
      expect(b.pending, 0);
      expect(b.link['lastSync'], isNotNull);
      server.offline = true;
      final trip = manual(220);
      await r.save(b, [trip]);
      await expectLater(service.synchronize(), throwsA(isA<Problem>()));
      await r.db.close();
      r = Repository(await openStore(file: file, factory: databaseFactoryFfi));
      final next = SyncService(r, transport: server);
      expect((await r.read()).pending, 1);
      server.offline = false;
      server.failAck = true;
      await expectLater(next.synchronize(), throwsA(isA<Problem>()));
      await next.synchronize();
      expect(server.batches.length, 2);
      b = await r.read();
      expect(b.pending, 0);
      server.rows[trip.id] = trip.withData({'name': 'Remote'}).encode();
      server.revision++;
      await r.save(b, [
        trip.withData({'name': 'Local'}),
      ]);
      await expectLater(next.synchronize(), throwsA(isA<Problem>()));
      expect(next.status, contains('Conflict'));
      await next.synchronize(resolve: 'remote');
      b = await r.read();
      expect(b.expenses.single.name, 'Remote');
      server.role = 'Viewer';
      await next.synchronize();
      b = await r.read();
      expect(b.edit, false);
      await expectLater(r.save(b, [milk()]), throwsA(isA<Problem>()));
    },
  );

  test(
    'revocation locks a linked household without losing offline edits',
    () async {
      final server = FakeServer();
      final service = SyncService(r, transport: server);
      await service.enable(b);
      server.role = 'Editor';
      await service.synchronize();
      server.offline = true;
      await expectLater(service.synchronize(), throwsA(isA<Problem>()));
      final editor = await r.read();
      expect(editor.edit, isTrue);
      await r.save(editor, [milk()]);
      server.offline = false;
      server.revoked = true;
      await expectLater(service.synchronize(), throwsA(isA<Problem>()));
      final locked = await r.read();
      expect(locked.edit, isFalse);
      expect(locked.link['enabled'], 0);
      expect(locked.pending, 1);
      expect(service.label(locked), contains('removed'));
      await expectLater(r.save(editor, [milk()]), throwsA(isA<Problem>()));
      await service.detach(locked);
      final copy = await r.read();
      expect(copy.linked, isFalse);
      expect(copy.items(list.id).single.name, 'Milk');
      expect(copy.pending, 0);
    },
  );
  test('a rejected in-flight batch stays queued through a downgrade', () async {
    final server = FakeServer();
    final service = SyncService(r, transport: server);
    await service.enable(b);
    server.role = 'Editor';
    await service.synchronize();
    await r.save(await r.read(), [milk()]);
    server.failBeforeCommit = true;
    await expectLater(service.synchronize(), throwsA(isA<Problem>()));
    expect((await r.read()).link['batch'], isNotNull);
    server.failBeforeCommit = false;
    server.role = 'Viewer';
    await expectLater(service.synchronize(), throwsA(isA<Problem>()));
    final viewer = await r.read();
    expect(viewer.edit, isFalse);
    expect(viewer.link['batch'], isNull);
    expect(viewer.pending, 1);
    expect(server.batches.length, 1);
    server.role = 'Editor';
    await service.synchronize();
    expect((await r.read()).pending, 0);
    expect(server.batches.length, 2);
  });

  test(
    'another database can recover and incrementally share the household',
    () async {
      final server = FakeServer();
      final owner = SyncService(r, transport: server);
      await owner.enable(b);
      final second = Repository(
        await openStore(
          file: '${temp.path}/other.db',
          factory: databaseFactoryFfi,
        ),
      );
      try {
        final peer = SyncService(second, transport: server);
        await peer.recover(b.home.id);
        final other = await second.read();
        expect(other.active.single.name, list.name);
        await second.addItems(other, [milk()]);
        await peer.synchronize();
        await owner.synchronize();
        final first = await r.read();
        final item = first.items(list.id).single;
        expect(item.q, 1250);
        await r.save(first, [removed(item)]);
        await owner.synchronize();
        await peer.synchronize();
        expect((await second.read()).items(list.id), isEmpty);
      } finally {
        await second.db.close();
      }
    },
  );
  test(
    'reassign custom category, favorite survives and currency move rejected',
    () async {
      final c = Entry.create('category', {'name': 'Breakfast', 'order': 20});
      await r.save(b, [c]);
      b = await r.read();
      final item = milk().withData({'cat': c.id});
      await r.addItems(b, [item]);
      b = await r.read();
      final f = b.all('template').single;
      await r.save(b, [
        f.withData({'favorite': true}),
      ]);
      b = await r.read();
      await r.deleteCategory(b, c, b.cats.first.id);
      b = await r.read();
      expect(b.items(list.id).single.s('cat'), b.cats.first.id);
      expect(b.all('template').single.yes('favorite'), true);
      final other = newList('USD groceries', 'USD');
      await expectLater(
        r.save(b, [
          other,
          b.get(item.id)!.withData({'list': other.id}),
        ]),
        throwsA(isA<Problem>()),
      );
      expect((await r.read()).get(other.id), isNull);
    },
  );
  test('invalid settings or foreign references cannot be restored', () async {
    final raw = jsonDecode(
      utf8.decode(await (await Archive.snapshot(r)).encode()),
    );
    raw['settings']['alerts'] = 'bad';
    await expectLater(
      Archive.decode(utf8.encode(jsonEncode(raw))),
      throwsA(isA<Problem>()),
    );
    raw['settings']['alerts'] = true;
    raw['homes'][b.home.id].add(
      milk().withData({'member': uuid.v4()}).encode(),
    );
    await expectLater(
      Archive.decode(utf8.encode(jsonEncode(raw))),
      throwsA(isA<Problem>()),
    );
    expect((await r.read()).active.single.name, list.name);
  });
}
