import 'dart:async';

import 'package:collection/collection.dart';
import 'package:sqflite/sqflite.dart';

import 'domain.dart';
import 'database.dart';

class Repository extends Store {
  Repository(super.db);
  final changes = StreamController<void>.broadcast(sync: true);
  void updated() => changes.add(null);
  Future<void> set(String key, dynamic value) async {
    await preference(key, value);
    updated();
  }

  Future<void> setup(
    String user,
    String name,
    String currency,
    int limit,
  ) async {
    final h = Entry.create('home', {
      'name': requiredText(name),
      'currency': currency,
    });
    await db.transaction((tx) async {
      await put(tx, h.id, h);
      await preference('current', h.id, tx);
      await put(
        tx,
        h.id,
        Entry.create('member', {
          'name': requiredText(user),
          'role': 'Owner',
          'self': true,
        }),
      );
      for (final (i, c) in categories.indexed) {
        await put(
          tx,
          h.id,
          Entry.create('category', {
            'name': c,
            'icon': i,
            'color': i,
            'order': i,
            'default': true,
          }),
        );
      }
      if (limit > 0) {
        await put(
          tx,
          h.id,
          budgetFor(h.id, DateTime.now(), currency, limit, 80),
        );
      }
    });
    updated();
  }

  Future<void> resetLocal() async {
    await db.transaction(reset);
    updated();
  }

  Future<void> save(Book b, Iterable<Entry> updates) async {
    final edits = {for (final e in updates) e.id: e};
    if (edits.isEmpty) return;
    await db.transaction((tx) async {
      final fresh = await read(tx);
      require(
        fresh.ready && fresh.home.id == b.home.id,
        'Household changed. Reopen this page.',
      );
      final records = {...fresh.records, ...edits};
      for (final e in edits.values) {
        require(
          fresh.allows(e.kind),
          'Your household role cannot make this change.',
        );
        final before = b.records[e.id], actual = fresh.records[e.id];
        require(
          const DeepCollectionEquality().equals(actual?.fields, before?.fields),
          'This record changed. Reopen it and try again.',
        );
        if (e.kind == 'item') {
          require(
            (fresh.get(e.s('list')) ?? records[e.s('list')])?.s('status') ==
                'Active',
            'This shopping list is closed.',
          );
          require(
            records[e.s('list')]?.currency == e.currency,
            'Move items within the same currency.',
          );
          if (!e.deleted) {
            require(
              records[e.s('cat')]?.deleted == false,
              'Choose a current category.',
            );
          }
        }
        if (e.kind == 'trip' && before == null && e.s('list').isNotEmpty) {
          final id = e.s('list');
          require(
            fresh.get(id)?.s('status') == 'Active' &&
                const DeepCollectionEquality().equals(
                  {for (final i in b.items(id)) i.id: i.fields},
                  {for (final i in fresh.items(id)) i.id: i.fields},
                ),
            'This trip changed or was already completed. Review it again.',
          );
        }
        await put(tx, b.home.id, e, queue: fresh.linked);
      }
      if (edits.values.any((e) => e.kind == 'trip')) {
        await budgetNotices(
          tx,
          await read(tx),
          edits.values.where((e) => e.kind == 'trip'),
        );
      }
    });
    updated();
  }

  Future<void> budgetNotices(
    DatabaseExecutor tx,
    Book book,
    Iterable<Entry> trips,
  ) async {
    if (!book.enabled('alerts')) return;
    for (final t in trips) {
      final d = DateTime.parse(t.s('date'));
      final m = book.stats(d, t.currency);
      if (m.limit == 0 || m.spent * 100 < m.limit * m.threshold) continue;
      final threshold = m.spent >= m.limit ? 100 : m.threshold;
      final id = uuid.v5(
        book.home.id,
        'alert:${period(d)}:${t.currency}:$threshold',
      );
      if (book.records.containsKey(id)) continue;
      await put(
        tx,
        book.home.id,
        Entry('notice', id, {
          'name': m.status,
          'type': 'Budget',
          'date': stamp(),
          'month': period(d),
          'message':
              '${money(m.spent, t.currency)} spent of ${money(m.limit, t.currency)} in ${period(d)}',
          'route': '/budget?month=${period(d)}&code=${t.currency}',
          'send': true,
        }),
      );
    }
  }

  Future<void> due(Book b, DateTime now) async {
    if (!b.ready || !b.enabled('reminders')) return;
    final changes = <Entry>[];
    for (final a in b.alarms.where((a) => a.yes('enabled'))) {
      final from =
          DateTime.tryParse(a.s('after')) ?? DateTime.parse(a.s('start'));
      final at = a.next(from);
      if (at == null || at.isAfter(now)) continue;
      changes.add(
        Entry('notice', uuid.v5(a.id, at.toIso8601String()), {
          'name': a.name,
          'type': 'Shopping',
          'date': at.toUtc().toIso8601String(),
          'message': a.s('message'),
          'route': a.s('list').isEmpty ? '/reminders' : '/list/${a.s('list')}',
        }),
      );
      changes.add(
        a.withData({
          'after': now.add(const Duration(seconds: 1)).toIso8601String(),
          'enabled': a.s('rule') != 'Once',
        }),
      );
    }
    await save(b, changes);
  }

