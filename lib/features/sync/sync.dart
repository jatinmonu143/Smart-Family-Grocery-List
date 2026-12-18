import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:sqflite/sqflite.dart';

import '../../core/domain.dart';
import '../../core/database/repository.dart';
import '../../core/database/schema.dart';

const endpoint = String.fromEnvironment('SUPABASE_URL');
const publicKey = String.fromEnvironment('SUPABASE_ANON_KEY');
final configured = endpoint.startsWith('https://') && publicKey != '';

class Conflict implements Exception {
  final String entity;
  Conflict(this.entity);
}

Data mergeRecord(String entity, Data base, Data local, Data remote) {
  if (mapEquals(local, remote) || mapEquals(local, base)) return remote;
  if (mapEquals(remote, base)) return local;
  if (base.isEmpty ||
      ['expenses', 'lines', 'budgets'].contains(entity) ||
      local['deleted'] != remote['deleted']) {
    throw Conflict(entity);
  }
  final result = {...remote};
  for (final key in local.keys) {
    if (key == 'updated' || local[key] == base[key]) continue;
    if (remote[key] != base[key] && remote[key] != local[key]) {
      throw Conflict(entity);
    }
    result[key] = local[key];
  }
  return result;
}

abstract interface class Transport {
  Future<Data> call(Data request);
  String get user;
}

class Supabase implements Transport {
  final vault = const FlutterSecureStorage();
  Data session = {};
  @override
  String get user => session['user']?['id'] ?? '';
  Future<void> load() async {
    if (configured) {
      session = jsonDecode(await vault.read(key: 'family.session') ?? '{}');
    }
  }

  Future<Data> post(String path, Data body, {String? token}) async {
    require(configured, 'Live sync needs a configured Supabase project.');
    final res = await http
        .post(
          Uri.parse('$endpoint/$path'),
          headers: {
            'Content-Type': 'application/json',
            'apikey': publicKey,
            if (token != null) 'Authorization': 'Bearer $token',
          },
          body: jsonEncode(body),
        )
        .timeout(const Duration(seconds: 18));
    if (res.statusCode >= 400) {
      if (res.body.contains('revision_conflict')) {
        throw Conflict('concurrent edits');
      }
      if (res.body.contains('membership_required')) {
        throw const Problem('Household access denied. Check your membership.');
      }
      if (res.statusCode == 401 || path.startsWith('auth')) {
        throw const Problem(
          'Sign-in failed. Check your email, password and email confirmation.',
        );
      }
      throw const Problem(
        'Unable to complete this request. Check permissions and try again.',
      );
    }
    return res.body.isEmpty ? {} : jsonDecode(res.body);
  }

  Future<void> authenticate(String mode, Data data) async {
    final next = await post('auth/v1/$mode', data);
    require(
      next['access_token'] != null,
      'Check your email to confirm your account, then sign in.',
    );
    await vault.write(key: 'family.session', value: jsonEncode(next));
    session = next;
  }

  Future<void> clear() async {
    session = {};
    if (configured) await vault.delete(key: 'family.session');
  }

  @override
  Future<Data> call(Data request) async {
    require(user.isNotEmpty, 'Sign in first.');
    if (session.i('expires_at') <
        DateTime.now().millisecondsSinceEpoch ~/ 1000 + 60) {
      await authenticate('token?grant_type=refresh_token', {
        'refresh_token': session['refresh_token'],
      });
    }
    return post('rest/v1/rpc/family', {
      'request': request,
    }, token: session['access_token']);
  }
}

class SyncService extends ChangeNotifier {
  final GroceryStore repo;
  final Transport api;
  SyncService(this.repo, {Transport? remote}) : api = remote ?? Supabase();
  bool busy = false, closed = false;
  int failures = 0;
  DateTime retry = DateTime(0);
  String? issue;
  String? conflictHome;
  List<Data> invites = [];
  String get user => api.user;
  String get status => busy
      ? 'Syncing'
      : repo.link.isEmpty
      ? 'Local household · Sync optional'
      : repo.link.i('enabled') == 0
      ? 'Sync paused'
      : user.isEmpty
      ? 'Sign in to sync'
      : issue ??
            (repo.rows('outbox').isNotEmpty
                ? 'Pending changes'
                : repo.link['last'] == null
                ? 'Ready to sync'
                : 'Up to date');
  void emit() {
    if (!closed) notifyListeners();
  }

