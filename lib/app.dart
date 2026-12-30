import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:share_plus/share_plus.dart';
import 'package:file_picker/file_picker.dart';

import 'core/domain.dart';
import 'core/repository.dart';
import 'core/theme.dart';
import 'core/platform.dart';
import 'core/privacy.dart';
import 'core/sync.dart';
import 'core/transfer.dart';
part 'app/components.dart';
part 'features/dashboard.dart';
part 'features/lists.dart';
part 'features/items.dart';
part 'features/finance.dart';
part 'features/family.dart';
part 'features/reminders.dart';
part 'features/settings.dart';

final repository = Provider<Repository>(
  (ref) => throw StateError('Open the database first'),
);
final initial = Provider<Book>(
  (ref) => throw StateError('Load the household first'),
);

class Catalog extends Notifier<Book> {
  int sequence = 0;
  Future<void> settled = Future.value();
  @override
  Book build() {
    final sub = ref.watch(repository).changes.stream.listen((_) {
      settled = reload();
    });
    ref.onDispose(sub.cancel);
    return ref.watch(initial);
  }

  Future<void> reload() async {
    final seq = ++sequence;
    final repo = ref.read(repository);
    final b = await repo.db.transaction((tx) => repo.read(tx));
    if (ref.mounted && seq == sequence) state = b;
  }
}

final catalog = NotifierProvider<Catalog, Book>(Catalog.new);
final syncService = Provider((ref) {
  final service = SyncService(ref.watch(repository));
  ref.onDispose(service.dispose);
  return service;
});
const tabs = ['Home', 'Lists', 'Budget', 'Family', 'More'];
const tabIcons = [
  Icons.home_outlined,
  Icons.checklist_outlined,
  Icons.account_balance_wallet_outlined,
  Icons.people_outline,
  Icons.more_horiz,
];
const selectedIcons = [
  Icons.home,
  Icons.checklist_rounded,
  Icons.account_balance_wallet,
  Icons.people,
  Icons.more_horiz,
];
const routes = [
  'intro',
  'setup',
  'notifications',
  'listForm',
  'list/:id',
  'item/:id',
  'quick',
  'categories',
  'shop/:id',
  'checkout/:id',
  'budgetForm',
  'expenses',
  'expenseForm',
  'expense/:id',
  'history',
  'receipt/:id',
  'reports',
  'member',
  'invite',
  'sync',
  'account',
  'calendar',
  'reminders',
  'reminder',
  'backup',
  'transfer',
  'settings',
  'appearance',
  'help',
  'privacy',
];
GoRouter makeRouter(bool ready) => GoRouter(
  initialLocation: ready ? '/home' : '/intro',
  routes: [
    StatefulShellRoute.indexedStack(
      builder: (context, state, shell) => Scaffold(
        body: shell,
        bottomNavigationBar: DecoratedBox(
          decoration: BoxDecoration(
            border: Border(
              top: BorderSide(color: Theme.of(context).dividerColor),
            ),
          ),
          child: NavigationBar(
            selectedIndex: shell.currentIndex,
            onDestinationSelected: (i) =>
                shell.goBranch(i, initialLocation: i == shell.currentIndex),
            destinations: [
              for (final (i, t) in tabs.indexed)
                NavigationDestination(
                  icon: Icon(tabIcons[i]),
                  selectedIcon: Icon(
                    selectedIcons[i],
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  label: t,
                ),
            ],
          ),
        ),
      ),
      branches: [
        for (final t in tabs)
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/${t.toLowerCase()}',
                builder: (_, s) =>
                    Screen(s.uri, key: ValueKey(s.uri.toString())),
              ),
            ],
          ),
      ],
    ),
    for (final route in routes)
      GoRoute(path: '/$route', builder: (_, s) => Screen(s.uri)),
  ],
);

