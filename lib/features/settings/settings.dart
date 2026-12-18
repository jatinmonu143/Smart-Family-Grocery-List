part of '../../app/app.dart';

extension Preferences on ViewState {
  Widget settings() => frame('Settings & More', [
    section('General'),
    tile(
      Icons.person_outline,
      'Profile & preferences',
      () => push('preferences'),
      hint: '${r.pref("user")} · ${r.currency}',
    ),
    tile(Icons.home_outlined, r.home.name, () => guard(selectHome)),
    tile(
      Icons.palette_outlined,
      'Appearance & Theme',
      () => push('appearance'),
      hint: r.pref('theme', 'System'),
    ),
    tile(Icons.sync, 'Account & Sync', () => push('account')),
    section('Shopping'),
    tile(
      Icons.category_outlined,
      'Grocery Categories',
      () => push('categories'),
    ),
    tile(Icons.favorite_border, 'Quick Add & Favorites', () => push('quick')),
    tile(Icons.calendar_month, 'Shopping Calendar', () => push('calendar')),
    tile(Icons.alarm, 'Shopping Reminders', () => push('reminders')),
    tile(Icons.notifications_outlined, 'Notifications', () => push('inbox')),
    section('Data management'),
    tile(Icons.backup_outlined, 'Backup & Restore', () => push('backup')),
    tile(Icons.import_export, 'Import & Export', () => push('files')),
    tile(Icons.help_outline, 'Help & About', () => push('help')),
    link(
      'Reset local data',
      () => guard(() async {
        if (!await confirm(
          'Reset this device?',
          'Remove all local households, settings, reminders and unsent changes? Remote data and exported files are unaffected.',
          'Reset',
        )) {
          return;
        }
        await sync.logout();
        final safety = await safetyFile();
        if (await safety.exists()) await safety.delete();
        await r.clear();
        if (alerts.ready) await alerts.plugin.cancelAll();
        go('welcome');
      }),
    ),
  ]);
  Widget appearance() => frame('Appearance', [
    section('Theme'),
    for (final mode in ['Light', 'Dark', 'System'])
      tile(
        mode == 'Light'
            ? Icons.light_mode
            : mode == 'Dark'
            ? Icons.dark_mode
            : Icons.brightness_auto,
        mode,
        () => guard(() => r.settings({'theme': mode})),
        end: Icon(
          r.pref('theme', 'System') == mode
              ? Icons.radio_button_checked
              : Icons.radio_button_off,
        ),
      ),
    section('Shopping display'),
    for (final e in {
      'estimate': 'Show estimated prices',
      'group': 'Group items by category',
      'showBought': 'Show purchased items',
      'awake': 'Keep screen awake in store',
    }.entries)
      SwitchListTile(
        title: Text(e.value),
        value: r.flag(e.key, e.key != 'awake'),
        onChanged: (v) => guard(() => r.settings({e.key: v ? '1' : '0'})),
      ),
  ]);
  Widget preferences() => frame(
    'Preferences',
    [
      field('user', 'Display name', required: true, initial: r.pref('user')),
      if (r.owner) ...[
        field('name', 'Household name', required: true, initial: r.home.name),
        pick(
          'currency',
          'Preferred currency',
          choices(currencies),
          initial: r.currency,
        ),
        sub(
          'Changes apply to new lists and expenses. Past purchases keep their original currency.',
        ),
        space,
      ],
      pick(
        'format',
        'Date format',
        choices(['d MMM yyyy', 'dd/MM/yyyy', 'MM/dd/yyyy', 'yyyy-MM-dd']),
        initial: r.pref('format', 'd MMM yyyy'),
      ),
      pick(
        'unit',
        'Default grocery unit',
        choices(units),
        initial: r.pref('unit', 'pcs'),
      ),
      pick(
        'sort',
        'Default list order',
        choices(sorts),
        initial: r.pref('sort', sorts.first),
      ),
      section('Notifications'),
      toggle('shoppingAlerts', 'Shopping reminders', r.flag('shoppingAlerts')),
      toggle('alerts', 'Budget warnings', r.flag('alerts', false)),
      toggle(
        'familyAlerts',
        'Family updates in notification center',
        r.flag('familyAlerts'),
      ),
    ],
    footer: btn('Save Preferences', () async {
      if (r.owner &&
          (r.currency != val('currency') || r.home.name != text('name'))) {
        await r.save('homes', {
          'id': r.hid,
          'name': text('name'),
          'currency': val('currency'),
        });
      }
      final ask =
          (!r.flag('alerts', false) && val('alerts') == '1' ||
          !r.flag('shoppingAlerts') && val('shoppingAlerts') == '1');
      await r.settings({
        'user': text('user'),
        for (final k in [
          'format',
          'unit',
          'sort',
          'shoppingAlerts',
          'alerts',
          'familyAlerts',
        ])
          k: val(k),
      });
      if (ask) await askAlerts();
      back();
      toast('Preferences saved');
    }),
  );
  Widget help() => frame('Help & About', [
    Center(child: art('icon', 92)),
    space,
    Center(child: title('Smart Family Grocery List', 22)),
    gap,
    Center(child: sub('Version 1.0.0 · Shop smarter, together.')),
    space,
    for (final e in {
      'How do I shop offline?': 'Open Lists, create a list and add groceries. Start Shopping to check off items. Your device keeps changes without a connection.',
      'How are totals calculated?': 'Prices are per unit. Checkout uses the actual prices you enter, less the discount plus charges. Only confirmed trips and expenses count toward budgets.',
      'How can I share?': 'Share a static copy from a list, or connect a household through Account & Sync. Local profiles are for assignment only.',
      'Why is a reminder late?': 'Allow notifications in Android settings. Battery restrictions and force stop can delay alerts. Open the app after changing time zones.',
      'Privacy and backups': 'Data lives in a private SQLite file without database encryption. Enable sync only with a trusted backend. Sign-out keeps the local copy. Backups include household data. Choose a password to encrypt your export. No advertising or tracking.',
    }.entries)
      ExpansionTile(
        title: title(e.key, 16),
        childrenPadding: const EdgeInsets.all(16),
        children: [sub(e.value)],
      ),
    space,
    tile(
      Icons.description_outlined,
      'Open-source licenses',
      () => showLicensePage(
        context: context,
        applicationName: 'Smart Family Grocery List',
      ),
    ),
  ]);
}