  @override
  void dispose() {
    closed = true;
    super.dispose();
  }

  Future<void> start() async {
    try {
      await (api as Supabase).load();
      await tick();
    } catch (_) {
      issue = 'Sign in to resume sync';
    }
    emit();
  }

  Future<void> login(String email, String password, bool signup) async {
    require(!busy, 'Wait for synchronization to finish.');
    await (api as Supabase).authenticate(
      signup ? 'signup' : 'token?grant_type=password',
      {'email': email, 'password': password},
    );
    issue = null;
    emit();
    await tick();
  }

  Future<void> logout() async {
    require(!busy, 'Wait for synchronization to finish.');
    if (api is Supabase) await (api as Supabase).clear();
    invites = [];
    issue = null;
    emit();
  }

  Future<void> tick() async {
    if (closed ||
        busy ||
        user.isEmpty ||
        repo.link.i('enabled') != 1 ||
        DateTime.now().isBefore(retry) ||
        conflictHome == repo.hid) {
      return;
    }
    await run();
  }

  Future<void> connect({String? invitation, String? existing}) async {
    require(!busy && user.isNotEmpty, 'Sign in to continue.');
    final create = invitation == null && existing == null;
    final hid = repo.hid;
    final response = await api.call({
      'action': create
          ? 'create'
          : invitation != null
          ? 'join'
          : 'pull',
      'hid': existing ?? hid,
      'name': repo.pref('user'),
      'token': invitation,
      'cursor': 0,
    });
    final target = response.s('hid');
    require(
      create || repo.homes.byId(target).isEmpty,
      'That household is already on this device.',
    );
    await repo.db.transaction((tx) async {
      if (create) {
        await tx.update(
          'members',
          {'account': user},
          where: "hid=? AND role='Owner' AND deleted=0",
          whereArgs: [hid],
        );
        for (final table in shared) {
          final rows = await tx.query(
            table,
            columns: ['id'],
            where: table == 'homes' ? 'id=?' : 'hid=?',
            whereArgs: [hid],
          );
          for (final row in rows) {
            await tx.insert('outbox', {
              'id': uid(),
              'hid': hid,
              'entity': table,
              'target': row.id,
              'created': stamp,
            });
          }
        }
      } else {
        await apply(tx, target, response, initial: true);
        await tx.update('settings', {'value': target}, where: "id='home'");
      }
      await tx.insert('connections', {
        'hid': target,
        'account': user,
        'role': response['role'],
        'cursor': create ? 0 : response.i('cursor'),
      });
    });
    await repo.load();
    await run();
  }

  Future<Data> command(String action, [Data fields = const {}]) async {
    require(!busy, 'Wait for synchronization to finish.');
    final result = await api.call({
      'action': action,
      'hid': repo.hid,
      ...fields,
    });
    if (result['invites'] != null) {
      invites = (result['invites'] as List).cast<Data>();
      emit();
    }
    return result;
  }

  Future<void> leave() async {
    final home = repo.hid;
    require(
      repo.link.s('account') == user && repo.homes.length > 1,
      'Create a separate local household first.',
    );
    await command('leave');
    await repo.db.transaction((tx) async {
      for (final t in [
        ...syncTables,
        ...personal.reversed,
        ...shared.reversed,
      ]) {
        await tx.delete(
          t,
          where: t == 'homes' ? 'id=?' : 'hid=?',
          whereArgs: [home],
        );
      }
      await tx.update('settings', {
        'value': repo.homes.firstWhere((e) => e.id != home).id,
      }, where: "id='home'");
    });
    await repo.load();
  }

