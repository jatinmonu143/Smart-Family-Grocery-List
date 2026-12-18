part of '../../app/app.dart';

extension Shopping on ViewState {
  Widget listsPage() {
    final filter = val('filter', 'All'),
        sort = val('sort', r.pref('sort', sorts.first));
    final lists = r.lists
        .where(
          (l) =>
              (filter == 'All' || l['status'] == filter) &&
              matches('${l.name} ${l.s("store")}'),
        )
        .toList();
    int cost(Data l) => r.contents(l.id).sum((i) => i.estimate);
    if (sort == 'Name') lists.sort((a, b) => a.name.compareTo(b.name));
    if (sort == 'Planned date') {
      lists.sort((a, b) => a.s('planned').compareTo(b.s('planned')));
    }
    if (sort == 'Estimate') {
      lists.sort(
        (a, b) => a.s('currency') == b.s('currency')
            ? cost(b).compareTo(cost(a))
            : a.s('currency').compareTo(b.s('currency')),
      );
    }
    return frame(
      'Shopping Lists',
      [
        search('Search lists or stores'),
        filters('filter', ['All', 'Active', 'Completed', 'Archived']),
        if (lists.isEmpty)
          empty(
            'No lists here',
            'Create a list or try another filter.',
            r.editor ? 'Create List' : null,
            () => push('listForm'),
          ),
        for (final l in lists) listCard(l),
      ],
      actions: [
        action(Icons.sort, 'Sort lists', () async {
          final v = await choose('Sort by', choices(sorts));
          if (v != null) set('sort', v);
        }),
      ],
      fab: r.editor ? add('Create List', 'listForm') : null,
    );
  }

