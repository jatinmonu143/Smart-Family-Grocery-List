import 'package:flutter/services.dart';

import 'core/sync.dart';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'core/database.dart';
import 'core/repository.dart';
import 'core/platform.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  start();
}

Future<void> start() async {
  runApp(const Splash());
  try {
    final r = Repository(await openStore());
    final b = await r.read();
    runApp(
      ProviderScope(
        overrides: [
          repository.overrideWithValue(r),
          initial.overrideWithValue(b),
        ],
        child: const GroceryApp(),
      ),
    );
    await Device.reconcile(r, b);
  } on Object {
    runApp(const Splash(failed: true));
  }
}

class Splash extends StatelessWidget {
  final bool failed;
  const Splash({super.key, this.failed = false});
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    home: Scaffold(
      backgroundColor: const Color(0xfff7f9f6),
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: Image.asset('assets/images/brand.png', width: 104),
            ),
            const SizedBox(height: 16),
            const Text(
              'Smart Family Grocery List',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 24),
            if (failed) ...[
              const Text('Could not open local storage.'),
              TextButton(onPressed: start, child: const Text('Try again')),
            ] else
              const CircularProgressIndicator(color: Color(0xff16803c)),
          ],
        ),
      ),
    ),
  );
}

@pragma('vm:entry-point')
Future<void> backgroundSync() async {
  WidgetsFlutterBinding.ensureInitialized();
  const bridge = MethodChannel('com.smartfamily.grocerylist/background');
  try {
    if (!Cloud.configured) return;
    final db = await openStore(independent: true);
    try {
      final service = SyncService(Repository(db));
      final links = await db.query(
        'links',
        columns: ['house'],
        where: 'enabled=1',
      );
      for (final row in links) {
        try {
          await service.synchronize(house: row['house'] as String);
        } on Object {
          continue;
        }
      }
      service.dispose();
    } finally {
      await db.close();
    }
  } finally {
    await bridge.invokeMethod('finished');
  }
}
