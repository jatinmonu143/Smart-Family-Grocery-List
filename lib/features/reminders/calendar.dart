part of '../../app/app.dart';

extension CalendarViews on ViewState {
  Future<void> askAlerts() async {
    try {
      if (!await alerts.permission()) {
        toast(
          'Saved in the app. Allow notifications in Android settings for alerts.',
        );
      }
    } catch (_) {
      toast('Saved locally. Android scheduling is unavailable.');
    }
  }

  Data reminderData(String name, String? lid) => {
    'name': name,
    'lid': lid,
    'due': val('due'),
    'recurrence': val('repeat', 'Once'),
    'enabled': 1,
    'alarm': 0x40000000 + math.Random.secure().nextInt(0x3fffffff),
  };
  DateTime? due(Data m, [DateTime? after]) => nextDue(
    DateTime.parse(m.s('due')),
    m.s('recurrence'),
    after ?? DateTime.now(),
  );
  Rows upcomingReminders() =>
      r
          .rows('reminders')
          .where((m) => m.i('enabled') == 1 && due(m) != null)
          .toList()
        ..sort((a, b) => due(a)!.compareTo(due(b)!));
  Widget reminderTile(Data m) {
    final next = due(m);
    final on = m.i('enabled') == 1 && next != null;
    return tile(
      Icons.alarm,
      m.name,
      () => push('reminder?id=${m.id}'),
      hint:
          '${m["recurrence"]} · ${next == null ? "Finished" : DateFormat("d MMM · h:mm a").format(next)}',
      end: Switch(
        value: on,
        onChanged: (v) => guard(() async {
          if (v && next == null) {
            push('reminder?id=${m.id}');
            return;
          }
          await r.save('reminders', {'id': m.id, 'enabled': v ? 1 : 0});
          if (v) await askAlerts();
        }),
      ),
    );
  }

  Widget reminders() {
    final filter = val('filter', 'All');
    final rows = filter == 'Upcoming'
        ? upcomingReminders()
        : r
              .rows('reminders')
              .where(
                (m) => filter == 'All' || m.i('enabled') == 0 || due(m) == null,
              );
    return frame(
      'Shopping Reminders',
      [
        filters('filter', ['All', 'Upcoming', 'Disabled']),
        if (!r.flag('shoppingAlerts'))
          sub('Shopping notifications are off in preferences.'),
        if (rows.isEmpty)
          empty(
            'No reminders here',
            'Pick a time for your next shopping trip.',
            'Add Reminder',
            () => push('reminder'),
          ),
        for (final m in rows) reminderTile(m),
      ],
      actions: [
        action(Icons.calendar_month, 'Calendar', () => push('calendar')),
      ],
      fab: add('Add Reminder', 'reminder'),
    );
  }

