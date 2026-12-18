part of '../../app/app.dart';

extension Household on ViewState {
  Widget family() => frame('My Family', [
    panel([
      Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                title(r.home.name, 22),
                gap,
                sub(
                  '${r.members.length} household members\n${r.active.length} active lists',
                ),
              ],
            ),
          ),
          art('family', 110),
        ],
      ),
      gap,
      link('Switch or create household', () => guard(selectHome)),
    ], color: c.primaryContainer),
    tile(Icons.cloud_outlined, sync.status, () => push('activity')),
    section(
      'Household members',
      r.owner ? link('Add Member', () => push('member')) : null,
    ),
    for (final m in r.members)
      tile(
        Icons.person,
        m.name,
        () => push('member?id=${m.id}'),
        leading: avatar(m),
        hint:
            '${m["role"]} · ${m["account"] == null ? "Local profile" : "Connected account"}\n${r.items.where((e) => e["member"] == m.id && !e.bought).length} pending items',
      ),
    tile(
      Icons.group_add_outlined,
      'Invite or join household',
      () => push('access'),
    ),
    tile(
      Icons.manage_accounts_outlined,
      'Account & Sync',
      () => push('account'),
    ),
    section('Shared lists'),
    for (final l in r.active) listCard(l),
  ]);
  Widget member() {
    final m = r.members.byId(id), linked = m['account'] != null;
    if (id.isNotEmpty && m.isEmpty) return unavailable();
    final purchases = r.expenses.where((e) => e['member'] == id);
    final assigned = r.items.where((e) => e['member'] == id);
    final canEdit = r.owner;
    return frame(
      id.isEmpty ? 'Add Member' : 'Member Details',
      [
        if (m.isNotEmpty) ...[
          Center(child: avatar(m)),
          gap,
          Center(child: title(m.name, 22)),
          space,
          duo(
            metric('Assigned items', '${assigned.length}'),
            metric(
              'This month',
              r.cash(
                r
                    .trips(DateTime.now())
                    .where((e) => e['member'] == id)
                    .sum((e) => e.i('total')),
              ),
            ),
          ),
        ],
        sub(
          linked ? 'Connected family account' : 'Local profile for assigning items and recording purchases. Local roles do not restrict access on this device.',
        ),
        space,
        if (canEdit && !linked)
          field('name', 'Display name', initial: m.name, required: true),
        if (canEdit && m['role'] != 'Owner')
          pick(
            'role',
            'Member role',
            choices(['Editor', 'Viewer']),
            initial: m['role'],
          ),
        if (!linked && canEdit)
          Wrap(
            children: [
              for (int i = 0; i < palette.length; i++)
                IconButton(
                  tooltip: 'Avatar color ${i + 1}',
                  onPressed: () => set('color', '$i'),
                  icon: Icon(
                    val('color', m.i('color').toString()) == '$i'
                        ? Icons.check_circle
                        : Icons.circle,
                    color: Color(palette[i]),
                  ),
                ),
            ],
          ),
        if (m.isNotEmpty) ...[
          section('Assigned groceries'),
          for (final i in assigned)
            tile(
              Icons.shopping_bag_outlined,
              i.name,
              () => push('list?id=${i["lid"]}'),
              hint: r.lists.byId(i.s('lid')).name,
            ),
          section('Recent purchases'),
          if (purchases.isEmpty) sub('No purchases yet.'),
          for (final e in purchases.take(10)) expenseTile(e),
          if (canEdit && m['role'] != 'Owner') ...[
            if (linked || r.link.isEmpty)
              link(
                'Transfer ownership',
                () => guard(() async {
                  if (!await confirm(
                    'Transfer ownership to ${m.name}?',
                    'The current owner will become an editor.',
                    'Transfer',
                  )) {
                    return;
                  }
                  if (linked) {
                    await sync.command('transfer', {'account': m['account']});
                    await sync.run();
                  } else {
                    await r.write((w) async {
                      await w.put('members', {
                        'id': r.members
                            .firstWhere((e) => e['role'] == 'Owner')
                            .id,
                        'role': 'Editor',
                      });
                      await w.put('members', {'id': id, 'role': 'Owner'});
                    });
                  }
                  back();
                }),
              ),
            link(
              'Remove member',
              () => guard(() async {
                if (!await confirm(
                  'Remove ${m.name}?',
                  'Assignments will be cleared. Purchase history will remain.',
                  'Remove',
                )) {
                  return;
                }
                if (linked) {
                  await sync.command('remove', {'account': m['account']});
                  await sync.run();
                } else {
                  await r.memberRemove(m);
                }
                back();
              }),
            ),
          ],
        ],
      ],
      footer: !canEdit || linked && m['role'] == 'Owner'
          ? null
          : btn('Save Member', () async {
              if (linked) {
                await sync.command('role', {
                  'account': m['account'],
                  'role': val('role'),
                });
                await sync.run();
              } else {
                await r.save('members', {
                  ...m,
                  'name': text('name'),
                  'role': m['role'] == 'Owner' ? 'Owner' : val('role'),
                  'color': int.parse(val('color')),
                });
              }
              back();
            }),
    );
  }

  Widget access() => ListenableBuilder(
    listenable: sync,
    builder: (_, _) => frame('Household Access', [
      sub(
        'Invitations require internet and a signed-in account. A code works once and expires in 48 hours.',
      ),
      space,
      if (sync.user.isEmpty)
        tile(Icons.login, 'Account & Sync', () => push('account'))
      else ...[
        if (r.link.isNotEmpty && r.owner) ...[
          section('Invite member'),
          pick('role', 'Invitation role', choices(['Editor', 'Viewer'])),
          btn('Create invitation', () async {
            final result = await sync.command('invite', {'role': val('role')});
            set('token', result.s('token'));
          }),
          if (val('token').isNotEmpty)
            panel([
              SelectableText(val('token')),
              link('Copy code', () async {
                await Clipboard.setData(ClipboardData(text: val('token')));
                toast('Code copied');
              }),
            ]),
          link(
            'Refresh pending invitations',
            () => guard(() async {
              await sync.command('pending');
            }),
          ),
          for (final i in sync.invites)
            tile(
              Icons.key,
              '${i["role"]} · expires ${r.date(i["expires"])}',
              () => guard(() async {
                if (await confirm(
                  'Revoke invitation?',
                  'This code will no longer work.',
                )) {
                  await sync.command('revoke', {'id': i.id});
                  set('token', '');
                }
              }),
              end: const Icon(Icons.close),
            ),
        ] else if (r.link.isEmpty)
          tile(
            Icons.cloud_upload_outlined,
            'Enable sync to invite',
            () => push('account'),
          ),
        space,
        section('Join a household'),
        field('invite', 'Invitation code'),
        btn('Join Household', () async {
          require(text('invite').isNotEmpty, 'Enter an invitation code.');
          await sync.connect(invitation: text('invite'));
          go('family');
        }),
      ],
    ]),
  );
  Widget activity() => ListenableBuilder(
    listenable: sync,
    builder: (_, _) => frame('Sync & Activity', [
      panel([
        title(sync.status),
        gap,
        sub(
          'Last sync · ${r.link["last"] == null ? "Never" : DateFormat.yMMMd().add_jm().format(DateTime.parse(r.link["last"]).toLocal())}\n${r.rows("outbox").length} pending changes',
        ),
      ], color: c.primaryContainer),
      if (r.link.i('enabled') == 1 && sync.user.isNotEmpty)
        btn('Sync Now', sync.run, icon: Icons.sync),
      if (sync.conflictHome == r.hid) ...[
        space,
        sub(
          'Export a backup first. Resolving affects all pending records in this household.',
        ),
        for (final keep in [false, true])
          link(
            keep ? 'Keep my pending edits' : 'Use shared versions',
            () => guard(() async {
              if (await confirm(
                'Resolve conflict?',
                keep
                    ? 'Replace conflicting shared records with your pending edits?'
                    : 'Discard pending edits to shared records?',
              )) {
                await (await safetyFile()).writeAsBytes(
                  await Archive(r).create(),
                );
                await sync.resolve(keep);
              }
            }),
          ),
      ],
      gap,
      tile(Icons.manage_accounts, 'Account & Sync', () => push('account')),
      section('Purchase activity'),
      if (r.expenses.isEmpty) sub('Completed purchases will appear here.'),
      for (final e in r.expenses.take(15)) expenseTile(e),
    ]),
  );
  Widget account() => ListenableBuilder(
    listenable: sync,
    builder: (_, _) => frame('Account & Sync', [
      Center(child: art('family', 200)),
      space,
      title('Optional live family sync', 23),
      gap,
      sub('Sign in to share household data. Your local lists work offline.'),
      space,
      if (!configured)
        panel([
          title('Local mode'),
          gap,
          sub(
            'This build has no Supabase connection. Configure the project URL and public key in the Android build to enable accounts and live invitations.',
          ),
        ], color: c.primaryContainer)
      else if (sync.user.isEmpty) ...[
        field('email', 'Email', required: true),
        field('password', 'Password', required: true, password: true),
        for (final signup in [false, true]) ...[
          btn(signup ? 'Create account' : 'Sign in', () async {
            await sync.login(text('email'), ctrl('password').text, signup);
            ctrl('password').clear();
          }),
          gap,
        ],
      ] else ...[
        sub(sync.status),
        gap,
        if (r.link.isEmpty) ...[
          btn('Share this household', () async {
            if (await confirm(
              'Enable family sync?',
              'Upload this household’s lists, members, budgets and purchases to the configured service?',
            )) {
              await sync.connect();
            }
          }),
        ] else if (r.link['account'] == sync.user) ...[
          SwitchListTile(
            title: const Text('Sync this household'),
            value: r.link.i('enabled') == 1,
            onChanged: (v) => guard(() async {
              await r.db.update(
                'connections',
                {'enabled': v ? 1 : 0},
                where: 'hid=?',
                whereArgs: [r.hid],
              );
              await r.load();
              await sync.tick();
            }),
          ),
          tile(Icons.sync, 'Sync & Activity', () => push('activity')),
          if (!r.owner)
            link(
              'Leave household',
              () => guard(() async {
                if (await confirm(
                  'Leave shared household?',
                  'This removes its local copy and any pending changes.',
                  'Leave',
                )) {
                  await sync.leave();
                  go('home');
                }
              }),
            )
          else
            link(
              'Stop sharing and delete cloud copy',
              () => guard(() async {
                if (!await confirm(
                  'Delete shared household?',
                  'All members will lose access. The local copy on this device will remain.',
                  'Delete cloud copy',
                )) {
                  return;
                }
                await sync.command('destroy');
                await r.db.transaction((t) async {
                  for (final table in ['connections', 'shadow', 'outbox']) {
                    await t.delete(table, where: 'hid=?', whereArgs: [r.hid]);
                  }
                  await t.update(
                    'members',
                    {'account': null},
                    where: 'hid=?',
                    whereArgs: [r.hid],
                  );
                });
                await r.load();
              }),
            ),
        ],
        gap,
        tile(Icons.group_add, 'Invite or join', () => push('access')),
        tile(
          Icons.cloud_download_outlined,
          'Open another shared household',
          () => guard(() async {
            final result = await sync.command('accounts');
            final options = (result['homes'] as List).cast<Data>().where(
              (e) => r.homes.byId(e.id).isEmpty,
            );
            require(
              options.isNotEmpty,
              'No additional shared households found.',
            );
            final h = await choose('Select household', labels(options));
            if (h != null) {
              await sync.connect(existing: h);
              go('home');
            }
          }),
        ),
        link('Sign out', () => guard(sync.logout)),
        link(
          'Delete account',
          () => guard(() async {
            if (await confirm(
              'Delete account?',
              'Leave or transfer all households first. Account deletion is permanent.',
              'Delete',
            )) {
              await sync.command('delete_account');
              await sync.logout();
            }
          }),
        ),
      ],
    ]),
  );
}
