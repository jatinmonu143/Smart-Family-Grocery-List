part of '../app.dart';

extension Settings on PageState {
  Widget more() => frame(
    'More & Settings',
    [
      small('${b.home.name} · ${sync.label(b)}'),
      pair(
        action(
          'Reminders',
          () => push('/reminders'),
          icon: Icons.notifications_none,
          outline: true,
        ),
        action(
          'Calendar',
          () => push('/calendar'),
          icon: Icons.calendar_month_outlined,
          outline: true,
        ),
      ),
      pair(
        action(
          'Expenses',
          () => push('/expenses'),
          icon: Icons.receipt_long_outlined,
          outline: true,
        ),
        action(
          'Reports',
          () => push('/reports'),
          icon: Icons.bar_chart,
          outline: true,
        ),
      ),
      section('Shopping'),
      panel([
        tile(Icons.star_outline, 'Quick Add & Favorites', '/quick'),
        tile(
          Icons.category_outlined,
          'Grocery Categories',
          '/categories',
          '${b.cats.length} categories',
        ),
        tile(Icons.history, 'Shopping History', '/history'),
      ], pad: 4),
      section('Preferences'),
      panel([
        tile(
          Icons.settings_outlined,
          'Application Settings',
          '/settings',
          'Household, ${b.currency}, units & alerts',
        ),
        tile(
          Icons.palette_outlined,
          'Theme & Appearance',
          '/appearance',
          b.pref('theme', 'System'),
        ),
        tile(Icons.sync, 'Account & Sync', '/account'),
      ], pad: 4),
      section('Data & backup'),
      panel([
        tile(Icons.privacy_tip_outlined, 'Privacy policy', '/privacy'),
        tile(Icons.cloud_upload_outlined, 'Backup & Restore', '/backup'),
        tile(Icons.swap_vert, 'Import & Export', '/transfer'),
        tile(Icons.help_outline, 'About & Help', '/help'),
      ], pad: 4),
    ],
    actions: [bell()],
  );
  Widget toggle(
    String k,
    String label, [
    bool initial = true,
    bool permission = false,
  ]) => SwitchListTile(
    title: Text(label),
    value: b.enabled(k, initial),
    onChanged: (v) => run(() async {
      if (v && permission && !await Device.permission()) {
        toast('Enable notifications in Android settings for system alerts.');
      }
      await repo.set(k, v);
    }),
  );
  Widget settings() {
    if (path == 'appearance') {
      return frame('Theme & Appearance', [
        for (final t in ['System', 'Light', 'Dark'])
          panel([
            ListTile(
              leading: Icon(
                t == 'System'
                    ? Icons.brightness_auto
                    : t == 'Dark'
                    ? Icons.dark_mode_outlined
                    : Icons.light_mode_outlined,
              ),
              title: Text(t),
              trailing: b.pref('theme', 'System') == t
                  ? Icon(Icons.check_circle, color: colors.primary)
                  : null,
              onTap: () => run(() => repo.set('theme', t)),
            ),
          ], pad: 6),
        budgetCard(b.stats(DateTime.now())),
      ]);
    }
    final me = b.get(b.me);
    return frame('Application Settings', [
      if (b.owner) ...[
        heading('Household'),
        field('name', 'Display name', initial: me?.name ?? ''),
        field('house', 'Household name', initial: b.home.name),
        pick('currency', 'Currency', currencies, b.currency),
        small(
          'Changing currency leaves all existing list and receipt prices unchanged. Choose the matching currency in reports.',
        ),
        action(
          'Save household',
          () => run(
            () => repo.save(b, [
              b.home.withData({
                'name': requiredText(input('house')),
                'currency': val('currency', b.currency),
              }),
              if (me != null)
                me.withData({'name': requiredText(input('name'))}),
            ]),
            success: 'Household updated',
          ),
        ),
      ],
      section('Defaults'),
      pick(
        'date',
        'Date format',
        ['d MMM yyyy', 'dd/MM/yyyy', 'MM/dd/yyyy', 'yyyy-MM-dd'],
        b.pref('date', 'd MMM yyyy'),
        onChange: (s) => repo.set('date', s),
      ),
      pick(
        'unit',
        'Default grocery unit',
        units,
        b.pref('unit', 'pc'),
        onChange: (s) => repo.set('unit', s),
      ),
      pick(
        'sort',
        'Shopping list order',
        ['Recent', 'Name', 'Planned date'],
        b.pref('sort', 'Recent'),
        onChange: (s) => repo.set('sort', s),
      ),
      section('Notifications'),
      panel([
        toggle('reminders', 'Shopping reminders', true, true),
        toggle('alerts', 'Budget alerts', true, true),
        toggle('familyAlerts', 'Family activity on sync', false, true),
        link(
          'Request Android notifications',
          () => run(() async {
            toast(
              await Device.permission()
                  ? 'Notifications enabled'
                  : 'Notifications disabled. Check Android settings.',
            );
          }),
        ),
      ], pad: 0),
      section('Shopping preferences'),
      panel([
        toggle('group', 'Group by category'),
        toggle('prices', 'Show estimated prices'),
        toggle('purchased', 'Show purchased items'),
        toggle('awake', 'Keep screen awake in store', false),
      ], pad: 0),
      link('Reset local data', () async {
        if (!await confirm(
          'Reset all local data?',
          'Remove every household on this device, including unsynced changes and reminders? This cannot be undone.',
          'Reset',
        )) {
          return;
        }
        await run(() async {
          await repo.resetLocal();
          if (Cloud.configured) await sync.auth.signOut();
          await ref.read(catalog.notifier).settled;
          go('/intro');
        });
      }),
    ]);
  }

