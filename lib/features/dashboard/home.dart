part of '../../app/app.dart';

extension Home on ViewState {
  Future<void> selectHome() async {
    final choice = await choose('Your households', {
      ...labels(r.homes),
      'new': '+ Create household',
      'join': 'Join by invitation',
    });
    if (choice == null) return;
    if (choice == 'new') {
      push('setup');
    } else if (choice == 'join') {
      push('access');
    } else {
      await r.settings({'home': choice});
      go('home');
    }
  }

  Future<void> targetList(String path) async {
    final active = r.active;
    if (active.isEmpty) {
      push('listForm?next=$path');
      return;
    }
    final choice = active.length == 1
        ? active.first.id
        : await choose('Choose a list', labels(active));
    if (choice != null) push('$path?${path == "item" ? "list" : "id"}=$choice');
  }

  Widget quickAction(IconData icon, String label, VoidCallback tap) => Expanded(
    child: InkWell(
      onTap: tap,
      borderRadius: BorderRadius.circular(16),
      child: Column(
        children: [
          Container(
            width: 50,
            height: 50,
            decoration: BoxDecoration(
              color: c.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: c.outlineVariant),
            ),
            child: Icon(icon, color: c.primary),
          ),
          const SizedBox(height: 6),
          Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    ),
  );
  Widget dashboard() {
    final now = DateTime.now(), user = r.pref('user', 'Family');
    final count = r.active.expand((l) => r.contents(l.id));
    final pending = count.where((i) => !i.bought).length;
    final upcoming = upcomingReminders();
    final frequent =
        r
            .rows('templates')
            .where((t) => t.i('uses') > 0 && t['currency'] == r.currency)
            .toList()
          ..sort((a, b) => b.i('uses').compareTo(a.i('uses')));
    final filter = val('filter', 'All');
    return frame('', [
      Row(
        children: [
          Flexible(
            child: OutlinedButton.icon(
              onPressed: () => guard(selectHome),
              icon: const Icon(Icons.home_rounded),
              label: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(r.home.name, overflow: TextOverflow.ellipsis),
                  ),
                  const Icon(Icons.expand_more),
                ],
              ),
            ),
          ),
          const SizedBox(width: 12),
          Badge(
            isLabelVisible: r.rows('notices').any((n) => n.i('seen') == 0),
            child: action(
              Icons.notifications_outlined,
              'Notifications',
              () => push('inbox'),
            ),
          ),
          IconButton(
            onPressed: () => push('preferences'),
            tooltip: 'Profile',
            icon: avatar({'name': user, 'color': 1}),
          ),
        ],
      ),
      gap,
      title(
        'Good ${now.hour < 12
            ? "morning"
            : now.hour < 17
            ? "afternoon"
            : "evening"}, $user!',
        24,
      ),
      sub('Let’s make shopping easier today.'),
      space,
      budgetCard(now, home: true),
      gap,
      if (r.editor)
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            quickAction(
              Icons.playlist_add,
              'Create List',
              () => push('listForm'),
            ),
            quickAction(
              Icons.add_shopping_cart,
              'Add Item',
              () => targetList('item'),
            ),
            quickAction(
              Icons.shopping_cart_outlined,
              'Shop Now',
              () => targetList('shop'),
            ),
            quickAction(
              Icons.receipt_long,
              'Add Expense',
              () => push('expense'),
            ),
          ],
        ),
      space,
      filters('filter', ['All', 'Shopping', 'Budget', 'Reminders']),
      if (r.link.isNotEmpty)
        tile(Icons.sync, sync.status, () => push('activity')),
      if (['Shopping', 'All'].contains(filter)) ...[
        section('Active Lists', link('View all', () => go('lists'))),
        if (r.active.isEmpty)
          empty(
            'No active lists',
            'Plan your first grocery run.',
            r.editor ? 'Create List' : null,
            () => push('listForm'),
          )
        else ...[
          sub('$pending pending · ${count.length - pending} purchased'),
          gap,
          for (final l in r.active.take(3)) listCard(l),
        ],
        if (frequent.isNotEmpty) ...[
          section('Frequent buys'),
          for (final t in frequent.take(3))
            tile(
              Icons.shopping_bag_outlined,
              t.name,
              () => targetList('quick'),
              hint: '${t.amount} · ${r.cash(t.i("price"))} / ${t["unit"]}',
            ),
        ],
      ],
      if (['Reminders', 'All'].contains(filter)) ...[
        section('Upcoming reminders', link('See all', () => push('reminders'))),
        if (upcoming.isEmpty)
          tile(Icons.alarm_add, 'Add reminder', () => push('reminder'))
        else
          for (final m in upcoming.take(2)) reminderTile(m),
      ],
      if (['Budget', 'All'].contains(filter)) ...[
        section('Recent activity', link('Expenses', () => push('expenses'))),
        if (r.expenses.isEmpty)
          sub('Completed trips and expenses will appear here.')
        else
          for (final e in r.expenses.take(3)) expenseTile(e),
      ],
    ]);
  }
}
