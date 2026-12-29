part of '../app.dart';

extension Finance on PageState {
  Widget payment() {
    final checkout = path == 'checkout';
    final l = checkout ? b.get(id) : null;
    final old = checkout ? null : b.get(id);
    final reviewed = values.putIfAbsent('paymentSource', () => b) as Book;
    final before = reviewed.get(id);
    if ((old != null && !equality.equals(old.fields, before?.fields)) ||
        (checkout &&
            (!equality.equals(l?.fields, before?.fields) ||
                !equality.equals(
                  {for (final e in reviewed.items(id)) e.id: e.fields},
                  {for (final e in b.items(id)) e.id: e.fields},
                )))) {
      return frame('Purchase changed', [
        const Text(
          'This purchase changed while you were reviewing it. Reopen it to review the latest items and prices.',
        ),
        action('Go back', back),
      ]);
    }
    final currency = l?.currency ?? old?.currency ?? b.currency;
    final bought = checkout
        ? b.items(id).where((i) => i.done).toList()
        : <Entry>[];
    final pending = checkout ? b.items(id).length - bought.length : 0;
    final hasList = checkout || old?.s('list').isNotEmpty == true;
    final lines = checkout
        ? [
            for (final i in bought)
              <String, dynamic>{
                'name': i.name,
                'q': i.q,
                'unit': i.s('unit'),
                'price': i.n('actual', i.n('price')),
                'category': b.label(i.s('cat')),
              },
          ]
        : old?.lines ?? <Data>[];
    final count = val('count', math.max(1, lines.length));
    final date = old?.s('date') ?? day(DateTime.now());
    final member = old?.s('member') ?? b.me;
    final method = old?.s('method') ?? 'UPI';
    void refresh(String s) => redraw(() {});
    final fields = <Widget>[];
    final updated = <Data>[];
    var subtotal = 0;
    for (int i = 0; i < (checkout ? lines.length : count); i++) {
      final line = lines.elementAtOrNull(i);
      final qty = line?['q'] as int? ?? 1000;
      final unit = line?['unit'] as String? ?? 'pc';
      final name = line?['name'] as String? ?? '';
      final category = line?['category'] as String? ?? b.cats.last.name;
      final price = line == null ? '' : decimal(line['price']);
      fields.add(
        panel([
          if (hasList) ...[
            heading(name, 16),
            small('$category · ${decimal(qty, 3)} $unit'),
            gap,
          ] else ...[
            select('cat$i', 'Category', {
              category: category,
              for (final c in b.cats) c.name: c.name,
            }, category),
            gap,
            field('item$i', 'Item (optional)', initial: name, changed: refresh),
            gap,
          ],
          field(
            'price$i',
            hasList ? 'Actual unit price ($currency)' : 'Amount ($currency)',
            initial: price,
            numeric: true,
            changed: refresh,
          ),
        ]),
      );
      int parsed = 0;
      try {
        parsed = fixed(input('price$i'));
      } on Problem {
        parsed = 0;
      }
      subtotal += cost(qty, parsed);
      updated.add({
        ...?line,
        'name': hasList
            ? name
            : input('item$i').isEmpty
            ? val('cat$i', category)
            : input('item$i'),
        'category': val('cat$i', category),
        'unit': unit,
        'q': qty,
        'price': parsed,
      });
    }
    int adjustment(String k) {
      final value = input(k, decimal(old?.n(k) ?? 0));
      return value.isEmpty ? 0 : fixed(value);
    }

    int? total;
    try {
      total = subtotal - adjustment('discount') + adjustment('extra');
    } on Problem {
      total = null;
    }
    final finalText = total == null ? 'Check amount' : money(total, currency);
    return frame(
      checkout
          ? 'Complete Shopping'
          : old == null
          ? 'Add Expense'
          : 'Edit Expense',
      [
        field(
          'name',
          'Store or expense title',
          initial:
              old?.name ??
              (l == null
                  ? ''
                  : l.s('store').isEmpty
                  ? l.name
                  : l.s('store')),
        ),
        dateField('date', 'Shopping date', date),
        section(
          hasList ? 'Purchased items (${lines.length})' : 'Category breakdown',
        ),
        if (checkout && bought.any((e) => e.fields['actual'] == null))
          small(
            'Check each unit price. Where an actual price is missing, the estimate is shown for you to confirm or correct.',
          ),
        ...fields,
        if (!hasList)
          pair(
            link('Add category', () => change('count', count + 1)),
            ifButton(
              'Remove last',
              count > 1 ? () => change('count', count - 1) : null,
            ),
          ),
        if (pending > 0)
          select('destination', '$pending pending · move to', {
            '': 'New list · Remaining groceries',
            for (final target in b.active.where(
              (e) => e.id != id && e.currency == currency,
            ))
              target.id: target.name,
          }, ''),
        pick('method', 'Payment method', methods, method),
        select('member', 'Purchased by', {
          if (member.isNotEmpty) member: b.label(member),
          for (final m in b.members) m.id: m.name,
        }, member),
        pair(
          field('discount', 'Discount', numeric: true, changed: refresh),
          field('extra', 'Additional charges', numeric: true, changed: refresh),
        ),
        field(
          'notes',
          'Notes (optional)',
          lines: 2,
          initial: old?.s('notes') ?? '',
        ),
        panel([
          pair(const Text('Subtotal'), heading(money(subtotal, currency), 16)),
          const Divider(height: 24),
          pair(heading('Total'), heading(finalText, 22)),
        ], hero: true),
      ],
      bottom: action(
        checkout
            ? 'Confirm Purchase · $finalText'
            : 'Save Expense · $finalText',
        () => run(() async {
          final snapshot = b;
          final data = <String, dynamic>{
            'name': requiredText(input('name')),
            'date': val('date', date),
            'method': val('method', method),
            'member': val('member', member),
            'notes': input('notes'),
            'discount': adjustment('discount'),
            'extra': adjustment('extra'),
          };
          for (final (i, line) in updated.indexed) {
            line['price'] = fixed(input('price$i'));
          }
          require(total != null && total >= 0, 'Check the total and discount.');
          if (checkout) {
            if (pending > 0 &&
                !await confirm(
                  'Finish with $pending pending?',
                  'Pending groceries will move to the selected active list. Record $finalText now?',
                  'Complete',
                )) {
              return;
            }
            final dest = val('destination', '');
            await repo.checkout(
              snapshot,
              l!,
              data,
              destination: dest.isEmpty ? null : dest,
              prices: {
                for (final (i, e) in bought.indexed) e.id: updated[i]['price'],
              },
            );
            await ref.read(catalog.notifier).settled;
            go('/lists');
            push('/receipt/${uuid.v5(l.id, "checkout")}');
            toast('Purchase saved');
          } else {
            if (old != null &&
                !await confirm(
                  'Update this expense?',
                  'Budget and reports will use $finalText.',
                  'Save',
                )) {
              return;
            }
            await repo.save(snapshot, [
              expense(data, updated, currency, original: old),
            ]);
            toast('Expense saved');
            back();
          }
        }),
      ),
    );
  }

