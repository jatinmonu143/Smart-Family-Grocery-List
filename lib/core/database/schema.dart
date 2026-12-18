import '../domain.dart';

import 'package:sqflite/sqflite.dart';

const shared = [
  'homes',
  'members',
  'categories',
  'lists',
  'items',
  'budgets',
  'expenses',
  'lines',
];
const personal = ['templates', 'reminders', 'notices'];
const backupTables = [...shared, ...personal, 'settings'];
const syncTables = ['connections', 'outbox', 'shadow'];
const schemaVersion = 2;
const common =
    "id TEXT PRIMARY KEY NOT NULL, updated TEXT NOT NULL, deleted INTEGER NOT NULL DEFAULT 0 CHECK(deleted IN (0,1))";
const base = "$common, hid TEXT NOT NULL REFERENCES homes(id)";
const names = "name TEXT NOT NULL CHECK(length(trim(name)) BETWEEN 1 AND 256)";
const prices =
    "qty INTEGER NOT NULL CHECK(qty BETWEEN 1 AND 9999999999), unit TEXT NOT NULL, price INTEGER NOT NULL CHECK(price BETWEEN 0 AND 999999999)";
const creation = [
  'CREATE TABLE settings(id TEXT PRIMARY KEY, value TEXT NOT NULL)',
  'CREATE TABLE homes($common, $names, currency TEXT NOT NULL)',
  "CREATE TABLE members($base, $names, role TEXT NOT NULL CHECK(role IN ('Owner','Editor','Viewer')), account TEXT, color INTEGER DEFAULT 0)",
  "CREATE TABLE categories($base, $names, icon INTEGER NOT NULL, color INTEGER NOT NULL, rank INTEGER NOT NULL, preset INTEGER DEFAULT 0)",
  "CREATE UNIQUE INDEX category_names ON categories(hid,name COLLATE NOCASE) WHERE deleted=0",
  "CREATE TABLE lists($base, $names, description TEXT, store TEXT, planned TEXT, status TEXT NOT NULL DEFAULT 'Active' CHECK(status IN ('Active','Completed','Archived')), currency TEXT NOT NULL, completed TEXT)",
  'CREATE TABLE items($base, $names, lid TEXT NOT NULL REFERENCES lists(id), category TEXT NOT NULL REFERENCES categories(id), $prices, actual INTEGER CHECK(actual BETWEEN 0 AND 999999999), notes TEXT, priority INTEGER DEFAULT 1, bought INTEGER DEFAULT 0, member TEXT REFERENCES members(id), purchased TEXT)',
  'CREATE TABLE templates($base, $names, category TEXT NOT NULL REFERENCES categories(id), $prices, currency TEXT NOT NULL, favorite INTEGER DEFAULT 0, uses INTEGER DEFAULT 0, UNIQUE(hid,name COLLATE NOCASE,currency))',
  'CREATE TABLE budgets($base, period TEXT NOT NULL, amount INTEGER NOT NULL CHECK(amount>0), warning INTEGER NOT NULL CHECK(warning BETWEEN 1 AND 100), currency TEXT NOT NULL, UNIQUE(hid,period,currency))',
  'CREATE TABLE expenses($base, $names, lid TEXT UNIQUE REFERENCES lists(id), listName TEXT, date TEXT NOT NULL, currency TEXT NOT NULL, member TEXT NOT NULL REFERENCES members(id), payer TEXT NOT NULL, method TEXT NOT NULL, notes TEXT, subtotal INTEGER NOT NULL CHECK(subtotal>=0), discount INTEGER NOT NULL DEFAULT 0 CHECK(discount>=0), extra INTEGER NOT NULL DEFAULT 0 CHECK(extra>=0), total INTEGER NOT NULL CHECK(total>=0 AND total=subtotal-discount+extra))',
  'CREATE TABLE lines($base, $names, expense TEXT NOT NULL REFERENCES expenses(id), item TEXT REFERENCES items(id), category TEXT NOT NULL, $prices, total INTEGER NOT NULL CHECK(total>=0))',
  'CREATE TABLE reminders($base, $names, lid TEXT REFERENCES lists(id), due TEXT NOT NULL, recurrence TEXT NOT NULL, enabled INTEGER DEFAULT 1, alarm INTEGER NOT NULL UNIQUE)',
  'CREATE TABLE notices($base, $names, kind TEXT NOT NULL, detail TEXT, route TEXT, seen INTEGER DEFAULT 0)',
  'CREATE INDEX list_status ON lists(hid,status,planned)',
  'CREATE INDEX items_by_list ON items(hid,lid,bought)',
  'CREATE INDEX item_category ON items(category)',
  'CREATE INDEX trips ON expenses(hid,currency,date)',
  'CREATE INDEX receipt ON lines(hid,expense)',
  'CREATE INDEX schedule ON reminders(hid,enabled,due)',
  'CREATE INDEX recent ON templates(hid,updated)',
  'CREATE INDEX family ON members(hid)',
  'CREATE INDEX inbox ON notices(hid,updated)',
];
const collaboration = [
  'CREATE TABLE connections(hid TEXT PRIMARY KEY REFERENCES homes(id), account TEXT NOT NULL, role TEXT NOT NULL, enabled INTEGER DEFAULT 1, cursor INTEGER DEFAULT 0, last TEXT)',
  'CREATE TABLE outbox(id TEXT PRIMARY KEY, hid TEXT NOT NULL REFERENCES homes(id), entity TEXT NOT NULL, target TEXT NOT NULL, retries INTEGER DEFAULT 0, created TEXT NOT NULL, UNIQUE(hid,entity,target))',
  'CREATE INDEX pending ON outbox(hid,created)',
  'CREATE TABLE shadow(hid TEXT NOT NULL REFERENCES homes(id), entity TEXT NOT NULL, target TEXT NOT NULL, body TEXT NOT NULL, revision INTEGER NOT NULL, PRIMARY KEY(hid,entity,target))',
];
Future<void> migrate(Database db, int old, int next) async {
  if (old < 1) {
    for (final sql in creation) {
      await db.execute(sql);
    }
  }
  if (old < 2 && next >= 2) {
    for (final sql in collaboration) {
      await db.execute(sql);
    }
  }
}

