import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import 'package:sqflite/sqflite.dart';

import '../domain.dart';
import 'schema.dart';

class GroceryStore extends ChangeNotifier {
  final Database db;
  GroceryStore(this.db);
  final Map<String, Rows> _cache = {};
  Map<String, String> prefs = {};
  String get hid => pref('home', '');
  String pref(String key, [String fallback = '']) => prefs[key] ?? fallback;
  bool flag(String key, [bool fallback = true]) =>
      pref(key, fallback ? '1' : '0') == '1';
  Rows rows(String table) => _cache[table] ?? [];
  Rows get homes => rows('homes');
  Data get home => homes.byId(hid);
  Data get link => rows('connections').firstOrNull ?? {};
  bool get owner => link.isEmpty || link.s('role') == 'Owner';
  bool get editor => owner || link.s('role') == 'Editor';
  String get currency =>
      home.s('currency').isEmpty ? 'INR' : home.s('currency');
  String cash(int value, [String? code]) => money(value, code ?? currency);
  String date(String? raw) => raw == null || raw.isEmpty
      ? ''
      : DateFormat(pref('format', 'd MMM yyyy'))
            .format(DateTime.parse(raw).toLocal());
  Rows get members => rows('members');
  Rows get cats => rows('categories');
  Rows get lists => rows('lists');
  Rows get active => lists.where((e) => e['status'] == 'Active').toList();
  // Rebuild just the affected lookup when a transaction commits. Rendering a
  // receipt or list card then visits only that record's children.
  Map<String, Rows> _byList = {}, _byExpense = {}, _byPeriod = {};
  Map<String, Rows> _group(Rows source, String Function(Data) key) {
    final index = <String, Rows>{};
    for (final row in source) {
      (index[key(row)] ??= []).add(row);
    }
    return index;
  }

  Rows get items => lists.expand((l) => contents(l.id)).toList();
  Rows contents(String id) => _byList[id] ?? const [];
  Rows get expenses => rows('expenses');
  Rows receipt(String id) => _byExpense[id] ?? const [];
  Rows trips(DateTime d, [String? code]) =>
      _byPeriod['${code ?? currency}:${month(d)}'] ?? const [];
  Data budget(DateTime d, [String? code]) =>
      rows('budgets')
          .where(
            (b) =>
                b['period'] == month(d) && b['currency'] == (code ?? currency),
          )
          .firstOrNull ??
      {};
  Balance balance(DateTime d, [String? code]) {
    final b = budget(d, code);
    return Balance(
      b.i('amount'),
      trips(d, code).sum((e) => e.i('total')),
      b['warning'] ?? 80,
    );
  }

  Future<void> load([Set<String>? changed]) async {
    final fresh = <String, Rows>{};
    final settings = await db.query('settings');
    final options = {for (final r in settings) r.s('id'): r.s('value')};
    final scope = options['home'] ?? '';
    final batch = db.batch();
    final keys = <String>[];
    for (final t in [...shared, ...personal, 'connections', 'outbox']) {
      if (scope == hid &&
          changed != null &&
          !changed.contains(t) &&
          !syncTables.contains(t)) {
        continue;
      }
      keys.add(t);
      final scoped = t != 'homes';
      batch.query(
        t,
        where: scoped
            ? 'hid=?${syncTables.contains(t) ? "" : " AND deleted=0"}'
            : 'deleted=0',
        whereArgs: scoped ? [scope] : null,
        orderBy:
            const {
              'categories': 'rank',
              'expenses': 'date DESC,updated DESC',
              'reminders': 'due',
              'members': 'role DESC',
              'connections': 'hid',
              'outbox': 'created',
            }[t] ??
            'updated DESC',
      );
    }
    final result = await batch.commit(noResult: false);
    for (int i = 0; i < keys.length; i++) {
      fresh[keys[i]] = (result[i] as List).cast<Data>();
    }
    prefs = options;
    _cache.addAll(fresh);
    if (fresh.containsKey('items')) {
      _byList = _group(rows('items'), (i) => i.s('lid'));
    }
    if (fresh.containsKey('lines')) {
      _byExpense = _group(rows('lines'), (i) => i.s('expense'));
    }
    if (fresh.containsKey('expenses')) {
      _byPeriod = _group(
        expenses,
        (e) => '${e.s("currency")}:${e.s("date").substring(0, 7)}',
      );
    }
    notifyListeners();
  }

  Future<void> settings(Map<String, String> values) async {
    final b = db.batch();
    values.forEach(
      (k, v) => b.insert('settings', {
        'id': k,
        'value': v,
      }, conflictAlgorithm: ConflictAlgorithm.replace),
    );
    await b.commit(noResult: true);
    await load({});
  }

