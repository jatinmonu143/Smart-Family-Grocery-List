import 'dart:convert';

import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';

typedef Data = Map<String, dynamic>;
const uuid = Uuid();
const currencies = [
  'INR',
  'USD',
  'EUR',
  'GBP',
  'AUD',
  'CAD',
  'AED',
  'SGD',
  'NZD',
  'ZAR',
];
const units = [
  'pc',
  'pack',
  'packet',
  'bottle',
  'box',
  'dozen',
  'kg',
  'g',
  'L',
  'ml',
];
const categories = [
  'Fruits',
  'Vegetables',
  'Dairy & Eggs',
  'Bakery',
  'Grains & Pulses',
  'Meat & Seafood',
  'Snacks',
  'Beverages',
  'Frozen Foods',
  'Spices & Condiments',
  'Household Essentials',
  'Personal Care',
  'Other',
];
const methods = ['Cash', 'UPI', 'Debit Card', 'Credit Card', 'Other'];
const roles = ['Owner', 'Editor', 'Viewer'];
const recurrence = ['Once', 'Daily', 'Weekly', 'Monthly'];
const kinds = [
  'home',
  'member',
  'category',
  'list',
  'item',
  'template',
  'trip',
  'budget',
  'alarm',
  'notice',
];
const sharedKinds = [
  'home',
  'member',
  'category',
  'list',
  'item',
  'trip',
  'budget',
];

class Problem implements Exception {
  final String message;
  const Problem(this.message);
  @override
  String toString() => message;
}

void require(bool ok, String message) {
  if (!ok) throw Problem(message);
}

String requiredText(String s) {
  require(
    s.trim().isNotEmpty && s.trim().length <= 120,
    'Enter a name or title of up to 120 characters.',
  );
  return s.trim();
}

int fixed(String input, [int places = 2]) {
  final s = input.trim();
  require(
    RegExp(r'^\d{1,8}(\.\d+)?$').hasMatch(s),
    'Enter a non-negative number with up to 8 whole digits.',
  );
  final pair = s.split('.');
  final decimals = pair.length == 2 ? pair.last : '';
  require(decimals.length <= places, 'Use up to $places decimal places.');
  return int.parse(pair.first + decimals.padRight(places, '0'));
}

int quantity(String s) {
  final q = fixed(s, 3);
  require(
    q > 0 && q <= 100000000,
    'Quantity must be above zero and at most 100,000.',
  );
  return q;
}

int cost(int q, int price) {
  require(
    q > 0 && q <= 100000000 && price >= 0 && price <= 9999999999,
    'Check quantity and unit price.',
  );
  return (q * price + 500) ~/ 1000;
}

String decimal(int n, [int digits = 2]) {
  final s = n.abs().toString().padLeft(digits + 1, '0');
  final part = s.substring(s.length - digits).replaceAll(RegExp('0+\$'), '');
  return '${n < 0 ? '-' : ''}${s.substring(0, s.length - digits)}${part.isEmpty ? '' : '.$part'}';
}

final _formats = <String, NumberFormat>{};
String money(int value, String currency) {
  final fmt = _formats.putIfAbsent(
    currency,
    () => NumberFormat.simpleCurrency(
      locale: currency == 'INR' ? 'en_IN' : 'en_US',
      name: currency,
      decimalDigits: 0,
    ),
  );
  final cents = value.abs() % 100;
  return '${value < 0 ? '−' : ''}${fmt.format(value.abs() ~/ 100)}${cents == 0 ? '' : '.${cents.toString().padLeft(2, '0')}'}';
}

String day(DateTime d) => DateFormat('yyyy-MM-dd').format(d);
String period(DateTime d) => day(d).substring(0, 7);
DateTime shift(DateTime d, int n) => DateTime(d.year, d.month + n);
String stamp() => DateTime.now().toUtc().toIso8601String();
DateTime? occurrence(DateTime start, String rule, DateTime from) {
  if (!start.isBefore(from)) return start;
  if (rule == 'Once') return null;
  if (rule == 'Monthly') {
    for (var i = 0; i < 3; i++) {
      final m = shift(from, i);
      final last = DateTime(m.year, m.month + 1, 0).day;
      final result = DateTime(
        m.year,
        m.month,
        start.day.clamp(1, last),
        start.hour,
        start.minute,
      );
      if (!result.isBefore(from)) return result;
    }
  }
  final step = rule == 'Weekly' ? 7 : 1;
  final elapsed = DateTime.utc(
    from.year,
    from.month,
    from.day,
  ).difference(DateTime.utc(start.year, start.month, start.day)).inDays;
  var offset = elapsed ~/ step * step;
  DateTime next() => DateTime(
    start.year,
    start.month,
    start.day + offset,
    start.hour,
    start.minute,
  );
  if (next().isBefore(from)) offset += step;
  return next();
}

