part of '../app.dart';

extension Lists on PageState {
  Widget listCard(Entry list, {bool home = false}) {
    final items = b.items(list.id);
    final bought = items.where((i) => i.done).length;
    final members = items
        .map((e) => e.s('member'))
        .toSet()
        .map(b.get)
        .whereType<Entry>();
    return panel([
      Row(
        children: [
          symbol(
            Icons.shopping_basket_outlined,
            list.s('status') == 'Active' ? 1 : 8,
            44,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                heading(list.name, 16),
                small(
                  '$bought of ${items.length} purchased${list.s("date").isEmpty ? '' : ' · ${b.date(list.s("date"))}'}',
                ),
              ],
            ),
          ),
          if (!home)
            ic(Icons.more_vert, 'List actions', () => listActions(list)),
        ],
      ),
      gap,
      progress(items.isEmpty ? 0 : bought / items.length),
      gap,
      Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          if (members.isNotEmpty)
            Wrap(
              spacing: 2,
              children: [for (final m in members.take(4)) avatar(m, 14)],
            )
          else
            small(list.s('status')),
          heading(money(items.sum((i) => i.estimate), list.currency), 16),
        ],
      ),
      if (home && b.edit)
        Align(
          alignment: Alignment.centerRight,
          child: link(
            bought > 0 ? 'Continue Shopping ›' : 'Start Shopping ›',
            () => push('/shop/${list.id}'),
          ),
        ),
    ], tap: () => push('/list/${list.id}'));
  }

  Widget lists() {
    final filter = val('status', 'All');
    final sort = val('sort', b.pref('sort', 'Recent'));
    final rows = b
        .all('list')
        .where(
          (l) =>
              (filter == 'All' || l.s('status') == filter) &&
              '${l.name} ${l.s("store")}'.toLowerCase().contains(query),
        )
        .toList();
    if (sort == 'Name') rows.sort((a, b) => a.name.compareTo(b.name));
    if (sort == 'Planned date') {
      rows.sort((a, b) => a.s('date').compareTo(b.s('date')));
    }
    return frame(
      'Shopping Lists',
      [
        if (val('showSearch', false)) search('Search lists and stores'),
        options('status', ['All', 'Active', 'Completed', 'Archived'], 'All'),
        if (rows.isEmpty)
          empty(
            'No lists here',
            'Create List',
            b.edit ? () => push('/listForm') : null,
          ),
        for (final l in rows) listCard(l),
      ],
      actions: [
        ic(Icons.search, 'Search lists', () {
          change('showSearch', !val('showSearch', false));
          controller('search').clear();
          changeSearch();
        }),
        ic(Icons.tune, 'Sort lists', () async {
          final s = await choose('Sort by', {
            for (final k in ['Recent', 'Name', 'Planned date']) k: k,
          });
          if (s != null) change('sort', s);
        }),
      ],
      fab: b.edit ? fab('Create List', '/listForm') : null,
    );
  }

  Widget listForm() {
    final list = b.get(id);
    return frame(
      list == null ? 'Create List' : 'Edit List',
      [
        graphic('basket', 150),
        field('name', 'List name', initial: list?.name ?? ''),
        field('store', 'Preferred store', initial: list?.s('store') ?? ''),
        dateField(
          'date',
          'Planned shopping date',
          list?.s('date') ?? '',
          clear: true,
        ),
        field(
          'notes',
          'Description',
          initial: list?.s('notes') ?? '',
          lines: 3,
        ),
        if (list == null) pick('currency', 'Currency', currencies, b.currency),
        SwitchListTile(
          title: const Text('Set a reminder after saving'),
          value: val('alarm', false),
          onChanged: (v) => change('alarm', v),
        ),
      ],
      bottom: action(
        list == null ? 'Create List' : 'Save changes',
        () => run(() async {
          final e =
              (list ?? newList(input('name'), val('currency', b.currency)))
                  .withData({
                    'name': requiredText(input('name')),
                    'store': input('store'),
                    'date': val('date', list?.s('date') ?? ''),
                    'notes': input('notes'),
                  });
          await repo.save(b, [e]);
          await ref.read(catalog.notifier).settled;
          if (!mounted) return;
          if (list == null) {
            context.replace('/list/${e.id}');
          } else {
            back();
          }
          if (val('alarm', false)) push('/reminder?list=${e.id}');
        }),
      ),
    );
  }

  Future<void> listActions(Entry l) async {
    final s = l.s('status');
    final a = await choose(l.name, {
      'share': 'Share a static copy',
      'alarm': 'Add reminder',
      if (b.edit) ...{
        'edit': 'Edit',
        'copy': 'Duplicate',
        if (s != 'Active') 'archive': s == 'Archived' ? 'Restore' : 'Archive',
        'delete': 'Delete list',
      },
    });
    if (a == null || !mounted) return;
    if (a == 'share') {
      await shareList(l);
      return;
    }
    if (a == 'alarm') {
      push('/reminder?list=${l.id}');
      return;
    }
    if (a == 'edit') {
      push('/listForm?id=${l.id}');
      return;
    }
    if (a == 'delete' &&
        !await confirm(
          'Delete ${l.name}?',
          'This removes the list and its reminders. Past receipts stay in history.',
          'Delete',
        )) {
      return;
    }
    await run(() async {
      if (a == 'copy') {
        final target = await repo.copyList(b, l);
        await ref.read(catalog.notifier).settled;
        push('/list/$target');
      }
      if (a == 'archive') {
        await repo.save(b, [
          l.withData({'status': s == 'Archived' ? 'Completed' : 'Archived'}),
        ]);
      }
      if (a == 'delete') {
        await repo.deleteList(b, l);
        if (path == 'list') back();
      }
    });
  }

  Future<void> shareList(Entry list) async {
    final mode = await choose('Static copy · won’t update live', {
      'plain': 'Names and quantities',
      'status': 'Include purchased status',
      'all': 'Include status and estimated total',
    });
    if (mode != null && mounted) {
      await share(listText(list, b.items(list.id), mode));
    }
  }
}