  Future<bool> saveFile(String name, Uint8List bytes) async {
    final uri = await FilePicker.saveFile(
      fileName: name,
      bytes: bytes,
      mimeType: name.endsWith('.csv') ? 'text/csv' : 'application/octet-stream',
    );
    if (uri != null) toast('Saved $name');
    return uri != null;
  }

  Future<Uint8List?> readFile() async {
    final file = await FilePicker.pickFile();
    if (file == null) return null;
    require(
      (await file.length() ?? 0) <= 32 * 1024 * 1024,
      'Choose a file under 32 MB.',
    );
    final buffer = BytesBuilder(copy: false);
    await for (final part in file.readAsByteStream()) {
      require(
        buffer.length + part.length <= 32 * 1024 * 1024,
        'Choose a file under 32 MB.',
      );
      buffer.add(part);
    }
    return buffer.takeBytes();
  }

  Widget transfer() {
    if (path == 'backup') {
      Future<void> create(bool sharing) async {
        final bytes = await (await Archive.snapshot(repo))
            .encode(controller('password').text);
        final file = 'groceries-${day(DateTime.now())}.grocery';
        if (sharing) {
          await SharePlus.instance.share(
            ShareParams(
              files: [
                XFile.fromData(bytes, mimeType: 'application/octet-stream'),
              ],
              fileNameOverrides: [file],
            ),
          );
        } else if (await saveFile(file, bytes)) {
          await repo.set(
            'backup',
            '${DateFormat.yMMMd().add_jm().format(DateTime.now())} · ${bytes.length} bytes',
          );
        }
      }

      return frame('Backup & Restore', [
        panel([
          heading('Local backup'),
          small(b.pref('backup', 'No saved backup yet')),
          gap,
          const Text(
            'Includes every household, preferences, receipts and reminders. '
            'It can include member IDs and entries marked deleted. '
            'Sign-in tokens are excluded. Share only with someone you trust.',
          ),
        ], hero: true),
        field('password', 'Backup password (optional)', secret: true),
        small(
          'Leave empty for a readable backup or enter at least 8 characters to encrypt. Keep your password safe. Use the same field to unlock a backup.',
        ),
        action('Save backup', () => run(() => create(false))),
        action('Share backup', () => run(() => create(true)), outline: true),
        section('Restore'),
        small(
          'Restore replaces local data and disconnects family sync. You’ll be asked to save a safety copy first.',
        ),
        action(
          'Choose a backup',
          () => run(() async {
            final file = await readFile();
            if (file == null) return;
            final restore = await Archive.decode(
              file,
              controller('password').text,
            );
            if (!await confirm(
              'Restore backup?',
              '${restore.households.length} households · ${restore.count} records. Replace local data after saving a safety copy?',
              'Continue',
            )) {
              return;
            }
            final safety = await (await Archive.snapshot(repo))
                .encode(controller('password').text);
            if (!await saveFile(
              'safety-${day(DateTime.now())}.grocery',
              safety,
            )) {
              return;
            }
            await restore.restore(repo);
            await ref.read(catalog.notifier).settled;
            go('/home');
            toast('Backup restored as local data');
          }),
          outline: true,
        ),
      ]);
    }
    return frame('Import & Export', [
      section('Import a grocery list'),
      const Text('CSV columns in order'),
      SelectableText(header.join(',')),
      small(
        'Use existing category names, decimal unit prices and one currency. Supported units include ${units.join(", ")}.',
      ),
      field('list', 'New list name'),
      pick('currency', 'Currency', currencies, b.currency),
      if (b.edit)
        action(
          'Preview CSV',
          () => run(() async {
            final l = newList(input('list'), val('currency', b.currency));
            final bytes = await readFile();
            if (bytes == null) return;
            final items = parseCsv(b, utf8.decode(bytes), l);
            if (!await confirm(
              'Import ${items.length} items?',
              items
                  .take(6)
                  .map(
                    (e) =>
                        '${e.name} · ${e.amount} · ${money(e.estimate, e.currency)}',
                  )
                  .join('\n'),
              'Import',
            )) {
              return;
            }
            await repo.save(b, [l, ...items, ...repo.remember(b, items)]);
            await ref.read(catalog.notifier).settled;
            push('/list/${l.id}');
          }),
        ),
      section('Export'),
      if (b.all('list').isNotEmpty) ...[
        select('export', 'Shopping list', {
          for (final l in b.all('list')) l.id: l.name,
        }, b.all('list').first.id),
        for (final csv in [true, false])
          action(
            csv ? 'Save grocery CSV' : 'Share text copy',
            () => run(() async {
              final list = b.get(val('export', b.all('list').first.id))!;
              if (csv) {
                await saveFile(
                  'shopping.csv',
                  utf8.encode(listCsv(b, list.id)),
                );
              } else {
                await shareList(list);
              }
            }),
            outline: true,
          ),
      ],
      monthBar(),
      action(
        'Save monthly expenses CSV',
        () => run(() async {
          await saveFile(
            'expenses-${period(month)}.csv',
            utf8.encode(
              expenseCsv(
                b,
                b.expenses
                    .where((e) => e.s('date').startsWith(period(month)))
                    .toList(),
              ),
            ),
          );
        }),
        outline: true,
      ),
      action(
        'Save history CSV',
        () => run(() async {
          await saveFile('history.csv', utf8.encode(expenseCsv(b, b.expenses)));
        }),
        outline: true,
      ),
      tile(Icons.backup_outlined, 'Full backup or restore', '/backup'),
    ]);
  }

