part of '../../app/app.dart';

const gap = SizedBox(height: 12, width: 12);
const space = SizedBox(height: 24);
const palette = [
  0xffc2410c,
  0xff15803d,
  0xff1d4ed8,
  0xff92400e,
  0xff854d0e,
  0xffb91c1c,
  0xffbe185d,
  0xff0369a1,
  0xff0e7490,
  0xff9a3412,
  0xff6d28d9,
  0xff9d174d,
  0xff475569,
];
const symbols = [
  Icons.apple_rounded,
  Icons.eco,
  Icons.egg_alt,
  Icons.bakery_dining,
  Icons.grain,
  Icons.set_meal,
  Icons.cookie,
  Icons.local_drink,
  Icons.ac_unit,
  Icons.spa,
  Icons.cleaning_services,
  Icons.soap,
  Icons.category,
];
Widget title(String text, [double size = 18, Color? color]) => Text(
  text,
  style: TextStyle(
    fontWeight: FontWeight.w700,
    fontSize: size,
    color: color,
    fontFeatures: const [FontFeature.tabularFigures()],
  ),
);
Widget art(String name, [double width = 96]) => ClipRRect(
  borderRadius: BorderRadius.circular(18),
  child: Image.asset(
    'assets/$name.png',
    width: width,
    excludeFromSemantics: true,
  ),
);
Widget action(IconData icon, String hint, VoidCallback? tap) =>
    IconButton(tooltip: hint, onPressed: tap, icon: Icon(icon));
Widget duo(Widget a, Widget b) => Row(
  children: [
    Expanded(child: a),
    gap,
    Expanded(child: b),
  ],
);
Widget spread(Widget a, Widget b) => Row(
  children: [
    Expanded(child: a),
    const SizedBox(width: 6),
    Flexible(
      flex: 1,
      fit: FlexFit.loose,
      child: Align(alignment: Alignment.centerRight, child: b),
    ),
  ],
);
Widget badge(IconData icon, Color color) => Container(
  width: 44,
  height: 44,
  decoration: BoxDecoration(
    color: Color.lerp(color, Colors.white, .87),
    borderRadius: BorderRadius.circular(14),
  ),
  child: Icon(icon, color: color),
);
Widget categoryBadge(Data r) => badge(
  symbols[r.i('icon') % symbols.length],
  Color(palette[r.i('color') % palette.length]),
);
Widget avatar(Data m) => CircleAvatar(
  backgroundColor: Color(palette[m.i('color') % palette.length]),
  foregroundColor: Colors.white,
  child: Text(m.name.isEmpty ? '?' : m.name.characters.first.toUpperCase()),
);
Map<String, String> labels(Iterable<Data> rows) => {
  for (final r in rows) r.id: r.name,
};
Map<String, String> choices(Iterable<String> values) => {
  for (final v in values) v: v,
};

class View extends ConsumerStatefulWidget {
  final String page;
  final Map<String, String> args;
  final SyncService sync;
  final Alerts alerts;
  const View({
    super.key,
    required this.page,
    required this.args,
    required this.sync,
    required this.alerts,
  });
  @override
  ConsumerState<View> createState() => ViewState();
}

class ViewState extends ConsumerState<View> {
  late final GroceryStore r = ref.read(storeProvider);
  ColorScheme get c => Theme.of(context).colorScheme;
  String get id => widget.args['id'] ?? '';
  String get page => widget.page;
  SyncService get sync => widget.sync;
  Alerts get alerts => widget.alerts;
  final form = GlobalKey<FormState>();
  final fields = <String, TextEditingController>{};
  final values = <String, String>{};
  final selected = <String>{};
  bool busy = false;
  String? scope;
  String? previousCurrency;
  String? previousSort;
  Timer? debounce;
  late DateTime period =
      DateTime.tryParse(widget.args['date'] ?? '') ?? DateTime.now();
  @override
  void initState() {
    super.initState();
    if (page == 'shop' && r.flag('awake', false)) {
      unawaited(guard(() => WakelockPlus.enable()));
    }
  }

