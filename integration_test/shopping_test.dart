import 'package:grocerylist/core/services/alerts.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grocerylist/app/app.dart';
import 'package:grocerylist/core/database/repository.dart';
import 'package:grocerylist/core/database/schema.dart';
import 'package:grocerylist/core/domain.dart';
import 'package:grocerylist/features/backup/archive.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite/sqflite.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'local shopping from first launch through checkout and database reopen',
    (t) async {
      // Use Flutter's test IME so the emulator keyboard does not send stale
      // composing text back when an existing value is replaced.
      t.testTextInput.register();
      addTearDown(t.testTextInput.unregister);
      final path = 'integration-${uid()}.db';
      final r = GroceryStore(await openStore(databaseFactory, path));
      await r.load();
      await t.pumpWidget(
        ProviderScope(
          overrides: [storeProvider.overrideWith((ref) => r)],
          child: const GroceryApp(platform: false),
        ),
      );
      Future<void> settle() async {
        await t.pump(const Duration(milliseconds: 220));
        await t.pumpAndSettle(
          const Duration(milliseconds: 100),
          EnginePhase.sendSemanticsUpdate,
          const Duration(seconds: 22),
        );
      }

      Future<void> tap(String label) async {
        for (
          var attempt = 0;
          attempt < 6 && find.text(label).evaluate().isEmpty;
          attempt++
        ) {
          await t.drag(find.byType(ListView).first, const Offset(0, -240));
          await settle();
        }
        expect(
          find.text(label),
          findsWidgets,
          reason: 'Expected action $label',
        );
        final target = find.text(label).last;
        await t.ensureVisible(target);
        await settle();
        await t.tap(target);
        await settle();
      }

      Future<void> enter(String key, String value) async {
        final target = find.byKey(ValueKey(key));
        await t.ensureVisible(target);
        await settle();
        await t.enterText(target, value);
        await settle();
        expect(t.widget<TextFormField>(target).controller!.text, value);
        FocusManager.instance.primaryFocus?.unfocus();
        await settle();
      }

      await settle();
      await tap('Skip');
      await enter('user', 'Sam');
      await enter('name', 'Maple');
      await enter('amount', '1000');
      await tap('Get Started');
      await tap('Create List');
      await enter('name', 'Weekly');
      await tap('Create List');
      await tap('Add Item');
      await enter('name', 'Apples');
      await enter('qty', '1.5');
      await enter('price', '50');
      await tap('Add Item');
      expect(r.items.single.estimate, 7500);
      await tap('Start Shopping');
      await t.tap(find.byType(Checkbox));
      await settle();
      expect(r.expenses, isEmpty);
      await tap('Review checkout');
      await enter(r.items.single.id, '40');
      await enter('discount', '5');
      await enter('extra', '2');
      await tap('Complete Shopping');
      await tap('Complete');
      expect(r.balance(DateTime.now()).spent, 5700);
      expect(r.receipt(r.expenses.single.id).single.name, 'Apples');
      expect(find.text('Itemized receipt (1)'), findsOneWidget);
      await t.pageBack();
      await settle();
      expect(find.text('Monthly Budget'), findsOneWidget);
      await tap('Reports & Analytics');
      expect(find.text('Reports'), findsOneWidget);
      await t.pageBack();
      await settle();
      await tap('More');
      await tap('Appearance & Theme');
      await tap('Dark');
      expect(r.pref('theme'), 'Dark');
      await t.pageBack();
      await settle();
      await tap('Shopping Reminders');
      await tap('Add Reminder');
      await enter('name', 'Pickup');
      await tap('Save Reminder');
      expect(r.rows('reminders').single.name, 'Pickup');
      await tap('Pickup');
      expect(find.text('Edit Reminder'), findsOneWidget);
      await enter('name', 'Collect order');
      await tap('Save Reminder');
      for (
        int i = 0;
        i < 5 && r.rows('reminders').single.name != 'Collect order';
        i++
      ) {
        await settle();
      }
      expect(
        r.rows('reminders').single.name,
        'Collect order',
        reason: t
            .widgetList<Text>(find.byType(Text))
            .map((w) => w.data)
            .join(' | '),
      );
      await tap('Collect order');
      await tap('Delete Reminder');
      await tap('Delete');
      expect(r.rows('reminders'), isEmpty);
      final archive = Archive(r);
      final snapshot = await decodeArchive((await archive.create(), ''));
      await archive.restore(snapshot);
      await archive.restore(snapshot, preview: false);
      await t.pumpWidget(const SizedBox.shrink());
      await r.db.close();
      final fresh = GroceryStore(await openStore(databaseFactory, path));
      await fresh.load();
      expect(fresh.expenses.single.i('total'), 5700);
      expect(fresh.pref('theme'), 'Dark');
      await fresh.db.close();
      await databaseFactory.deleteDatabase(path);
    },
  );

  testWidgets('Android reminder registration and cancellation', (t) async {
    final path = 'alerts-${uid()}.db';
    final r = GroceryStore(await openStore(databaseFactory, path));
    await r.load();
    await r.createHome('Sam', 'Test', 'INR', 0);
    String? opened;
    final alerts = Alerts(r, (route) => opened = route);
    await alerts.start();
    try {
      await r.save('reminders', {
        'name': 'Trip',
        'due': DateTime.now().add(const Duration(days: 1)).toIso8601String(),
        'recurrence': 'Weekly',
        'alarm': 4567,
      });
      await alerts.refresh();
      expect(
        (await alerts.plugin.pendingNotificationRequests()).single.id,
        4567,
      );
      await alerts.open('${r.hid}|/reminders');
      expect(opened, '/reminders');
      await r.trash('reminders', r.rows('reminders').single);
      await alerts.refresh();
      expect(await alerts.plugin.pendingNotificationRequests(), isEmpty);
    } finally {
      alerts.dispose();
      await r.db.close();
      await databaseFactory.deleteDatabase(path);
    }
  });
}
