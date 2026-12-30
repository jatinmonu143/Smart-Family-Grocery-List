import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:collection/collection.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import 'domain.dart';
import 'database.dart';
import 'live_updates.dart';
import 'repository.dart';

const endpoint = String.fromEnvironment('SUPABASE_URL');
const publicKey = String.fromEnvironment('SUPABASE_ANON_KEY');

abstract interface class Transport {
  Future<Data> call(String op, Data args);
  Future<String?> identity();
}

/// An authenticated request was explicitly refused by the household RPC.
/// Transport failures or expired sessions must never revoke offline access.
class MembershipRevoked extends Problem {
  const MembershipRevoked() : super('Household access was removed.');
}

class ViewerWriteDenied extends Problem {
  const ViewerWriteDenied() : super('Viewers can only read shared data.');
}

class Cloud implements Transport {
  final vault = const FlutterSecureStorage();
  static bool get configured {
    final uri = Uri.tryParse(endpoint);
    if (uri == null ||
        uri.host.isEmpty ||
        publicKey.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment) {
      return false;
    }
    // 10.0.2.2 is the Android emulator alias for the host's loopback.
    return uri.scheme == 'https' ||
        (kDebugMode &&
            uri.scheme == 'http' &&
            uri.host == '10.0.2.2' &&
            uri.hasPort &&
            const bool.fromEnvironment('SUPABASE_EMULATOR'));
  }

  Future<Data> request(String path, Data body, [String? token]) async {
    require(
      configured,
      'Family sync needs a configured Supabase project. Local features are available.',
    );
    final result = await http
        .post(
          Uri.parse('$endpoint/$path'),
          headers: {
            'apikey': publicKey,
            'Content-Type': 'application/json',
            if (token != null) 'Authorization': 'Bearer $token',
          },
          body: jsonEncode(body),
        )
        .timeout(const Duration(seconds: 18));
    if (result.statusCode == 401) throw const Problem('Please sign in again.');
    if (result.statusCode >= 400) {
      if (path == 'rest/v1/rpc/family' && result.statusCode == 400) {
        final response = jsonDecode(result.body);
        if (response is Data && response['code'] == 'P0001') {
          switch (response['message']) {
            case 'No membership':
              throw const MembershipRevoked();
            case 'Read only':
              throw const ViewerWriteDenied();
            case 'Owner required':
              throw const Problem('Only the household owner can do this.');
            case 'Invalid invitation':
              throw const Problem(
                'Invitation invalid, expired or already used.',
              );
            case 'Invalid change':
              throw const Problem('The server rejected this household change.');
          }
        }
      }
      throw const Problem(
        'Request declined. Check your account, membership or invitation and try again.',
      );
    }
    final response = jsonDecode(result.body) as Data;
    require(response['error'] == null, response['error'] ?? 'Request failed.');
    return response;
  }

  Future<Data> session() async =>
      jsonDecode(await vault.read(key: 'session') ?? '{}');
  @override
  Future<String?> identity() async => (await session())['uid'];
  Future<void> store(Data d) => vault.write(
    key: 'session',
    value: jsonEncode({
      'uid': d['user']['id'],
      'access': d['access_token'],
      'refresh': d['refresh_token'],
      'expires': d['expires_at'],
    }),
  );
  Future<void> signIn(String email, String password, bool create) async {
    require(
      email.contains('@') && password.length >= 8,
      'Enter an email and a password with at least eight characters.',
    );
    final d = await request(
      'auth/v1/${create ? 'signup' : 'token?grant_type=password'}',
      {'email': email, 'password': password},
    );
    require(
      d['access_token'] != null,
      'Check your email to verify your account, then sign in.',
    );
    await store(d);
  }

  Future<void> signOut() => vault.delete(key: 'session');
  Future<String> token() async {
    var d = await session();
    require(d['uid'] != null, 'Sign in before syncing.');
    if (d['expires'] * 1000 < DateTime.now().millisecondsSinceEpoch + 60000) {
      final auth = await request('auth/v1/token?grant_type=refresh_token', {
        'refresh_token': d['refresh'],
      });
      await store(auth);
      d = await session();
    }
    return d['access'];
  }

