import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

import 'domain.dart';
import 'repository.dart';

abstract final class Device {
  static const channel = MethodChannel('com.smartfamily.grocerylist/device');
  static void Function(String)? onOpen;
  static void listen() {
    channel.setMethodCallHandler((c) async {
      if (c.method == 'open') await openPending();
    });
  }

  static Future<void> openPending() async {
    if (!Platform.isAndroid) return;
    final route = await channel.invokeMethod<String>('pending');
    if (route != null && route.contains('|/')) onOpen?.call(route);
  }

  static Future<void> awake(bool on) async {
    if (Platform.isAndroid) await channel.invokeMethod('awake', on);
  }

  static Future<bool> permission() async =>
      Platform.isAndroid &&
      await channel.invokeMethod<bool>('permission') == true;
  static String? _previous;
  static Future<void> _queue = Future.value();
  static Future<void> reconcile(Repository repo, Book b) {
    return _queue = _queue.then((_) => _apply(repo, b)).catchError((
      Object error,
    ) {
      _previous = null;
    });
  }

  static bool? _enabled;
  static Future<void> _apply(Repository repo, Book b) async {
    if (!Platform.isAndroid) return;
    try {
      final alarms = <Data>[];
      var connected = false;
      for (final h in b.homes) {
        final household = h.id == b.home.id ? b : await repo.read(null, h.id);
        connected = connected || household.link['enabled'] == 1;
        if (household.enabled('reminders')) {
          for (final a in household.alarms.where((a) => a.yes('enabled'))) {
            alarms.add({
              ...a.fields,
              'id': a.id,
              'house': h.id,
              'route': a.s('list').isEmpty
                  ? '/reminders'
                  : '/list/${a.s("list")}',
            });
          }
        }
        if (h.id != b.home.id) continue;
        for (final n in household.all('notice').where((e) => e.yes('send'))) {
          final current = (await repo.read()).get(n.id);
          if (current == null || !current.yes('send')) continue;
          await channel.invokeMethod(
            'notify',
            jsonEncode({...n.fields, 'id': n.id, 'house': h.id}),
          );
          await repo.save(household, [
            n.withData({'send': false}),
          ]);
        }
      }
      if (_enabled != connected) {
        await channel.invokeMethod('background', connected);
        _enabled = connected;
      }
      final encoded = jsonEncode(alarms);
      if (encoded != _previous) {
        await channel.invokeMethod('schedule', encoded);
        _previous = encoded;
      }
    } on PlatformException {
      _previous = null;
    }
  }
}
