import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';

import '../../core/domain.dart';
import '../../core/database/repository.dart';
import '../../core/database/schema.dart';

const format = 'family-grocery-v2';
Future<SecretKey> derive(String password, List<int> salt) => Pbkdf2(
  macAlgorithm: Hmac.sha256(),
  iterations: 600000,
  bits: 256,
).deriveKeyFromPassword(password: password, nonce: salt);
Future<Uint8List> encodeArchive((Data, String) input) async {
  final (data, password) = input;
  final plain = utf8.encode(jsonEncode(data));
  if (password.isEmpty) return plain;
  final random = Random.secure();
  final salt = List.generate(16, (_) => random.nextInt(256));
  final box = await AesGcm.with256bits().encrypt(
    plain,
    secretKey: await derive(password, salt),
  );
  return utf8.encode(
    jsonEncode({
      'salt': base64Encode(salt),
      'encrypted': base64Encode(box.concatenation()),
    }),
  );
}

Future<Data> decodeArchive((Uint8List, String) input) async {
  try {
    Data doc = jsonDecode(utf8.decode(input.$1));
    if (doc.containsKey('encrypted')) {
      final cipher = SecretBox.fromConcatenation(
        base64Decode(doc['encrypted']),
        nonceLength: 12,
        macLength: 16,
      );
      doc = jsonDecode(
        utf8.decode(
          await AesGcm.with256bits().decrypt(
            cipher,
            secretKey: await derive(input.$2, base64Decode(doc['salt'])),
          ),
        ),
      );
    }
    require(
      doc['format'] == format && doc['schema'] == schemaVersion,
      'This backup version is incompatible.',
    );
    for (final t in backupTables) {
      require(doc[t] is List, 'Missing backup data.');
    }
    return doc;
  } on Problem {
    rethrow;
  } catch (_) {
    throw const Problem('Invalid backup or incorrect password.');
  }
}

class _Preview implements Exception {}

class Archive {
  final GroceryStore repo;
  Archive(this.repo);
  Future<Uint8List> create([String password = '']) async {
    final doc = await repo.db.transaction(
      (tx) async => {
        'format': format,
        'schema': schemaVersion,
        'date': stamp,
        for (final t in backupTables) t: await tx.query(t),
      },
    );
    return compute(encodeArchive, (doc, password));
  }

  Future<void> restore(Data doc, {bool preview = true}) async {
    try {
      await repo.db.transaction((tx) async {
        for (final table in [...syncTables, ...backupTables.reversed]) {
          await tx.delete(table);
        }
        for (final t in backupTables) {
          final columns = (await tx.rawQuery('PRAGMA table_info($t)'))
              .map((e) => e.name)
              .toSet();
          final batch = tx.batch();
          for (final raw in doc[t]) {
            final row = Data.from(raw);
            require(
              row.keys.toSet().containsAll(columns) &&
                  columns.containsAll(row.keys),
              'Backup columns are incompatible.',
            );
            if (t == 'members') row['account'] = null;
            if (t == 'reminders') {
              require(
                DateTime.tryParse(row.s('due')) != null &&
                    recurrence.contains(row['recurrence']),
                'Invalid reminder.',
              );
            }
            validateImported(t, row);
            batch.insert(t, row);
          }
          await batch.commit(noResult: true);
        }
        require(
          (await tx.rawQuery('PRAGMA foreign_key_check')).isEmpty,
          'Broken record relationships.',
        );
        await checkRelationships(tx);
        require(
          (await tx.rawQuery(
            "SELECT id FROM homes WHERE id=(SELECT value FROM settings WHERE id='home')",
          )).isNotEmpty,
          'Missing household.',
        );
        require(
          (await tx.rawQuery(
            'SELECT 1 FROM expenses e WHERE subtotal<>(SELECT COALESCE(SUM(total),0) FROM lines WHERE expense=e.id AND deleted=0) LIMIT 1',
          )).isEmpty,
          'Receipt totals do not match.',
        );
        if (preview) throw _Preview();
      });
      if (!preview) await repo.load();
    } on _Preview {
      return;
    } on DatabaseException {
      throw const Problem(
        'This backup contains inconsistent records. No data changed.',
      );
    }
  }
}