Future<Database> openStore(DatabaseFactory factory, String path) =>
    factory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: schemaVersion,
        onConfigure: (db) => db.execute('PRAGMA foreign_keys=ON'),
        onCreate: (db, v) => migrate(db, 0, v),
        onUpgrade: migrate,
      ),
    );

Future<void> checkRelationships(Transaction tx) async {
  for (final (table, column, target) in const [
    ('items', 'lid', 'lists'),
    ('items', 'member', 'members'),
    ('items', 'category', 'categories'),
    ('templates', 'category', 'categories'),
    ('reminders', 'lid', 'lists'),
    ('expenses', 'member', 'members'),
    ('expenses', 'lid', 'lists'),
    ('lines', 'expense', 'expenses'),
    ('lines', 'item', 'items'),
  ]) {
    require(
      (await tx.rawQuery(
        'SELECT 1 FROM $table a JOIN $target b ON a.$column=b.id WHERE a.hid<>b.hid LIMIT 1',
      )).isEmpty,
      'Invalid household relationship.',
    );
  }
}

void validateImported(String table, Data row) {
  const invalid = 'Invalid record in imported data.';
  if (table == 'settings') {
    if (row.id == 'format') {
      require(
        [
          'd MMM yyyy',
          'dd/MM/yyyy',
          'MM/dd/yyyy',
          'yyyy-MM-dd',
        ].contains(row['value']),
        invalid,
      );
    }
    return;
  }
  require(
    row.id.isNotEmpty && DateTime.tryParse(row.s('updated')) != null,
    invalid,
  );
  if (row.containsKey('currency')) {
    require(currencies.contains(row['currency']), invalid);
  }
  if (row.s('planned').isNotEmpty) {
    require(DateTime.tryParse(row.s('planned')) != null, invalid);
  }
  if (table == 'expenses') {
    final date = DateTime.tryParse(row.s('date'));
    require(
      date != null &&
          day(date) == row['date'] &&
          methods.contains(row['method']),
      invalid,
    );
  }
  if (['items', 'lines', 'templates'].contains(table)) {
    require(units.contains(row['unit']), invalid);
    final n = lineTotal(row.i('qty'), row.i('price'));
    if (table == 'lines') require(n == row.i('total'), invalid);
  }
}
