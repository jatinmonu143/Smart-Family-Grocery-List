import 'dart:async';
import 'dart:io';
import 'dart:convert';
import 'dart:math' as math;

import 'package:csv/csv.dart';
import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../core/domain.dart';
import '../core/database/repository.dart';
import '../core/services/alerts.dart';
import '../features/sync/sync.dart';
import '../features/backup/archive.dart';

part '../core/widgets/shared.dart';
part '../features/onboarding/setup.dart';
part '../features/dashboard/home.dart';
part '../features/shopping_lists/lists.dart';
part '../features/grocery_items/items.dart';
part '../features/budget/finance.dart';
part '../features/family/family.dart';
part '../features/reminders/calendar.dart';
part '../features/settings/settings.dart';
part '../features/backup/files.dart';

final storeProvider = ChangeNotifierProvider<GroceryStore>(
  (ref) => throw StateError('Open a store first'),
);
final messenger = GlobalKey<ScaffoldMessengerState>();
void toast(String text, {Future<void> Function()? undo}) {
  final host = messenger.currentState;
  host?.hideCurrentSnackBar();
  host?.showSnackBar(
    SnackBar(
      content: Text(text),
      action: undo == null
          ? null
          : SnackBarAction(label: 'Undo', onPressed: () => guard(undo)),
    ),
  );
}

Future<void> guard(Future<void> Function() work) async {
  try {
    await work();
  } on Problem catch (e) {
    toast(e.message);
  } catch (_) {
    toast('Couldn’t save or open this data. Check your entries and try again.');
  }
}

ThemeData groceryTheme(bool dark) {
  Color tone(int light, int night) => Color(dark ? night : light);
  final p = tone(0xff16803c, 0xff86efac);
  final c =
      ColorScheme.fromSeed(
        seedColor: p,
        brightness: dark ? Brightness.dark : Brightness.light,
      ).copyWith(
        primary: p,
        onPrimary: tone(0xffffffff, 0xff052e16),
        primaryContainer: tone(0xffdcfce7, 0xff14532d),
        onPrimaryContainer: tone(0xff14532d, 0xffdcfce7),
        secondary: tone(0xff0f766e, 0xff5eead4),
        secondaryContainer: tone(0xffccfbf1, 0xff134e4a),
        surface: tone(0xffffffff, 0xff18221b),
        surfaceContainerLow: tone(0xffeef2ed, 0xff243229),
        onSurface: tone(0xff17251c, 0xfff1f5f1),
        onSurfaceVariant: tone(0xff526057, 0xffb2c2b5),
        outlineVariant: tone(0xffdce5dd, 0xff38483c),
        error: tone(0xffb91c1c, 0xfffca5a5),
      );
  final bg = tone(0xfff7f9f6, 0xff101713);
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(14));
  return ThemeData(
    useMaterial3: true,
    colorScheme: c,
    scaffoldBackgroundColor: bg,
    fontFamily: 'Roboto',
    appBarTheme: AppBarTheme(
      backgroundColor: bg,
      surfaceTintColor: Colors.transparent,
      titleTextStyle: TextStyle(
        color: c.onSurface,
        fontSize: 22,
        fontWeight: FontWeight.bold,
      ),
      centerTitle: false,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: c.surface,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: c.outlineVariant),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        shape: shape,
        minimumSize: const Size(48, 52),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        shape: shape,
        minimumSize: const Size(48, 48),
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: p,
      foregroundColor: c.onPrimary,
      elevation: 2,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: c.surface,
      indicatorColor: c.primaryContainer,
      height: 74,
    ),
    dividerColor: c.outlineVariant,
    chipTheme: ChipThemeData(
      selectedColor: c.primaryContainer,
      side: BorderSide(color: c.outlineVariant),
      shape: const StadiumBorder(),
      showCheckmark: false,
    ),
  );
}

class GroceryApp extends ConsumerStatefulWidget {
  const GroceryApp({super.key, this.platform = true});
  final bool platform;
  @override
  ConsumerState<GroceryApp> createState() => _AppState();
}

