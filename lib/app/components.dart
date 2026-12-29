part of '../app.dart';

const gap = SizedBox(height: 12);
const space = SizedBox(height: 24);
Widget heading(String title, [double size = 18]) => Text(
  title,
  style: TextStyle(
    fontWeight: FontWeight.w700,
    fontSize: size,
    height: 1.3,
    fontFeatures: const [FontFeature.tabularFigures()],
  ),
);
Widget pair(Widget left, Widget right, {double width = 12}) => Row(
  crossAxisAlignment: CrossAxisAlignment.center,
  children: [
    Expanded(child: left),
    SizedBox(width: width),
    Expanded(child: right),
  ],
);
Widget spread(Widget left, Widget right) => Row(
  children: [
    Expanded(child: left),
    const SizedBox(width: 6),
    Flexible(flex: 0, child: right),
  ],
);
Widget ic(IconData icon, String tip, VoidCallback onTap) =>
    IconButton(tooltip: tip, onPressed: onTap, icon: Icon(icon));
Widget link(String text, VoidCallback onTap) =>
    TextButton(onPressed: onTap, child: Text(text));
Widget action(
  String name,
  VoidCallback? tap, {
  bool outline = false,
  IconData? icon,
}) {
  final child = Row(
    mainAxisSize: MainAxisSize.min,
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      if (icon != null) ...[Icon(icon, size: 20), const SizedBox(width: 6)],
      Flexible(child: Text(name, textAlign: TextAlign.center)),
    ],
  );
  return outline
      ? OutlinedButton(onPressed: tap, child: child)
      : FilledButton(onPressed: tap, child: child);
}

Widget bounded(Widget child) => Align(
  alignment: Alignment.topCenter,
  heightFactor: 1,
  child: ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 720),
    child: child,
  ),
);
Widget graphic(String name, double width) => Center(
  child: ClipRRect(
    borderRadius: BorderRadius.circular(24),
    child: Image.asset(
      'assets/images/$name.png',
      width: width,
      excludeFromSemantics: true,
    ),
  ),
);
Widget symbol(IconData icon, [int i = 1, double size = 40]) => Container(
  width: size,
  height: size,
  decoration: BoxDecoration(
    borderRadius: BorderRadius.circular(12),
    color: Color(pastels[i]),
  ),
  child: Icon(icon, size: size * .57, color: Color(palette[i])),
);
Widget catSymbol(Entry? c) =>
    symbol(catIcons[c?.n('icon') ?? 12], c?.n('color') ?? 12, 36);

