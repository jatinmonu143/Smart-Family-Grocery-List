import 'dart:convert';

import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';

import 'domain.dart';

const schema = 2;
Future<Database> openStore({
  DatabaseFactory? factory,
  String? file,
  int version = schema,
  bool independent = false,
}) async {
  final f = factory ?? databaseFactory;
  return f.openDatabase(
    file ?? path.join(await f.getDatabasesPath(), 'groceries.db'),
    options: OpenDatabaseOptions(
      version: version,
      singleInstance: !independent,
      onConfigure: (db) => db.execute('PRAGMA foreign_keys=ON'),
      onCreate: (db, v) => migrate(db, 0, v),
      onUpgrade: migrate,
    ),
  );
}

Future<void> migrate(Database db, int old, int target) async {
  if (old < 1) {
    await db.execute(
      'CREATE TABLE prefs(key TEXT PRIMARY KEY,value TEXT NOT NULL)',
    );
    await db.execute('''CREATE TABLE records(
 id TEXT PRIMARY KEY, house TEXT NOT NULL REFERENCES records(id) DEFERRABLE INITIALLY DEFERRED,
 kind TEXT NOT NULL, data TEXT NOT NULL, deleted INTEGER NOT NULL,
 parent TEXT REFERENCES records(id) DEFERRABLE INITIALLY DEFERRED,
 category TEXT REFERENCES records(id) DEFERRABLE INITIALLY DEFERRED,
 member TEXT REFERENCES records(id) DEFERRABLE INITIALLY DEFERRED,
 name TEXT, status TEXT, date TEXT, currency TEXT, amount INTEGER, quantity INTEGER,
 created TEXT NOT NULL, updated TEXT NOT NULL)''');
    for (final key in [
      'kind,deleted',
      'parent,status',
      'category',
      'member',
      'status',
      'date',
      'name COLLATE NOCASE',
    ]) {
      await db.execute(
        'CREATE INDEX idx_${key.split(RegExp("[, ]")).first} ON records(house,$key)',
      );
    }
    await db.execute(
      "CREATE UNIQUE INDEX budget_month ON records(house,date,currency) WHERE kind='budget' AND deleted=0",
    );
    await db.execute(
      "CREATE UNIQUE INDEX one_checkout ON records(parent) WHERE kind='trip' AND parent IS NOT NULL",
    );
    await db.execute(
      "CREATE UNIQUE INDEX category_name ON records(house,name COLLATE NOCASE) WHERE kind='category' AND deleted=0",
    );
  }
  if (old < 2 && target >= 2) {
    await db.execute(
      'CREATE TABLE links(house TEXT PRIMARY KEY REFERENCES records(id),account TEXT NOT NULL,role TEXT NOT NULL,cursor INTEGER DEFAULT 0,enabled INTEGER DEFAULT 1,lastSync TEXT,retries INTEGER DEFAULT 0,batch TEXT)',
    );
    await db.execute(
      'CREATE TABLE shadow(id TEXT PRIMARY KEY,house TEXT NOT NULL REFERENCES links(house) ON DELETE CASCADE,data TEXT NOT NULL)',
    );
    await db.execute(
      'CREATE TABLE outbox(id TEXT PRIMARY KEY REFERENCES records(id),house TEXT NOT NULL REFERENCES links(house) ON DELETE CASCADE,token TEXT NOT NULL)',
    );
    await db.execute('CREATE INDEX pending ON outbox(house)');
  }
}

Entry decodeRow(Map<String, Object?> r) => Entry(
  r['kind'] as String,
  r['id'] as String,
  jsonDecode(r['data'] as String),
);
String? refId(String id) => id.isEmpty ? null : id;

