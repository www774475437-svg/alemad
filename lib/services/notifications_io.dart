import 'dart:convert';

import 'package:flutter/widgets.dart' show WidgetsBinding, AppLifecycleState;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'safe_prefs.dart';
import 'package:workmanager/workmanager.dart';

import '../config.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

/// One-off alerts (new question for staff, reply for the asker).
class AppAlerts {
  static int _n = 100;
  static bool _asked = false;

  /// True when the server's notifications reach this phone: then the app itself speaks only while it is open.
  static bool pushed = false;

  /// The channel the server's notifications come through on Android.
  static Future<void> channel() async {
    try {
      await DailyNotifications._plugin
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
          ?.createNotificationChannel(const AndroidNotificationChannel('questions', 'الأسئلة والبث',
              description: 'سؤال جديد، أو جواب سؤالك، أو بث مباشر للشيخ', importance: Importance.high));
    } catch (_) {}
  }

  static Future<void> show(String title, String body) async {
    if (!DailyNotifications._ready) return;
    if (pushed && WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) return;
    try {
      if (!_asked) {
        _asked = true;
        await DailyNotifications.allowed();
      }
      await DailyNotifications._plugin.show(
        _n++,
        title,
        body,
        const NotificationDetails(
          android: AndroidNotificationDetails(
            'questions',
            'الأسئلة والأجوبة',
            channelDescription: 'تنبيه عند وصول سؤال جديد أو جواب سؤالك',
            importance: Importance.high,
            priority: Priority.high,
          ),
          iOS: DarwinNotificationDetails(presentAlert: true, presentSound: true),
        ),
      );
    } catch (_) {}
  }
}

class DailyNotifications {
  static final _plugin = FlutterLocalNotificationsPlugin();
  static bool _ready = false;
  static const _id = 1;

  static Future<void> init() async {
    try {
      tzdata.initializeTimeZones();
      const settings = InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        // the iPhone is asked for its leave when the reader turns a reminder on, not at the first opening
        iOS: DarwinInitializationSettings(requestAlertPermission: false, requestBadgePermission: false, requestSoundPermission: false),
      );
      await _plugin.initialize(settings);
      _ready = true;
    } catch (_) {
      _ready = false;
    }
  }

  /// The phone's leave to show notifications. With [quiet] the iPhone is not asked, only looked at.
  static Future<bool> allowed({bool quiet = false}) async {
    try {
      final ios = _plugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();
      if (ios != null) {
        final now = await ios.checkPermissions();
        if (now?.isEnabled ?? false) return true;
        if (quiet) return false;
        return await ios.requestPermissions(alert: true, badge: true, sound: true) ?? false;
      }
      final a = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      return await a?.requestNotificationsPermission() ?? true;
    } catch (_) {
      return false;
    }
  }

  static Future<void> setEnabled(bool enabled, {int hour = 8, int minute = 0, bool quiet = false}) async {
    if (!_ready) return;
    try {
      await _plugin.cancel(_id);
      if (!enabled) return;

      if (!await allowed(quiet: quiet)) return;

      final now = DateTime.now();
      var next = DateTime(now.year, now.month, now.day, hour, minute);
      if (!next.isAfter(now)) next = next.add(const Duration(days: 1));
      final when = tz.TZDateTime.from(next, tz.UTC);

      await _plugin.zonedSchedule(
        _id,
        'جواب اليوم',
        'افتح تطبيق الشيخ سلمان العماد واقرأ جواب اليوم',
        when,
        const NotificationDetails(
          android: AndroidNotificationDetails(
            'daily_fatwa',
            'جواب اليوم',
            channelDescription: 'تنبيه يومي بجواب اليوم',
            importance: Importance.defaultImportance,
            priority: Priority.defaultPriority,
          ),
        ),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        matchDateTimeComponents: DateTimeComponents.time,
      );
    } catch (_) {
      // Never let a notification problem crash the app.
    }
  }
}

/// Morning and evening adhkar reminders, each switched on by the user himself.
class AdhkarNotifications {
  static Future<void> set(int id, bool enabled, int hour, int minute, String title) async {
    if (!DailyNotifications._ready) return;
    try {
      await DailyNotifications._plugin.cancel(id);
      if (!enabled) return;
      if (!await DailyNotifications.allowed()) return;
      final now = DateTime.now();
      var next = DateTime(now.year, now.month, now.day, hour, minute);
      if (!next.isAfter(now)) next = next.add(const Duration(days: 1));
      await DailyNotifications._plugin.zonedSchedule(
        id,
        title,
        'افتح الأذكار في تطبيق الشيخ سلمان العماد',
        tz.TZDateTime.from(next, tz.UTC),
        const NotificationDetails(
          android: AndroidNotificationDetails(
            'adhkar',
            'تذكير الأذكار',
            channelDescription: 'تذكير بأذكار الصباح والمساء في الوقت الذي تختاره',
            importance: Importance.defaultImportance,
            priority: Priority.defaultPriority,
          ),
        ),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        matchDateTimeComponents: DateTimeComponents.time,
      );
    } catch (_) {}
  }
}


