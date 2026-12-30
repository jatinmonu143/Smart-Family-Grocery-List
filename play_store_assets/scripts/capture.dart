// Separate, debug-only entry point. Only the staged capture APK imports it.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:grocerylist/app.dart';
import 'package:grocerylist/core/database.dart';
import 'package:grocerylist/core/domain.dart';
import 'package:grocerylist/core/repository.dart';
import 'package:sqflite/sqflite.dart';

Future<String> seed(Repository repo) async {
  await repo.setup('Asha', 'The Rao Family', 'INR', 1500000);
  await repo.set('theme', 'Light');
  final initial = await repo.read();
  await repo.save(initial, [
    for (final name in ['Kabir', 'Leela', 'Ravi'])
      Entry.create('member', {'name': name, 'role': 'Editor'}),
  ]);
  final b = await repo.read();
  final people = [
    b.me,
    ...b.members.where((m) => m.id != b.me).map((m) => m.id),
  ];
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final weekly = newList(
    'Weekly groceries',
    'INR',
    store: 'Neighborhood market',
  ).withData({'date': day(today)});
  final pantry = newList('Pantry staples', 'INR');
  final brunch = newList('Sunday brunch', 'INR');
  final home = newList('Home essentials', 'INR');
  final lunch = newList('Lunch boxes', 'INR');
  final lists = [lunch, home, brunch, pantry, weekly];
  // Name, category, price in rupees, unit, quantity in thousandths.
  const goods = <List<(String, int, int, String, int)>>[
    [
      ('Pita bread', 3, 75, 'pack', 1000),
      ('Cucumber', 1, 60, 'kg', 500),
      ('Hummus', 2, 140, 'pack', 1000),
      ('Grapes', 0, 120, 'kg', 1000),
      ('Granola bars', 6, 195, 'box', 1000),
    ],
    [
      ('Dish soap', 10, 115, 'bottle', 2000),
      ('Paper towels', 10, 140, 'pack', 1000),
      ('Hand wash', 11, 95, 'bottle', 1000),
      ('Laundry powder', 10, 165, 'kg', 2000),
      ('Toothpaste', 11, 85, 'pc', 2000),
      ('Kitchen wipes', 10, 110, 'pack', 1000),
    ],
    [
      ('Sourdough', 3, 140, 'pc', 1000),
      ('Orange juice', 7, 160, 'L', 2000),
      ('Eggs', 2, 96, 'dozen', 1000),
      ('Avocados', 0, 105, 'pc', 2000),
      ('Mushrooms', 1, 85, 'pack', 2000),
      ('Butter', 2, 64, 'pack', 1000),
      ('Coffee', 7, 360, 'pack', 1000),
    ],
    [
      ('Basmati rice', 4, 160, 'kg', 5000),
      ('Chickpeas', 4, 115, 'kg', 1000),
      ('Cumin', 9, 65, 'packet', 1000),
      ('Olive oil', 9, 540, 'bottle', 1000),
      ('Red lentils', 4, 140, 'kg', 1500),
      ('Black pepper', 9, 95, 'packet', 1000),
      ('Rolled oats', 4, 210, 'kg', 1000),
      ('Wheat flour', 4, 62, 'kg', 3000),
    ],
    [
      ('Whole milk', 2, 64, 'L', 2000),
      ('Eggs', 2, 96, 'dozen', 1000),
      ('Brown bread', 3, 55, 'pack', 1000),
      ('Yogurt', 2, 85, 'pack', 1000),
      ('Carrots', 1, 70, 'kg', 1000),
      ('Oranges', 0, 110, 'kg', 1000),
      ('Apples', 0, 180, 'kg', 1500),
      ('Bananas', 0, 65, 'dozen', 1000),
      ('Spinach', 1, 35, 'pack', 2000),
      ('Tomatoes', 1, 50, 'kg', 1000),
      ('Sweet corn', 1, 35, 'pc', 3000),
      ('Paneer', 2, 105, 'pack', 2000),
      ('Green tea', 7, 240, 'box', 1000),
      ('Almonds', 6, 320, 'pack', 1000),
    ],
  ];
  final purchases = <Entry>[];
  const baskets = [
    [
      ('Basmati rice', 4, 675),
      ('Lentils', 4, 335),
      ('Whole wheat flour', 4, 320),
      ('Cashews', 6, 360),
    ],
    [
      ('Apples', 0, 315),
      ('Bananas', 0, 115),
      ('Spinach', 1, 90),
      ('Carrots', 1, 160),
      ('Pears', 0, 285),
    ],
    [
      ('Whole milk', 2, 384),
      ('Eggs', 2, 192),
      ('Yogurt', 2, 175),
      ('Paneer', 2, 240),
    ],
    [('Dish soap', 10, 235), ('Towels', 10, 340), ('Detergent', 10, 565)],
    [
      ('Sourdough', 3, 210),
      ('Brown bread', 3, 115),
      ('Coffee', 7, 495),
      ('Tea', 7, 210),
    ],
    [
      ('Mangoes', 0, 445),
      ('Tomatoes', 1, 145),
      ('Green beans', 1, 185),
      ('Broccoli', 1, 220),
    ],
    [
      ('Whole milk', 2, 384),
      ('Cheese', 2, 365),
      ('Granola', 6, 375),
      ('Oats', 4, 260),
    ],
    [
      ('Oranges', 0, 345),
      ('Grapes', 0, 210),
      ('Cucumber', 1, 90),
      ('Basil', 1, 65),
    ],
    [
      ('Chickpeas', 4, 230),
      ('Rice', 4, 415),
      ('Flour', 4, 310),
      ('Bread rolls', 3, 145),
    ],
  ];
  for (int m = 3; m >= 0; m--) {
    final count = [9, 7, 10, 6][m];
    for (int t = 0; t < count; t++) {
      final rows = baskets[t % baskets.length];
      final date = DateTime(
        now.year,
        now.month - m,
        1 + (((m == 0 ? now.day : 27) - 1) * t / (count - 1)).round(),
      );
      purchases.add(
        expense(
          {
            'name': [
              'Corner grocer',
              'Orchard market',
              'Dairy shop',
              'Home supplies',
              'Village bakery',
              'Produce market',
              'Dairy shop',
              'Orchard market',
              'Grain shop',
            ][t % 9],
            'date': day(date),
            'method': ['UPI', 'Cash', 'Debit Card'][t % 3],
            'member': people[t % 4],
          },
          [
            for (final row in rows)
              {
                'name': row.$1,
                'category': categories[row.$2],
                'q': 1000,
                'price': row.$3 * 100,
                'unit': 'pack',
              },
          ],
          'INR',
        ),
      );
    }
  }
  await repo.save(b, [...purchases, ...lists]);
  final items = <Entry>[];
  for (final (i, l) in lists.indexed) {
    for (final (j, g) in goods[i].indexed) {
      final done = j < [0, 2, 1, 3, 6][i];
      items.add(
        newItem(l, g.$1, b.cats[g.$2].id, g.$5, g.$4, g.$3 * 100).withData({
          'member': people[(j + i) % (i % 2 + 2)],
          'done': done,
          if (done) ...{'buyer': b.me, 'bought': stamp()},
        }),
      );
    }
  }
  final current = await repo.read();
  final shortcuts = repo.remember(current, items);
  const priority = [
    'Whole milk',
    'Bananas',
    'Brown bread',
    'Eggs',
    'Apples',
    'Tomatoes',
    'Yogurt',
    'Rolled oats',
    'Coffee',
    'Spinach',
    'Paneer',
    'Carrots',
  ];
  final updated = [
    for (final e in shortcuts)
      e.withData({
        'favorite': priority.take(8).contains(e.name),
        'uses': priority.contains(e.name) ? 14 - priority.indexOf(e.name) : 1,
        'date': day(
          today.subtract(
            Duration(
              days: priority.contains(e.name) ? priority.indexOf(e.name) : 22,
            ),
          ),
        ),
      }),
  ];
  final tasks = [
    ('Pick up fresh milk', 'Daily', 1, 8, 0),
    ('Visit the farmers’ market', 'Weekly', 2, 9, 30),
    ('Restock the pantry', 'Monthly', 4, 17, 0),
    ('Buy fresh flowers', 'Once', 6, 11, 0),
    ('Check kitchen supplies', 'Weekly', 7, 18, 30),
    ('Plan next week’s meals', 'Weekly', 8, 10, 0),
  ];
  await repo.save(current, [
    ...items,
    ...updated,
    for (final a in tasks)
      Entry.create('alarm', {
        'name': a.$1,
        'rule': a.$2,
        'enabled': true,
        'start': DateTime(
          now.year,
          now.month,
          now.day + a.$3,
          a.$4,
          a.$5,
        ).toIso8601String(),
      }),
  ]);
  return weekly.id;
}

