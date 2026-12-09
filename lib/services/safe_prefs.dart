import 'package:shared_preferences/shared_preferences.dart';

/// Reading a saved setting never stops the app: the website shares its storage with the
/// developer's other sites on the same address, where a setting of the same name may be
/// saved in another form. Such a value is read as «not saved».
extension SafePrefs on SharedPreferences {
  T? _safe<T>(T? Function() f) {
    try {
      return f();
    } catch (_) {
      return null;
    }
  }

  String? safeString(String k) => _safe(() => getString(k));
  List<String>? safeStringList(String k) => _safe(() => getStringList(k));
  int? safeInt(String k) => _safe(() => getInt(k));
  double? safeDouble(String k) => _safe(() => getDouble(k));
  bool? safeBool(String k) => _safe(() => getBool(k));
}