  @override
  Future<Data> call(String op, Data args) async =>
      request('rest/v1/rpc/family', {'op': op, 'args': args}, await token());
}

const equality = DeepCollectionEquality();
Entry? merge(Entry? base, Entry local, Entry remote) {
  if (equality.equals(local.encode(), remote.encode())) return local;
  if (base == null || remote.kind != local.kind) return null;
  if (equality.equals(remote.encode(), base.encode())) return local;
  if (equality.equals(local.encode(), base.encode())) return remote;
  if (['trip', 'budget'].contains(local.kind) ||
      remote.deleted ||
      local.deleted) {
    return null;
  }
  final combined = {...remote.fields};
  for (final k in {...local.fields.keys, ...base.fields.keys}) {
    final v = local.fields[k];
    if (equality.equals(v, base.fields[k])) continue;
    if (!equality.equals(remote.fields[k], base.fields[k]) &&
        !equality.equals(remote.fields[k], v)) {
      return null;
    }
    combined[k] = v;
  }
  return Entry(local.kind, local.id, combined);
}

class SyncService extends ChangeNotifier {
  final Repository repo;
  final Transport remote;
  SyncService(this.repo, {Transport? transport})
    : remote = transport ?? Cloud();
  Cloud get auth => remote as Cloud;
  late final live = LiveUpdates(automatic);
  int _generation = 0;
  void stopWatching() {
    _generation++;
    live.stop();
  }

  @override
  void dispose() {
    stopWatching();
    super.dispose();
  }

  Future<void> watch(Book b) async {
    final generation = ++_generation;
    if (!Cloud.configured || remote is! Cloud || b.link['enabled'] != 1) {
      live.stop();
      return;
    }
    try {
      // Use the session already refreshed by the RPC transport. Never race
      // two refreshes when starting the foreground subscription.
      final session = await auth.session();
      if (generation != _generation) return;
      if (session['uid'] != b.link['account'] || session['access'] == null) {
        live.stop();
        return;
      }
      await live.watch(
        endpoint: endpoint,
        publicKey: publicKey,
        house: b.home.id,
        token: session['access'],
        cursor: b.link['cursor'],
        pending: b.pending > 0,
      );
    } on Object {
      // Resume checks and periodic pulls remain available without Realtime.
      if (generation == _generation) live.stop();
    }
  }

  bool syncing = false;
  String status = '';
  DateTime retryAt = DateTime(2000);
  String label(Book b) => !b.linked
      ? 'Local only'
      : b.link['role'] == 'Removed'
      ? 'Household access was removed.'
      : b.link['enabled'] == 0
      ? 'Sync paused'
      : syncing
      ? 'Syncing…'
      : status.isNotEmpty
      ? status
      : b.pending > 0
      ? '${b.pending} pending changes'
      : b.link['lastSync'] == null
      ? 'Awaiting first sync'
      : 'Up to date';
  Future<void> automatic() async {
    if (syncing || DateTime.now().isBefore(retryAt)) return;
    final b = await repo.read();
    if (!b.linked || b.link['enabled'] != 1) return;
    try {
      await synchronize();
    } on Object {
      return;
    }
  }

  Future<void> enable(Book b) async {
    final account = await remote.identity();
    require(account != null, 'Sign in first.');
    if (!b.linked) {
      final result = await remote.call('create', {'house': b.home.id});
      require(
        result['role'] == 'Owner',
        'This household already belongs to another account.',
      );
      await repo.db.transaction((tx) async {
        await tx.insert('links', {
          'house': b.home.id,
          'account': account,
          'role': 'Owner',
        });
        for (final e in b.records.values.where(
          (e) => sharedKinds.contains(e.kind),
        )) {
          await repo.put(
            tx,
            b.home.id,
            e.id == b.me ? e.withData({'account': account}) : e,
            queue: true,
          );
        }
      });
    } else {
      require(
        account == b.link['account'],
        'Sign in with the account linked to this household.',
      );
      await pause(b, false);
    }
    repo.updated();
    await synchronize();
  }

  Future<void> pause(Book b, bool value) async {
    await repo.db.update(
      'links',
      {'enabled': value ? 0 : 1},
      where: 'house=?',
      whereArgs: [b.home.id],
    );
    repo.updated();
  }