  Widget budgetCard(MonthStats s, {bool home = false}) {
    final has = s.limit > 0;
    final used = '${(s.progress * 100).round()}%';
    String cash(int n) => money(n, s.code);
    final edit = '/budgetForm?month=${period(s.month)}&code=${s.code}';
    return panel(
      [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    home
                        ? '${DateFormat("MMMM").format(s.month)} Grocery Budget'
                        : 'Spent this month',
                    style: TextStyle(
                      color: colors.onPrimaryContainer,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    children: [
                      heading(cash(s.spent), 32),
                      if (home) const Text('spent'),
                    ],
                  ),
                ],
              ),
            ),
            if (home) graphic('wallet', 64) else if (has) Text('$used used'),
          ],
        ),
        if (has) ...[
          gap,
          progress(
            s.progress,
            color: s.left < 0
                ? colors.error
                : s.spent * 100 >= s.limit * s.threshold
                ? Color(
                    colors.brightness == Brightness.dark
                        ? 0xfffbbf24
                        : 0xffb45309,
                  )
                : null,
          ),
          gap,
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            children: [
              Text('${cash(s.limit)} budget'),
              Text(
                '${cash(s.left)} remaining',
                style: TextStyle(
                  color: s.left < 0 ? colors.error : null,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const Divider(height: 20),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                home
                    ? "$used utilized · ${s.trips.length} ${s.trips.length == 1 ? 'trip' : 'trips'}"
                    : '${s.status} · alert at ${s.threshold}%',
              ),
              if (home)
                link('View Budget →', () => go('/budget'))
              else if (b.owner)
                link('Edit Budget', () => push(edit)),
            ],
          ),
        ] else ...[
          gap,
          small('No monthly budget set for ${s.code}.'),
          if (b.owner)
            Align(
              alignment: Alignment.centerLeft,
              child: link('Set Budget →', () => push(edit)),
            ),
        ],
      ],
      hero: true,
      pad: 20,
      tap: home ? () => go('/budget') : null,
    );
  }

  Widget budgetForm() {
    final code = arg('code').isEmpty ? b.currency : arg('code');
    final stats = b.stats(month, code);
    return frame(
      stats.budget == null ? 'Set Budget' : 'Edit Budget',
      [
        graphic('family', 180),
        monthBar(),
        field(
          'limit${period(month)}',
          'Monthly budget ($code)',
          numeric: true,
          initial: stats.limit == 0 ? '' : decimal(stats.limit),
        ),
        field(
          'threshold${period(month)}',
          'Warning threshold (%)',
          numeric: true,
          initial: stats.threshold.toString(),
        ),
        small(
          'Alerts use finalized expenses only. Your budget applies to this household, month and currency.',
        ),
      ],
      bottom: action(
        'Save Budget',
        () => run(() async {
          final budget = budgetFor(
            b.home.id,
            month,
            code,
            fixed(input('limit${period(month)}')),
            int.tryParse(input('threshold${period(month)}')) ?? 0,
          );
          await repo.save(b, [budget]);
          if (b.enabled('alerts') && !await Device.permission()) {
            toast('Budget saved. Android notifications are disabled.');
          } else {
            toast('Budget saved');
          }
        }, close: true),
      ),
    );
  }

  Widget stat(String label, String value) =>
      panel([small(label), heading(value, 20)]);
  Widget breakdown(
    String title,
    Map<String, int> groups,
    String currency, {
    bool donut = false,
    bool frequency = false,
  }) {
    final total = groups.values.sum((v) => v);
    final entries = groups.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return panel([
      heading(title),
      if (entries.isEmpty) small('No purchases for this period.'),
      if (donut && total > 0) ...[
        gap,
        Center(
          child: ExcludeSemantics(
            child: CustomPaint(
              size: const Size.square(104),
              painter: Donut(entries.map((e) => e.value / total).toList()),
            ),
          ),
        ),
      ],
      for (final (i, e) in entries.indexed) ...[
        gap,
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          children: [
            Text(e.key),
            heading(
              frequency ? '${e.value} purchases' : money(e.value, currency),
              14,
            ),
          ],
        ),
        if (total > 0) ...[
          const SizedBox(height: 5),
          progress(e.value / total, color: Color(palette[i % palette.length])),
        ],
      ],
    ]);
  }

  Widget budget() {
    final reports = path == 'reports';
    final code = val('code', arg('code').isEmpty ? b.currency : arg('code'));
    final s = b.stats(month, code);
    final prev = b.stats(shift(month, -1), code);
    String cash(int amount) => money(amount, code);
    final series = [
      for (var i = -3; i <= 0; i++) b.stats(shift(month, i), code),
    ];
    final max = series.map((m) => m.spent).reduce(math.max);
    final args = 'month=${period(month)}&code=$code';
    return frame(
      reports ? 'Reports & Analytics' : 'Monthly Budget',
      [
        monthBar(),
        if (b.expenses.any((e) => e.currency != b.currency) ||
            code != b.currency)
          pick('code', 'Currency', currencies, code),
        budgetCard(s),
        pair(
          stat('Shopping trips', '${s.trips.length}'),
          stat('Average trip', cash(s.average)),
        ),
        pair(
          stat('Daily average', cash(s.daily)),
          stat('Previous month', cash(prev.spent)),
        ),
        if (reports)
          panel([
            heading('Monthly spending trend'),
            gap,
            if (max == 0)
              small('No expenses in these four months.')
            else
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (final m in series)
                    Expanded(
                      child: Column(
                        children: [
                          Text(
                            cash(m.spent),
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 12),
                          ),
                          const SizedBox(height: 6),
                          Container(
                            height: 96 * m.spent / max,
                            width: 32,
                            decoration: BoxDecoration(
                              color: m == s || m == series.last
                                  ? colors.primary
                                  : colors.secondary,
                              borderRadius: const BorderRadius.vertical(
                                top: Radius.circular(8),
                              ),
                            ),
                          ),
                          Text(DateFormat('MMM').format(m.month)),
                        ],
                      ),
                    ),
                ],
              ),
            const Divider(),
            Text(
              '${cash(s.spent - prev.spent)} change from ${DateFormat("MMMM").format(prev.month)}',
            ),
          ]),
        breakdown(
          'Category spending',
          s.grouped('category'),
          code,
          donut: reports,
        ),
        if (s.trips.any((t) => t.n('extra') + t.n('discount') > 0))
          small(
            'Categories show item subtotals before order discounts and fees.',
          ),
        if (reports) ...[
          breakdown('Family member spending', {
            for (final e in s.grouped('member').entries)
              (b.records.values
                          .where(
                            (m) =>
                                m.kind == 'member' && m.name == b.label(e.key),
                          )
                          .length >
                      1
                  ? '${b.label(e.key)} (${e.key.substring(0, 4)})'
                  : b.label(e.key)): e
                  .value,
          }, code),
          breakdown('Stores', s.grouped('name'), code),
          breakdown(
            'Frequently purchased',
            s.grouped('frequency'),
            code,
            frequency: true,
          ),
        ] else ...[
          section('Recent expenses', 'View all', () => push('/expenses?$args')),
          if (s.trips.isEmpty)
            empty(
              'No expenses this month',
              'Add Expense',
              b.edit ? () => push('/expenseForm') : null,
              'family',
            ),
          for (final t in s.trips.take(4)) expenseTile(t),
          panel([
            tile(Icons.history, 'Shopping history', '/history?$args'),
          ], pad: 2),
        ],
      ],
      actions: reports ? null : [link('Reports', () => push('/reports?$args'))],
      fab: !reports && b.edit ? fab('Add Expense', '/expenseForm') : null,
    );
  }

  Widget expenseTile(Entry t, {bool history = false}) => panel([
    ListTile(
      leading: symbol(Icons.receipt_long_outlined),
      title: heading(t.name, 16),
      subtitle: small(
        '${b.date(t.s("date"))} · ${b.label(t.s("member"))} · ${t.s("method")}${history ? " · ${t.lines.length} items · ${t.s("source", "Independent")}" : ""}',
      ),
      trailing: Text(money(t.n('total'), t.currency)),
      onTap: () => push('/${history ? 'receipt' : 'expense'}/${t.id}'),
    ),
  ], pad: 2);
  Widget expenses() {
    final history = path == 'history';
    final code = val('code', arg('code').isEmpty ? b.currency : arg('code'));
    final all = b.expenses;
    bool matches(String k, String v) => val(k, '').isEmpty || val(k, '') == v;
    final filtered = all
        .where(
          (t) =>
              t.currency == code &&
              (val('all', history && arg('month').isEmpty) ||
                  t.s('date').startsWith(period(month))) &&
              matches('date', t.s('date')) &&
              matches('member', t.s('member')) &&
              matches('method', t.s('method')) &&
              matches('store', t.name) &&
              t.lines.any((l) => matches('cat', l['category'])) &&
              [
                t.name,
                t.s('source'),
                ...t.lines.map((l) => l['name'] as String),
              ].join(' ').toLowerCase().contains(query),
        )
        .toList();
    final count = val('page', 40);
    return frame(
      history ? 'Shopping History' : 'All Expenses',
      [
        search('Search items, lists or stores'),
        if (!val('all', history && arg('month').isEmpty)) monthBar(),
        if (val('filters', false)) ...[
          SwitchListTile(
            title: const Text('All months'),
            value: val('all', history && arg('month').isEmpty),
            onChanged: (v) => change('all', v),
          ),
          dateField('date', 'Exact date', '', clear: true),
          pick('code', 'Currency', currencies, code),
          select('member', 'Member', {
            '': 'All',
            for (final t in all) t.s('member'): b.label(t.s('member')),
          }, ''),
          select('store', 'Store', {
            '': 'All',
            for (final t in all) t.name: t.name,
          }, ''),
          select('cat', 'Category', {
            '': 'All',
            for (final t in all)
              for (final l in t.lines) l['category']: l['category'],
          }, ''),
          select('method', 'Payment', {
            '': 'All',
            for (final m in methods) m: m,
          }, ''),
        ],
        panel([
          small('${filtered.length} transactions · $code'),
          heading(money(filtered.sum((e) => e.n("total")), code), 26),
        ], hero: true),
        if (filtered.isEmpty)
          empty(
            'No purchases found',
            history ? 'Start Shopping' : 'Add Expense',
            b.edit ? () => history ? go('/lists') : push('/expenseForm') : null,
            'family',
          ),
        for (final t in filtered.take(count)) expenseTile(t, history: history),
        if (filtered.length > count)
          link('Load more', () => change('page', count + 40)),
      ],
      actions: [
        ic(
          Icons.filter_list,
          'Filter',
          () => change('filters', !val('filters', false)),
        ),
      ],
      fab: b.edit ? fab('Add Expense', '/expenseForm') : null,
    );
  }

  Widget receipt() {
    final t = b.get(id)!;
    String cash(int n) => money(n, t.currency);
    return frame(
      path == 'receipt' ? 'Shopping Receipt' : 'Expense Details',
      [
        panel([
          heading(t.name, 22),
          small('${b.date(t.s("date"))} · ${t.currency}'),
          gap,
          heading(cash(t.n('total')), 32),
          Text('${t.s("method")} · ${b.label(t.s("member"))}'),
          if (t.s('source').isNotEmpty) Text(t.s('source')),
          if (t.s('notes').isNotEmpty) Text(t.s('notes')),
        ], hero: true),
        panel([
          heading('Purchased items'),
          for (final line in t.lines) ...[
            const Divider(height: 24),
            pair(
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  heading(line['name'], 16),
                  small(
                    '${line["category"]} · ${decimal(line["q"], 3)} ${line["unit"]} × ${cash(line["price"])}',
                  ),
                ],
              ),
              Align(
                alignment: Alignment.centerRight,
                child: Text(cash(cost(line['q'], line['price']))),
              ),
            ),
          ],
          const Divider(height: 24),
          pair(const Text('Discount'), Text(cash(t.n('discount')))),
          pair(const Text('Charges'), Text(cash(t.n('extra')))),
        ]),
        if (b.edit) ...[
          action(
            'Recreate shopping list',
            () => run(() async {
              final target = await repo.copyList(b, t);
              await ref.read(catalog.notifier).settled;
              push('/list/$target');
            }),
            outline: true,
          ),
          pair(
            action('Edit', () => push('/expenseForm?id=$id'), outline: true),
            action('Delete', () async {
              if (await confirm(
                'Delete expense?',
                'This will remove the purchase from history and reports.',
                'Delete',
              )) {
                await run(() => repo.save(b, [removed(t)]), close: true);
              }
            }, outline: true),
          ),
        ],
      ],
      actions: [
        ic(Icons.share_outlined, 'Export receipt', () => share(receiptText(t))),
      ],
    );
  }
}

class Donut extends CustomPainter {
  final List<double> portions;
  Donut(this.portions);
  @override
  void paint(Canvas canvas, Size size) {
    var angle = -math.pi / 2;
    for (final (i, p) in portions.indexed) {
      final sweep = p * 2 * math.pi;
      canvas.drawArc(
        (Offset.zero & size).deflate(10),
        angle,
        sweep,
        false,
        Paint()
          ..color = Color(palette[i % palette.length])
          ..strokeWidth = 18
          ..style = PaintingStyle.stroke,
      );
      angle += sweep;
    }
  }

  @override
  bool shouldRepaint(Donut oldDelegate) => true;
}