extension Layout on PageState {
  Widget frame(
    String title,
    List<Widget> children, {
    List<Widget>? actions,
    Widget? bottom,
    Widget? fab,
    Widget? body,
  }) {
    return Scaffold(
      appBar: title.isEmpty
          ? null
          : AppBar(
              title: Text(title, maxLines: 2, overflow: TextOverflow.ellipsis),
              actions: actions,
              toolbarHeight: 68,
            ),
      floatingActionButton: fab,
      body: SafeArea(
        child: bounded(
          body ??
              ListView.separated(
                key: PageStorageKey(widget.uri.toString()),
                padding: EdgeInsets.fromLTRB(
                  16,
                  title.isEmpty ? 16 : 8,
                  16,
                  fab == null ? 32 : 104,
                ),
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                itemCount: children.length,
                itemBuilder: (_, i) => children[i],
                separatorBuilder: (_, i) => gap,
              ),
        ),
      ),
      bottomNavigationBar: bottom == null
          ? null
          : Material(
              color: colors.surface,
              child: SafeArea(
                top: false,
                child: bounded(
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      border: Border(
                        top: BorderSide(color: colors.outlineVariant),
                      ),
                    ),
                    child: busy
                        ? const Center(
                            heightFactor: 1.4,
                            child: CircularProgressIndicator(),
                          )
                        : bottom,
                  ),
                ),
              ),
            ),
    );
  }

  Widget small(String text) => Text(
    text,
    style: TextStyle(
      fontSize: 13,
      color: colors.onSurfaceVariant,
      height: 1.45,
    ),
  );
  Widget section(String title, [String? button, VoidCallback? tap]) => Padding(
    padding: const EdgeInsets.only(top: 6),
    child: spread(heading(title), ifButton(button, tap)),
  );
  Widget ifButton(String? s, VoidCallback? tap) =>
      tap == null ? const SizedBox.shrink() : link(s!, tap);
  Widget panel(
    List<Widget> children, {
    bool hero = false,
    double pad = 16,
    VoidCallback? tap,
  }) {
    final radius = BorderRadius.circular(hero ? 24 : 16);
    return Material(
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(color: colors.outlineVariant),
      ),
      color: hero ? colors.primaryContainer : colors.surface,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: tap,
        borderRadius: radius,
        child: Padding(
          padding: EdgeInsets.all(pad),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: children,
          ),
        ),
      ),
    );
  }

  Widget tile(IconData icon, String name, String route, [String? subtitle]) =>
      ListTile(
        leading: Icon(icon, color: colors.primary),
        title: Text(name),
        subtitle: subtitle == null ? null : small(subtitle),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => push(route),
      );
  Widget progress(double v, {Color? color}) => TweenAnimationBuilder<double>(
    duration: Duration(
      milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 260,
    ),
    tween: Tween(begin: 0, end: v.clamp(0.0, 1.0)),
    builder: (_, x, child) => LinearProgressIndicator(
      value: x,
      color: color,
      backgroundColor: colors.surfaceContainer,
      minHeight: 9,
      borderRadius: BorderRadius.circular(12),
    ),
  );
  Widget empty(
    String text, [
    String? button,
    VoidCallback? tap,
    String image = 'basket',
  ]) => panel([
    graphic(image, 120),
    gap,
    Center(child: heading(text, 16)),
    if (tap != null) ...[gap, action(button!, tap, outline: true)],
  ]);
  Widget avatar(Entry e, [double r = 20]) => CircleAvatar(
    radius: r,
    backgroundColor: e.id == b.me ? colors.primary : colors.secondary,
    foregroundColor: e.id == b.me ? colors.onPrimary : colors.onSecondary,
    child: Text(
      e.name.characters.first.toUpperCase(),
      style: TextStyle(fontSize: r * .86, fontWeight: FontWeight.bold),
    ),
  );
  Widget field(
    String key,
    String label, {
    String initial = '',
    bool numeric = false,
    bool secret = false,
    int lines = 1,
    ValueChanged<String>? changed,
    Widget? prefix,
    Widget? suffix,
    String? hint,
  }) => TextField(
    key: ValueKey(key),
    controller: controller(key, initial),
    obscureText: secret,
    maxLines: lines,
    keyboardType: numeric
        ? const TextInputType.numberWithOptions(decimal: true)
        : null,
    textCapitalization: secret || numeric || key == 'email'
        ? TextCapitalization.none
        : TextCapitalization.sentences,
    onChanged: changed,
    decoration: InputDecoration(
      labelText: label,
      hintText: hint,
      prefixIcon: prefix,
      suffixIcon: suffix,
    ),
  );
  Widget search(String label) => field(
    'search',
    label,
    prefix: const Icon(Icons.search),
    changed: (s) {
      debounce?.cancel();
      debounce = Timer(const Duration(milliseconds: 180), () {
        if (mounted) redraw(() => query = s.trim().toLowerCase());
      });
    },
    suffix: query.isEmpty
        ? null
        : ic(Icons.close, 'Clear', () {
            controller('search').clear();
            changeSearch();
          }),
  );
  void changeSearch() {
    debounce?.cancel();
    redraw(() => query = '');
  }

  Widget options(String key, List<String> choices, String initial) =>
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final c in choices)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text(c),
                  selected: val(key, initial) == c,
                  showCheckmark: false,
                  shape: const StadiumBorder(),
                  selectedColor: colors.primaryContainer,
                  side: BorderSide(
                    color: val(key, initial) == c
                        ? colors.primary
                        : colors.outlineVariant,
                  ),
                  onSelected: (_) => change(key, c),
                ),
              ),
          ],
        ),
      );
  Widget select(
    String key,
    String label,
    Map<String, String> choices,
    String initial, {
    ValueChanged<String>? onChange,
  }) {
    final v = val(key, initial);
    return DropdownButtonFormField<String>(
      key: ValueKey('$key:$v'),
      isExpanded: true,
      initialValue: choices.containsKey(v) ? v : null,
      decoration: InputDecoration(labelText: label),
      items: [
        for (final e in choices.entries)
          DropdownMenuItem(
            value: e.key,
            child: Text(e.value, overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: (v) {
        if (v != null) {
          change(key, v);
          onChange?.call(v);
        }
      },
    );
  }

  Widget pick(
    String k,
    String label,
    List<String> options,
    String initial, {
    ValueChanged<String>? onChange,
  }) => select(
    k,
    label,
    {for (final o in options) o: o},
    initial,
    onChange: onChange,
  );
  Widget dateField(
    String k,
    String title,
    String initial, {
    bool clear = false,
  }) {
    final date = val(k, initial);
    return InkWell(
      onTap: () async {
        final selected = await showDatePicker(
          context: context,
          initialDate: DateTime.tryParse(date) ?? DateTime.now(),
          firstDate: DateTime(1900),
          lastDate: DateTime(2200),
        );
        if (selected != null) change(k, day(selected));
      },
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: title,
          suffixIcon: clear && date.isNotEmpty
              ? ic(Icons.close, 'Clear date', () => change(k, ''))
              : const Icon(Icons.calendar_today_outlined, size: 20),
        ),
        child: Text(date.isEmpty ? 'Optional' : b.date(date)),
      ),
    );
  }

  Widget fab(String title, String route) => FloatingActionButton.extended(
    heroTag: route,
    backgroundColor: colors.primary,
    foregroundColor: colors.onPrimary,
    onPressed: () => push(route),
    icon: const Icon(Icons.add),
    label: Text(title),
  );
  Widget monthBar() => panel([
    Row(
      children: [
        ic(
          Icons.chevron_left,
          'Previous month',
          () => redraw(() => month = shift(month, -1)),
        ),
        Expanded(
          child: TextButton(
            onPressed: () async {
              final d = await showDatePicker(
                context: context,
                initialDate: month,
                initialDatePickerMode: DatePickerMode.year,
                firstDate: DateTime(1900),
                lastDate: DateTime(2200),
              );
              if (d != null && mounted) redraw(() => month = d);
            },
            child: heading(DateFormat('MMMM yyyy').format(month), 16),
          ),
        ),
        ic(
          Icons.chevron_right,
          'Next month',
          () => redraw(() => month = shift(month, 1)),
        ),
      ],
    ),
  ], pad: 2);
  Future<Entry?> chooseList({String? except, String? currency}) async {
    final choices = b.active
        .where(
          (e) => e.id != except && (currency == null || currency == e.currency),
        )
        .toList();
    if (choices.isEmpty) {
      if (except == null) {
        push('/listForm');
      } else {
        toast('Create another list in the same currency first.');
      }
      return null;
    }
    if (choices.length == 1) return choices.first;
    final target = await choose('Choose a list', {
      for (final l in choices) l.id: l.name,
    });
    return mounted ? b.get(target ?? '') : null;
  }

  Future<void> share(String text) =>
      SharePlus.instance.share(ShareParams(text: text));
}
