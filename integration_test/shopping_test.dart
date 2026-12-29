import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grocerylist/app.dart';
import 'package:grocerylist/core/database.dart';
import 'package:grocerylist/core/domain.dart';
import 'package:grocerylist/core/repository.dart';
import 'package:grocerylist/core/transfer.dart';
import 'package:integration_test/integration_test.dart';
import 'package:sqflite/sqflite.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('New family to receipt, reopen, backup and reminders', (
    tester,
  ) async {
    final file = '${await getDatabasesPath()}/test-${uuid.v4()}.db';
    var r = Repository(await openStore(file: file));
    addTearDown(() async {
      await r.db.close();
      await deleteDatabase(file);
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          repository.overrideWithValue(r),
          initial.overrideWithValue(await r.read()),
        ],
        child: const GroceryApp(platform: false),
      ),
    );
    await tester.pumpAndSettle();
    Future<void> waitFor(Finder f) async {
      for (int i = 0; i < 50 && f.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(f, findsWidgets);
      await tester.pumpAndSettle();
    }

    Future<void> tap(String name) async {
      final f = find.text(name).last;
      await waitFor(f);
      await tester.ensureVisible(f);
      await tester.pumpAndSettle();
      await tester.tap(f);
      await tester.pumpAndSettle();
    }

    Future<void> enter(String key, String text) async {
      final f = find.byKey(ValueKey(key));
      await waitFor(f);
      await tester.ensureVisible(f);
      await tester.enterText(f, text);
      await tester.pumpAndSettle();
    }

    await tap('Skip');
    await enter('name', 'Test');
    await enter('house', 'Family');
    await enter('limit', '1000');
    await tap('Get Started');
    await waitFor(find.text('Lists'));
    await tap('Lists');
    await tap('Create List');
    await enter('name', 'Weekly');
    await tap('Create List');
    await waitFor(find.text('Weekly'));
    await tap('Add Item');
    await enter('name', 'Milk');
    await enter('qty', '1.5');
    await enter('estimate', '60');
    await enter('actual', '50');
    await tap('Add Item');
    await waitFor(find.text('Milk'));
    await tap('Start Shopping');
    await tap('Milk');
    await waitFor(find.text('Purchased (1)'));
    await tap('Complete Shopping');
    await waitFor(find.text('Complete Shopping'));
    await enter('name', 'Test store');
    await tester.tap(find.textContaining('Confirm Purchase'));
    await tester.pumpAndSettle();
    await waitFor(find.text('Shopping Receipt'));
    expect((await r.read()).stats(DateTime.now()).spent, 7500);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    await r.db.close();
    r = Repository(await openStore(file: file));
    var b = await r.read();
    expect(b.expenses.single.lines.single['price'], 5000);
    final backup = await (await Archive.snapshot(r)).encode();
    final a = Entry.create('alarm', {
      'name': 'Shop',
      'start': DateTime.now().add(const Duration(days: 1)).toIso8601String(),
      'rule': 'Weekly',
      'enabled': true,
    });
    await r.save(b, [a]);
    b = await r.read();
    await r.save(b, [
      a.withData({'rule': 'Daily'}),
    ]);
    b = await r.read();
    expect(b.alarms.single.s('rule'), 'Daily');
    await r.save(b, [removed(b.alarms.single)]);
    await (await Archive.decode(backup)).restore(r);
    expect((await r.read()).stats(DateTime.now()).spent, 7500);
  });
}
