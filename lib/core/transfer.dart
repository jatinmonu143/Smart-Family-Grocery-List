import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:csv/csv.dart';

import 'database.dart';
import 'domain.dart';
import 'repository.dart';

String listText(Entry l, List<Entry> items, String mode) => [
  '${l.name} · static copy',
  for (final i in items)
    '${mode == "plain"
        ? "•"
        : i.done
        ? "☑"
        : "☐"} ${i.name} · ${i.amount}',
  if (mode == 'all')
    'Estimated total · ${money(items.sum((i) => i.estimate), l.currency)} ${l.currency}',
].join('\n');
String receiptText(Entry t) => [
  t.name,
  t.s('date'),
  t.s('source'),
  for (final l in t.lines)
    '${l["name"]} · ${decimal(l["q"], 3)} ${l["unit"]} × ${money(l["price"], t.currency)}',
  'Discount ${money(t.n("discount"), t.currency)}',
  'Charges ${money(t.n("extra"), t.currency)}',
  'Total ${money(t.n("total"), t.currency)} ${t.currency} · ${t.s("method")}',
  t.s('notes'),
].join('\n');

String csvSafe(String s) => RegExp(r'^[\s]*[=+@-]').hasMatch(s) ? "'$s" : s;
const header = ['name', 'quantity', 'unit', 'price', 'category', 'currency'];
String listCsv(Book b, String id) => const ListToCsvConverter().convert([
  header,
  for (final i in b.items(id))
    [
      csvSafe(i.name),
      decimal(i.q, 3),
      i.s('unit'),
      decimal(i.n('price')),
      csvSafe(b.label(i.s('cat'))),
      i.currency,
    ],
]);
String expenseCsv(Book b, List<Entry> trips) =>
    const ListToCsvConverter().convert([
      [
        'date',
        'store',
        'member',
        'method',
        'currency',
        'total',
        'discount',
        'charges',
        'list',
        'items',
      ],
      for (final e in trips)
        [
          e.s('date'),
          csvSafe(e.name),
          csvSafe(b.label(e.s('member'))),
          e.s('method'),
          e.currency,
          decimal(e.n('total')),
          decimal(e.n('discount')),
          decimal(e.n('extra')),
          csvSafe(e.s('source')),
          csvSafe(e.lines.map((l) => l['name']).join(', ')),
        ],
    ]);
List<Entry> parseCsv(Book b, String input, Entry list) {
  final rows = const CsvToListConverter(
    shouldParseNumbers: false,
    allowInvalid: false,
    eol: '\n',
  ).convert(input.replaceAll('\r\n', '\n').trim());
  require(
    rows.length > 1 && rows.first.join(',') == header.join(','),
    'Use the columns ${header.join(", ")} with at least one row.',
  );
  require(rows.length <= 5001, 'Import up to 5,000 rows at once.');
  final items = <Entry>[];
  for (final (i, row) in rows.skip(1).indexed) {
    try {
      require(
        row.length == 6 && row[5] == list.currency,
        'Use six columns and ${list.currency} prices.',
      );
      final c = b.cats
          .where((e) => e.name.toLowerCase() == row[4].toString().toLowerCase())
          .firstOrNull;
      require(c != null, 'Unknown category.');
      final item = newItem(
        list,
        row[0],
        c!.id,
        quantity(row[1]),
        row[2],
        fixed(row[3]),
      );
      item.validate();
      items.add(item);
    } on Problem catch (e) {
      throw Problem('Row ${i + 2} · ${e.message}');
    }
  }
  return items;
}

