part of '../app.dart';

extension Items on PageState {
  Future<void> reversible(
    List<Entry> before,
    List<Entry> after,
    String message,
  ) async {
    final snapshot = b;
    await run(() async {
      await repo.save(snapshot, after);
      await ref.read(catalog.notifier).settled;
      final current = b;
      toast(message, undo: () => run(() => repo.save(current, before)));
    });
  }

  Future<void> itemMenu(List<Entry> items) async {
    if (items.isEmpty) return;
    final item = items.first;
    final a = await choose(
      items.length == 1 ? item.name : '${items.length} selected',
      {
        if (items.length == 1) ...{'edit': 'Edit item', 'copy': 'Duplicate'},
        'move': 'Move to another list',
        'delete': 'Delete',
      },
    );
    if (a == null || !mounted) return;
    if (a == 'edit') {
      push('/item/$id?edit=${item.id}');
      return;
    }
    if (a == 'copy') {
      await run(() => repo.addItems(b, [copyItem(item, id)]));
      return;
    }
    if (a == 'move') {
      final target = await chooseList(except: id, currency: item.currency);
      if (target == null) return;
      await reversible(items, [
        for (final e in items) e.withData({'list': target.id}),
      ], 'Moved to ${target.name}');
    } else {
      if (!await confirm(
        'Delete ${items.length} item(s)?',
        'Remove from this list?',
        'Delete',
      )) {
        return;
      }
      await reversible(items, items.map(removed).toList(), 'Items removed');
    }
    if (mounted) redraw(selected.clear);
  }