  Future<void> join(String token, String name) async {
    final account = await remote.identity();
    require(account != null, 'Please sign in.');
    final data = await remote.call('join', {
      'token': token,
      'name': requiredText(name),
    });
    await recover(data['house']);
  }

  Future<void> recover(String house) async {
    final account = await remote.identity();
    require(account != null, 'Sign in again.');
    final result = await remote.call('pull', {'house': house, 'cursor': 0});
    final docs = (result['changes'] as List)
        .map((e) => Entry.decode(e))
        .toList();
    validateGraph({for (final e in docs) e.id: e}, house);
    await repo.db.transaction((tx) async {
      require(
        (await repo.rows(tx, 'house=?', [house])).isEmpty,
        'This household is already on this device.',
      );
      for (final e in docs) {
        await repo.put(tx, house, e);
      }
      await tx.insert('links', {
        'house': house,
        'role': result['role'],
        'account': account,
        'cursor': result['cursor'],
        'lastSync': stamp(),
      });
      for (final e in docs) {
        await tx.insert('shadow', {
          'id': e.id,
          'house': house,
          'data': jsonEncode(e.encode()),
        });
      }
      await repo.preference('current', house, tx);
    });
    repo.updated();
  }

  Future<void> detach(Book b) async {
    await repo.db.transaction((tx) async {
      await tx.delete('links', where: 'house=?', whereArgs: [b.home.id]);
      for (final m in b.members) {
        await repo.put(
          tx,
          b.home.id,
          m.withData({
            'account': '',
            'self': m.id == b.me,
            'role': m.id == b.me
                ? 'Owner'
                : m.s('role') == 'Owner'
                ? 'Editor'
                : m.s('role'),
          }),
        );
      }
    });
    repo.updated();
  }

  Future<void> synchronize({String? resolve, String? house}) async {
    if (syncing) return;
    syncing = true;
    notifyListeners();
    final b = await repo.read(null, house);
    try {
      require(
        b.linked && b.link['enabled'] == 1,
        'Enable sync for this household first.',
      );
      require(
        await remote.identity() == b.link['account'],
        'Sign in with the linked account to sync.',
      );
      final h = b.home.id;
      final batch = b.link['batch'];
      if (batch != null) await _send(h, jsonDecode(batch));
      final current = await repo.read(null, h);
      final response = await remote.call('pull', {
        'house': h,
        'cursor': current.link['cursor'],
      });
      final role = response['role'] as String;
      await repo.db.update(
        'links',
        {'role': role},
        where: 'house=?',
        whereArgs: [h],
      );
      final work = await repo.db.transaction((tx) async {
        final view = await repo.read(tx, h);
        require(
          view.link['cursor'] == current.link['cursor'] &&
              view.link['batch'] == null &&
              view.link['enabled'] == 1,
          'Sync changed. Retry shortly.',
        );
        final queue = await tx.query(
          'outbox',
          where: 'house=?',
          whereArgs: [h],
        );
        final tokens = {
          for (final row in queue) row['id'] as String: row['token'],
        };
        final edits = {for (final id in tokens.keys) id: view.records[id]!};
        require(
          edits.values.every((e) => view.allows(e.kind)),
          'Your role changed. Your local edits are saved. Ask the owner to restore editing access.',
        );
        final incoming = <String, Entry>{};
        for (final raw in response['changes']) {
          final e = Entry.decode(raw);
          require(sharedKinds.contains(e.kind), 'Invalid sync data.');
          incoming[e.id] = e;
          if (!edits.containsKey(e.id)) continue;
          final last = (await tx.query(
            'shadow',
            where: 'id=? AND house=?',
            whereArgs: [e.id, h],
          )).firstOrNull;
          final merged = merge(
            last == null
                ? null
                : Entry.decode(jsonDecode(last['data'] as String)),
            edits[e.id]!,
            e,
          );
          if (merged != null) {
            edits[e.id] = merged;
          } else if (resolve == 'remote') {
            edits.remove(e.id);
          } else if (resolve != 'local') {
            throw const Problem('Conflict requires attention');
          }
        }
        final result = {...view.records, ...incoming, ...edits};
        validateGraph(result, h);
        final doc = <String, dynamic>{
          'house': h,
          'batch': uuid.v4(),
          'cursor': response['cursor'],
          'changes': edits.values.map((e) => e.encode()).toList(),
          'incoming': incoming.values.map((e) => e.encode()).toList(),
          'tokens': tokens,
        };
        await tx.update(
          'links',
          {'batch': jsonEncode(doc)},
          where: 'house=?',
          whereArgs: [h],
        );
        return doc;
      });
      await _send(h, work);
      status = '';
      retryAt = DateTime(2000);
    } on Object catch (e) {
      status = e is Problem
          ? e.message
          : e is SocketException ||
                e is TimeoutException ||
                e is http.ClientException
          ? 'Offline · changes saved locally'
          : 'Sync failed';
      final tries = min(9, (b.link['retries'] as int? ?? 0) + 1);
      retryAt = DateTime.now().add(Duration(seconds: 1 << tries));
      if (b.linked) {
        await repo.db.update(
          'links',
          {
            'retries': tries,
            if (e is MembershipRevoked) ...{'role': 'Removed', 'enabled': 0},
            // A replay rejected after a downgrade was never applied. Keep
            // the outbox and re-evaluate it on the next authenticated pull.
            if (e is ViewerWriteDenied) ...{'role': 'Viewer', 'batch': null},
          },
          where: 'house=? AND account=?',
          whereArgs: [b.home.id, b.link['account']],
        );
      }
      throw Problem(status);
    } finally {
      syncing = false;
      repo.updated();
      notifyListeners();
    }
  }