class GroceryApp extends ConsumerStatefulWidget {
  const GroceryApp({super.key, this.platform = true});
  final bool platform;
  @override
  ConsumerState<GroceryApp> createState() => _AppState();
}

class _AppState extends ConsumerState<GroceryApp> with WidgetsBindingObserver {
  late final router = makeRouter(ref.read(initial).ready);
  Timer? timer;
  bool ticking = false;
  SyncService? foregroundSync;
  bool active = true;
  @override
  void initState() {
    super.initState();
    if (widget.platform) {
      foregroundSync = ref.read(syncService);
      WidgetsBinding.instance.addObserver(this);
      Device.onOpen = (payload) async {
        final parts = payload.split('|');
        final book = ref.read(catalog);
        if (!mounted ||
            parts.length != 2 ||
            !book.homes.any((e) => e.id == parts.first)) {
          return;
        }
        final route = parts.last;
        if (!RegExp(r'^/(reminders|family|budget(\?.*)?|list/[a-f0-9-]+)$')
            .hasMatch(route)) {
          return;
        }
        if (book.home.id != parts.first) {
          await ref.read(repository).set('current', parts.first);
          await ref.read(catalog.notifier).settled;
          router.go('/home');
        }
        if (!mounted) return;
        if (route.startsWith('/budget') || route == '/family') {
          router.go(route);
        } else {
          router.push(route);
        }
      };
      Device.listen();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && active) foregroundSync?.watch(ref.read(catalog));
        tick();
      });
      timer = Timer.periodic(const Duration(seconds: 25), (_) => tick());
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.paused || s == AppLifecycleState.detached) {
      active = false;
      foregroundSync?.stopWatching();
    }
    if (s == AppLifecycleState.resumed) {
      active = true;
      ref.read(catalog.notifier).reload();
      tick();
    }
  }

  Future<void> tick() async {
    if (!mounted || !active || ticking) return;
    ticking = true;
    try {
      final b = ref.read(catalog);
      if (!b.ready) return;
      await Device.openPending();
      await ref.read(repository).due(b, DateTime.now());
      await ref.read(syncService).automatic();
    } on Object {
      /* Persisted schedules and pending operations are retried on resume. */
    } finally {
      ticking = false;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    foregroundSync?.stopWatching();
    timer?.cancel();
    router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.platform) {
      ref.listen(catalog, (old, b) {
        if (active) foregroundSync?.watch(b);
        Device.reconcile(ref.read(repository), b);
      });
    }
    final theme = ref.watch(catalog.select((b) => b.pref('theme', 'System')));
    return MaterialApp.router(
      routerConfig: router,
      title: 'Smart Family Grocery List',
      debugShowCheckedModeBanner: false,
      theme: groceryTheme(false),
      darkTheme: groceryTheme(true),
      themeMode: theme == 'Light'
          ? ThemeMode.light
          : theme == 'Dark'
          ? ThemeMode.dark
          : ThemeMode.system,
    );
  }
}

class Screen extends ConsumerStatefulWidget {
  final Uri uri;
  const Screen(this.uri, {super.key});
  @override
  ConsumerState<Screen> createState() => PageState();
}

class PageState extends ConsumerState<Screen> {
  void redraw(VoidCallback update) {
    if (mounted) setState(update);
  }

  String get path => widget.uri.pathSegments.first;
  String get id => widget.uri.pathSegments.elementAtOrNull(1) ?? arg('id');
  String arg(String k) => widget.uri.queryParameters[k] ?? '';
  Book get b => ref.read(catalog);
  Repository get repo => ref.read(repository);
  SyncService get sync => ref.read(syncService);
  ColorScheme get colors => Theme.of(context).colorScheme;
  final values = <String, dynamic>{};
  final controllers = <String, TextEditingController>{};
  final selected = <String>{};
  bool busy = false;
  Timer? debounce;
  late DateTime month =
      DateTime.tryParse('${arg("month")}-01') ?? DateTime.now();
  String query = '';
  T val<T>(String key, T fallback) => values[key] as T? ?? fallback;
  void change(String k, dynamic v) {
    if (mounted) setState(() => values[k] = v);
  }

