class AppAlerts {
  static bool pushed = false;
  static Future<void> channel() async {}
  static Future<void> show(String title, String body) async {}
}

class DailyNotifications {
  static Future<bool> allowed({bool quiet = false}) async => false;
  static Future<void> init() async {}
  static Future<void> setEnabled(bool enabled, {int hour = 8, int minute = 0, bool quiet = false}) async {}
}

class AdhkarNotifications {
  static Future<void> set(int id, bool enabled, int hour, int minute, String title) async {}
}

class UpdateWatch {
  static Future<void> start() async {}
  static Future<void> checkNow() async {}
}

class OnceNotifications {
  static Future<void> replace(int from, int count, List<(DateTime, String, String)> items) async {}
  static Future<void> showNow(String title, String body) async {}
}

class PrayerNotifications {
  static Future<bool> ask() async => false;
  static Future<void> replace(List<(DateTime, String, String)> items) async {}
}