  Widget listCard(Data l) {
    final items = r.contents(l.id), done = items.where((e) => e.bought).length;
    final assigned = r.members.where(
      (m) => items.any((i) => i['member'] == m.id),
    );
    return panel([
      Row(
        children: [
          badge(Icons.shopping_basket_rounded, const Color(0xff16803c)),
          gap,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                title(l.name, 17),
                sub(
                  '$done of ${items.length} items${l.s("planned").isEmpty ? "" : " · ${r.date(l["planned"])}"}',
                ),
              ],
            ),
          ),
          action(
            Icons.more_vert,
            'List options',
            () => guard(() => listMenu(l)),
          ),
        ],
      ),
      gap,
      bar(items.isEmpty ? 0 : done / items.length),
      gap,
      spread(
        assigned.isEmpty
            ? sub(l.s('status'))
            : Wrap(
                spacing: 4,
                children: [
                  for (final m in assigned.take(3))
                    SizedBox.square(dimension: 28, child: avatar(m)),
                ],
              ),
        title(
          r.cash(items.sum((e) => e.estimate), l.s('currency')),
          16,
          c.primary,
        ),
      ),
    ], tap: () => push('list?id=${l.id}'));
  }

  Future<void> listMenu(Data l) async {
    final archived = l['status'] == 'Archived';
    final cmd = await choose(l.name, {
      'share': 'Share a static copy',
      'csv': 'Export CSV',
      if (r.editor) ...{
        'edit': 'Edit list',
        'copy': 'Duplicate list',
        'archive': archived ? 'Restore list' : 'Archive list',
        'reminder': 'Set reminder',
        'delete': 'Delete list',
      },
    });
    switch (cmd) {
      case 'share':
        await shareList(l);
      case 'csv':
        await exportList(l);
      case 'edit':
        push('listForm?id=${l.id}');
      case 'copy':
        final copy = await r.copyList(l, r.contents(l.id));
        push('list?id=$copy');
      case 'reminder':
        push('reminder?list=${l.id}');
      case 'archive':
        await r.write((w) async {
          await w.put('lists', {
            'id': l.id,
            'status': archived
                ? (l['completed'] == null ? 'Active' : 'Completed')
                : 'Archived',
          });
          if (!archived) await w.stopReminders(l.id);
        });
      case 'delete':
        if (await confirm(
          'Delete ${l.name}?',
          'Items will be removed from your lists. Saved expenses stay in history.',
          'Delete',
        )) {
          await r.trash('lists', l);
          if (page == 'list') back();
          toast('List removed', undo: () => r.trash('lists', l, undo: true));
        }
    }
  }

  Widget listForm() {
    final l = r.lists.byId(id);
    return frame(
      l.isEmpty ? 'Create Shopping List' : 'Edit Shopping List',
      [
        panel([
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    title('Plan your next trip'),
                    sub('Add store details and an optional reminder.'),
                  ],
                ),
              ),
              art('basket', 84),
            ],
          ),
        ], color: c.primaryContainer),
        gap,
        field('name', 'List name', initial: l.name, required: true),
        field(
          'description',
          'Description (optional)',
          initial: l.s('description'),
          lines: 2,
        ),
        field('store', 'Store name', initial: l.s('store')),
        dateField(
          'planned',
          'Planned shopping date',
          initial: l['planned'],
          optional: true,
        ),
        toggle('notify', 'Add shopping reminder'),
        if (val('notify') == '1')
          dateField(
            'due',
            'Reminder date and time',
            time: true,
            initial: DateTime.now()
                .add(const Duration(hours: 1))
                .toIso8601String(),
          ),
      ],
      footer: btn(l.isEmpty ? 'Create List' : 'Save List', () async {
        final notify = val('notify') == '1';
        if (notify) {
          require(
            DateTime.parse(val('due')).isAfter(DateTime.now()),
            'Choose a future time.',
          );
        }
        final list = await r.write((w) async {
          final key = await w.put('lists', {
            ...l,
            'name': text('name'),
            'description': text('description'),
            'store': text('store'),
            'planned': val('planned'),
            'currency': l['currency'] ?? r.currency,
          });
          if (notify) await w.put('reminders', reminderData(text('name'), key));
          return key;
        });
        if (notify) await askAlerts();
        if (l.isNotEmpty) {
          back();
          return;
        }
        final next = widget.args['next'] ?? 'list';
        if (mounted) {
          context.pushReplacement(
            '/$next?${next == "item" ? "list" : "id"}=$list',
          );
        }
      }),
    );
  }

  Widget listPage() {
    final list = r.lists.byId(id);
    if (list.isEmpty) return unavailable();
    final shop = page == 'shop',
        editable = r.editor && list['status'] == 'Active';
    final items = r.contents(id),
        done = items.where((i) => i.bought).toList(),
        left = items.length - done.length;
    final code = list.s('currency');
    final sort = val('order', 'Category');
    final filter = val('filter', r.flag('showBought') ? 'All' : 'Pending');
    final visible = items
        .where(
          (i) => shop
              ? !i.bought
              : matches(i.name) &&
                    (filter == 'All' || (filter == 'Purchased') == i.bought),
        )
        .toList();
    if (sort == 'Name') visible.sort((a, b) => a.name.compareTo(b.name));
    if (sort == 'Price') {
      visible.sort((a, b) => b.estimate.compareTo(a.estimate));
    }
    if (sort == 'Priority') {
      visible.sort((a, b) => b.i('priority').compareTo(a.i('priority')));
    }
    final group = shop || sort == 'Category' && r.flag('group');
    final known = done.where((i) => i['actual'] != null);
    final total = r.cash(items.sum((i) => i.estimate), code);
    final marked = items.where((e) => selected.contains(e.id)).toList();
    return frame(
      shop ? 'Shopping Mode' : list.name,
      [
        if (shop) ...[title(list.name, 22), gap],
        panel([
          title('${done.length} of ${items.length} items purchased', 17),
          gap,
          bar(items.isEmpty ? 0 : done.length / items.length),
          gap,
          sub(
            '$left remaining${r.flag("estimate") || shop ? "  ·  Est. $total" : ""}',
          ),
          if (list.s('store').isNotEmpty || list.s('planned').isNotEmpty)
            sub(
              [
                list.s('store'),
                r.date(list['planned']),
              ].where((s) => s.isNotEmpty).join(' · '),
            ),
          if (list.s('description').isNotEmpty) Text(list.s('description')),
        ], color: c.primaryContainer),
        if (!shop) ...[
          search('Find an item'),
          filters('filter', ['All', 'Pending', 'Purchased']),
          if (editable)
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              children: [
                link('Quick Add', () => push('quick?id=$id')),
                if (items.isNotEmpty)
                  link(val('multi') == '1' ? 'Done' : 'Select', () {
                    set('multi', val('multi') == '1' ? '0' : '1');
                    selected.clear();
                  }),
              ],
            ),
        ],
        if (val('multi') == '1')
          Row(
            children: [
              Expanded(child: Text('${marked.length} selected')),
              action(
                Icons.drive_file_move_outline,
                'Move selected',
                marked.isEmpty
                    ? null
                    : () => guard(() => moveItems(marked, list)),
              ),
              action(
                Icons.delete_outline,
                'Delete selected',
                marked.isEmpty ? null : () => guard(() => removeItems(marked)),
              ),
            ],
          ),
        if (items.isEmpty)
          empty(
            'Your list is empty',
            'Add a grocery or pick from your recent purchases.',
            editable ? 'Add Item' : null,
            () => push('item?list=$id'),
          )
        else if (visible.isEmpty && !shop)
          sub('No matching groceries.'),
        if (group)
          for (final cat in r.cats)
            categoryGroup(
              cat,
              visible.where((e) => e['category'] == cat.id).toList(),
              editable,
              code,
            )
        else
          for (final e in visible) itemRow(e, editable, code),
        if (shop && done.isNotEmpty)
          panel([
            ExpansionTile(
              shape: const Border(),
              title: title('Purchased (${done.length})'),
              children: [for (final e in done) itemRow(e, editable, code)],
            ),
          ], pad: 0),
      ],
      actions: shop
          ? [link('Exit', back)]
          : [
              action(
                Icons.share_outlined,
                'Share list',
                () => guard(() => shareList(list)),
              ),
              action(Icons.sort, 'Sort items', () async {
                final s = await choose(
                  'Sort items',
                  choices(['Category', 'Name', 'Priority', 'Price']),
                );
                if (s != null) set('order', s);
              }),
              action(
                Icons.more_vert,
                'List options',
                () => guard(() => listMenu(list)),
              ),
            ],
      footer: !editable || items.isEmpty
          ? null
          : shop
          ? Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                title(
                  'Purchased · ${r.cash(known.sum((e) => e.actual), code)}',
                  16,
                ),
                if (known.length != done.length)
                  sub(
                    '${done.length - known.length} prices needed at checkout',
                  ),
                gap,
                FilledButton(
                  onPressed: done.isEmpty
                      ? null
                      : () => push('checkout?id=$id'),
                  child: const Text('Review checkout'),
                ),
              ],
            )
          : duo(
              OutlinedButton(
                onPressed: () => push('item?list=$id'),
                child: const Text('Add Item'),
              ),
              FilledButton(
                onPressed: () => push('shop?id=$id'),
                child: const Text('Start Shopping'),
              ),
            ),
    );
  }

  Widget categoryGroup(Data cat, Rows rows, bool edit, String code) {
    if (rows.isEmpty) return const SizedBox.shrink();
    return ExpansionTile(
      key: PageStorageKey('${cat.id}-$page'),
      tilePadding: EdgeInsets.zero,
      initiallyExpanded: true,
      shape: const Border(),
      leading: categoryBadge(cat),
      title: title('${cat.name} · ${rows.length}', 16),
      children: [for (final i in rows) itemRow(i, edit, code)],
    );
  }
}
