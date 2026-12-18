import 'dart:async';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../database/repository.dart';
import '../domain.dart';

class Alerts {
  final GroceryStore repo;
  final void Function(String) navigate;
  Alerts(this.repo, this.navigate);
  final plugin = FlutterLocalNotificationsPlugin();
  Timer? timer;
  bool ready = false;
  String lastSchedule = '';
  bool working = false;
  Future<void> start() async {
    tzdata.initializeTimeZones();
    await plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('basket_mark'),
      ),
      onDidReceiveNotificationResponse: (n) => unawaited(open(n.payload)),
    );
    ready = true;
    repo.addListener(changed);
    final launch = await plugin.getNotificationAppLaunchDetails();
    if (launch?.didNotificationLaunchApp == true) {
      await open(launch?.notificationResponse?.payload);
    }
    await refresh();
  }

  Future<void> open(String? payload) async {
    final parts = payload?.split('|');
    if (parts == null ||
        parts.length != 2 ||
        repo.homes.byId(parts.first).isEmpty) {
      return;
    }
    if (repo.hid != parts.first) await repo.settings({'home': parts.first});
    navigate(parts.last);
  }

  void changed() {
    timer?.cancel();
    timer = Timer(const Duration(milliseconds: 350), () async {
      try {
        await refresh();
      } catch (_) {
        lastSchedule = '';
      }
    });
  }

  Future<bool> permission() async {
    if (!ready) return false;
    final enabled =
        await plugin
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >()
            ?.requestNotificationsPermission() ??
        false;
    lastSchedule = '';
    await refresh();
    return enabled;
  }

  Future<void> refresh() async {
    if (!ready) return;
    if (working) {
      changed();
      return;
    }
    working = true;
    try {
      final reminders = await repo.db.query(
        'reminders',
        where: 'enabled=1 AND deleted=0',
        orderBy: 'id',
      );
      final zone = (await FlutterTimezone.getLocalTimezone()).identifier;
      final signature = '$zone:${repo.flag("shoppingAlerts")}:$reminders';
      if (lastSchedule != signature) {
        tz.setLocalLocation(tz.getLocation(zone));
        await plugin.cancelAllPendingNotifications();
        if (repo.flag('shoppingAlerts')) {
          for (final r in reminders) {
            final next = nextDue(
              DateTime.parse(r.s('due')),
              r.s('recurrence'),
              DateTime.now(),
            );
            if (next == null) continue;
            final route = r['lid'] == null
                ? '/reminders'
                : '/list?id=${r["lid"]}';
            await plugin.zonedSchedule(
              id: r.i('alarm'),
              title: r.name,
              body: 'Time for your shopping trip',
              scheduledDate: tz.TZDateTime.from(next, tz.local),
              notificationDetails: const NotificationDetails(
                android: AndroidNotificationDetails(
                  'shopping',
                  'Shopping reminders',
                  importance: Importance.high,
                ),
              ),
              androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
              matchDateTimeComponents: const {
                'Daily': DateTimeComponents.time,
                'Weekly': DateTimeComponents.dayOfWeekAndTime,
                'Monthly': DateTimeComponents.dayOfMonthAndTime,
              }[r['recurrence']],
              payload: '${r["hid"]}|$route',
            );
          }
        }
        lastSchedule = signature;
      }
      if (repo.flag('alerts', false)) await budgetAlert();
    } finally {
      working = false;
    }
  }

  Future<void> budgetAlert() async {
    final now = DateTime.now(), b = repo.balance(DateTime.now());
    if (b.limit == 0 || b.spent * 100 < b.limit * b.warning) return;
    final threshold = b.left <= 0 ? 100 : b.warning;
    final key = 'alert-${repo.hid}-${month(now)}-${repo.currency}-$threshold';
    if (repo.prefs.containsKey(key)) return;
    final heading = threshold == 100
        ? 'Budget limit reached'
        : 'Budget warning · $threshold%';
    final detail = '${repo.cash(b.spent)} spent of ${repo.cash(b.limit)}';
    final hid = repo.hid;
    await repo.write((w) async {
      await w.tx.insert('settings', {'id': key, 'value': '1'});
      await w.put('notices', {
        'kind': 'Budget',
        'name': heading,
        'detail': detail,
        'route': 'budget',
      });
    });
    if (ready) {
      await plugin.show(
        id: key.hashCode & 0x3fffffff,
        title: heading,
        body: detail,
        payload: '$hid|/budget',
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails('budget', 'Budget alerts'),
        ),
      );
    }
  }

  void dispose() {
    ready = false;
    timer?.cancel();
    repo.removeListener(changed);
  }
}
