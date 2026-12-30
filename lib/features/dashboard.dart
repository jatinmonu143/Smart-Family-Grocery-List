part of '../app.dart';

extension Dashboard on PageState {
  Widget intro() {
    final i = val('step', 0);
    return frame(
      '',
      [],
      body: Column(
        children: [
          Align(
            alignment: Alignment.centerRight,
            child: link('Skip', () => go('/setup')),
          ),
          Expanded(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Column(
                  children: [
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 220),
                      child: KeyedSubtree(
                        key: ValueKey(i),
                        child: graphic(
                          ['basket', 'brand', 'family'][i],
                          i == 1 ? 144 : 300,
                        ),
                      ),
                    ),
                    space,
                    Text(
                      [
                        'Make shopping simpler.',
                        'Shop as a family.',
                        'Stay within budget.',
                      ][i],
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 26,
                      ),
                    ),
                    gap,
                    Text(
                      [
                        'Create organized grocery lists with quantities, categories and estimated prices — ready even without internet.',
                        'Assign items to family members, share a list or connect your devices later.',
                        'Set a monthly goal and track what you actually spend, one shopping trip at a time.',
                      ][i],
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 16,
                        height: 1.5,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var j = 0; j < 3; j++)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  margin: const EdgeInsets.all(4),
                  width: i == j ? 28 : 10,
                  height: 10,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    color: i == j ? colors.primary : colors.outlineVariant,
                  ),
                ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: SizedBox(
              width: double.infinity,
              child: action(
                i == 2 ? 'Set up household' : 'Next',
                () => i == 2 ? go('/setup') : change('step', i + 1),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget setup() => frame(
    b.ready ? 'New household' : '',
    [
      graphic('brand', 96),
      Center(child: heading('Let’s set up your household', 23)),
      const Text(
        'No account required. Your grocery data stays available offline.',
        textAlign: TextAlign.center,
      ),
      link('Privacy policy', () => push('/privacy')),
      gap,
      field('name', 'Display name'),
      field('house', 'Household name'),
      pick('code', 'Currency', currencies, 'INR'),
      field('limit', 'Monthly grocery budget (optional)', numeric: true),
      small(
        'To join a shared household, create your local profile first, then go to Family → Account & sync.',
      ),
    ],
    bottom: action(
      'Get Started',
      () => run(() async {
        await repo.setup(
          input('name'),
          input('house'),
          val('code', 'INR'),
          input('limit').isEmpty ? 0 : fixed(input('limit')),
        );
        await ref.read(catalog.notifier).settled;
        go('/home');
      }),
    ),
  );
  Widget bell() => Badge(
    isLabelVisible: b.all('notice').any((e) => !e.deleted && !e.yes('read')),
    child: ic(
      Icons.notifications_none_rounded,
      'Notifications',
      () => push('/notifications'),
    ),
  );
  Future<void> switchHouse() async {
    final choice = await choose('Households', {
      for (final h in b.homes) h.id: h.name,
      'new': '+ Create household',
    });
    if (!mounted || choice == null) return;
    if (choice == 'new') {
      push('/setup');
      return;
    }
    await run(() async {
      await repo.set('current', choice);
      await ref.read(catalog.notifier).settled;
      go('/home');
    });
  }

  Widget dashboard() {
    final now = DateTime.now();
    final stats = b.stats(now);
    final user = b.get(b.me);
    final hour = now.hour;
    final focus = val('focus', 'All');
    final frequent =
        b
            .all('template')
            .where((i) => i.n('uses') > 0 && i.currency == b.currency)
            .toList()
          ..sort((a, b) => b.n('uses').compareTo(a.n('uses')));
    final upcoming = b.alarms.where((e) => e.next() != null);
    final items = b.active.expand((l) => b.items(l.id));
    return frame('', [
      Row(
        children: [
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                onPressed: switchHouse,
                icon: const Icon(Icons.home_outlined, size: 18),
                label: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(b.home.name, overflow: TextOverflow.ellipsis),
                    ),
                    const Icon(Icons.expand_more, size: 18),
                  ],
                ),
              ),
            ),
          ),
          bell(),
          const SizedBox(width: 8),
          if (user != null)
            InkWell(
              onTap: () => push('/member?id=${user.id}'),
              child: avatar(user),
            ),
        ],
      ),
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          heading(
            'Good ${hour < 12
                ? 'morning'
                : hour < 17
                ? 'afternoon'
                : 'evening'}, ${user?.name.split(" ").first ?? 'there'}!',
            24,
          ),
          small('Let’s make shopping easier today.'),
        ],
      ),
      budgetCard(stats, home: true),
      if (b.edit)
        LayoutBuilder(
          builder: (_, constraints) {
            final width = constraints.maxWidth;
            final n =
                width < 326 || MediaQuery.textScalerOf(context).scale(14) > 18
                ? 2
                : 4;
            return Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final (i, label) in [
                  'Create List',
                  'Add Item',
                  'Shop Now',
                  'Add Expense',
                ].indexed)
                  SizedBox(
                    width: (width - 8 * (n - 1)) / n,
                    child: panel(
                      [
                        Center(
                          child: symbol(
                            [
                              Icons.playlist_add_rounded,
                              Icons.add_shopping_cart,
                              Icons.shopping_cart_outlined,
                              Icons.receipt_long_outlined,
                            ][i],
                            [1, 8, 1, 12][i],
                          ),
                        ),
                        const SizedBox(height: 6),
                        ConstrainedBox(
                          constraints: BoxConstraints(
                            minHeight: MediaQuery.textScalerOf(context)
                                .scale(31),
                          ),
                          child: Center(
                            child: Text(
                              label,
                              textAlign: TextAlign.center,
                              strutStyle: const StrutStyle(
                                fontSize: 12,
                                height: 1.3,
                              ),
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ],
                      pad: 8,
                      tap: () async {
                        if (i == 0 || i == 3) {
                          push(i == 0 ? '/listForm' : '/expenseForm');
                          return;
                        }
                        final list = await chooseList();
                        if (list != null) {
                          push('/${i == 1 ? 'item' : 'shop'}/${list.id}');
                        }
                      },
                    ),
                  ),
              ],
            );
          },
        ),
      options('focus', [
        'All',
        'Shopping',
        'Budget',
        'Family',
        'Reminders',
      ], 'All'),
      if (['All', 'Shopping'].contains(focus)) ...[
        section('Active Shopping Lists', 'View all', () => go('/lists')),
        if (b.active.isEmpty)
          empty(
            'No shopping lists yet',
            'Create List',
            b.edit ? () => push('/listForm') : null,
          )
        else ...[
          small(
            '${items.where((i) => !i.done).length} pending  ·  ${items.where((i) => i.done).length} purchased',
          ),
          for (final l in b.active.take(3)) listCard(l, home: true),
        ],
        if (frequent.isNotEmpty) ...[
          section('Frequently purchased'),
          Wrap(
            spacing: 8,
            children: [
              for (final i in frequent.take(6))
                ActionChip(
                  avatar: const Icon(Icons.add, size: 16),
                  label: Text(i.name),
                  onPressed: b.edit ? () => quickAdd(i) : null,
                ),
            ],
          ),
        ],
      ],
      if (['All', 'Reminders'].contains(focus)) ...[
        section('Upcoming reminders', 'Calendar', () => push('/calendar')),
        if (upcoming.isEmpty)
          panel([
            tile(Icons.alarm_add, 'Set a shopping reminder', '/reminder'),
          ], pad: 0)
        else
          for (final a in upcoming.take(2)) alarmTile(a),
      ],
      if (focus == 'Family' || b.linked)
        panel([
          tile(Icons.people_outline, b.home.name, '/sync', sync.label(b)),
          if (focus == 'Family')
            for (final m in b.members) memberTile(m),
        ], pad: 4),
      if (focus == 'Budget' || focus == 'All') ...[
        section('Recent activity', 'History', () => push('/history')),
        if (b.expenses.isEmpty)
          empty(
            'No expenses recorded',
            'Add Expense',
            b.edit ? () => push('/expenseForm') : null,
            'family',
          )
        else
          for (final e in b.expenses.take(3)) expenseTile(e),
      ],
    ]);
  }
}
