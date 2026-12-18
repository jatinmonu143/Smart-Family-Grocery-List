import 'package:grocerylist/core/domain.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grocerylist/app/app.dart';
import 'package:grocerylist/core/database/repository.dart';
import 'package:grocerylist/core/database/schema.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  for (final dark in [false, true]) {
    testWidgets(
      'dashboard, list details and empty states in ${dark ? "dark" : "light"} mode',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(dark ? 320 : 420, 800);
        tester.platformDispatcher.textScaleFactorTestValue = dark ? 1.45 : 1;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final repo = await tester.runAsync(() async {
          final r = GroceryStore(
            await openStore(databaseFactoryFfi, inMemoryDatabasePath),
          );
          await r.load();
          await r.createHome('Sam', 'Oak Street', 'INR', 10000);
          await r.settings({'theme': dark ? 'Dark' : 'Light'});
          final id = await r.save('lists', {
            'name': 'Weekend',
            'currency': 'INR',
          });
          await r.saveItem({
            'name': 'Bread',
            'lid': id,
            'category': r.cats.first.id,
            'price': 1200,
            'qty': 1000,
            'unit': 'pcs',
          });
          return r;
        });
        addTearDown(() => repo!.db.close());
        await tester.pumpWidget(
          ProviderScope(
            overrides: [storeProvider.overrideWith((ref) => repo!)],
            child: const GroceryApp(platform: false),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.textContaining('Sam!'), findsOneWidget);
        expect(
          Theme.of(tester.element(find.byType(NavigationBar))).brightness,
          dark ? Brightness.dark : Brightness.light,
        );
        await tester.tap(find.text('Lists'));
        await tester.pumpAndSettle();
        expect(find.text('Weekend'), findsOneWidget);
        await tester.ensureVisible(find.text('Archived'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Archived'));
        await tester.pumpAndSettle();
        expect(find.text('No lists here'), findsOneWidget);
        await tester.ensureVisible(find.text('All'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('All'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Weekend'));
        await tester.pumpAndSettle();
        expect(find.text('Bread'), findsOneWidget);
        await tester.tap(find.text('Start Shopping'));
        await tester.pumpAndSettle();
        expect(find.byType(Checkbox), findsOneWidget);
        await tester.pageBack();
        await tester.pumpAndSettle();
        await tester.pageBack();
        await tester.pumpAndSettle();
        for (final tab in ['Budget', 'Family', 'More', 'Home']) {
          await tester.tap(find.text(tab).last);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        }
      },
    );
  }
}