Element? findElement(bool Function(Element) match) {
  Element? found;
  void visit(Element e) {
    if (found != null) return;
    if (match(e)) {
      found = e;
      return;
    }
    e.visitChildren(visit);
  }

  visit(WidgetsBinding.instance.rootElement!);
  return found;
}

Future<void> settle([int ms = 600]) async {
  await Future<void>.delayed(Duration(milliseconds: ms));
  await WidgetsBinding.instance.endOfFrame;
}

Future<void> main() async {
  if (!kDebugMode || !const bool.fromEnvironment('STORE_CAPTURE')) {
    throw StateError('For the isolated store capture build only');
  }
  WidgetsFlutterBinding.ensureInitialized();
  final socket = await Socket.connect(InternetAddress.loopbackIPv4, 40962);
  var failure = '';
  FlutterError.onError = (details) {
    failure = details.exceptionAsString().split('\n').first;
    FlutterError.presentError(details);
  };
  try {
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    final db = await openStore(
      file: '${await getDatabasesPath()}/showcase-${uuid.v4()}.db',
    );
    final repo = Repository(db);
    final list = await seed(repo);
    final book = await repo.read();
    runApp(
      ProviderScope(
        overrides: [
          repository.overrideWithValue(repo),
          initial.overrideWithValue(book),
        ],
        child: const GroceryApp(platform: false),
      ),
    );
    await settle(1100);
    final screen = findElement((e) => e.widget is Screen)!;
    final router = GoRouter.of(screen);
    final routes = {
      'dashboard': '/home',
      'lists': '/lists',
      'shopping': '/shop/$list',
      'favorites': '/quick?id=$list',
      'family': '/family',
      'budget': '/budget',
      'reports': '/reports',
      'reminders': '/reminders',
    };
    socket.writeln('ready');
    await for (final cmd
        in utf8.decoder.bind(socket).transform(const LineSplitter())) {
      if (cmd == 'done') break;
      final name = cmd.split(' ').first;
      final route = routes[name]!;
      if (['/home', '/lists', '/family', '/budget'].contains(route)) {
        router.go(route);
      } else {
        router.go('/home');
        await settle(300);
        unawaited(router.push<void>(route));
      }
      await settle();
      if (name == 'reports') {
        final title = findElement(
          (e) =>
              e.widget is Text &&
              (e.widget as Text).data == 'Monthly spending trend',
        )!;
        final scroll = Scrollable.of(title).position;
        await Scrollable.ensureVisible(title, alignment: 0);
        scroll.jumpTo((scroll.pixels - 23).clamp(0, scroll.maxScrollExtent));
        await settle(300);
      }
      final current = findElement(
        (e) =>
            e.widget is Screen && (e.widget as Screen).uri.toString() == route,
      );
      if (current == null || failure.isNotEmpty) {
        throw StateError('Render failed for $name $failure');
      }
      final size = MediaQuery.sizeOf(current);
      socket.writeln(
        'ok $name ${size.width.toStringAsFixed(1)}x${size.height.toStringAsFixed(1)}',
      );
    }
  } on Object catch (e, stack) {
    socket.writeln('error ${e.toString().split('\n').first}');
    debugPrint('$e $stack');
  } finally {
    await socket.close();
  }
}