class Archive {
  final Data preferences;
  final Map<String, List<Entry>> households;
  Archive(this.preferences, this.households);
  int get count => households.values.sum((l) => l.length);
  static Future<Archive> snapshot(Repository r) => r.db.transaction((tx) async {
    final b = await r.read(tx);
    return Archive(b.prefs, {
      for (final h in b.homes) h.id: await r.rows(tx, 'house=?', [h.id]),
    });
  });
  static Future<SecretKey> derive(String password, List<int> salt) => Pbkdf2(
    macAlgorithm: Hmac.sha256(),
    iterations: 210000,
    bits: 256,
  ).deriveKeyFromPassword(password: password, nonce: salt);
  Future<Uint8List> encode([String password = '']) =>
      Isolate.run(() => _encode(password));
  Future<Uint8List> _encode(String password) async {
    final json = utf8.encode(
      jsonEncode({
        'format': 'smart-family',
        'version': 1,
        'schema': schema,
        'created': stamp(),
        'settings': preferences,
        'homes': {
          for (final h in households.entries)
            h.key: h.value.map((e) => e.encode()).toList(),
        },
      }),
    );
    if (password.isEmpty) return json;
    require(
      password.length >= 8,
      'Choose a backup password of at least eight characters.',
    );
    final aes = AesGcm.with256bits();
    final salt = await (await aes.newSecretKey()).extractBytes();
    final box = await aes.encrypt(
      json,
      secretKey: await derive(password, salt),
    );
    return utf8.encode(
      jsonEncode({
        'protected': 1,
        'salt': base64Encode(salt),
        'box': base64Encode(box.concatenation()),
      }),
    );
  }

  static Future<Archive> decode(List<int> bytes, [String password = '']) =>
      Isolate.run(() => _decode(bytes, password));
  static Future<Archive> _decode(List<int> bytes, String password) async {
    try {
      Data raw = jsonDecode(utf8.decode(bytes));
      if (raw['protected'] == 1) {
        require(password.isNotEmpty, 'Enter the backup password first.');
        final box = SecretBox.fromConcatenation(
          base64Decode(raw['box']),
          nonceLength: 12,
          macLength: 16,
        );
        raw = jsonDecode(
          utf8.decode(
            await AesGcm.with256bits().decrypt(
              box,
              secretKey: await derive(password, base64Decode(raw['salt'])),
            ),
          ),
        );
      }
      require(
        raw['format'] == 'smart-family' &&
            raw['version'] == 1 &&
            raw['schema'] == schema,
        'Unsupported backup version.',
      );
      final houses = <String, List<Entry>>{};
      final ids = <String>{};
      for (final h in (raw['homes'] as Data).entries) {
        final entries = (h.value as List).map((e) => Entry.decode(e)).toList();
        for (final e in entries) {
          require(ids.add(e.id), 'Duplicate record in backup.');
          require(
            e.kind != 'home' || e.id == h.key,
            'Unexpected household record.',
          );
        }
        validateGraph({for (final e in entries) e.id: e}, h.key);
        houses[h.key] = entries;
      }
      final settings = raw['settings'] as Data;
      require(
        houses.containsKey(settings['current']),
        'Missing active household.',
      );
      const toggles = {
        'group',
        'prices',
        'purchased',
        'awake',
        'reminders',
        'alerts',
        'familyAlerts',
      };
      const lists = <String, List<String>>{
        'theme': ['Light', 'Dark', 'System'],
        'date': ['d MMM yyyy', 'dd/MM/yyyy', 'MM/dd/yyyy', 'yyyy-MM-dd'],
        'unit': units,
        'sort': ['Recent', 'Name', 'Planned date'],
      };
      for (final p in settings.entries) {
        final options = lists[p.key];
        require(
          toggles.contains(p.key)
              ? p.value is bool
              : p.value is String &&
                    (options == null || options.contains(p.value)),
          'Invalid settings.',
        );
      }
      return Archive(settings, houses);
    } on Problem {
      rethrow;
    } on Object {
      throw const Problem('Invalid backup or incorrect password.');
    }
  }

  Future<void> restore(Repository r) async {
    await r.db.transaction((tx) async {
      await r.reset(tx);
      for (final p in preferences.entries) {
        await r.preference(p.key, p.value, tx);
      }
      for (final house in households.entries) {
        for (final e in house.value) {
          final copy = e.kind == 'member'
              ? e.withData({'account': ''})
              : e.kind == 'notice'
              ? e.withData({'send': false})
              : e;
          await r.put(tx, house.key, copy);
        }
      }
    });
    r.updated();
  }
}
