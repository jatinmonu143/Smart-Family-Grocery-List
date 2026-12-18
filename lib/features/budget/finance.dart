part of '../../app/app.dart';

extension Finance on ViewState {
  Widget budgetCard(DateTime d, {bool home = false, String? currency}) {
    final code = currency ?? r.currency, b = r.balance(d, code);
    String fmt(int n) => r.cash(n, code);
    final color = b.left < 0 && b.limit > 0
        ? c.error
        : b.limit > 0 && b.ratio * 100 >= b.warning
        ? (c.brightness == Brightness.dark
              ? Colors.amber
              : const Color(0xffb45309))
        : c.onPrimaryContainer;
    final edit = 'budgetForm?date=${day(d)}';
    return panel(
      [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${DateFormat.MMMM().format(d)} Grocery Budget',
                    style: TextStyle(
                      color: c.onPrimaryContainer,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  title(fmt(b.spent), 30, c.onPrimaryContainer),
                  sub(
                    b.limit == 0
                        ? 'Spent this month'
                        : 'spent of ${fmt(b.limit)} monthly budget',
                  ),
                ],
              ),
            ),
            gap,
            art('wallet', 68),
          ],
        ),
        gap,
        if (b.limit > 0) ...[
          bar(b.ratio, color: b.ratio * 100 >= b.warning ? color : c.primary),
          gap,
          title(
            '${fmt(b.left)} remaining · ${(100 * b.ratio).round()}%',
            15,
            color,
          ),
        ],
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              b.status,
              style: TextStyle(color: color, fontWeight: FontWeight.w600),
            ),
            if (home)
              link('View Budget →', () => go('budget'))
            else if (code == r.currency && r.owner)
              link(
                b.limit == 0 ? 'Set Budget' : 'Edit Budget',
                () => push(edit),
              ),
          ],
        ),
      ],
      color: c.primaryContainer,
      pad: 20,
    );
  }

  Widget budgetForm() {
    final b = r.budget(period),
        limit = numFrom('amount', b.isEmpty ? '' : decimal(b.i('amount')), 2);
    final warn = int.parse(val('warning', b['warning']?.toString() ?? '80'));
    return frame(
      'Monthly Budget',
      [
        title(DateFormat.yMMMM().format(period)),
        space,
        field(
          'amount',
          'Monthly budget (${r.currency})',
          digits: 2,
          required: true,
          positive: true,
          live: true,
        ),
        section('Warning threshold', title('$warn%', 18, c.primary)),
        Slider(
          value: warn.toDouble(),
          min: 1,
          max: 100,
          divisions: 99,
          label: '$warn%',
          onChanged: (x) => set('warning', '${x.round()}'),
        ),
        panel([
          Text(
            'Warn me when spending reaches ${r.cash((limit * warn + 99) ~/ 100)}.',
          ),
        ], color: c.primaryContainer),
        toggle('alert', 'Budget notifications', r.flag('alerts', false)),
      ],
      footer: btn('Save Budget', () async {
        await r.settings({'alerts': val('alert')});
        await r.setBudget(period, numAt('amount'), warn);
        if (val('alert') == '1') await askAlerts();
        back();
        toast('Budget saved');
      }),
    );
  }

  Widget metric(String key, String value) =>
      panel([sub(key), gap, title(value, 19)]);
  Widget finance() {
    final report = page == 'reports';
    final code = val('currency', widget.args['currency'] ?? r.currency);
    final trips = r.trips(period, code), b = r.balance(period, code);
    final now = DateTime.now();
    final elapsed = month(now) == month(period)
        ? now.day
        : DateTime(period.year, period.month + 1, 0).day;
    final previous = r.balance(shift(period, -1), code).spent;
    final breakdown = trips
        .expand((e) => allocate(e, r.receipt(e.id)))
        .totals('category');
    final colors = palette.map(Color.new).toList();
    final date = day(period);
    final common = 'date=$date&currency=$code';
    String fmt(int n) => r.cash(n, code);
    Widget bars(String name, Map<String, int> values, {bool count = false}) =>
        panel([
          title(name),
          for (final (i, e) in values.entries.indexed) ...[
            gap,
            spread(
              Text(e.key),
              title(count ? '${e.value}×' : fmt(e.value), 15),
            ),
            const SizedBox(height: 6),
            bar(
              e.value / math.max(1, count ? values.values.first : b.spent),
              color: colors[i % colors.length],
            ),
          ],
        ]);
    final trend = [for (int i = 5; i >= 0; i--) shift(period, -i)];
    final amounts = trend.map((d) => r.balance(d, code).spent).toList();
    final high = amounts.reduce(math.max);
    final buys = trips
        .where((e) => e['lid'] != null)
        .expand((e) => r.receipt(e.id))
        .totals('name', count: true);
    return frame(report ? 'Reports' : 'Monthly Budget', [
      monthNav(),
      gap,
      if ({
            r.currency,
            ...r.expenses.map((e) => e.s('currency')),
            ...r.rows('budgets').map((e) => e.s('currency')),
          }.length >
          1)
        pick('currency', 'Reporting currency', choices(currencies)),
      budgetCard(period, currency: code),
      duo(
        metric('Shopping trips', '${trips.length}'),
        metric(
          'Average trip',
          fmt(trips.isEmpty ? 0 : (b.spent / trips.length).round()),
        ),
      ),
      panel([
        sub('Daily average · ${fmt((b.spent / elapsed).round())}'),
        gap,
        Text(
          previous == 0
              ? 'No spending recorded last month.'
              : '${fmt((b.spent - previous).abs())} ${b.spent >= previous ? "more" : "less"} than last month (${fmt(previous)}).',
        ),
        if (b.limit > 0) ...[gap, sub('Warning at ${b.warning}%')],
      ]),
      if (!report) ...[
        tile(
          Icons.receipt_long,
          'Grocery Expenses',
          () => push('expenses?$common'),
        ),
        tile(Icons.history, 'Shopping History', () => push('history?$common')),
        tile(
          Icons.insights,
          'Reports & Analytics',
          () => push('reports?$common'),
        ),
      ],
      if (report && high > 0)
        panel([
          title('Monthly spending trend'),
          space,
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (final (i, d) in trend.indexed)
                Expanded(
                  child: Tooltip(
                    message: fmt(amounts[i]),
                    child: Column(
                      children: [
                        Container(
                          width: 22,
                          height: 120 * amounts[i] / high,
                          decoration: BoxDecoration(
                            color: i == 5 ? c.primary : c.secondary,
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                        gap,
                        Text(
                          DateFormat.MMM().format(d),
                          style: const TextStyle(fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          gap,
          sub(
            [
              for (final (i, d) in trend.indexed)
                '${DateFormat.MMM().format(d)} ${fmt(amounts[i])}',
            ].join(' · '),
          ),
        ]),
      if (trips.isEmpty)
        empty(
          'No expenses recorded',
          'Only confirmed purchases count toward this month.',
          r.editor ? 'Add Expense' : null,
          () => push('expense'),
          'receipt',
        ),
      if (b.spent > 0) ...[
        if (report)
          Center(
            child: Semantics(
              label: 'Spending by category',
              child: CustomPaint(
                size: const Size.square(160),
                painter: Donut(breakdown.values.toList(), colors),
              ),
            ),
          ),
        gap,
        bars('Category spending', breakdown),
        if (report) ...[
          bars('Family member spending', trips.totals('payer')),
          bars('Store spending', trips.totals('name')),
        ],
      ],
      if (report && buys.isNotEmpty)
        bars('Frequently purchased', buys, count: true),
    ], fab: r.editor && !report ? add('Add Expense', 'expense') : null);
  }

  Widget history() {
    final hist = page == 'history',
        code = val('currency', widget.args['currency'] ?? r.currency);
    final all = r.trips(period, code);
    final filtered = all.where((e) {
      final lines = r.receipt(e.id);
      return matches(
            '${e.name} ${e.s("listName")} ${lines.map((l) => l.name).join(" ")}',
          ) &&
          [
            'member',
            'method',
            'name',
            'date',
          ].every((k) => val(k).isEmpty || val(k) == e.s(k)) &&
          (val('category').isEmpty ||
              lines.any((l) => l['category'] == val('category')));
    }).toList();
    Map<String, String> options(String k, Iterable<Data> rows) => {
      '': 'All',
      ...choices(rows.map((e) => e.s(k)).toSet()),
    };
    return frame(hist ? 'Shopping History' : 'Grocery Expenses', [
      monthNav(),
      search('Search stores, lists or purchases'),
      ExpansionTile(
        title: const Text('Filters'),
        children: [
          pick('currency', 'Currency', choices(currencies)),
          pick('name', 'Store', options('name', r.expenses)),
          pick('member', 'Member', {
            '': 'All',
            for (final e in r.expenses) e.s('member'): e.s('payer'),
          }),
          pick('category', 'Category', options('category', r.rows('lines'))),
          pick('method', 'Payment', options('method', r.expenses)),
          dateField('date', 'Exact date', optional: true),
        ],
      ),
      gap,
      panel([
        sub('${filtered.length} purchases · $code'),
        title(r.cash(filtered.sum((e) => e.i('total')), code), 26),
      ], color: c.primaryContainer),
      if (filtered.isEmpty)
        empty(
          'No purchases here',
          'Try another month or adjust the filters.',
          hist ? 'View lists' : null,
          () => go('lists'),
          'receipt',
        ),
      for (final e in filtered) expenseTile(e, history: hist),
    ], fab: r.editor && !hist ? add('Add Expense', 'expense') : null);
  }

  Widget expenseTile(Data e, {bool history = false}) => panel([
    Row(
      children: [
        badge(
          history ? Icons.history : Icons.storefront,
          const Color(0xff0f766e),
        ),
        gap,
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              title(
                history && e['listName'] != null ? e.s('listName') : e.name,
                16,
              ),
              sub('${r.date(e["date"])} · ${e["payer"]}'),
              sub(
                '${history ? e.name : e.s("method")} · ${r.receipt(e.id).length} items',
              ),
              title(r.cash(e.i('total'), e.s('currency')), 16, c.primary),
            ],
          ),
        ),
        const Icon(Icons.chevron_right),
      ],
    ),
  ], tap: () => push('receipt?id=${e.id}${history ? "&history=1" : ""}'));
  Widget expenseForm() {
    final checkout = page == 'checkout';
    final list = checkout ? r.lists.byId(id) : <String, dynamic>{};
    final e = checkout ? <String, dynamic>{} : r.expenses.byId(id);
    if (id.isNotEmpty && list.isEmpty && e.isEmpty) return unavailable();
    final code = list['currency'] ?? e['currency'] ?? r.currency;
    final receiptEdit = e['lid'] != null;
    final items = checkout ? r.contents(id) : <Data>[];
    final done = items.where((i) => i.bought).toList(),
        left = items.length - done.length;
    final old = r.receipt(e.id).firstOrNull;
    int price(Data i) =>
        numFrom(i.id, i['actual'] == null ? '' : decimal(i.i('actual')), 2);
    final subtotal = done.sum((i) => lineTotal(i.i('qty'), price(i)));
    final total =
        subtotal - numFrom('discount', '', 2) + numFrom('extra', '', 2);
    final knownMembers = labels(r.members);
    if (e.isNotEmpty) {
      knownMembers.putIfAbsent(e.s('member'), () => e.s('payer'));
    }
    return frame(
      checkout
          ? 'Complete Shopping'
          : e.isEmpty
          ? 'Add Expense'
          : 'Edit Expense',
      [
        if (!checkout && !receiptEdit) ...[
          field(
            'total',
            'Total amount ($code)',
            digits: 2,
            required: true,
            positive: true,
            initial: e.isEmpty ? '' : decimal(e.i('total')),
          ),
          pick(
            'cat',
            'Category',
            {
              ...labels(r.cats),
              if (old != null &&
                  !r.cats.any((cat) => cat.name == old['category']))
                'original': old.s('category'),
            },
            initial:
                r.cats
                    .where((cat) => cat.name == old?['category'])
                    .firstOrNull
                    ?.id ??
                (old == null ? null : 'original'),
          ),
        ],
        field(
          'name',
          checkout ? 'Store' : 'Expense title or store',
          initial: checkout
              ? (list.s('store').isEmpty ? list.name : list.s('store'))
              : e.name,
          required: true,
        ),
        dateField('date', 'Date', initial: e['date']),
        pick(
          'method',
          'Payment method',
          choices(methods),
          initial: e['method'],
        ),
        pick('member', 'Purchased by', knownMembers, initial: e['member']),
        if (checkout) ...[
          section('Purchased items (${done.length})'),
          sub('Enter actual unit prices in $code. Estimates stay separate.'),
          gap,
          for (final i in done) ...[
            spread(
              title(i.name, 16),
              Text(r.cash(lineTotal(i.i('qty'), price(i)), code)),
            ),
            gap,
            field(
              i.id,
              'Actual unit price · ${i.amount}',
              required: true,
              digits: 2,
              live: true,
            ),
          ],
          if (left > 0) ...[
            section('$left pending'),
            Text(items.where((i) => !i.bought).map((i) => i.name).join(', ')),
            gap,
            pick('move', 'Keep pending items in', {
              '': 'New active list',
              ...labels(
                r.active.where((l) => l.id != id && l['currency'] == code),
              ),
            }),
          ],
          field('discount', 'Discount', digits: 2, live: true),
          field('extra', 'Additional charges', digits: 2, live: true),
          panel([
            spread(sub('Subtotal'), Text(r.cash(subtotal, code))),
            gap,
            spread(title('Final payable'), title(r.cash(total, code))),
          ], color: c.primaryContainer),
        ],
        if (receiptEdit)
          sub(
            'Item snapshots and totals are preserved. You can update receipt details.',
          ),
        field('notes', 'Notes', lines: 2, initial: e.s('notes')),
      ],
      footer: btn(checkout ? 'Complete Shopping' : 'Save Expense', () async {
        final data = {
          ...e,
          'name': text('name'),
          'currency': code,
          'date': val('date'),
          'method': val('method'),
          'member': val('member'),
          'payer': knownMembers[val('member')],
          'notes': text('notes'),
        };
        if (checkout) {
          require(done.isNotEmpty, 'Mark at least one item purchased.');
          require(
            done.every((i) => parseFixed(text(i.id)) != null),
            'Fill in all actual prices.',
          );
          payable(subtotal, numAt('discount'), numAt('extra'));
          if (!await confirm(
            'Complete shopping?',
            'Record ${r.cash(total, code)} for ${list.name}.${left > 0 ? " $left pending items will stay in an active list." : ""}',
            'Complete',
          )) {
            return;
          }
          final receiptId = await r.checkout(
            list,
            {...data, 'discount': numAt('discount'), 'extra': numAt('extra')},
            {for (final i in done) i.id: price(i)},
            val('move').isEmpty ? null : val('move'),
            items,
          );
          go('budget');
          push('receipt?id=$receiptId&history=1');
          toast('Shopping complete');
        } else {
          if (e.isNotEmpty &&
              !await confirm(
                'Save changes?',
                'The reports will use these updated details.',
                'Save',
              )) {
            return;
          }
          if (!receiptEdit) {
            data.addAll({'total': numAt('total'), 'subtotal': numAt('total')});
          }
          await r.manualExpense(
            data,
            val('cat') == 'original'
                ? {'name': old!.s('category')}
                : r.cats.byId(val('cat')),
          );
          back();
          toast('Expense saved');
        }
      }),
    );
  }

  Widget receipt() {
    final e = r.expenses.byId(id);
    if (e.isEmpty) return unavailable();
    final rows = r.receipt(id);
    String fmt(int n) => r.cash(n, e.s('currency'));
    return frame(
      widget.args['history'] == '1' ? 'Shopping Details' : 'Expense Details',
      [
        panel([
          title(e.name, 22),
          sub('${r.date(e["date"])} · ${e.s("currency")}'),
          gap,
          title(fmt(e.i('total')), 30, c.onPrimaryContainer),
        ], color: c.primaryContainer),
        panel([
          for (final p in {
            'Payment method': e.s('method'),
            'Purchased by': e.s('payer'),
            'Shopping list': e.s('listName'),
            'Notes': e.s('notes'),
          }.entries)
            if (p.value.isNotEmpty) ...[spread(sub(p.key), Text(p.value)), gap],
        ]),
        section('Itemized receipt (${rows.length})'),
        panel([
          for (final l in rows) ...[
            spread(title(l.name, 16), title(fmt(l.i('total')), 16)),
            sub('${l["category"]} · ${l.amount} × ${fmt(l.i("price"))}'),
            gap,
          ],
          const Divider(),
          for (final p in {
            'Subtotal': e.i('subtotal'),
            'Discount': -e.i('discount'),
            'Charges': e.i('extra'),
            'Total': e.i('total'),
          }.entries) ...[gap, spread(Text(p.key), title(fmt(p.value), 16))],
        ]),
        if (r.editor) ...[
          btn('Recreate Shopping List', () async {
            final newId = await r.copyList(e, rows, history: true);
            push('list?id=$newId');
          }),
          gap,
          duo(
            OutlinedButton(
              onPressed: () => push('expense?id=$id'),
              child: const Text('Edit'),
            ),
            link(
              'Delete',
              () => guard(() async {
                if (await confirm(
                  'Delete expense?',
                  'This will change reports and budget totals.',
                  'Delete',
                )) {
                  await r.trash('expenses', e);
                  back();
                  toast(
                    'Expense removed',
                    undo: () => r.trash('expenses', e, undo: true),
                  );
                }
              }),
            ),
          ),
        ],
      ],
      actions: [
        action(
          Icons.share_outlined,
          'Share receipt',
          () => guard(
            () => shareText(
              [
                '${e.name} · ${e["date"]}',
                for (final l in rows)
                  '${l.name} ${l.amount} — ${fmt(l.i("total"))}',
                'Discount ${fmt(e.i("discount"))} · Charges ${fmt(e.i("extra"))}',
                'Total ${fmt(e.i("total"))} ${e["currency"]}',
              ].join('\n'),
            ),
          ),
        ),
      ],
    );
  }
}

class Donut extends CustomPainter {
  final List<int> values;
  final List<Color> colors;
  Donut(this.values, this.colors);
  @override
  void paint(Canvas canvas, Size size) {
    final total = values.fold<int>(0, (a, b) => a + b);
    if (total <= 0) return;
    var offset = -math.pi / 2;
    for (final (i, v) in values.indexed) {
      final sweep = 2 * math.pi * v / total;
      canvas.drawArc(
        (Offset.zero & size).deflate(16),
        offset,
        sweep,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 27
          ..color = colors[i % colors.length],
      );
      offset += sweep;
    }
  }

  @override
  bool shouldRepaint(Donut old) => true;
}