  Widget privacy() => frame('Privacy policy', [
    for (final (isHeading, text) in privacyText)
      if (isHeading)
        Semantics(header: true, child: heading(text, 20))
      else
        SelectableText(text, style: const TextStyle(height: 1.5)),
  ]);

  Widget help() => frame('About & Help', [
    graphic('brand', 112),
    Center(child: heading('Smart Family Grocery List', 22)),
    Center(child: small('Version 1.0.0 · Android')),
    section('Getting started'),
    panel([
      const Text(
        'Create a shopping list, add groceries and tap Start Shopping. Check off each purchase and confirm actual prices at checkout. Only saved expenses count toward your monthly budget.',
      ),
    ]),
    for (final entry in {
      'Can I shop offline?': 'Yes. Local lists, budgets and receipts need no account. Sync retries while the app is open and on resume.',
      'How do I share?': 'Use Share on a list for a static copy. For live updates, connect your household under Family in a sync-enabled build.',
      'Why is my alert late?': 'Check notification permission and battery settings. Android can delay inexact alarms or suspend a force-stopped app.',
      'Where is my data?': 'SQLite stores records in this app’s sandbox without database encryption. Sync is optional. Backups are readable unless protected by a password. No ads or tracking.',
      'How do I change units?': 'Open More → Application Settings. Choose a default unit for future groceries.',
    }.entries)
      panel([
        ExpansionTile(
          title: Text(entry.key),
          childrenPadding: const EdgeInsets.all(16),
          children: [Text(entry.value)],
        ),
      ], pad: 0),
    action(
      'Open-source licenses',
      () => showLicensePage(
        context: context,
        applicationName: 'Smart Family Grocery List',
        applicationVersion: '1.0.0',
      ),
      outline: true,
    ),
  ]);
}