  Future<void> _send(String house, Data doc) async {
    final changes = doc['changes'] as List;
    final reply = changes.isEmpty
        ? {'cursor': doc['cursor']}
        : await remote.call('push', {
            for (final k in ['house', 'batch', 'cursor', 'changes']) k: doc[k],
          });
    if (reply['stale'] == true) {
      await repo.db.update(
        'links',
        {'batch': null},
        where: 'house=?',
        whereArgs: [house],
      );
      throw const Problem('Family changed during sync. Try again.');
    }
    await repo.db.transaction((tx) async {
      final prev = await repo.read(tx, house);
      if (prev.link['batch'] == null ||
          jsonDecode(prev.link['batch'])['batch'] != doc['batch']) {
        return;
      }
      final queue = {
        for (final q in await tx.query(
          'outbox',
          where: 'house=?',
          whereArgs: [house],
        ))
          q['id']: q['token'],
      };
      final data = <String, Entry>{};
      for (final raw in [...doc['incoming'], ...changes]) {
        final e = Entry.decode(raw);
        data[e.id] = e;
      }
      var replay = false;
      for (final e in data.values) {
        if (queue[e.id] != doc['tokens'][e.id]) {
          // Never acknowledge a later, unreviewed edit. Pull this revision again.
          replay = true;
          continue;
        }
        await tx.delete(
          'shadow',
          where: 'id=? AND house=?',
          whereArgs: [e.id, house],
        );
        await tx.insert('shadow', {
          'id': e.id,
          'house': house,
          'data': jsonEncode(e.encode()),
        });

        await repo.put(tx, house, e);
        await tx.delete(
          'outbox',
          where: 'id=? AND house=?',
          whereArgs: [e.id, house],
        );
      }
      final purchases = data.values.where(
        (e) => e.kind == 'trip' && !e.deleted,
      );
      if (purchases.isNotEmpty) {
        await repo.budgetNotices(tx, await repo.read(tx, house), purchases);
      }
      if (prev.enabled('familyAlerts', false) && doc['incoming'].isNotEmpty) {
        await repo.put(
          tx,
          house,
          Entry.create('notice', {
            'type': 'Family',
            'name': 'Family updates',
            'message': '${doc["incoming"].length} changes received',
            'date': stamp(),
            'route': '/family',
            'send': true,
          }),
        );
      }
      await tx.update(
        'links',
        {
          'cursor': replay ? prev.link['cursor'] : reply['cursor'],
          'lastSync': stamp(),
          'retries': 0,
          'batch': null,
        },
        where: 'house=?',
        whereArgs: [house],
      );
    });
  }
}
