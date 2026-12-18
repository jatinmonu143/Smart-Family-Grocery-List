import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite/sqflite.dart';

import 'app/app.dart';
import 'core/database/repository.dart';
import 'core/database/schema.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const Bootstrap());
}

class Bootstrap extends StatefulWidget {
  const Bootstrap({super.key});
  @override
  State<Bootstrap> createState() => _BootstrapState();
}

class _BootstrapState extends State<Bootstrap> {
  Future<GroceryStore> start() async {
    final repo = GroceryStore(await openStore(databaseFactory, 'family.db'));
    await repo.load();
    return repo;
  }

  late var future = start();
  @override
  Widget build(BuildContext context) => FutureBuilder<GroceryStore>(
    future: future,
    builder: (context, s) {
      if (s.hasData) {
        return ProviderScope(
          overrides: [storeProvider.overrideWith((ref) => s.data!)],
          child: const GroceryApp(),
        );
      }
      return MaterialApp(
        debugShowCheckedModeBanner: false,
        home: Scaffold(
          body: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Image.asset('assets/icon.png', width: 100),
                const SizedBox(height: 20),
                const Text(
                  'Smart Family Grocery List',
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                ),
                const Text('Shop smarter, together.'),
                const SizedBox(height: 24),
                if (s.hasError)
                  TextButton(
                    onPressed: () => setState(() => future = start()),
                    child: const Text('Couldn’t open local data. Retry'),
                  )
                else
                  const CircularProgressIndicator(),
              ],
            ),
          ),
        ),
      );
    },
  );
}