class Entry {
  final String kind, id;
  final Data fields;
  Entry(this.kind, this.id, Data data) : fields = Map.unmodifiable(data);
  factory Entry.create(String kind, Data data) => Entry(kind, uuid.v4(), data);
  factory Entry.decode(Data raw) =>
      Entry(raw['kind'], raw['id'], raw['fields']);
  Data encode() => {'kind': kind, 'id': id, 'fields': fields};
  Entry withData(Data changes) => Entry(kind, id, {...fields, ...changes});
  String s(String key, [String fallback = '']) =>
      fields[key] as String? ?? fallback;
  int n(String key, [int fallback = 0]) => fields[key] as int? ?? fallback;
  bool yes(String key) => fields[key] == true;
  String get name => s('name');
  bool get deleted => yes('deleted');
  bool get done => yes('done');
  int get q => n('q', 1000);
  String get amount => '${decimal(q, 3)} ${s("unit")}';
  String get currency => s('currency', 'INR');
  int get estimate => cost(q, n('price'));
  int get actual => cost(q, n('actual', n('price')));
  List<Data> get lines => (fields['lines'] as List? ?? []).cast<Data>();
  DateTime? next([DateTime? from]) => yes('enabled')
      ? occurrence(
          DateTime.parse(s('start')),
          s('rule'),
          from ?? DateTime.now(),
        )
      : null;

  void validate() {
    require(
      kinds.contains(kind) && Uuid.isValidUUID(fromString: id),
      'Invalid record.',
    );
    for (final key in [
      'name',
      'cat',
      'unit',
      'list',
      'member',
      'notes',
      'message',
      'route',
      'date',
      'source',
      'priority',
      'store',
      'account',
      'month',
      'rule',
      'start',
      'after',
      'completed',
      'role',
      'status',
      'currency',
      'method',
    ]) {
      require(
        fields[key] == null || fields[key] is String,
        'Invalid text field.',
      );
    }
    for (final key in [
      'q',
      'price',
      'actual',
      'limit',
      'threshold',
      'discount',
      'extra',
      'total',
      'icon',
      'color',
      'order',
      'uses',
    ]) {
      require(fields[key] == null || fields[key] is int, 'Invalid number.');
    }
    if (deleted) return;
    requiredText(name);
    if (s('date').isNotEmpty) {
      final d = DateTime.tryParse(s('date'));
      require(d != null && d.year >= 1900 && d.year <= 2200, 'Invalid date.');
    }
    require(currencies.contains(currency), 'Choose a supported currency.');
    if (kind == 'member') require(roles.contains(s('role')), 'Choose a role.');
    if (kind == 'category') {
      require(
        n('icon') >= 0 && n('icon') < 13 && n('color') >= 0 && n('color') < 13,
        'Invalid category.',
      );
    }
    if (kind == 'item' || kind == 'template') {
      require(units.contains(s('unit')), 'Choose a unit.');
      cost(q, n('price'));
      cost(q, n('actual'));
    }
    if (kind == 'list') {
      require(
        ['Active', 'Archived', 'Completed'].contains(s('status')),
        'Unknown status.',
      );
    }
    if (kind == 'trip') {
      final date = DateTime.tryParse(s('date'));
      require(
        date != null && day(date) == s('date') && methods.contains(s('method')),
        'Invalid expense date or payment method.',
      );
      var subtotal = 0;
      for (final l in lines) {
        requiredText(l['name']);
        requiredText(l['category']);
        require(units.contains(l['unit']), 'Unknown unit.');
        subtotal += cost(l['q'], l['price']);
      }
      require(
        lines.isNotEmpty &&
            n('discount') >= 0 &&
            n('extra') >= 0 &&
            n('total') >= 0 &&
            n('total') == subtotal - n('discount') + n('extra'),
        'Check the expense total and discount.',
      );
    }
    if (kind == 'notice') {
      require(
        DateTime.tryParse(s('date')) != null &&
            ['Budget', 'Shopping', 'Family'].contains(s('type')),
        'Invalid notification.',
      );
    }
    if (kind == 'alarm') {
      require(
        DateTime.tryParse(s('start')) != null &&
            !DateTime.parse(s('start')).isUtc &&
            DateTime.parse(s('start')).year >= 1900 &&
            DateTime.parse(s('start')).year <= 2200 &&
            s('start') == DateTime.parse(s('start')).toIso8601String() &&
            recurrence.contains(s('rule')),
        'Invalid schedule.',
      );
    }
    if (kind == 'budget') {
      require(
        n('limit') > 0 &&
            n('threshold') > 0 &&
            n('threshold') <= 100 &&
            RegExp(r'^\d{4}-(0[1-9]|1[0-2])$').hasMatch(s('month')),
        'Enter a positive budget and a threshold from 1 to 100.',
      );
    }
    jsonEncode(fields);
  }
}

