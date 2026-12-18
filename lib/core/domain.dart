import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';

typedef Data = Map<String, dynamic>;
typedef Rows = List<Data>;
String uid() => const Uuid().v4();
String get stamp => DateTime.now().toUtc().toIso8601String();
String day(DateTime d) => DateFormat('yyyy-MM-dd').format(d);
String month(DateTime d) => day(d).substring(0, 7);
DateTime shift(DateTime d, int n) => DateTime(d.year, d.month + n);
const currencies = ['INR', 'USD', 'EUR', 'GBP', 'CAD', 'AUD', 'SGD', 'AED'];
const units = [
  'pcs',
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
const methods = ['Cash', 'UPI', 'Debit Card', 'Credit Card', 'Other'];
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
const sorts = ['Recent', 'Name', 'Planned date', 'Estimate'];
const recurrence = ['Once', 'Daily', 'Weekly', 'Monthly'];

class Problem implements Exception {
  final String message;
  const Problem(this.message);
}

void require(bool ok, String message) {
  if (!ok) throw Problem(message);
}

int? parseFixed(String text, [int digits = 2]) {
  final parts = text.trim().split('.');
  if (parts.length > 2 ||
      parts.first.isEmpty ||
      parts.first.length > 7 ||
      !RegExp(r'^\d+(\.\d+)?$').hasMatch(text.trim()) ||
      parts.length == 2 && parts.last.length > digits) {
    return null;
  }
  return int.tryParse(
    parts.first + (parts.length == 1 ? '' : parts.last).padRight(digits, '0'),
  );
}

String decimal(int n, [int digits = 2]) {
  final s = n.abs().toString().padLeft(digits + 1, '0');
  return '${n < 0 ? "-" : ""}${s.substring(0, s.length - digits)}.${s.substring(s.length - digits)}'
      .replaceFirst(RegExp(r'\.?0+$'), '');
}

int lineTotal(int qty, int price) {
  require(
    qty > 0 && qty <= 9999999999 && price >= 0 && price <= 999999999,
    'Enter a valid quantity and price.',
  );
  // Split at whole units to avoid overflowing intermediate products.
  return (qty ~/ 1000) * price + (qty % 1000 * price + 500) ~/ 1000;
}

String money(int n, String code) {
  final v = NumberFormat.simpleCurrency(
    name: code,
    locale: code == 'INR' ? 'en_IN' : 'en_US',
    decimalDigits: n % 100 == 0 ? 0 : 2,
  );
  return v.format(n / 100);
}

extension RecordAccess on Data {
  String s(String k) => this[k]?.toString() ?? '';
  int i(String k) => this[k] as int? ?? 0;
  String get id => s('id');
  String get name => s('name');
  bool get bought => i('bought') == 1;
  int get estimate => lineTotal(i('qty'), i('price'));
  int get actual => lineTotal(i('qty'), i('actual'));
  String get amount => '${decimal(i("qty"), 3)} ${s("unit")}';
}

extension Group on Iterable<Data> {
  int sum(int Function(Data) f) => fold(0, (a, b) => a + f(b));
  Data byId(String? id) => where((e) => e.id == id).firstOrNull ?? {};
  Map<String, int> totals(String key, {bool count = false}) {
    final result = <String, int>{};
    for (final e in this) {
      result.update(
        e.s(key),
        (a) => a + (count ? 1 : e.i('total')),
        ifAbsent: () => count ? 1 : e.i('total'),
      );
    }
    return Map.fromEntries(
      result.entries.toList()..sort((a, b) => b.value.compareTo(a.value)),
    );
  }
}

class Balance {
  final int limit, spent, warning;
  const Balance(this.limit, this.spent, [this.warning = 80]);
  int get left => limit - spent;
  double get ratio => limit <= 0 ? 0 : spent / limit;
  String get status => limit == 0
      ? 'No budget set'
      : left < 0
      ? 'Over budget'
      : left == 0
      ? 'Budget reached'
      : ratio * 100 >= warning
      ? 'Approaching limit'
      : 'Within budget';
}

int payable(int subtotal, int discount, int extra) {
  require(
    discount >= 0 && extra >= 0 && discount <= subtotal + extra,
    'Check the discount and charges.',
  );
  return subtotal + extra - discount;
}

DateTime? nextDue(DateTime start, String repeat, DateTime now) {
  if (start.isAfter(now)) return start;
  if (repeat == 'Once') return null;
  if (repeat == 'Monthly') {
    for (int n = 0; n <= 12; n++) {
      final d = DateTime(
        now.year,
        now.month + n,
        start.day,
        start.hour,
        start.minute,
      );
      if (d.day == start.day && d.isAfter(now)) return d;
    }
    return null;
  }
  final delta = repeat == 'Weekly' ? (start.weekday - now.weekday + 7) % 7 : 0;
  DateTime at(int days) =>
      DateTime(now.year, now.month, now.day + days, start.hour, start.minute);
  return at(delta).isAfter(now)
      ? at(delta)
      : at(delta + (repeat == 'Weekly' ? 7 : 1));
}

bool permitted(String role, String table) =>
    role == 'Owner' ||
    role == 'Editor' && ['lists', 'items', 'expenses', 'lines'].contains(table);

// Allocate any receipt-level adjustment proportionally, carrying fractional
// remainders forward so the final category totals equal the payable amount.
Rows allocate(Data expense, Rows lines) {
  final subtotal = expense.i('subtotal'), total = expense.i('total');
  if (subtotal == 0) {
    return total == 0
        ? []
        : [
            {'category': 'Additional charges', 'total': total},
          ];
  }
  var carry = BigInt.zero;
  return [
    for (final l in lines)
      () {
        final n = BigInt.from(l.i('total')) * BigInt.from(total) + carry;
        carry = n % BigInt.from(subtotal);
        return {...l, 'total': (n ~/ BigInt.from(subtotal)).toInt()};
      }(),
  ];
}