  @override
  void dispose() {
    if (page == 'shop' && r.flag('awake', false)) {
      unawaited(guard(() => WakelockPlus.disable()));
    }
    for (final f in fields.values) {
      f.dispose();
    }
    debounce?.cancel();
    super.dispose();
  }

  void refresh() {
    if (mounted) setState(() {});
  }

  void set(String k, String v) {
    values[k] = v;
    refresh();
  }

  String val(String k, [String initial = '']) =>
      values.putIfAbsent(k, () => initial);
  TextEditingController ctrl(String k, [String initial = '']) =>
      fields.putIfAbsent(k, () => TextEditingController(text: initial));
  String text(String k, [String initial = '']) => ctrl(k, initial).text.trim();
  int numAt(String k, [int digits = 2]) => parseFixed(text(k), digits) ?? 0;
  void push(String path) {
    if (mounted) context.push('/$path');
  }

  void go(String path) {
    if (mounted) context.go('/$path');
  }

  void back() {
    if (!mounted) return;
    if (context.canPop()) {
      context.pop();
    } else {
      go('home');
    }
  }

  Future<void> submit(Future<void> Function() task) async {
    if (busy || !(form.currentState?.validate() ?? true)) return;
    busy = true;
    refresh();
    await guard(task);
    busy = false;
    refresh();
  }