const tabs = ['home', 'lists', 'budget', 'family', 'more'];
typedef Screen = Widget Function(ViewState);
final screens = <String, Screen>{
  'welcome': (v) => v.welcome(),
  'setup': (v) => v.setup(),
  'home': (v) => v.dashboard(),
  'lists': (v) => v.listsPage(),
  'listForm': (v) => v.listForm(),
  'list': (v) => v.listPage(),
  'item': (v) => v.itemForm(),
  'quick': (v) => v.quickAdd(),
  'categories': (v) => v.categoryPage(),
  'category': (v) => v.categoryForm(),
  'shop': (v) => v.listPage(),
  'checkout': (v) => v.expenseForm(),
  'budget': (v) => v.finance(),
  'budgetForm': (v) => v.budgetForm(),
  'expenses': (v) => v.history(),
  'expense': (v) => v.expenseForm(),
  'receipt': (v) => v.receipt(),
  'history': (v) => v.history(),
  'reports': (v) => v.finance(),
  'family': (v) => v.family(),
  'member': (v) => v.member(),
  'access': (v) => v.access(),
  'activity': (v) => v.activity(),
  'calendar': (v) => v.calendar(),
  'reminders': (v) => v.reminders(),
  'reminder': (v) => v.reminder(),
  'inbox': (v) => v.inbox(),
  'backup': (v) => v.backup(),
  'files': (v) => v.files(),
  'more': (v) => v.settings(),
  'appearance': (v) => v.appearance(),
  'account': (v) => v.account(),
  'help': (v) => v.help(),
  'preferences': (v) => v.preferences(),
};

class _AppState extends ConsumerState<GroceryApp> with WidgetsBindingObserver {
  late final GroceryStore repo = ref.read(storeProvider);
  late final SyncService sync = SyncService(repo);
  late final Alerts alerts = Alerts(repo, openNotification);
  Timer? timer;
  void openNotification(String route) {
    if (!mounted || repo.home.isEmpty) return;
    if (route == '/budget') {
      router.go(route);
    } else if (route == '/reminders' || route.startsWith('/list?')) {
      router.push(route);
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.platform) {
      unawaited(guard(alerts.start));
      unawaited(sync.start());
      timer = Timer.periodic(const Duration(seconds: 30), (_) => sync.tick());
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (widget.platform && state == AppLifecycleState.resumed) {
      unawaited(sync.tick());
      unawaited(guard(alerts.refresh));
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    alerts.dispose();
    sync.dispose();
    router.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  GoRoute route(String key) => GoRoute(
    path: '/$key',
    builder: (_, state) => View(
      key: state.pageKey,
      page: key,
      args: state.uri.queryParameters,
      sync: sync,
      alerts: alerts,
    ),
  );
  late final router = GoRouter(
    initialLocation: repo.home.isEmpty ? '/welcome' : '/home',
    routes: [
      StatefulShellRoute.indexedStack(
        branches: [
          for (final key in tabs) StatefulShellBranch(routes: [route(key)]),
        ],
        builder: (context, state, shell) => Scaffold(
          body: shell,
          bottomNavigationBar: NavigationBar(
            selectedIndex: shell.currentIndex,
            onDestinationSelected: (i) => shell.goBranch(i),
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.home_outlined),
                selectedIcon: Icon(Icons.home_rounded),
                label: 'Home',
              ),
              NavigationDestination(
                icon: Icon(Icons.checklist_outlined),
                selectedIcon: Icon(Icons.fact_check),
                label: 'Lists',
              ),
              NavigationDestination(
                icon: Icon(Icons.account_balance_wallet_outlined),
                selectedIcon: Icon(Icons.account_balance_wallet),
                label: 'Budget',
              ),
              NavigationDestination(
                icon: Icon(Icons.people_outline),
                selectedIcon: Icon(Icons.people),
                label: 'Family',
              ),
              NavigationDestination(
                icon: Icon(Icons.more_horiz),
                selectedIcon: Icon(Icons.settings),
                label: 'More',
              ),
            ],
          ),
        ),
      ),
      for (final key in screens.keys.where((e) => !tabs.contains(e)))
        route(key),
    ],
  );
  @override
  Widget build(BuildContext context) {
    final theme = ref.watch(
      storeProvider.select((s) => s.pref('theme', 'System')),
    );
    return MaterialApp.router(
      title: 'Smart Family Grocery List',
      debugShowCheckedModeBanner: false,
      scaffoldMessengerKey: messenger,
      theme: groceryTheme(false),
      darkTheme: groceryTheme(true),
      themeMode: theme == 'Dark'
          ? ThemeMode.dark
          : theme == 'Light'
          ? ThemeMode.light
          : ThemeMode.system,
      routerConfig: router,
    );
  }
}
