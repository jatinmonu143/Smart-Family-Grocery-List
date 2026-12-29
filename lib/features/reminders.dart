part of '../app.dart';

extension Reminders on PageState {
  Widget alarmTile(Entry a) {
    final next = a.next();
    return panel([
      ListTile(
        leading: symbol(Icons.alarm_rounded, 8),
        title: heading(a.name, 16),
        subtitle: small(
          '${a.s("rule")} · ${next == null ? "Inactive" : DateFormat("d MMM, h:mm a").format(next)}',
        ),
        onTap: () => push('/reminder?id=${a.id}'),
        trailing: Switch(
          value: a.yes('enabled') && next != null,
          onChanged: (v) => run(() async {
            if (v && a.withData({'enabled': true}).next() == null) {
              push('/reminder?id=${a.id}');
              return;
            }
            if (v && !await Device.permission()) {
              toast(
                'Notifications are off. Reminders are available in the app.',
              );
            }
            await repo.save(b, [
              a.withData({'enabled': v, 'after': stamp()}),
            ]);
          }),
        ),
      ),
    ], pad: 2);
  }

  Widget reminders() {
    final calendar = path == 'calendar';
    final planned = b.active.where(
      (e) => e.s('date').isNotEmpty && (!calendar || e.s('date') == day(month)),
    );
    final start = DateTime(month.year, month.month, month.day);
    final alarms = b.alarms.where(
      (a) =>
          !calendar ||
          a
                  .next(start)
                  ?.isBefore(
                    DateTime(start.year, start.month, start.day + 1),
                  ) ==
              true,
    );
    return frame(
      calendar ? 'Shopping Calendar' : 'Reminders',
      [
        if (calendar)
          panel([
            CalendarDatePicker(
              initialDate: month,
              firstDate: DateTime(1900),
              lastDate: DateTime(2200),
              onDateChanged: (d) => redraw(() => month = d),
            ),
          ], pad: 0),
        if (planned.isNotEmpty) ...[
          section('Planned shopping'),
          for (final l in planned) listCard(l),
        ],
        if (!b.enabled('reminders'))
          panel([
            tile(
              Icons.notifications_off_outlined,
              'Reminders are paused',
              '/settings',
            ),
          ], pad: 0),
        if (alarms.isEmpty)
          empty(calendar ? 'No reminders on this date' : 'No reminders yet')
        else
          for (final a in alarms) alarmTile(a),
      ],
      actions: [
        ic(
          calendar ? Icons.alarm : Icons.calendar_today_outlined,
          calendar ? 'Reminders' : 'Calendar',
          () => push(calendar ? '/reminders' : '/calendar'),
        ),
      ],
      fab: fab('Add Reminder', '/reminder?date=${day(month)}'),
    );
  }

  Widget reminderForm() {
    final e = b.get(id);
    final list = e?.s('list') ?? arg('list');
    final start =
        DateTime.tryParse(e?.s('start') ?? '') ??
        DateTime.now().add(const Duration(hours: 1));
    final initial = e == null
        ? (arg('date').isNotEmpty ? arg('date') : b.get(list)?.s('date') ?? '')
        : '';
    final date = initial.isEmpty ? day(start) : initial;
    final time = val('time', TimeOfDay.fromDateTime(start));
    final rule = e?.s('rule') ?? 'Once';
    return frame(
      e == null ? 'Create Reminder' : 'Edit Reminder',
      [
        field(
          'name',
          'Reminder title',
          initial: e?.name ?? b.get(list)?.name ?? '',
        ),
        field(
          'message',
          'Message (optional)',
          initial: e?.s('message') ?? '',
          lines: 2,
        ),
        select('list', 'Shopping list', {
          '': 'No linked list',
          for (final l in b.all('list')) l.id: l.name,
        }, list),
        dateField('date', 'Start date', date),
        panel([
          ListTile(
            leading: const Icon(Icons.access_time),
            title: Text(time.format(context)),
            trailing: const Icon(Icons.edit_outlined),
            onTap: () async {
              final t = await showTimePicker(
                context: context,
                initialTime: time,
              );
              if (t != null) change('time', t);
            },
          ),
        ], pad: 0),
        pick('rule', 'Repeat', recurrence, rule),
        small(
          'Uses local device time. Android may delay reminders to save battery. Monthly reminders use the last day in shorter months.',
        ),
        if (e != null)
          link('Delete reminder', () async {
            if (await confirm(
              'Delete reminder?',
              'Future alerts will be cancelled.',
              'Delete',
            )) {
              await run(() => repo.save(b, [removed(e)]), close: true);
            }
          }),
      ],
      bottom: action(
        'Save Reminder',
        () => run(() async {
          final d = DateTime.parse(val('date', date));
          final when = DateTime(d.year, d.month, d.day, time.hour, time.minute);
          final a = (e ?? Entry.create('alarm', {})).withData({
            'name': requiredText(input('name')),
            'message': input('message'),
            'list': val('list', list),
            'rule': val('rule', rule),
            'start': when.toIso8601String(),
            'enabled': true,
            'after': stamp(),
          });
          require(a.next() != null, 'Choose a future time for this reminder.');
          final permitted = await Device.permission();
          await repo.save(b, [a]);
          toast(
            permitted
                ? 'Reminder saved'
                : 'Saved in the app. Enable Android notifications for alerts.',
          );
        }, close: true),
      ),
    );
  }

  Widget inbox() {
    final notices = b.all('notice')
      ..sort((a, b) => b.s('date').compareTo(a.s('date')));
    final filter = val('type', 'All');
    return frame('Notifications', [
      options('type', ['All', 'Shopping', 'Budget', 'Family'], 'All'),
      spread(
        link(
          'Mark all as read',
          () => run(
            () => repo.save(b, [
              for (final n in notices) n.withData({'read': true}),
            ]),
          ),
        ),
        link('Clear history', () async {
          if (await confirm(
            'Clear history?',
            'Scheduled reminders will stay active.',
          )) {
            await run(() => repo.save(b, notices.map(removed)));
          }
        }),
      ),
      if (!notices.any((e) => filter == 'All' || filter == e.s('type')))
        empty('You’re all caught up'),
      for (final n in notices.where(
        (e) => filter == 'All' || filter == e.s('type'),
      ))
        panel([
          ListTile(
            leading: Badge(
              isLabelVisible: !n.yes('read'),
              child: symbol(
                n.s('type') == 'Shopping'
                    ? Icons.alarm
                    : Icons.notifications_outlined,
              ),
            ),
            title: Text(n.name),
            subtitle: small(
              '${n.s("message")}\n${DateFormat("d MMM · h:mm a").format(DateTime.parse(n.s("date")).toLocal())}',
            ),
            trailing: ic(
              Icons.delete_outline,
              'Delete notification',
              () => run(() => repo.save(b, [removed(n)])),
            ),
            onTap: () => run(() async {
              await repo.save(b, [
                n.withData({'read': true}),
              ]);
              final route = n.s('route');
              if (route == '/family' ||
                  route.startsWith('/budget') ||
                  route == '/reminders' ||
                  route.startsWith('/list/')) {
                push(route);
              }
            }),
          ),
        ], pad: 2),
    ]);
  }
}