  Future<bool> confirm(
    String heading,
    String detail, [
    String yes = 'Confirm',
  ]) async =>
      await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(heading),
          content: SingleChildScrollView(child: Text(detail)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(yes),
            ),
          ],
        ),
      ) ??
      false;
  Future<String?> choose(String heading, Map<String, String> options) =>
      showModalBottomSheet<String>(
        context: context,
        useSafeArea: true,
        showDragHandle: true,
        builder: (ctx) => ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
          children: [
            title(heading),
            gap,
            for (final o in options.entries)
              ListTile(
                title: Text(o.value),
                onTap: () => Navigator.pop(ctx, o.key),
                trailing: const Icon(Icons.chevron_right),
              ),
          ],
        ),
      );
  Widget btn(String label, Future<void> Function() task, {IconData? icon}) =>
      FilledButton.icon(
        onPressed: busy ? null : () => submit(task),
        icon: busy && ModalRoute.isCurrentOf(context) != false
            ? const SizedBox.square(
                dimension: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : icon == null
            ? null
            : Icon(icon),
        label: Text(label, textAlign: TextAlign.center),
      );
  Widget link(String label, VoidCallback tap) => TextButton(
    onPressed: tap,
    child: Text(label, textAlign: TextAlign.center),
  );
  Widget sub(String label) => Text(
    label,
    style: TextStyle(color: c.onSurfaceVariant, fontSize: 14, height: 1.45),
  );
  Widget panel(
    List<Widget> children, {
    Color? color,
    VoidCallback? tap,
    double pad = 16,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Material(
      clipBehavior: Clip.antiAlias,
      color: color ?? c.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(color == null ? 16 : 24),
        side: BorderSide(color: color ?? c.outlineVariant),
      ),
      child: InkWell(
        onTap: tap,
        child: Padding(
          padding: EdgeInsets.all(pad),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        ),
      ),
    ),
  );
  Widget tile(
    IconData icon,
    String label,
    VoidCallback tap, {
    String? hint,
    Widget? end,
    Widget? leading,
  }) => panel([
    ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
      leading: leading ?? Icon(icon, color: c.primary),
      title: title(label, 16),
      subtitle: hint == null ? null : sub(hint),
      trailing: end ?? const Icon(Icons.chevron_right),
      onTap: tap,
    ),
  ], pad: 0);
  Widget section(String label, [Widget? right]) => Padding(
    padding: const EdgeInsets.only(top: 8, bottom: 12),
    child: Row(
      children: [
        Expanded(child: title(label)),
        ?right,
      ],
    ),
  );
  Widget empty(
    String heading,
    String detail, [
    String? label,
    VoidCallback? tap,
    String image = 'basket',
  ]) => panel([
    Center(child: art(image, 130)),
    gap,
    Center(child: title(heading)),
    gap,
    Text(detail, textAlign: TextAlign.center),
    if (label != null && tap != null) ...[
      gap,
      OutlinedButton(onPressed: tap, child: Text(label)),
    ],
  ], pad: 24);
  Widget bar(double value, {Color? color}) => TweenAnimationBuilder<double>(
    duration: Duration(
      milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 240,
    ),
    tween: Tween(begin: 0, end: value.clamp(0, 1).toDouble()),
    builder: (_, v, _) => LinearProgressIndicator(
      value: v,
      minHeight: 9,
      borderRadius: BorderRadius.circular(16),
      backgroundColor: c.surfaceContainerHighest,
      color: color ?? c.primary,
    ),
  );
  Widget field(
    String k,
    String label, {
    String initial = '',
    bool required = false,
    int? digits,
    bool positive = false,
    int lines = 1,
    bool live = false,
    bool password = false,
    String? Function(String)? check,
    Widget? suffix,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: TextFormField(
      key: ValueKey(k),
      controller: ctrl(k, initial),
      maxLines: lines,
      obscureText: password,
      keyboardType: digits == null
          ? null
          : const TextInputType.numberWithOptions(decimal: true),
      decoration: InputDecoration(
        labelText: label,
        suffixIcon: suffix,
        errorMaxLines: 3,
      ),
      onChanged: live ? (_) => refresh() : null,
      validator: (raw) {
        final s = raw?.trim() ?? '';
        if (s.isEmpty) return required ? 'Enter $label' : null;
        if (s.length > 250) return 'Use up to 250 characters';
        if (digits != null &&
            (parseFixed(s, digits) == null ||
                positive && parseFixed(s, digits) == 0)) {
          return 'Use ${positive ? "a positive" : "a nonnegative"} number with up to $digits decimals';
        }
        return check?.call(s);
      },
    ),
  );
  Widget pick(
    String k,
    String label,
    Map<String, String> options, {
    String? initial,
  }) {
    final chosen = val(k, initial ?? options.keys.firstOrNull ?? '');
    if (!options.containsKey(chosen)) {
      values[k] = options.keys.firstOrNull ?? '';
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: DropdownButtonFormField<String>(
        key: ValueKey('$k-${values[k]}'),
        initialValue: values[k],
        isExpanded: true,
        decoration: InputDecoration(labelText: label),
        items: [
          for (final e in options.entries)
            DropdownMenuItem(
              value: e.key,
              child: Text(e.value, overflow: TextOverflow.ellipsis),
            ),
        ],
        onChanged: (v) => set(k, v!),
        validator: (v) => v == null ? 'Choose $label' : null,
      ),
    );
  }

  Widget dateField(
    String k,
    String label, {
    String? initial,
    bool optional = false,
    bool time = false,
  }) {
    final current = val(k, initial ?? (optional ? '' : day(DateTime.now())));
    final dt = DateTime.tryParse(current) ?? DateTime.now();
    return tile(
      time ? Icons.schedule : Icons.calendar_today,
      label,
      () async {
        final d = await showDatePicker(
          context: context,
          initialDate: dt,
          firstDate: DateTime(1900),
          lastDate: DateTime(2200),
        );
        if (d == null || !mounted) return;
        if (time) {
          final t = await showTimePicker(
            context: context,
            initialTime: TimeOfDay.fromDateTime(dt),
          );
          if (t != null) {
            set(
              k,
              DateTime(
                d.year,
                d.month,
                d.day,
                t.hour,
                t.minute,
              ).toIso8601String(),
            );
          }
        } else {
          set(k, day(d));
        }
      },
      hint: current.isEmpty
          ? 'Optional'
          : time
          ? DateFormat('d MMM yyyy · h:mm a').format(dt)
          : r.date(current),
      end: optional && current.isNotEmpty
          ? action(Icons.clear, 'Clear date', () => set(k, ''))
          : null,
    );
  }

  Widget toggle(String k, String label, [bool initial = false]) =>
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(label),
        value: val(k, initial ? '1' : '0') == '1',
        onChanged: (v) => set(k, v ? '1' : '0'),
      );
  Widget filters(String k, List<String> names) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: Row(
      children: [
        for (final name in names)
          Padding(
            padding: const EdgeInsets.only(right: 8, bottom: 10),
            child: ChoiceChip(
              label: Text(name),
              selected: val(k, names.first) == name,
              onSelected: (_) => set(k, name),
            ),
          ),
      ],
    ),
  );
  Widget search(String hint) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextField(
      controller: ctrl('search'),
      onChanged: (s) {
        debounce?.cancel();
        debounce = Timer(const Duration(milliseconds: 200), refresh);
      },
      decoration: InputDecoration(
        prefixIcon: const Icon(Icons.search),
        hintText: hint,
        suffixIcon: text('search').isEmpty
            ? null
            : action(Icons.close, 'Clear', () {
                ctrl('search').clear();
                refresh();
              }),
      ),
    ),
  );
  bool matches(String s) =>
      s.toLowerCase().contains(text('search').toLowerCase());
  Widget monthNav() => Row(
    children: [
      action(Icons.chevron_left, 'Previous month', () {
        period = shift(period, -1);
        refresh();
      }),
      Expanded(
        child: Center(
          child: link(DateFormat('MMMM yyyy').format(period), () async {
            final d = await showDatePicker(
              context: context,
              initialDate: period,
              firstDate: DateTime(1900),
              lastDate: DateTime(2200),
              initialDatePickerMode: DatePickerMode.year,
            );
            if (d != null) {
              period = d;
              refresh();
            }
          }),
        ),
      ),
      action(Icons.chevron_right, 'Next month', () {
        period = shift(period, 1);
        refresh();
      }),
    ],
  );
  Widget frame(
    String heading,
    List<Widget> children, {
    List<Widget>? actions,
    Widget? footer,
    Widget? fab,
  }) {
    Widget constrain(Widget child) => Center(
      heightFactor: 1,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 680),
        child: child,
      ),
    );
    return Scaffold(
      appBar: heading.isEmpty
          ? null
          : AppBar(title: Text(heading), actions: actions),
      body: SafeArea(
        child: constrain(
          Form(
            key: form,
            child: ListView(
              scrollCacheExtent: footer == null
                  ? null
                  : const ScrollCacheExtent.pixels(4000),
              padding: EdgeInsets.fromLTRB(16, 12, 16, fab == null ? 32 : 100),
              children: children,
            ),
          ),
        ),
      ),
      floatingActionButton: fab,
      bottomNavigationBar: footer == null
          ? null
          : SafeArea(
              top: false,
              child: constrain(
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  child: SizedBox(width: double.infinity, child: footer),
                ),
              ),
            ),
    );
  }

  Widget add(String label, String path) => FloatingActionButton.extended(
    heroTag: page,
    onPressed: () => push(path),
    icon: const Icon(Icons.add),
    label: Text(label),
  );
  Widget unavailable() => frame('Unavailable', [
    empty(
      'Record unavailable',
      'It may have been removed or belong to another household.',
      'Go home',
      () => go('home'),
    ),
  ]);
  @override
  Widget build(BuildContext context) {
    ref.watch(storeProvider);
    if (tabs.contains(page)) {
      if (scope != r.hid) {
        values.clear();
        selected.clear();
        fields['search']?.clear();
        period = DateTime.now();
        scope = r.hid;
      }
      if (previousCurrency != r.currency) values.remove('currency');
      if (previousSort != r.pref('sort')) values.remove('sort');
      previousCurrency = r.currency;
      previousSort = r.pref('sort');
    }
    return screens[page]!(this);
  }
}