extension Sum<T> on Iterable<T> {
  int sum(int Function(T) pick) => fold(0, (v, x) => v + pick(x));
}

class Book {
  final Map<String, Entry> records;
  final Data prefs;
  final List<Entry> homes;
  final Data link;
  final int pending;
  Book(this.records, this.prefs, this.homes, this.link, this.pending);
  bool get ready => homes.isNotEmpty;
  Entry get home => homes.firstWhere(
    (e) => e.id == prefs['current'],
    orElse: () => homes.first,
  );
  String get currency => home.currency;
  String cash(int n) => money(n, currency);
  String date(String iso) => iso.isEmpty
      ? ''
      : DateFormat(pref('date', 'd MMM yyyy')).format(DateTime.parse(iso));
  String pref(String k, [String d = '']) => prefs[k] as String? ?? d;
  bool enabled(String k, [bool d = true]) => prefs[k] as bool? ?? d;
  bool get linked => link.isNotEmpty;
  bool get owner => !linked || link['role'] == 'Owner';
  bool get edit => !linked || link['role'] != 'Viewer';
  bool allows(String kind) =>
      !sharedKinds.contains(kind) ||
      owner ||
      (edit && ['item', 'list', 'trip'].contains(kind));
  List<Entry> all(String k) =>
      records.values.where((e) => e.kind == k && !e.deleted).toList();
  Entry? get(String id) => records[id]?.deleted == false ? records[id] : null;
  String label(String id, [String fallback = 'Unassigned']) =>
      records[id]?.name ?? fallback;
  List<Entry> get members => all('member');
  String get me =>
      members
          .where(
            (m) => linked ? m.s('account') == link['account'] : m.yes('self'),
          )
          .firstOrNull
          ?.id ??
      members.firstOrNull?.id ??
      '';
  List<Entry> get cats =>
      all('category')..sort((a, b) => a.n('order').compareTo(b.n('order')));
  List<Entry> get active =>
      all('list').where((e) => e.s('status') == 'Active').toList();
  late final Map<String, List<Entry>> _items = () {
    final groups = <String, List<Entry>>{};
    for (final item in all('item')) {
      (groups[item.s('list')] ??= []).add(item);
    }
    return groups;
  }();
  List<Entry> items(String list) => [...?_items[list]];
  late final List<Entry> expenses = all('trip')
    ..sort((a, b) => b.s('date').compareTo(a.s('date')));
  List<Entry> get alarms => all('alarm')
    ..sort(
      (a, b) =>
          (a.next() ?? DateTime(9999)).compareTo(b.next() ?? DateTime(9999)),
    );
  final _stats = <(String, String), MonthStats>{};
  MonthStats stats(DateTime month, [String? code]) => _stats.putIfAbsent((
    period(month),
    code ?? currency,
  ), () => MonthStats(this, month, code ?? currency));
}

class MonthStats {
  final DateTime month;
  final String code;
  final List<Entry> trips;
  final Entry? budget;
  MonthStats(Book b, this.month, this.code)
    : trips = b.expenses
          .where(
            (e) => e.currency == code && e.s('date').startsWith(period(month)),
          )
          .toList(),
      budget = b
          .all('budget')
          .where((e) => e.currency == code && e.s('month') == period(month))
          .firstOrNull;
  int get limit => budget?.n('limit') ?? 0;
  late final int spent = trips.sum((e) => e.n('total'));
  int get left => limit - spent;
  double get progress => limit == 0 ? 0 : spent / limit;
  int get threshold => budget?.n('threshold') ?? 80;
  int get average => trips.isEmpty ? 0 : (spent / trips.length).round();
  int get daily =>
      (spent /
              (period(month) == period(DateTime.now())
                  ? DateTime.now().day
                  : DateTime(month.year, month.month + 1, 0).day))
          .round();
  String get status => limit == 0
      ? 'No budget'
      : left < 0
      ? 'Over budget'
      : left == 0
      ? 'Budget reached'
      : spent * 100 >= limit * threshold
      ? 'Approaching limit'
      : 'Within budget';
  Map<String, int> grouped(String field) {
    final out = <String, int>{};
    void add(String k, int v) => out[k] = (out[k] ?? 0) + v;
    for (final t in trips) {
      if (field == 'category' || field == 'frequency') {
        for (final l in t.lines) {
          if (field == 'category') {
            add(l['category'], cost(l['q'], l['price']));
          } else {
            add(l['name'], 1);
          }
        }
      } else {
        add(t.s(field), t.n('total'));
      }
    }
    return out;
  }
}