  Widget reminder() {
    final m = r.rows('reminders').byId(id);
    final start =
        DateTime.tryParse(widget.args['date'] ?? '')
            ?.add(const Duration(hours: 10)) ??
        DateTime.now().add(const Duration(hours: 1));
    return frame(
      m.isEmpty ? 'Create Reminder' : 'Edit Reminder',
      [
        field('name', 'Reminder title', required: true, initial: m.name),
        pick('list', 'Related shopping list', {
          '': 'No list',
          ...labels(r.active),
        }, initial: m['lid'] ?? widget.args['list'] ?? ''),
        dateField(
          'due',
          'Date and time',
          initial: m['due'] ?? start.toIso8601String(),
          time: true,
        ),
        pick(
          'repeat',
          'Repeat frequency',
          choices(recurrence),
          initial: m['recurrence'],
        ),
        toggle('enabled', 'Enabled', m.isEmpty || m.i('enabled') == 1),
        sub(
          'Android may delay reminders to conserve battery. Monthly reminders skip months without that day.',
        ),
        if (m.isNotEmpty)
          link(
            'Delete Reminder',
            () => guard(() async {
              if (await confirm(
                'Delete reminder?',
                'Scheduled alerts for this reminder will stop.',
                'Delete',
              )) {
                await r.trash('reminders', m);
                await alerts.refresh();
                back();
              }
            }),
          ),
      ],
      footer: btn('Save Reminder', () async {
        final enabled = val('enabled') == '1';
        final data = {
          ...m,
          ...reminderData(
            text('name'),
            val('list').isEmpty ? null : val('list'),
          ),
          'enabled': enabled ? 1 : 0,
          if (m.isNotEmpty) 'alarm': m['alarm'],
        };
        require(
          !enabled || due(data) != null,
          'Choose a future date and time.',
        );
        await r.write((w) async {
          await w.put('reminders', data);
          await w.put('notices', {
            'kind': 'Shopping',
            'name': data.name,
            'detail':
                '${enabled ? "Reminder set" : "Disabled"} · ${DateFormat("d MMM · h:mm a").format(DateTime.parse(data.s("due")))}',
            'route': data['lid'] == null
                ? 'reminders'
                : 'list?id=${data["lid"]}',
          });
        });
        if (enabled) await askAlerts();
        back();
      }),
    );
  }

  Widget calendar() {
    final selectedDate = day(period);
    final lists = r.active.where((e) => e['planned'] == selectedDate);
    final events = r.rows('reminders').where((m) {
      final next = due(
        m,
        DateTime(
          period.year,
          period.month,
          period.day,
        ).subtract(const Duration(seconds: 1)),
      );
      return m.i('enabled') == 1 && next != null && day(next) == selectedDate;
    });
    return frame('Shopping Calendar', [
      panel([
        CalendarDatePicker(
          initialDate: period,
          firstDate: DateTime(1900),
          lastDate: DateTime(2200),
          onDateChanged: (d) {
            period = d;
            refresh();
          },
        ),
      ], pad: 2),
      section(DateFormat.yMMMMEEEEd().format(period)),
      if (lists.isEmpty && events.isEmpty)
        sub('No trips or reminders on this day.'),
      for (final l in lists) listCard(l),
      for (final m in events) reminderTile(m),
    ], fab: add('Add Reminder', 'reminder?date=$selectedDate'));
  }

  Widget inbox() {
    final notes = r.rows('notices');
    Future<void> all(String key) => r.write((w) async {
      for (final n in notes) {
        await w.put('notices', {'id': n.id, key: 1});
      }
    });
    return frame(
      'Notifications',
      [
        filters('kind', ['All', 'Shopping', 'Budget', 'Family']),
        if (notes.isEmpty)
          empty(
            'You’re caught up',
            'Reminder changes and budget warnings appear here.',
            'Manage reminders',
            () => push('reminders'),
          ),
        for (final n in notes.where(
          (n) => val('kind') == 'All' || n['kind'] == val('kind'),
        ))
          tile(
            n.i('seen') == 0
                ? Icons.mark_email_unread_outlined
                : Icons.drafts_outlined,
            n.name,
            () => guard(() async {
              await r.save('notices', {'id': n.id, 'seen': 1});
              final route = n.s('route');
              if (tabs.contains(route)) {
                go(route);
              } else if (['reminders', 'activity'].contains(route) ||
                  route.startsWith('list?id=')) {
                push(route);
              }
            }),
            hint: '${n["detail"]} · ${r.date(n["updated"])}',
            end: action(
              Icons.close,
              'Remove',
              () => guard(() => r.trash('notices', n)),
            ),
          ),
      ],
      actions: [
        action(Icons.done_all, 'Mark all read', () => guard(() => all('seen'))),
        action(
          Icons.delete_sweep_outlined,
          'Clear history',
          () => guard(() async {
            if (await confirm(
              'Clear notifications?',
              'Your reminders will stay scheduled.',
              'Clear',
            )) {
              await all('deleted');
            }
          }),
        ),
      ],
    );
  }
}
