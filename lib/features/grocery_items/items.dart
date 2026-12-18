part of '../../app/app.dart';

extension Groceries on ViewState {
  Future<void> removeItems(Rows rows) async {
    if (!await confirm(
      'Remove ${rows.length} item(s)?',
      'You can undo this after removal.',
      'Remove',
    )) {
      return;
    }
    await r.bulk(rows, {'deleted': 1});
    selected.clear();
    set('multi', '0');
    toast('Items removed', undo: () => r.bulk(rows, {'deleted': 0}));
  }

  Future<void> moveItems(Rows rows, Data list) async {
    final destinations = r.active.where(
      (l) => l.id != list.id && l['currency'] == list['currency'],
    );
    require(
      destinations.isNotEmpty,
      'Create another active list in this currency first.',
    );
    final target = await choose('Move to', labels(destinations));
    if (target == null) return;
    await r.bulk(rows, {'lid': target});
    selected.clear();
    set('multi', '0');
    toast('Items moved', undo: () => r.bulk(rows, {'lid': list.id}));
  }

  Data fromItem(Data item, String lid) => {
    'name': item.name,
    'category': item['category'],
    'qty': item.i('qty'),
    'unit': item['unit'],
    'price': item.i('price'),
    'lid': lid,
    'priority': item['priority'] ?? 1,
    'notes': item['notes'],
    'member': item['member'],
  };
  Widget itemRow(Data item, bool edit, String code) {
    final multi = val('multi') == '1',
        shop = page == 'shop',
        qty = item.i('qty');
    final member = r.members.byId(item['member']);
    void change(int delta) => guard(() async {
      await r.save('items', {'id': item.id, 'qty': qty + delta});
    });
    void check(bool? yes) {
      if (multi) {
        if (yes == true) {
          selected.add(item.id);
        } else {
          selected.remove(item.id);
        }
        refresh();
        return;
      }
      guard(() async {
        await r.save('items', {
          'id': item.id,
          'bought': yes == true ? 1 : 0,
          'purchased': yes == true ? stamp : null,
        });
        toast(
          yes == true ? '${item.name} purchased' : 'Returned to pending',
          undo: () async {
            await r.save('items', {
              'id': item.id,
              'bought': item['bought'],
              'purchased': item['purchased'],
            });
          },
        );
      });
    }

    void open() => push('item?id=${item.id}&list=$id');
    return AnimatedOpacity(
      key: ValueKey(item.id),
      opacity: item.bought && !multi ? 0.75 : 1,
      duration: const Duration(milliseconds: 160),
      child: panel(
        [
          Row(
            children: [
              Transform.scale(
                scale: shop ? 1.28 : 1,
                child: Checkbox(
                  semanticLabel: item.name,
                  value: multi ? selected.contains(item.id) : item.bought,
                  onChanged: edit ? check : null,
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.name,
                      style: TextStyle(
                        fontSize: shop ? 19 : 16,
                        fontWeight: FontWeight.w600,
                        decoration: item.bought
                            ? TextDecoration.lineThrough
                            : null,
                      ),
                    ),
                    sub(
                      '${item.amount}${item.i("priority") == 2 ? " · High priority" : ""}',
                    ),
                    if (item.s('notes').isNotEmpty) sub(item.s('notes')),
                  ],
                ),
              ),
              if (member.isNotEmpty)
                SizedBox.square(dimension: 30, child: avatar(member)),
              if (edit && !multi)
                action(
                  shop ? Icons.edit_outlined : Icons.more_vert,
                  shop ? 'Edit price and item' : 'Item options',
                  shop
                      ? open
                      : () => guard(() async {
                          final cmd = await choose(
                            item.name,
                            choices(['Edit', 'Duplicate', 'Move', 'Delete']),
                          );
                          if (cmd == 'Edit') open();
                          if (cmd == 'Duplicate') {
                            await r.saveItem(fromItem(item, id));
                          }
                          if (cmd == 'Move') {
                            await moveItems([item], r.lists.byId(id));
                          }
                          if (cmd == 'Delete') await removeItems([item]);
                        }),
                ),
            ],
          ),
          if (!multi)
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (edit)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      action(
                        Icons.remove_circle_outline,
                        'Decrease ${item.name}',
                        qty <= 1000 ? null : () => change(-1000),
                      ),
                      Text(decimal(qty, 3)),
                      action(
                        Icons.add_circle_outline,
                        'Increase ${item.name}',
                        () => change(1000),
                      ),
                    ],
                  ),
                if (shop || item['actual'] != null || r.flag('estimate'))
                  TextButton(
                    onPressed: edit ? open : null,
                    child: Text(
                      item['actual'] == null
                          ? 'Est. ${r.cash(item.estimate, code)}'
                          : r.cash(item.actual, code),
                    ),
                  ),
              ],
            ),
        ],
        tap: !edit
            ? null
            : multi
            ? () => check(!selected.contains(item.id))
            : shop
            ? () => check(!item.bought)
            : open,
        pad: 8,
      ),
    );
  }

  Widget itemForm() {
    final i = r.rows('items').byId(id),
        list = r.lists.byId(widget.args['list']);
    if (list.isEmpty || id.isNotEmpty && i.isEmpty) return unavailable();
    final code = list.s('currency');
    final quantity = numFrom('qty', decimal(i['qty'] ?? 1000, 3), 3);
    final price = numFrom('price', i.isEmpty ? '' : decimal(i.i('price')), 2);
    void change(int n) {
      ctrl('qty').text = decimal(math.max(1, quantity + n), 3);
      refresh();
    }

    return frame(
      i.isEmpty ? 'Add Grocery Item' : 'Edit Grocery Item',
      [
        field('name', 'Item name', required: true, initial: i.name),
        pick('category', 'Category', labels(r.cats), initial: i['category']),
        Row(
          children: [
            action(
              Icons.remove,
              'Decrease quantity',
              quantity > 1000 ? () => change(-1000) : null,
            ),
            Expanded(
              child: field(
                'qty',
                'Quantity',
                digits: 3,
                positive: true,
                required: true,
                live: true,
              ),
            ),
            action(Icons.add, 'Increase quantity', () => change(1000)),
            Expanded(
              child: pick(
                'unit',
                'Unit',
                choices(units),
                initial: i['unit'] ?? r.pref('unit', 'pcs'),
              ),
            ),
          ],
        ),
        field('price', 'Est. unit price ($code)', digits: 2, live: true),
        field(
          'actual',
          'Actual unit price ($code)',
          digits: 2,
          initial: i['actual'] == null ? '' : decimal(i.i('actual')),
        ),
        pick('priority', 'Priority', {
          '0': 'Low',
          '1': 'Normal',
          '2': 'High',
        }, initial: i['priority']?.toString() ?? '1'),
        pick('member', 'Assign to', {
          '': 'Anyone',
          ...labels(r.members),
        }, initial: i.s('member')),
        field('notes', 'Notes', initial: i.s('notes'), lines: 2),
        panel([
          sub('Estimated total'),
          title(
            r.cash(quantity > 0 ? lineTotal(quantity, price) : 0, code),
            24,
          ),
        ], color: c.primaryContainer),
      ],
      footer: btn(i.isEmpty ? 'Add Item' : 'Save Item', () async {
        await r.saveItem({
          ...i,
          'lid': list.id,
          'name': text('name'),
          'category': val('category'),
          'qty': numAt('qty', 3),
          'unit': val('unit'),
          'price': numAt('price'),
          'actual': text('actual').isEmpty ? null : numAt('actual'),
          'priority': int.parse(val('priority')),
          'member': val('member').isEmpty ? null : val('member'),
          'notes': text('notes'),
        });
        back();
        toast(i.isEmpty ? 'Item added' : 'Item saved');
      }),
    );
  }

  int numFrom(String k, String initial, int digits) =>
      parseFixed(text(k, initial), digits) ?? 0;
  Widget quickAdd() {
    final lid = val('lid', id.isEmpty ? r.active.firstOrNull?.id ?? '' : id);
    final list = r.active.byId(lid);
    final tab = val('tab', 'Recent');
    final suggestions = r
        .rows('templates')
        .where(
          (e) =>
              e['currency'] == (list['currency'] ?? r.currency) &&
              matches(e.name) &&
              (val('cat').isEmpty || e['category'] == val('cat')) &&
              (tab != 'Favorites' || e.i('favorite') == 1) &&
              (tab != 'Frequent' || e.i('uses') > 0),
        )
        .toList();
    if (tab == 'Frequent') {
      suggestions.sort((a, b) => b.i('uses').compareTo(a.i('uses')));
    }
    return frame('Quick Add', [
      if (r.active.isNotEmpty)
        pick('lid', 'Adding to', labels(r.active))
      else if (r.editor)
        tile(Icons.add, 'Create a list', () => push('listForm?next=quick')),
      search('Search your groceries'),
      filters('tab', ['Recent', 'Frequent', 'Favorites']),
      pick('cat', 'Category', {'': 'All categories', ...labels(r.cats)}),
      if (suggestions.isEmpty)
        empty(
          'No matches yet',
          'Add groceries to a list to build your suggestions.',
          list.isEmpty || !r.editor ? null : 'Add Item',
          () => push('item?list=$lid'),
        ),
      for (final t in suggestions)
        panel([
          Row(
            children: [
              categoryBadge(r.cats.byId(t.s('category'))),
              gap,
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    title(t.name, 16),
                    sub(
                      '${t.amount} · ${r.cash(t.i("price"), t.s("currency"))}/${t["unit"]}',
                    ),
                  ],
                ),
              ),
              action(
                t.i('favorite') == 1 ? Icons.favorite : Icons.favorite_border,
                'Favorite ${t.name}',
                () => guard(() async {
                  await r.save('templates', {
                    'id': t.id,
                    'favorite': 1 - t.i('favorite'),
                  });
                }),
              ),
              if (list.isNotEmpty && r.editor)
                action(
                  Icons.add_circle,
                  'Add ${t.name}',
                  () => guard(() async {
                    await r.saveItem(fromItem(t, lid));
                    toast('${t.name} added');
                  }),
                ),
            ],
          ),
        ]),
    ]);
  }

  Widget categoryPage() => frame('Grocery Categories', [
    sub(
      r.owner
          ? 'Drag to reorder. Tap a category to edit.'
          : 'Household categories',
    ),
    gap,
    ReorderableListView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: r.cats.length,
      buildDefaultDragHandles: false,
      onReorderItem: (a, b) => guard(() async {
        if (!r.owner) return;
        final sorted = r.cats.toList();
        sorted.insert(b, sorted.removeAt(a));
        await r.write((w) async {
          for (final (i, t) in sorted.indexed) {
            await w.put('categories', {'id': t.id, 'rank': i});
          }
        });
      }),
      itemBuilder: (_, i) {
        final cat = r.cats[i];
        return KeyedSubtree(
          key: ValueKey(cat.id),
          child: panel([
            ListTile(
              leading: categoryBadge(cat),
              title: Text(cat.name),
              subtitle: sub(
                '${r.items.where((e) => e["category"] == cat.id).length} items',
              ),
              onTap: r.owner ? () => push('category?id=${cat.id}') : null,
              trailing: r.owner
                  ? ReorderableDragStartListener(
                      index: i,
                      child: const Icon(Icons.drag_handle),
                    )
                  : null,
            ),
          ], pad: 0),
        );
      },
    ),
  ], fab: r.owner ? add('Add Category', 'category') : null);
  Widget categoryForm() {
    final cat = r.cats.byId(id);
    return frame(
      cat.isEmpty ? 'New Category' : 'Edit Category',
      [
        field('name', 'Category name', required: true, initial: cat.name),
        for (final type in ['icon', 'color']) ...[
          section(type == 'icon' ? 'Choose icon' : 'Choose color'),
          Wrap(
            children: [
              for (int j = 0; j < symbols.length; j++)
                IconButton.filledTonal(
                  isSelected: val(type, cat.i(type).toString()) == '$j',
                  tooltip: type == 'icon' ? categories[j] : 'Color ${j + 1}',
                  onPressed: () => set(type, '$j'),
                  icon: Icon(
                    type == 'icon' ? symbols[j] : Icons.circle,
                    color: type == 'color' ? Color(palette[j]) : null,
                  ),
                ),
            ],
          ),
          space,
        ],
        if (cat.isNotEmpty && cat.i('preset') == 0)
          link(
            'Delete and reassign items',
            () => guard(() async {
              final next = await choose(
                'Move items to',
                labels(r.cats.where((e) => e.id != id)),
              );
              if (next != null &&
                  await confirm(
                    'Delete ${cat.name}?',
                    'Receipt history stays unchanged.',
                    'Delete',
                  )) {
                await r.reassign(cat, next);
                back();
              }
            }),
          ),
      ],
      footer: btn('Save Category', () async {
        require(
          !r.cats.any(
            (e) =>
                e.id != id &&
                e.name.toLowerCase() == text('name').toLowerCase(),
          ),
          'Choose a unique category name.',
        );
        await r.save('categories', {
          ...cat,
          'name': text('name'),
          'icon': int.parse(val('icon')),
          'color': int.parse(val('color')),
          'rank': cat['rank'] ?? r.cats.length,
        });
        back();
      }),
    );
  }
}