  Future<void> apply(
    Transaction tx,
    String hid,
    Data response, {
    bool initial = false,
  }) async {
    final changes = (response['changes'] as List).cast<Data>().toList();
    require(
      changes.every((e) => shared.contains(e['entity'])),
      'Unsupported remote record.',
    );
    changes.sort(
      (a, b) =>
          shared.indexOf(a['entity']).compareTo(shared.indexOf(b['entity'])),
    );
    final columns = <String, Set<String>>{};
    for (final row in changes) {
      final t = row.s('entity'), id = row.s('target');
      final body = Data.from(row['body']);
      columns[t] ??= (await tx.rawQuery('PRAGMA table_info($t)'))
          .map((e) => e.name)
          .toSet();
      require(
        body.id == id &&
            (t == 'homes' ? id : body['hid']) == hid &&
            columns[t]!.containsAll(body.keys) &&
            body.keys.toSet().containsAll(columns[t]!),
        'Invalid shared data.',
      );
      validateImported(t, body);
      final old = (await tx.query(
        t,
        where: 'id=?',
        whereArgs: [id],
      )).firstOrNull;
      require(
        old == null || (t == 'homes' ? !initial : old['hid'] == hid),
        'Record belongs to another household.',
      );
      final key = [hid, t, id];
      const where = 'hid=? AND entity=? AND target=?';
      final pending = await tx.query('outbox', where: where, whereArgs: key);
      Data result = body;
      if (pending.isNotEmpty && old != null) {
        final base = (await tx.query(
          'shadow',
          where: where,
          whereArgs: key,
        )).firstOrNull;
        result = mergeRecord(
          t,
          jsonDecode(base?['body'] as String? ?? '{}'),
          old,
          body,
        );
        if (mapEquals(result, body)) {
          await tx.delete('outbox', where: where, whereArgs: key);
        }
      }
      if (old == null) {
        await tx.insert(t, result);
      } else {
        await tx.update(t, result, where: 'id=?', whereArgs: [id]);
      }
      if (t == 'lists' &&
          (result.i('deleted') != 0 || result['status'] != 'Active')) {
        await tx.update(
          'reminders',
          {'enabled': 0},
          where: 'hid=? AND lid=?',
          whereArgs: [hid, id],
        );
      }
      await tx.insert('shadow', {
        'hid': hid,
        'entity': t,
        'target': id,
        'body': jsonEncode(body),
        'revision': row['revision'],
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    }
    if (changes.isNotEmpty) await checkRelationships(tx);
    if (!initial) {
      await tx.update(
        'connections',
        {'cursor': response['cursor'], 'role': response['role']},
        where: 'hid=?',
        whereArgs: [hid],
      );
    }
  }

  Future<void> run() async {
    if (busy || repo.link.isEmpty || repo.link.i('enabled') == 0) return;
    final hid = repo.hid;
    busy = true;
    issue = null;
    emit();
    try {
      require(
        user.isNotEmpty && repo.link['account'] == user,
        'Sign in with the account linked to this household.',
      );
      final pull = await api.call({
        'action': 'pull',
        'hid': hid,
        'cursor': repo.link.i('cursor'),
      });
      final batch = <Data>[];
      await repo.db.transaction((tx) async {
        await apply(tx, hid, pull);
        for (final entry in await tx.query(
          'outbox',
          where: 'hid=?',
          whereArgs: [hid],
        )) {
          final t = entry.s('entity'), id = entry.s('target');
          require(
            shared.contains(t) && permitted(pull.s('role'), t),
            'Your role changed. Review unsent changes.',
          );
          final record = (await tx.query(
            t,
            where: 'id=?',
            whereArgs: [id],
          )).single;
          batch.add({
            'entity': t,
            'target': id,
            'body': record,
            'op': entry.id,
          });
        }
      });
      final answer = batch.isEmpty
          ? pull
          : await api.call({
              'action': 'push',
              'hid': hid,
              'cursor': pull.i('cursor'),
              'batch': batch,
            });
      await repo.db.transaction((tx) async {
        for (final entry in batch) {
          await tx.delete(
            'outbox',
            where: 'id=? AND hid=?',
            whereArgs: [entry['op'], hid],
          );
        }
        if (batch.isNotEmpty) {
          // The server echoes the acknowledged state. Preserve edits made in flight.
          for (final entry in batch) {
            await tx.insert('shadow', {
              'hid': hid,
              'entity': entry['entity'],
              'target': entry['target'],
              'body': jsonEncode(entry['body']),
              'revision': answer['cursor'],
            }, conflictAlgorithm: ConflictAlgorithm.replace);
          }
          await apply(tx, hid, answer);
        }
        if ((pull['changes'] as List).isNotEmpty && repo.flag('familyAlerts')) {
          await tx.insert('notices', {
            'id': uid(),
            'hid': hid,
            'name': 'Household updated',
            'detail': '${pull["changes"].length} shared changes',
            'route': 'activity',
            'kind': 'Family',
            'updated': stamp,
          });
        }
        await tx.update(
          'connections',
          {'last': stamp},
          where: 'hid=?',
          whereArgs: [hid],
        );
      });
      failures = 0;
      conflictHome = null;
      retry = DateTime(0);
    } on Conflict catch (e) {
      issue = 'Conflict requires attention · ${e.entity}';
      conflictHome = hid;
    } on Problem catch (e) {
      issue = e.message;
    } on DatabaseException {
      issue = 'Conflict requires attention · relationships';
      conflictHome = hid;
    } catch (e) {
      issue =
          e is SocketException ||
              e is TimeoutException ||
              e is http.ClientException
          ? 'Offline · Changes saved locally'
          : 'Sync failed · Retry';
    } finally {
      if (issue != null) {
        retry = DateTime.now().add(Duration(seconds: 1 << min(++failures, 10)));
        await repo.db.rawUpdate(
          'UPDATE outbox SET retries=retries+1 WHERE hid=?',
          [hid],
        );
      }
      if (!closed && repo.hid == hid) await repo.load();
      busy = false;
      emit();
    }
  }

  Future<void> resolve(bool keepLocal) async {
    final h = repo.hid;
    require(conflictHome == h && !busy, 'Refresh the synchronization status.');
    final remote = await command('pull', {'cursor': 0});
    await repo.db.transaction((tx) async {
      if (keepLocal) {
        for (final e in remote['changes']) {
          await tx.insert('shadow', {
            'hid': h,
            'entity': e['entity'],
            'target': e['target'],
            'revision': e['revision'],
            'body': jsonEncode(e['body']),
          }, conflictAlgorithm: ConflictAlgorithm.replace);
        }
      } else {
        // Rebuild the shared part from a complete server snapshot. Local-only
        // purchases must not coexist with the server's competing checkout.
        final records = (remote['changes'] as List).cast<Data>();
        require(
          records.any((e) => e['entity'] == 'homes' && e['target'] == h),
          'Shared copy is unavailable.',
        );
        await tx.execute('PRAGMA defer_foreign_keys=ON');
        for (final table in shared.reversed.where((t) => t != 'homes')) {
          await tx.delete(table, where: 'hid=?', whereArgs: [h]);
        }
        await tx.delete('outbox', where: 'hid=?', whereArgs: [h]);
        await tx.delete('shadow', where: 'hid=?', whereArgs: [h]);
      }
      await apply(tx, h, remote);
      if (!keepLocal) {
        await tx.rawUpdate(
          'UPDATE reminders SET lid=NULL,enabled=0 WHERE hid=? AND lid NOT IN (SELECT id FROM lists WHERE hid=?)',
          [h, h],
        );
        await tx.rawDelete(
          'DELETE FROM templates WHERE hid=? AND category NOT IN (SELECT id FROM categories WHERE hid=?)',
          [h, h],
        );
        require(
          (await tx.rawQuery('PRAGMA foreign_key_check')).isEmpty,
          'Shared copy is incomplete.',
        );
      }
    });
    conflictHome = null;
    await repo.load();
    await run();
  }
}