  TextEditingController controller(String k, [String initial = '']) =>
      controllers.putIfAbsent(k, () => TextEditingController(text: initial));
  String input(String key, [String fallback = '']) =>
      controller(key, fallback).text.trim();
  void push(String route) {
    if (!mounted) return;
    if (route.startsWith('/budget?') || route == '/family') {
      context.go(route);
    } else {
      context.push(route);
    }
  }

  void go(String route) {
    if (mounted) context.go(route);
  }

  void back() {
    if (mounted) {
      if (context.canPop()) {
        context.pop();
      } else {
        go('/home');
      }
    }
  }

  void toast(String s, {VoidCallback? undo}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(s),
          action: undo == null
              ? null
              : SnackBarAction(label: 'Undo', onPressed: undo),
        ),
      );
  }

  Future<void> run(
    Future<void> Function() fn, {
    String? success,
    bool close = false,
  }) async {
    if (!mounted || busy) return;
    setState(() => busy = true);
    try {
      await fn();
      if (!mounted) return;
      await ref.read(catalog.notifier).settled;
      if (success != null) toast(success);
      if (close) back();
    } on Problem catch (e) {
      toast(e.message);
    } on FormatException {
      toast('Check the format and try again.');
    } on Object catch (e) {
      debugPrint('Action failed (${e.runtimeType})');
      toast(
        'Could not save. Check for duplicates or missing details and try again.',
      );
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<bool> confirm(
    String title,
    String message, [
    String action = 'Confirm',
  ]) async =>
      (await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          scrollable: true,
          title: Text(title),
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => c.pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(onPressed: () => c.pop(true), child: Text(action)),
          ],
        ),
      )) ??
      false;
  Future<String?> choose(String title, Map<String, String> entries) =>
      showModalBottomSheet<String>(
        context: context,
        showDragHandle: true,
        builder: (c) => SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: [
              Padding(padding: const EdgeInsets.all(16), child: heading(title)),
              for (final e in entries.entries)
                ListTile(title: Text(e.value), onTap: () => c.pop(e.key)),
            ],
          ),
        ),
      );
  @override
  void initState() {
    super.initState();
    if (path == 'shop' && b.enabled('awake', false)) Device.awake(true);
  }

  @override
  void dispose() {
    if (path == 'shop') Device.awake(false);
    for (final c in controllers.values) {
      c.dispose();
    }
    debounce?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final book = ref.watch(catalog);
    if (!book.ready && !['intro', 'setup', 'privacy'].contains(path)) {
      return const SizedBox.shrink();
    }
    if (id.isNotEmpty && book.get(id) == null) {
      return frame('Unavailable', [
        const Text('This record has been removed.'),
      ]);
    }
    return switch (path) {
      'intro' => intro(),
      'setup' => setup(),
      'home' => dashboard(),
      'lists' => lists(),
      'listForm' => listForm(),
      'list' || 'shop' => items(),
      'item' => itemForm(),
      'quick' => quick(),
      'categories' => categoryPage(),
      'checkout' || 'expenseForm' => payment(),
      'budget' || 'reports' => budget(),
      'budgetForm' => budgetForm(),
      'expenses' || 'history' => expenses(),
      'expense' || 'receipt' => receipt(),
      'family' => family(),
      'member' => member(),
      'invite' || 'sync' || 'account' => account(),
      'calendar' || 'reminders' => reminders(),
      'reminder' => reminderForm(),
      'notifications' => inbox(),
      'more' => more(),
      'settings' || 'appearance' => settings(),
      'backup' || 'transfer' => transfer(),
      'help' => help(),
      'privacy' => privacy(),
      _ => throw StateError('Unknown route'),
    };
  }
}