  List<Entry> remember(Book b, Iterable<Entry> items, {bool purchase = false}) {
    final results = <String, Entry>{};
    for (final item in items) {
      final id = uuid.v5(
        b.home.id,
        'template:${item.name.toLowerCase()}:${item.currency}',
      );
      final old = results[id] ?? b.get(id);
      results[id] = Entry('template', id, {
        'name': item.name,
        'cat': item.s('cat'),
        'q': item.q,
        'unit': item.s('unit'),
        'price': item.n('actual', item.n('price')),
        'currency': item.currency,
        'favorite': old?.yes('favorite') ?? false,
        'uses': (old?.n('uses') ?? 0) + (purchase ? 1 : 0),
        'date': stamp(),
      });
    }
    return results.values.toList();
  }

  Future<void> addItems(Book b, List<Entry> items) =>
      save(b, [...items, ...remember(b, items)]);
  Future<void> deleteList(Book b, Entry l) => save(b, [
    removed(l),
    for (final a in b.alarms.where((e) => e.s('list') == l.id)) removed(a),
    if (l.s('status') == 'Active')
      for (final i in b.items(l.id)) removed(i),
  ]);
  Future<void> deleteCategory(Book b, Entry cat, String replacement) {
    require(
      !cat.yes('default') &&
          replacement != cat.id &&
          b.get(replacement)?.kind == 'category',
      'Choose another category.',
    );
    return save(b, [
      removed(cat),
      for (final e in b.records.values.where(
        (e) =>
            !e.deleted &&
            e.s('cat') == cat.id &&
            (e.kind != 'item' || b.get(e.s('list'))?.s('status') == 'Active'),
      ))
        e.withData({'cat': replacement}),
    ]);
  }

  Future<String> copyList(Book b, Entry src) async {
    final l = newList(
      '${src.name} copy',
      src.currency,
      store: src.s('store', src.name),
    ).withData({'notes': src.s('notes')});
    final items = src.kind == 'trip'
        ? [
            for (final line in src.lines)
              newItem(
                l,
                line['name'],
                b.cats
                        .where((c) => c.name == line['category'])
                        .firstOrNull
                        ?.id ??
                    b.cats.last.id,
                line['q'],
                line['unit'],
                line['price'],
              ),
          ]
        : [
            for (final i in b.items(src.id))
              copyItem(
                i,
                l.id,
              ).withData({'cat': b.get(i.s('cat'))?.id ?? b.cats.last.id}),
          ];
    await save(b, [l, ...items]);
    return l.id;
  }

  Future<void> checkout(
    Book b,
    Entry list,
    Data details, {
    String? destination,
    Map<String, int> prices = const {},
  }) async {
    final all = b.items(list.id);
    final bought = [
      for (final i in all.where((i) => i.done))
        i.withData({'actual': prices[i.id] ?? i.n('actual', i.n('price'))}),
    ];
    final pending = all.where((i) => !i.done);
    require(bought.isNotEmpty, 'Check at least one item before checkout.');
    final changes = <Entry>[...bought];
    if (pending.isNotEmpty) {
      final target = destination == null
          ? newList('Remaining groceries', list.currency)
          : b.get(destination);
      require(
        target != null &&
            target.id != list.id &&
            target.s('status') == 'Active' &&
            target.currency == list.currency,
        'Choose another active list in the same currency.',
      );
      if (destination == null) changes.add(target!);
      changes.addAll(pending.map((i) => i.withData({'list': target!.id})));
    }
    final lines = [
      for (final i in bought)
        {
          'item': i.id,
          'name': i.name,
          'category': b.label(i.s('cat'), 'Other'),
          'q': i.q,
          'unit': i.s('unit'),
          'price': i.n('actual'),
        },
    ];
    final trip = expense(details, lines, list.currency, list: list);
    await save(b, [
      ...changes,
      list.withData({'status': 'Completed', 'completed': stamp()}),
      trip,
      ...remember(b, bought, purchase: true),
      for (final a in b.alarms.where((a) => a.s('list') == list.id))
        a.withData({'enabled': false}),
    ]);
  }
}

Entry newList(String name, String currency, {String store = ''}) =>
    Entry.create('list', {
      'name': requiredText(name),
      'status': 'Active',
      'currency': currency,
      'store': store,
      'created': stamp(),
    });
Entry newItem(
  Entry list,
  String name,
  String cat,
  int q,
  String unit,
  int price,
) => Entry.create('item', {
  'name': requiredText(name),
  'cat': cat,
  'list': list.id,
  'currency': list.currency,
  'q': q,
  'unit': unit,
  'price': price,
  'done': false,
});
Entry copyItem(Entry item, String list) => Entry.create('item', {
  ...item.fields,
  'list': list,
  'done': false,
  'actual': null,
  'buyer': '',
  'bought': '',
});
Entry removed(Entry e) => e.withData({'deleted': true});
Entry budgetFor(
  String house,
  DateTime date,
  String code,
  int limit,
  int threshold,
) => Entry('budget', uuid.v5(house, 'budget:${period(date)}:$code'), {
  'name': 'Monthly budget',
  'month': period(date),
  'currency': code,
  'limit': limit,
  'threshold': threshold,
});
Entry expense(
  Data details,
  List<Data> lines,
  String currency, {
  Entry? list,
  Entry? original,
}) {
  final subtotal = lines.sum((l) => cost(l['q'], l['price']));
  final total =
      subtotal -
      (details['discount'] as int? ?? 0) +
      (details['extra'] as int? ?? 0);
  require(total >= 0, 'Discount exceeds the amount payable.');
  return Entry(
    'trip',
    original?.id ?? (list == null ? uuid.v4() : uuid.v5(list.id, 'checkout')),
    {
      ...?original?.fields,
      ...details,
      'lines': lines,
      'currency': currency,
      'total': total,
      if (list != null) ...{'list': list.id, 'source': list.name},
    },
  );
}