  Future<void> createHome(
    String user,
    String name,
    String code,
    int limit,
  ) async {
    final id = uid();
    await db.transaction((txn) async {
      final w = Writer(txn, id, {}, true);
      await w.put('homes', {'id': id, 'name': name, 'currency': code});
      await w.put('members', {'name': user, 'role': 'Owner'});
      for (final (i, c) in categories.indexed) {
        await w.put('categories', {
          'name': c,
          'rank': i,
          'icon': i,
          'color': i,
          'preset': 1,
        });
      }
      if (limit > 0) {
        await w.put('budgets', {
          'amount': limit,
          'currency': code,
          'warning': 80,
          'period': month(DateTime.now()),
        });
      }
      for (final e in {'home': id, 'user': user}.entries) {
        await txn.insert('settings', {
          'id': e.key,
          'value': e.value,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
    });
    await load();
  }

  Future<T> write<T>(Future<T> Function(Writer) action) async {
    final scope = hid;
    late Writer w;
    final result = await db.transaction((txn) async {
      final connection =
          (await txn.query(
            'connections',
            where: 'hid=?',
            whereArgs: [scope],
          )).firstOrNull ??
          {};
      w = Writer(txn, scope, connection, false);
      return action(w);
    });
    if (scope == hid) await load(w.changed);
    return result;
  }

  Future<String> save(String t, Data row) => write((w) => w.put(t, row));
  Future<void> trash(String t, Data row, {bool undo = false}) =>
      write((w) async {
        await w.put(t, {'id': row.id, 'deleted': undo ? 0 : 1});
        if (t == 'lists' && !undo) {
          await w.stopReminders(row.id);
        }
      });
  Future<void> setBudget(DateTime d, int limit, int warning) {
    final old = budget(d);
    return save('budgets', {
      ...old,
      'period': month(d),
      'amount': limit,
      'currency': currency,
      'warning': warning,
    }).then((_) {});
  }

  Future<void> saveItem(Data item, {bool remember = true}) =>
      write((w) => w.item(item, remember: remember));
  Future<void> bulk(Rows selected, Data changes) => write((w) async {
    for (final item in selected) {
      await w.put('items', {'id': item.id, ...changes});
    }
  });
  Future<String> copyList(Data list, Rows source, {bool history = false}) =>
      write((w) async {
        final id = await w.put('lists', {
          'name':
              '${history ? list["listName"] ?? list.name : list.name} · Copy',
          'currency': list['currency'],
          'store': history ? list.name : list['store'],
        });
        for (final item in source) {
          await w.put('items', {
            'lid': id,
            'name': item.name,
            'qty': item.i('qty'),
            'unit': item['unit'],
            'price': item.i('price'),
            'category': history
                ? (cats.where((c) => c.name == item['category']).firstOrNull ??
                          cats.last)
                      .id
                : item['category'],
            'member': item['member'],
            'priority': item['priority'] ?? 1,
            'notes': item['notes'],
          });
        }
        return id;
      });
  Future<void> reassign(Data category, String next) => write((w) async {
    require(
      category.i('preset') == 0 &&
          next != category.id &&
          cats.byId(next).isNotEmpty,
      'Choose another category.',
    );
    for (final t in ['items', 'templates']) {
      for (final r in rows(t).where((i) => i['category'] == category.id)) {
        await w.put(t, {'id': r.id, 'category': next});
      }
    }
    await w.put('categories', {'id': category.id, 'deleted': 1});
  });
  Future<void> memberRemove(Data m) => write((w) async {
    require(m['role'] != 'Owner', 'Transfer ownership first.');
    for (final i in rows('items').where((i) => i['member'] == m.id)) {
      await w.put('items', {'id': i.id, 'member': null});
    }
    await w.put('members', {'id': m.id, 'deleted': 1});
  });
  Future<void> manualExpense(Data data, Data? category) => write((w) async {
    final id = await w.put('expenses', data);
    if (data['lid'] == null) {
      final old = receipt(id).firstOrNull;
      await w.put('lines', {
        if (old != null) 'id': old.id,
        'expense': id,
        'name': data.name,
        'category': category!.name,
        'qty': 1000,
        'unit': 'pcs',
        'price': data.i('total'),
        'total': data.i('total'),
      });
    }
  });
  Future<String> checkout(
    Data list,
    Data details,
    Map<String, int> prices,
    String? moveTo,
    Rows reviewed,
  ) => write((w) async {
    final live = await w.get('lists', list.id);
    require(
      live['status'] == 'Active' && live.i('deleted') == 0,
      'This list is no longer active.',
    );
    final all = await w.tx.query(
      'items',
      where: 'hid=? AND lid=? AND deleted=0',
      whereArgs: [hid, list.id],
    );
    require(
      all.length == reviewed.length &&
          all.every((i) => reviewed.byId(i.id)['updated'] == i['updated']),
      'The list changed. Please review it again.',
    );
    final purchased = all.where((i) => i.bought);
    require(
      purchased.isNotEmpty && purchased.every((i) => prices[i.id] != null),
      'Enter the actual price of every purchased item.',
    );
    final subtotal = purchased.sum((i) => lineTotal(i.i('qty'), prices[i.id]!));
    final total = payable(subtotal, details.i('discount'), details.i('extra'));
    final expense = await w.put('expenses', {
      ...details,
      'subtotal': subtotal,
      'total': total,
      'currency': live['currency'],
      'listName': live.name,
      'lid': list.id,
    });
    String? target = moveTo;
    if (purchased.length != all.length) {
      target ??= await w.put('lists', {
        'name': '${live.name} · Remaining',
        'currency': live['currency'],
        'store': live['store'],
      });
      final dest = await w.get('lists', target);
      require(
        target != list.id &&
            dest['status'] == 'Active' &&
            dest.i('deleted') == 0 &&
            dest['currency'] == live['currency'],
        'Choose an active list in the same currency.',
      );
    }
    for (final item in all) {
      if (!item.bought) {
        await w.put('items', {'id': item.id, 'lid': target});
        continue;
      }
      final price = prices[item.id]!;
      final cat = await w.get('categories', item.s('category'));
      await w.put('lines', {
        'expense': expense,
        'item': item.id,
        'name': item.name,
        'category': cat.name,
        'qty': item.i('qty'),
        'unit': item['unit'],
        'price': price,
        'total': lineTotal(item.i('qty'), price),
      });
      await w.put('items', {'id': item.id, 'actual': price});
      await w.remember(
        {...item, 'price': price},
        live.s('currency'),
        purchased: true,
      );
    }
    await w.put('lists', {
      'id': list.id,
      'status': 'Completed',
      'completed': stamp,
    });
    await w.stopReminders(list.id);
    return expense;
  });
  Future<void> clear() async {
    await db.transaction((txn) async {
      for (final t in [...syncTables, ...backupTables.reversed]) {
        await txn.delete(t);
      }
    });
    await load();
  }
}

class Writer {
  final Transaction tx;
  final String hid;
  final Data link;
  final bool creating;
  final changed = <String>{};
  Writer(this.tx, this.hid, this.link, this.creating);
  Future<Data> get(String t, String id) async {
    final row = (await tx.query(t, where: 'id=?', whereArgs: [id])).firstOrNull;
    require(
      row != null && (t == 'homes' ? id : row['hid']) == hid,
      'This record is unavailable.',
    );
    return row!;
  }

  Future<String> put(String t, Data input) async {
    require(backupTables.contains(t) && t != 'settings', 'Unknown record.');
    final remote = link.isNotEmpty && shared.contains(t);
    require(
      !remote || permitted(link.s('role'), t),
      'Your household role does not allow this change.',
    );
    final id = input['id'] ?? uid();
    final data = {...input, 'updated': stamp};
    if (input['id'] == null || creating && t == 'homes') {
      await tx.insert(t, {...data, 'id': id, if (t != 'homes') 'hid': hid});
    } else {
      await get(t, id);
      await tx.update(t, data, where: 'id=?', whereArgs: [id]);
    }
    changed.add(t);
    if (remote) {
      await tx.insert('outbox', {
        'id': uid(),
        'hid': hid,
        'entity': t,
        'target': id,
        'created': stamp,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    }
    return id;
  }

  Future<void> stopReminders(String list) async {
    await tx.update(
      'reminders',
      {'enabled': 0},
      where: 'lid=? AND hid=?',
      whereArgs: [list, hid],
    );
    changed.add('reminders');
  }

  Future<void> item(Data data, {bool remember = true}) async {
    final list = await get('lists', data.s('lid'));
    require(
      list['status'] == 'Active' && list.i('deleted') == 0,
      'Choose an active list.',
    );
    require(
      (await get('categories', data.s('category'))).i('deleted') == 0,
      'Select an available category.',
    );
    await put('items', data);
    if (remember) await this.remember(data, list.s('currency'));
  }

  Future<void> remember(
    Data item,
    String code, {
    bool purchased = false,
  }) async {
    final old =
        (await tx.query(
          'templates',
          where: 'hid=? AND name=? COLLATE NOCASE AND currency=?',
          whereArgs: [hid, item.name, code],
        )).firstOrNull ??
        {};
    await put('templates', {
      ...old,
      'name': item.name,
      'category': item['category'],
      'price': item.i('price'),
      'qty': item.i('qty'),
      'unit': item['unit'],
      'currency': code,
      'uses': old.i('uses') + (purchased ? 1 : 0),
    });
  }
}
