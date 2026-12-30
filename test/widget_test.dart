import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:grocerylist/app.dart';
import 'package:grocerylist/core/database.dart';
import 'package:grocerylist/core/domain.dart';
import 'package:grocerylist/core/repository.dart';
import 'package:grocerylist/core/sync.dart';
import 'package:grocerylist/core/theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  late Repository r;
  late Book b;
  late Entry list;
  late Entry item;
  setUp(() async {
    r = Repository(
      await openStore(file: inMemoryDatabasePath, factory: databaseFactoryFfi),
    );
    await r.setup('Test', 'My family', 'INR', 400000);
    b = await r.read();
    list = newList('Weekly', 'INR');
    item = newItem(list, 'Carrots', b.cats.first.id, 1500, 'kg', 4500);
    await r.save(b, [list, item]);
    b = await r.read();
  });
  tearDown(() async {
    await r.db.close();
  });
  Widget provide(Widget child) => ProviderScope(
    overrides: [repository.overrideWithValue(r), initial.overrideWithValue(b)],
    child: child,
  );
  testWidgets('dashboard, navigation, list filters and dialogs', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpWidget(provide(const GroceryApp(platform: false)));
    await tester.pumpAndSettle();
    expect(find.textContaining('Grocery Budget'), findsOneWidget);
    expect(find.textContaining('Test!'), findsOneWidget);
    await tester.tap(find.text('Lists'));
    await tester.pumpAndSettle();
    expect(find.text('Weekly'), findsOneWidget);
    await tester.ensureVisible(find.text('Archived'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Archived'));
    await tester.pumpAndSettle();
    expect(find.text('No lists here'), findsOneWidget);
    await tester.ensureVisible(find.text('All'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('All'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('List actions'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete list'));
    await tester.pumpAndSettle();
    expect(find.text('Delete Weekly?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Weekly'));
    await tester.pumpAndSettle();
    expect(find.text('Carrots'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('search')), 'missing');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.text('No matching items.'), findsOneWidget);
  });
  testWidgets('privacy policy opens without a local household', (tester) async {
    await tester.runAsync(() async {
      await r.resetLocal();
      b = await r.read();
    });
    expect(b.ready, isFalse);
    await tester.pumpWidget(provide(const GroceryApp(platform: false)));
    await tester.pumpAndSettle();
    GoRouter.of(tester.element(find.text('Next'))).go('/setup');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Privacy policy'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Who is responsible'), findsOneWidget);
    expect(await tester.runAsync(() async => (await r.read()).ready), isFalse);
  });
  if (Cloud.configured) {
    setUp(() => FlutterSecureStorage.setMockInitialValues({}));
    testWidgets('declining family sync keeps the household local', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 640);
      FlutterSecureStorage.setMockInitialValues({
        'session': '{"uid":"test-member"}',
      });
      await tester.pumpWidget(provide(const GroceryApp(platform: false)));
      await tester.pumpAndSettle();
      final router = GoRouter.of(tester.element(find.text('Home')));
      for (final (path, label) in [
        ('/account', 'Enable family sync'),
        ('/invite', 'Join household'),
      ]) {
        router.go(path);
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text(label),
          220,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
        expect(find.textContaining('including viewers'), findsOneWidget);
        expect(find.textContaining('in the background'), findsOneWidget);
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        expect(
          await tester.runAsync(() async => (await r.read()).linked),
          isFalse,
        );
      }
    });
  }
  testWidgets('privacy policy works from setup, More and account', (
    tester,
  ) async {
    await tester.pumpWidget(provide(const GroceryApp(platform: false)));
    await tester.pumpAndSettle();
    final router = GoRouter.of(tester.element(find.text('Home')));
    for (final path in ['/setup', '/more', '/account']) {
      router.go(path);
      await tester.pumpAndSettle();
      final policy = find.text('Privacy policy');
      await tester.scrollUntilVisible(
        policy,
        280,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(policy);
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Smart Family Grocery List · Android'),
        findsOneWidget,
      );
      expect(find.textContaining('Who is responsible'), findsOneWidget);
      router.pop();
      await tester.pumpAndSettle();
    }
  });
  testWidgets('quantity controls and calculated total', (tester) async {
    await tester.pumpWidget(
      provide(
        MaterialApp(
          home: Screen(Uri.parse('/item/${list.id}?edit=${item.id}')),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('1.5'), findsOneWidget);
    await tester.tap(find.byTooltip('Increase quantity'));
    await tester.pump();
    expect(find.text('2.5'), findsOneWidget);
    expect(find.textContaining('112.50'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  for (final dark in [false, true]) {
    testWidgets('screens at compact width, dark=$dark', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 800);
      for (final path in [
        'home',
        'lists',
        'budget',
        'family',
        'more',
        'list/${list.id}',
        'shop/${list.id}',
        'item/${list.id}',
        'quick',
        'reports',
        'expenses',
        'expenseForm',
        'history',
        'categories',
        'backup',
        'transfer',
        'settings',
        'appearance',
        'help',
        'privacy',
        'reminders',
        'reminder',
        'calendar',
        'notifications',
        'account',
        'member',
        'listForm',
        'budgetForm',
        'setup',
        'intro',
      ]) {
        await tester.pumpWidget(
          provide(
            MaterialApp(
              theme: groceryTheme(dark),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: TextScaler.linear(dark ? 1.4 : 1)),
                child: child!,
              ),
              home: Screen(Uri.parse('/$path'), key: ValueKey(path)),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: path);
      }
    });
  }
  testWidgets('budget deep link selects the correct tab and accounting month', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(412, 880);
    await tester.pumpWidget(provide(const GroceryApp(platform: false)));
    await tester.pumpAndSettle();
    final appContext = tester.element(find.byType(Screen).first);
    GoRouter.of(appContext).go('/budget?month=2023-04&code=INR');
    await tester.pumpAndSettle();
    expect(
      tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
      2,
    );
    expect(find.text('April 2023'), findsOneWidget);
    expect(find.textContaining('No monthly budget'), findsOneWidget);
  });
  testWidgets('tablet landscape and tab switching', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1024, 600);
    await tester.pumpWidget(provide(const GroceryApp(platform: false)));
    await tester.pumpAndSettle();
    for (final label in ['Lists', 'Family', 'Budget', 'More', 'Home']) {
      await tester.tap(find.text(label).last);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: label);
    }
  });
  test('light and dark primary action contrast', () {
    for (final dark in [false, true]) {
      final c = groceryTheme(dark).colorScheme;
      final a = c.primary.computeLuminance(),
          z = c.onPrimary.computeLuminance();
      expect(
        a > z ? (a + .05) / (z + .05) : (z + .05) / (a + .05),
        greaterThanOrEqualTo(4.5),
      );
    }
  });
}
