part of '../app.dart';

extension Family on PageState {
  Future<bool> confirmSync(String title, String details, String action) =>
      confirm(
        title,
        '$details Supabase syncs names, roles, lists, items, notes, purchases '
        'and budgets with all household members, including viewers. '
        'Updates can run in the background and send offline edits when '
        'you reconnect. Members can keep downloaded copies.',
        action,
      );

  Widget memberTile(Entry m) {
    final spent = b
        .stats(DateTime.now())
        .trips
        .where((e) => e.s('member') == m.id)
        .sum((e) => e.n('total'));
    return ListTile(
      leading: avatar(m),
      title: heading(m.name, 16),
      subtitle: small(
        '${m.s("role")} · ${m.s("account").isEmpty ? "Local profile" : "Connected"} · ${b.cash(spent)}',
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => push('/member?id=${m.id}'),
    );
  }

  Widget family() => frame('Family', [
    panel([
      heading(b.home.name, 22),
      Text('${b.members.length} members · ${sync.label(b)}'),
      gap,
      pair(
        action('Account & sync', () => push('/account')),
        action('Sync status', () => push('/sync'), outline: true),
      ),
    ], hero: true),
    section(
      'Members',
      b.owner ? 'Add member' : null,
      b.owner ? () => push('/member') : null,
    ),
    panel([for (final m in b.members) memberTile(m)], pad: 2),
    if (!b.linked)
      small(
        'Local profiles are for assignments and receipts on this device. Connect accounts to share changes and enforce roles.',
      ),
    if (b.linked)
      action('Invitations & joining', () => push('/invite'), outline: true),
    section('Household lists'),
    for (final l in b.active) listCard(l),
    panel([
      tile(Icons.home_outlined, 'Household settings', '/settings'),
    ], pad: 0),
  ]);
  Widget member() {
    final m = b.get(id);
    final role = m?.s('role') ?? 'Editor';
    final local = m?.s('account').isEmpty ?? true;
    final canManage = b.owner && role != 'Owner';
    final assigned = b
        .all('item')
        .where(
          (e) =>
              e.s('member') == id &&
              b.get(e.s('list'))?.s('status') == 'Active',
        );
    return frame(
      m == null ? 'Add local member' : 'Member profile',
      [
        if (m != null) Center(child: avatar(m, 36)),
        if (b.owner)
          field('name', 'Display name', initial: m?.name ?? '')
        else
          heading(m!.name),
        if (canManage)
          pick('role', 'Role', ['Editor', 'Viewer'], role)
        else
          Text(role),
        small(
          local
              ? 'Local profile · no account or device access.'
              : 'Connected account · permissions apply to shared records.',
        ),
        if (m != null) ...[
          section('Assigned groceries'),
          if (assigned.isEmpty) small('No current assignments.'),
          for (final i in assigned)
            panel([
              tile(
                Icons.shopping_basket_outlined,
                i.name,
                '/list/${i.s("list")}',
                i.amount,
              ),
            ], pad: 0),
          section('Purchase activity'),
          for (final t
              in b.expenses.where((t) => t.s('member') == m.id).take(10))
            expenseTile(t),
          if (canManage) ...[
            if (local != b.linked)
              action('Transfer ownership', () async {
                if (!await confirm(
                  'Transfer ownership?',
                  '${m.name} will manage household access and budgets.',
                )) {
                  return;
                }
                await run(() async {
                  if (local) {
                    await repo.save(b, [
                      b.get(b.me)!.withData({'role': 'Editor', 'self': false}),
                      m.withData({'role': 'Owner', 'self': true}),
                    ]);
                  } else {
                    await manage('transfer', {'target': m.s('account')});
                  }
                }, close: true);
              }, outline: true),
            action('Remove member', () async {
              if (!await confirm(
                'Remove ${m.name}?',
                'Their earlier purchases will remain in history.',
                'Remove',
              )) {
                return;
              }
              await run(() async {
                if (local) {
                  await repo.save(b, [
                    removed(m),
                    for (final i in assigned) i.withData({'member': ''}),
                  ]);
                } else {
                  await manage('remove', {'target': m.s('account')});
                }
              }, close: true);
            }, outline: true),
          ],
        ],
      ],
      bottom: !b.owner
          ? null
          : action(
              'Save member',
              () => run(() async {
                final name = requiredText(input('name'));
                if (!local && canManage && val('role', role) != role) {
                  await manage('permission', {
                    'target': m!.s('account'),
                    'role': val('role', role),
                  });
                }
                final current = m == null
                    ? Entry.create('member', {})
                    : b.get(m.id)!;
                await repo.save(b, [
                  current.withData({'name': name, 'role': val('role', role)}),
                ]);
              }, close: true),
            ),
    );
  }

  Future<Data> manage(String op, Data args) async {
    await sync.synchronize();
    final result = await sync.remote.call(op, {'house': b.home.id, ...args});
    await sync.synchronize();
    await ref.read(catalog.notifier).settled;
    return result;
  }

  Widget account() {
    final enabled = b.linked && b.link['enabled'] == 1;
    final removed = b.link['role'] == 'Removed';
    final sign = path == 'account';
    final invite = path == 'invite';
    final configured = Cloud.configured;
    final signed = val('user', '').isNotEmpty;
    if (configured && !values.containsKey('user')) {
      values['user'] = '';
      sync.remote.identity().then((s) => change('user', s ?? ''));
    }
    return frame(
      sign
          ? 'Account & Sync'
          : invite
          ? 'Household invitations'
          : 'Family sync',
      [
        panel([
          heading(b.home.name, 22),
          ListenableBuilder(
            listenable: sync,
            builder: (_, child) => Text(sync.label(b)),
          ),
          small(
            'Last sync · ${b.link["lastSync"] == null ? "Never" : DateFormat.yMMMd().add_jm().format(DateTime.parse(b.link["lastSync"]).toLocal())}',
          ),
          small('${b.pending} pending changes'),
        ], hero: true),
        link('Privacy policy', () => push('/privacy')),
        if (!configured) ...[
          heading('Family sync is not configured'),
          const Text(
            'This build works locally. Live invitations and account access require a Supabase project. Share static copies from a list’s share menu.',
          ),
          panel([
            tile(Icons.people_outline, 'Manage local profiles', '/member'),
          ], pad: 2),
        ] else if (!signed) ...[
          const Text(
            'Supabase receives your email and password to sign you in. '
            'Its service logs can include your IP address and approximate region. '
            'Signing in can resume background sync of lists, member details, '
            'purchases and budgets in previously connected households. '
            'You can keep using local lists without signing in.',
          ),
          field('email', 'Email'),
          field('password', 'Password', secret: true),
          for (final create in [false, true])
            action(
              create ? 'Create account' : 'Sign in',
              () => run(() async {
                await sync.auth.signIn(
                  input('email'),
                  controller('password').text,
                  create,
                );
                controller('password').clear();
                repo.updated();
                change('user', await sync.remote.identity());
              }),
              outline: create,
            ),
        ] else ...[
          if (!invite) ...[
            if (!b.linked)
              action(
                'Enable family sync',
                () => run(() async {
                  if (await confirmSync(
                    'Share this household?',
                    'This uploads the existing household, including local '
                        'profiles and entries marked deleted.',
                    'Enable sync',
                  )) {
                    await sync.enable(b);
                  }
                }),
              ),
            if (removed) ...[
              const Text(
                'The last downloaded copy is read-only. You can keep it as a separate local household.',
              ),
              action('Keep local copy', () async {
                if (await confirm(
                  'Disconnect household?',
                  'Keep the records on this device and stop sharing changes?',
                )) {
                  await run(() => sync.detach(b));
                }
              }),
            ] else if (b.linked) ...[
              SwitchListTile(
                title: const Text('Synchronize this household'),
                value: enabled,
                onChanged: (v) => run(() async {
                  if (v &&
                      !await confirmSync(
                        'Resume family sync?',
                        'Pending changes may upload now.',
                        'Resume',
                      )) {
                    return;
                  }
                  await sync.pause(b, !v);
                }),
              ),
              if (enabled)
                action('Sync now', () => run(() => sync.synchronize())),
              if (sync.status == 'Conflict requires attention') ...[
                const Text(
                  'The same records changed on two devices. Save a backup before choosing which versions to keep for all conflicts.',
                ),
                for (final side in ['local', 'remote'])
                  action('Keep $side versions', () async {
                    if (await confirm(
                      'Resolve all conflicts?',
                      'Use $side versions for conflicting records, including financial changes?',
                    )) {
                      await run(() => sync.synchronize(resolve: side));
                    }
                  }, outline: true),
              ],
            ],
            action(
              'Open a connected household',
              () => run(() async {
                final response = await sync.remote.call('mine', {});
                final choices = {
                  for (final h in response['houses'])
                    h['id'] as String: h['name'] as String,
                };
                require(
                  choices.isNotEmpty,
                  'No households linked to this account yet.',
                );
                final target = await choose('Connected households', choices);
                if (target == null) return;
                if (b.homes.any((e) => e.id == target)) {
                  await repo.set('current', target);
                } else {
                  if (!await confirmSync(
                    'Connect this household?',
                    'This downloads shared records to this device.',
                    'Connect',
                  )) {
                    return;
                  }
                  await sync.recover(target);
                }
                await ref.read(catalog.notifier).settled;
                go('/family');
              }),
              outline: true,
            ),
            action(
              'Invitations & joining',
              () => push('/invite'),
              outline: true,
            ),
            if (b.linked && !b.owner && !removed)
              action('Leave shared household', () async {
                if (!await confirm(
                  'Leave household?',
                  'Stop sharing and retain a local copy on this device.',
                )) {
                  return;
                }
                await run(() async {
                  await sync.remote.call('leave', {'house': b.home.id});
                  await sync.detach(b);
                });
              }, outline: true),
            action(
              'Sign out',
              () => run(() async {
                sync.stopWatching();
                await sync.auth.signOut();
                change('user', '');
              }),
              outline: true,
            ),
            link('Delete online account', () async {
              if (!await confirm(
                'Delete online account?',
                'Transfer households you own first. This removes your login '
                    'and memberships. Local copies, shared history and profile '
                    'details can remain. For help as a sole owner or to request '
                    'removal of remaining data, see Privacy policy.',
                'Delete',
              )) {
                return;
              }
              await run(() async {
                await sync.remote.call('delete_account', {});
                for (final h in b.homes) {
                  final local = await repo.read(null, h.id);
                  if (local.link['account'] == val('user', '')) {
                    await sync.detach(local);
                  }
                }
                sync.stopWatching();
                await sync.auth.signOut();
                change('user', '');
              });
            }),
          ] else ...[
            if (b.owner && b.linked) ...[
              pick('role', 'Invite as', ['Editor', 'Viewer'], 'Editor'),
              action(
                'Create invitation',
                () => run(() async {
                  final invite = await manage('invite', {
                    'role': val('role', 'Editor'),
                  });
                  change('token', invite['token']);
                }),
              ),
              if (val('token', '').isNotEmpty) ...[
                SelectableText(val('token', '')),
                link(
                  'Share one-time code',
                  () => share(
                    'Join ${b.home.name} in Smart Family Grocery List. Code expires in 48 hours. ${val("token", "")}',
                  ),
                ),
              ],
              link(
                'View pending invitations',
                () => run(() async {
                  change('pending', (await manage('pending', {}))['invites']);
                }),
              ),
              if (values['pending'] != null &&
                  (values['pending'] as List).isEmpty)
                small('No pending invitations.'),
              for (final i in val<List>('pending', []))
                ListTile(
                  title: Text(i['role']),
                  subtitle: Text('Expires ${i["expires"]}'),
                  trailing: link(
                    'Revoke',
                    () => run(() async {
                      await manage('revoke', {'invite': i['id']});
                      change(
                        'pending',
                        (await manage('pending', {}))['invites'],
                      );
                    }),
                  ),
                ),
            ],
            section('Join a household'),
            field('invite', 'Invitation code'),
            action(
              'Join household',
              () => run(() async {
                if (!await confirmSync(
                  'Join this household?',
                  'Your invitation code and display name will be sent to Supabase.',
                  'Join and sync',
                )) {
                  return;
                }
                await sync.join(input('invite'), b.label(b.me));
                await ref.read(catalog.notifier).settled;
                go('/family');
              }),
            ),
          ],
        ],
      ],
    );
  }
}