class Store {
  final Database db;
  Store(this.db);
  Future<List<Entry>> rows(
    DatabaseExecutor tx,
    String where, [
    List<Object?> args = const [],
  ]) async => (await tx.query(
    'records',
    where: where,
    whereArgs: args,
    orderBy: 'updated DESC, rowid DESC',
  )).map(decodeRow).toList();
  Future<Book> read([DatabaseExecutor? source, String? house]) async {
    final tx = source ?? db;
    final prefs = {
      for (final p in await tx.query('prefs'))
        p['key'] as String: jsonDecode(p['value'] as String),
    };
    final homes = await rows(tx, "kind='home' AND deleted=0");
    final id = house ?? prefs['current'] ?? homes.firstOrNull?.id;
    if (id == null) return Book({}, prefs, homes, {}, 0);
    if (house != null) prefs['current'] = house;
    final records = await rows(tx, 'house=?', [id]);
    final link =
        (await tx.query(
          'links',
          where: 'house=?',
          whereArgs: [id],
        )).firstOrNull ??
        {};
    final count = Sqflite.firstIntValue(
      await tx.rawQuery('SELECT count(*) FROM outbox WHERE house=?', [id]),
    )!;
    return Book({for (final e in records) e.id: e}, prefs, homes, link, count);
  }

  Future<void> preference(
    String key,
    dynamic value, [
    DatabaseExecutor? tx,
  ]) async {
    await (tx ?? db).insert('prefs', {
      'key': key,
      'value': jsonEncode(value),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> put(
    DatabaseExecutor tx,
    String house,
    Entry e, {
    bool queue = false,
  }) async {
    e.validate();
    require((e.kind == 'home') == (house == e.id), 'Household mismatch.');
    final now = stamp();
    final values = <String, Object?>{
      'house': house,
      'kind': e.kind,
      'data': jsonEncode(e.fields),
      'deleted': e.deleted ? 1 : 0,
      'name': e.name,
      'status': e.kind == 'item'
          ? (e.done ? 'done' : 'pending')
          : e.s('status'),
      'date': e.s('date', e.s('month', e.s('start'))),
      'currency': e.currency,
      'amount': e.fields['total'] ?? e.fields['price'] ?? e.fields['limit'],
      'quantity': e.fields['q'],
      'parent': refId(e.s('list')),
      'category': refId(e.s('cat')),
      'member': refId(e.s('member')),
      'updated': now,
    };
    final count = await tx.update(
      'records',
      values,
      where: 'id=? AND house=? AND kind=?',
      whereArgs: [e.id, house, e.kind],
    );
    if (count == 0) {
      await tx.insert('records', {'id': e.id, 'created': now, ...values});
    }
    if (queue && sharedKinds.contains(e.kind)) {
      await tx.insert('outbox', {
        'house': house,
        'id': e.id,
        'token': uuid.v4(),
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    }
  }

  Future<void> reset(DatabaseExecutor tx) async {
    for (final table in ['links', 'records', 'prefs']) {
      await tx.delete(table);
    }
  }
}

void validateGraph(Map<String, Entry> records, String house) {
  require(
    records[house]?.kind == 'home' && !records[house]!.deleted,
    'Household missing.',
  );
  for (final r in records.values) {
    r.validate();
    require(
      (r.kind == 'home') == (r.id == house),
      'Unexpected household record.',
    );
    if (r.kind == 'item') {
      require(
        records[r.s('list')]?.currency == r.currency,
        'Item currency differs from its list.',
      );
    }
    if (r.kind == 'trip' && r.s('list').isNotEmpty) {
      require(
        records[r.s('list')]?.currency == r.currency,
        'Receipt currency differs from its list.',
      );
    }
    for (final pair in {
      'cat': 'category',
      'list': 'list',
      'member': 'member',
    }.entries) {
      final id = r.s(pair.key);
      if (id.isNotEmpty) {
        require(
          records[id]?.kind == pair.value,
          'A linked ${pair.value} is missing.',
        );
      }
    }
    if (r.kind == 'item' && !r.deleted) {
      require(
        r.s('list').isNotEmpty && r.s('cat').isNotEmpty,
        'Items need a list and category.',
      );
    }
  }
  require(
    records.values.any((e) => !e.deleted && e.kind == 'category') &&
        records.values.any((e) => !e.deleted && e.kind == 'member'),
    'Missing household setup.',
  );
}