/// One-off reminders at given times (Sunnah reminders, lesson reminders).
/// [ids] in [from, from+count) are cleared first, then the new ones set.
class OnceNotifications {
  static Future<void> replace(int from, int count, List<(DateTime, String, String)> items) async {
    if (!DailyNotifications._ready) return;
    try {
      for (var i = 0; i < count; i++) {
        await DailyNotifications._plugin.cancel(from + i);
      }
      if (items.isEmpty) return;
      if (!await DailyNotifications.allowed(quiet: true)) return;
      final now = DateTime.now();
      var i = 0;
      for (final it in items) {
        if (i >= count || !it.$1.isAfter(now)) continue;
        await DailyNotifications._plugin.zonedSchedule(
          from + i++,
          it.$2,
          it.$3,
          tz.TZDateTime.from(it.$1, tz.UTC),
          const NotificationDetails(
            android: AndroidNotificationDetails(
              'sunan',
              'تذكيرات',
              channelDescription: 'تذكيرات السنن ومواعيد الدروس',
              importance: Importance.defaultImportance,
              priority: Priority.defaultPriority,
            ),
          ),
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        );
      }
    } catch (_) {}
  }

  static Future<void> showNow(String title, String body) async {
    if (!DailyNotifications._ready) return;
    try {
      await DailyNotifications._plugin.show(
        8,
        title,
        body,
        const NotificationDetails(
          android: AndroidNotificationDetails('sunan', 'تذكيرات',
              channelDescription: 'تذكيرات السنن ومواعيد الدروس', importance: Importance.high, priority: Priority.high),
        ),
      );
    } catch (_) {}
  }
}

/// The call to each prayer at its time, for the coming days.
class PrayerNotifications {
  static const _from = 500, _max = 40;

  /// Asks the phone's leave; on Samsung and its like also for alarms at the exact minute.
  static Future<bool> ask() async {
    if (!DailyNotifications._ready) return false;
    final ok = await DailyNotifications.allowed();
    if (!ok) return false;
    try {
      final a = DailyNotifications._plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      if (a != null && !(await a.canScheduleExactNotifications() ?? true)) await a.requestExactAlarmsPermission();
    } catch (_) {}
    return true;
  }

  static Future<void> replace(List<(DateTime, String, String)> items) async {
    if (!DailyNotifications._ready) return;
    try {
      for (var i = 0; i < _max; i++) {
        await DailyNotifications._plugin.cancel(_from + i);
      }
      if (items.isEmpty) return;
      if (!await DailyNotifications.allowed(quiet: true)) return;
      final a = DailyNotifications._plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      final exact = a == null || (await a.canScheduleExactNotifications() ?? false);
      final now = DateTime.now();
      var i = 0;
      for (final it in items) {
        if (i >= _max || !it.$1.isAfter(now)) continue;
        await DailyNotifications._plugin.zonedSchedule(
          _from + i++,
          it.$2,
          it.$3,
          tz.TZDateTime.from(it.$1, tz.UTC),
          const NotificationDetails(
            android: AndroidNotificationDetails('prayer', 'أوقات الصلاة',
                channelDescription: 'تنبيه عند دخول وقت كل صلاة', importance: Importance.high, priority: Priority.high),
            iOS: DarwinNotificationDetails(presentAlert: true, presentSound: true),
          ),
          androidScheduleMode: exact ? AndroidScheduleMode.exactAllowWhileIdle : AndroidScheduleMode.inexactAllowWhileIdle,
        );
      }
    } catch (_) {}
  }
}

/// Every few hours, even with the app closed, Android asks whether a newer
/// version is out; if so, one notification per version tells the reader.
@pragma('vm:entry-point')
void updateWatchDispatcher() {
  Workmanager().executeTask((task, input) async {
    await UpdateWatch.checkNow();
    return true;
  });
}

class UpdateWatch {
  static Future<void> start() async {
    if (AppConfig.buildNumber == 0 || AppConfig.fromPlay) return;
    try {
      await Workmanager().initialize(updateWatchDispatcher);
      await Workmanager().registerPeriodicTask(
        'alemad-update-watch',
        'updateWatch',
        frequency: const Duration(hours: 3),
        constraints: Constraints(networkType: NetworkType.connected),
        existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
      );
      await DailyNotifications._plugin
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
          ?.requestNotificationsPermission();
    } catch (_) {}
  }

  static Future<void> checkNow() async {
    try {
      final res = await http.get(Uri.parse(AppConfig.latestReleaseApi)).timeout(const Duration(seconds: 25));
      if (res.statusCode != 200) return;
      final j = jsonDecode(res.body) as Map<String, dynamic>;
      final latest = int.tryParse('${j['tag_name'] ?? ''}'.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
      if (latest <= AppConfig.buildNumber) return;
      final prefs = await SharedPreferences.getInstance();
      if (prefs.safeInt('updateNotified') == latest) return;
      final plugin = FlutterLocalNotificationsPlugin();
      await plugin.initialize(const InitializationSettings(android: AndroidInitializationSettings('@mipmap/ic_launcher')));
      await plugin.show(
        9,
        'تحديث جديد لتطبيق الشيخ سلمان العماد 🎉',
        'افتح التطبيق واضغط «يوجد تحديث جديد» لتحميل النسخة الجديدة',
        const NotificationDetails(
          android: AndroidNotificationDetails(
            'updates',
            'تحديثات التطبيق',
            channelDescription: 'إشعار عند نزول نسخة جديدة من التطبيق',
            importance: Importance.high,
            priority: Priority.high,
          ),
        ),
      );
      await prefs.setInt('updateNotified', latest);
    } catch (_) {}
  }
}