  Future<void> priceDialog(Entry i) async {
    String value = decimal(i.n('actual', i.n('price')));
    final result = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Actual price per ${i.s("unit")}'),
        content: TextFormField(
          initialValue: value,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          onChanged: (s) => value = s,
        ),
        actions: [
          TextButton(onPressed: () => c.pop(), child: const Text('Cancel')),
          FilledButton(
            onPressed: () => c.pop(value),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (result != null) {
      await run(
        () => repo.save(b, [
          i.withData({'actual': fixed(result)}),
        ]),
      );
    }
  }

  Widget itemRow(Entry i, bool editable, bool shop) {
    final selecting = selected.isNotEmpty;
    void selectRow() => redraw(() {
      if (!selected.remove(i.id)) selected.add(i.id);
    });
    void toggle() => reversible(
      [i],
      [
        i.withData({
          'done': !i.done,
          'buyer': i.done ? '' : b.me,
          'bought': i.done ? '' : stamp(),
        }),
      ],
      i.done ? 'Back on the list' : '${i.name} purchased',
    );
    void step(int delta) => run(
      () => repo.addItems(b, [
        i.withData({'q': math.max(1, i.q + delta)}),
      ]),
    );
    final assigned = b.get(i.s('member'));
    return InkWell(
      key: ValueKey(i.id),
      onTap: !editable
          ? null
          : selecting
          ? selectRow
          : shop
          ? toggle
          : () => push('/item/$id?edit=${i.id}'),
      onLongPress: editable ? selectRow : null,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        color: selected.contains(i.id)
            ? colors.secondaryContainer
            : i.done
            ? colors.surfaceContainer
            : null,
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
        child: Column(
          children: [
            Row(
              children: [
                Transform.scale(
                  scale: shop ? 1.25 : 1,
                  child: Checkbox(
                    semanticLabel: 'Purchase ${i.name}',
                    value: selecting ? selected.contains(i.id) : i.done,
                    onChanged: editable
                        ? (_) => selecting ? selectRow() : toggle()
                        : null,
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${i.s("priority") == "High" ? "★ " : ""}${i.name}',
                        style: TextStyle(
                          fontSize: shop ? 18 : 16,
                          fontWeight: FontWeight.w500,
                          decoration: i.done
                              ? TextDecoration.lineThrough
                              : null,
                        ),
                      ),
                      small(
                        '${i.amount}${b.enabled("prices") && !shop ? " · ${money(i.n("price"), i.currency)}/${i.s("unit")}" : ""}',
                      ),
                      if (i.s('notes').isNotEmpty) small(i.s('notes')),
                    ],
                  ),
                ),
                if (assigned != null) avatar(assigned, 13),
                const SizedBox(width: 5),
                if (!shop && b.enabled('prices'))
                  Flexible(
                    child: heading(
                      money(i.done ? i.actual : i.estimate, i.currency),
                      14,
                    ),
                  ),
                if (!shop && editable)
                  ic(Icons.more_vert, 'Item actions', () => itemMenu([i])),
              ],
            ),
            if (shop && editable)
              Row(
                children: [
                  ic(
                    Icons.remove,
                    'Decrease quantity',
                    () => i.q > 1000
                        ? step(-1000)
                        : push('/item/$id?edit=${i.id}'),
                  ),
                  Flexible(child: Text(i.amount)),
                  ic(Icons.add, 'Increase quantity', () => step(1000)),
                  const Spacer(),
                  Flexible(
                    flex: 2,
                    child: TextButton.icon(
                      onPressed: () => priceDialog(i),
                      icon: const Icon(Icons.edit_outlined, size: 16),
                      label: Text(money(i.actual, i.currency)),
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget items() {
    final l = b.get(id)!;
    final shop = path == 'shop';
    final editable = b.edit && l.s('status') == 'Active';
    final all = b.items(id);
    final bought = all.where((e) => e.done);
    final pending = all.length - bought.length;
    final filter = val('filter', b.enabled('purchased') ? 'All' : 'Pending');
    final sort = val('sort', b.enabled('group') ? 'Category' : 'Name');
    final visible = all
        .where(
          (i) => shop
              ? !i.done
              : i.name.toLowerCase().contains(query) &&
                    (filter == 'All' || (filter == 'Purchased') == i.done),
        )
        .toList();
    const priorities = ['High', 'Normal', 'Low'];
    visible.sort(
      (a, b) => switch (sort) {
        'Price' => b.estimate.compareTo(a.estimate),
        'Priority' =>
          priorities
              .indexOf(a.s('priority', 'Normal'))
              .compareTo(priorities.indexOf(b.s('priority', 'Normal'))),
        _ => a.name.compareTo(b.name),
      },
    );
    List<Widget> group(
      String title,
      Iterable<Entry> items,
      Entry? cat, {
      bool collapse = false,
    }) {
      if (items.isEmpty) return [];
      final key = 'group:$title';
      final open = val(key, !collapse);
      return [
        panel([
          ListTile(
            leading: cat == null ? null : catSymbol(cat),
            title: heading(title, 16),
            trailing: Icon(open ? Icons.expand_less : Icons.expand_more),
            onTap: () => change(key, !open),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 160),
            child: open
                ? Column(
                    children: [
                      for (final i in items) ...[
                        const Divider(height: 1),
                        itemRow(i, editable, shop),
                      ],
                    ],
                  )
                : const SizedBox.shrink(),
          ),
        ], pad: 0),
      ];
    }

    final estimate = money(all.sum((i) => i.estimate), l.currency);
    return frame(
      l.name,
      [
        panel([
          if (shop) small('Shopping mode'),
          spread(
            heading('${bought.length} of ${all.length} items purchased', 16),
            Text(shop ? '$pending left' : estimate),
          ),
          if (l.s('date').isNotEmpty) small('Planned · ${b.date(l.s("date"))}'),
          if (l.s('store').isNotEmpty) small(l.s('store')),
          if (l.s('notes').isNotEmpty) Text(l.s('notes')),
          gap,
          progress(all.isEmpty ? 0 : bought.length / all.length),
        ], hero: !shop),
        if (!shop) ...[
          search('Search items in this list'),
          options('filter', ['All', 'Pending', 'Purchased'], filter),
          pick('sort', 'Sort by', [
            'Category',
            'Name',
            'Priority',
            'Price',
          ], sort),
          if (editable)
            spread(
              link('Quick add & favorites', () => push('/quick?id=$id')),
              link(
                selected.isEmpty ? 'Select all' : 'Clear',
                () => redraw(() {
                  if (selected.isEmpty) {
                    selected.addAll(visible.map((e) => e.id));
                  } else {
                    selected.clear();
                  }
                }),
              ),
            ),
        ],
        if (all.isEmpty)
          empty(
            'No groceries yet',
            'Add Item',
            editable ? () => push('/item/$id') : null,
          )
        else if (visible.isEmpty && !shop)
          small('No matching items.'),
        if (sort == 'Category' || shop)
          for (final c
              in b.records.values
                  .where((e) => e.kind == 'category')
                  .sortedByOrder())
            ...group(c.name, visible.where((i) => i.s('cat') == c.id), c)
        else
          for (final i in visible) panel([itemRow(i, editable, false)], pad: 0),
        if (shop)
          ...group(
            'Purchased (${bought.length})',
            bought,
            null,
            collapse: true,
          ),
      ],
      actions: shop
          ? [link('Exit', back)]
          : [
              ic(Icons.share_outlined, 'Share list', () => shareList(l)),
              ic(Icons.more_vert, 'List actions', () => listActions(l)),
            ],
      bottom: !editable
          ? null
          : selected.isNotEmpty
          ? pair(
              action('Cancel', () => redraw(selected.clear), outline: true),
              action(
                'Actions (${selected.length})',
                () => itemMenu(
                  all.where((e) => selected.contains(e.id)).toList(),
                ),
              ),
            )
          : shop
          ? Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                pair(
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      small('Purchased total'),
                      heading(
                        money(bought.sum((i) => i.actual), l.currency),
                        22,
                      ),
                    ],
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [small('Estimated total'), heading(estimate, 16)],
                  ),
                ),
                gap,
                action(
                  'Complete Shopping',
                  bought.isEmpty ? null : () => push('/checkout/$id'),
                ),
              ],
            )
          : pair(
              action(
                'Add Item',
                () => push('/item/$id'),
                outline: true,
                icon: Icons.add,
              ),
              action(
                'Start Shopping',
                all.isEmpty ? null : () => push('/shop/$id'),
                icon: Icons.shopping_cart_outlined,
              ),
            ),
    );
  }

  Widget itemForm() {
    final l = b.get(id)!;
    final e = b.get(arg('edit'));
    final q = decimal(e?.q ?? 1000, 3);
    final cat = e?.s('cat') ?? b.cats.first.id;
    final unit = e?.s('unit') ?? b.pref('unit', 'pc');
    final estimate = e == null ? '' : decimal(e.n('price'));
    final actual = e?.fields['actual'] == null ? '' : decimal(e!.n('actual'));
    int? total;
    try {
      total = cost(
        quantity(input('qty', q)),
        fixed(
          input('actual', actual).isEmpty
              ? (input('estimate', estimate).isEmpty ? '0' : input('estimate'))
              : input('actual'),
        ),
      );
    } on Problem {
      total = null;
    }
    void refresh(String value) => redraw(() {});
    void step(int diff) {
      try {
        final value = quantity(input('qty'));
        if (value + diff <= 0) {
          toast('Type a fractional quantity to use less than one unit.');
          return;
        }
        redraw(
          () => controller('qty').text = decimal(
            (value + diff).clamp(1, 100000000),
            3,
          ),
        );
      } on Problem catch (error) {
        toast(error.message);
      }
    }

    final name = input('name', e?.name ?? '');
    final suggestions = b
        .all('template')
        .where(
          (t) =>
              t.currency == l.currency &&
              name.isNotEmpty &&
              t.name.toLowerCase().startsWith(name.toLowerCase()) &&
              t.name != name,
        );
    return frame(
      e == null ? 'Add Grocery Item' : 'Edit Grocery Item',
      [
        field('name', 'Item name', changed: refresh),
        if (e == null && suggestions.isNotEmpty)
          Wrap(
            spacing: 6,
            children: [
              for (final t in suggestions.take(4))
                ActionChip(
                  label: Text(t.name),
                  onPressed: () {
                    controller('name').text = t.name;
                    controller('qty').text = decimal(t.q, 3);
                    controller('estimate').text = decimal(t.n('price'));
                    change('cat', t.s('cat'));
                    change('unit', t.s('unit'));
                  },
                ),
            ],
          ),
        select('cat', 'Category', {for (final c in b.cats) c.id: c.name}, cat),
        Row(
          children: [
            Expanded(
              flex: 3,
              child: field(
                'qty',
                'Quantity',
                numeric: true,
                changed: refresh,
                prefix: ic(
                  Icons.remove,
                  'Decrease quantity',
                  () => step(-1000),
                ),
                suffix: ic(Icons.add, 'Increase quantity', () => step(1000)),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(flex: 2, child: pick('unit', 'Unit', units, unit)),
          ],
        ),
        pair(
          field('estimate', 'Est. unit price', numeric: true, changed: refresh),
          field('actual', 'Actual price', numeric: true, changed: refresh),
        ),
        panel([
          small('Calculated item total · ${l.currency}'),
          heading(
            total == null
                ? 'Check price and quantity'
                : money(total, l.currency),
            24,
          ),
        ], hero: true),
        heading('Priority', 15),
        options('priority', [
          'Low',
          'Normal',
          'High',
        ], e?.s('priority', 'Normal') ?? 'Normal'),
        select('member', 'Assign to family member', {
          '': 'Unassigned',
          for (final m in b.members) m.id: m.name,
        }, e?.s('member') ?? ''),
        field(
          'notes',
          'Notes (optional)',
          initial: e?.s('notes') ?? '',
          lines: 3,
        ),
      ],
      bottom: action(
        e == null ? 'Add Item' : 'Save changes',
        () => run(
          () async {
            final item = newItem(
              l,
              input('name'),
              val('cat', cat),
              quantity(input('qty')),
              val('unit', unit),
              fixed(input('estimate').isEmpty ? '0' : input('estimate')),
            );
            final data = {
              ...item.fields,
              'done': e?.done ?? false,
              'actual': input('actual').isEmpty ? null : fixed(input('actual')),
              'priority': val(
                'priority',
                e?.s('priority', 'Normal') ?? 'Normal',
              ),
              'member': val('member', e?.s('member') ?? ''),
              'notes': input('notes'),
            };
            await repo.addItems(b, [(e ?? item).withData(data)]);
          },
          close: true,
          success: e == null ? 'Item added' : 'Item updated',
        ),
      ),
    );
  }

  Future<void> quickAdd(Entry t) async {
    final l = path == 'quick' && id.isNotEmpty
        ? b.get(id)
        : await chooseList(currency: t.currency);
    if (l == null || !mounted) return;
    await run(
      () => repo.addItems(b, [
        newItem(
          l,
          t.name,
          b.get(t.s('cat'))?.id ?? b.cats.last.id,
          t.q,
          t.s('unit'),
          t.n('price'),
        ),
      ]),
      success: 'Added to ${l.name}',
    );
  }

  Widget quick() {
    final mode = val('mode', 'Recent');
    final currency = b.get(id)?.currency ?? b.currency;
    final list = b
        .all('template')
        .where(
          (t) =>
              t.currency == currency &&
              t.name.toLowerCase().contains(query) &&
              (mode != 'Favorites' || t.yes('favorite')) &&
              (val('cat', '').isEmpty || val('cat', '') == t.s('cat')),
        )
        .toList();
    list.sort(
      (a, b) => mode == 'Frequent'
          ? b.n('uses').compareTo(a.n('uses'))
          : b.s('date').compareTo(a.s('date')),
    );
    return frame('Quick Add & Favorites', [
      search('Search groceries'),
      options('mode', ['Recent', 'Frequent', 'Favorites'], 'Recent'),
      select('cat', 'Category', {
        '': 'All',
        for (final c in b.cats) c.id: c.name,
      }, ''),
      if (list.isEmpty) empty('Add groceries to build your shortcuts'),
      for (final t in list)
        panel([
          ListTile(
            leading: ic(
              t.yes('favorite') ? Icons.star : Icons.star_border,
              'Toggle favorite',
              () => run(
                () => repo.save(b, [
                  t.withData({'favorite': !t.yes('favorite')}),
                ]),
              ),
            ),
            title: Text(t.name),
            subtitle: small(
              '${t.amount} · ${money(t.n("price"), t.currency)} per ${t.s("unit")}',
            ),
            trailing: b.edit
                ? ic(
                    Icons.add_circle_outline,
                    'Add ${t.name}',
                    () => quickAdd(t),
                  )
                : null,
          ),
        ], pad: 2),
    ]);
  }

  Widget categoryPage() {
    final cats = b.cats;
    return frame(
      'Grocery Categories',
      [
        for (final (i, c) in cats.indexed)
          panel([
            ListTile(
              leading: catSymbol(c),
              title: Text(c.name),
              onTap: b.owner ? () => categoryEdit(c) : null,
              trailing: b.owner
                  ? Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (i > 0)
                          ic(
                            Icons.arrow_upward,
                            'Move up',
                            () => run(
                              () => repo.save(b, [
                                c.withData({'order': cats[i - 1].n('order')}),
                                cats[i - 1].withData({'order': c.n('order')}),
                              ]),
                            ),
                          ),
                        if (!c.yes('default'))
                          ic(Icons.delete_outline, 'Delete category', () async {
                            final replacement = await choose(
                              'Reassign items and delete ${c.name}',
                              {
                                for (final other in cats.where(
                                  (e) => e.id != c.id,
                                ))
                                  other.id: other.name,
                              },
                            );
                            if (replacement != null) {
                              await run(
                                () => repo.deleteCategory(b, c, replacement),
                              );
                            }
                          }),
                      ],
                    )
                  : null,
            ),
          ], pad: 2),
      ],
      bottom: b.owner ? action('Add Category', () => categoryEdit(null)) : null,
    );
  }

  Future<void> categoryEdit(Entry? e) async {
    var name = e?.name ?? '';
    var icon = e?.n('icon') ?? 0, color = e?.n('color') ?? 0;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: Text(e == null ? 'Add category' : 'Edit category'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  initialValue: name,
                  decoration: const InputDecoration(labelText: 'Category name'),
                  onChanged: (s) => name = s,
                ),
                gap,
                Wrap(
                  children: [
                    for (final (i, v) in catIcons.indexed)
                      IconButton(
                        isSelected: icon == i,
                        onPressed: () => update(() => icon = i),
                        tooltip: categories[i],
                        icon: Icon(v, color: icon == i ? colors.primary : null),
                      ),
                  ],
                ),
                Wrap(
                  children: [
                    for (final (i, v) in palette.indexed)
                      IconButton(
                        onPressed: () => update(() => color = i),
                        tooltip: 'Color ${i + 1}',
                        icon: Icon(
                          i == color ? Icons.check_circle : Icons.circle,
                          color: Color(v),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => c.pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => c.pop(true),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    if (ok == true) {
      await run(
        () => repo.save(b, [
          (e ?? Entry.create('category', {'order': b.cats.last.n('order') + 1}))
              .withData({
                'name': requiredText(name),
                'icon': icon,
                'color': color,
              }),
        ]),
      );
    }
  }
}

extension on Iterable<Entry> {
  List<Entry> sortedByOrder() =>
      toList()..sort((a, b) => a.n('order').compareTo(b.n('order')));
}
