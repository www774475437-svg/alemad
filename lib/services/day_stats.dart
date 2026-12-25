import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'safe_prefs.dart';

/// What the reader did each day, kept on his phone only: pages of the mushaf, minutes of listening,
/// and adhkar finished. The cards and the page of «الإحصائيات» are drawn from it.
class DayStats extends ChangeNotifier {
  DayStats._();
  static final I = DayStats._();

  static const kinds = ['read', 'listen', 'adhkar'];
  final Map<String, Map<String, int>> _days = {for (final k in kinds) k: {}};
  bool ready = false;
  int _secs = 0;
  Set<int> _pages = {};
  String _pagesDay = '';

  static String key(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Future<void> load() async {
    if (ready) return;
    try {
      final p = await SharedPreferences.getInstance();
      final m = jsonDecode(p.safeString('dayStats') ?? '{}') as Map;
      for (final k in kinds) {
        (m[k] as Map? ?? const {}).forEach((d, n) => _days[k]!['$d'] = (n as num).toInt());
      }
      _pagesDay = p.safeString('dayPagesOf') ?? '';
      _pages = {for (final x in p.safeStringList('dayPages') ?? const <String>[]) int.tryParse(x) ?? 0};
    } catch (_) {}
    ready = true;
    notifyListeners();
  }

  Future<void> _add(String kind, int n) async {
    await load();
    final d = key(DateTime.now());
    _days[kind]!.update(d, (v) => v + n, ifAbsent: () => n);
    notifyListeners();
    (await SharedPreferences.getInstance()).setString('dayStats', jsonEncode(_days));
  }

  Timer? _stay;

  /// A page counts once a day, after he stayed on it a little.
  void page(int page) {
    _stay?.cancel();
    _stay = Timer(const Duration(seconds: 6), () async {
      await load();
      final d = key(DateTime.now());
      if (_pagesDay != d) {
        _pagesDay = d;
        _pages = {};
      }
      if (!_pages.add(page)) return;
      final p = await SharedPreferences.getInstance();
      await p.setString('dayPagesOf', d);
      await p.setStringList('dayPages', [for (final x in _pages) '$x']);
      await _add('read', 1);
    });
  }

  void leave() => _stay?.cancel();

  void listened(int seconds) {
    _secs += seconds;
    if (_secs >= 60) {
      _add('listen', _secs ~/ 60);
      _secs %= 60;
    }
  }

  void dhikr() => _add('adhkar', 1);

  int on(int kind, DateTime d) => _days[kinds[kind]]![key(d)] ?? 0;
  int today(int kind) => on(kind, DateTime.now());

  /// Days in a row with anything done, ending today (or yesterday, if today is still empty).
  int get streak {
    bool any(DateTime d) => kinds.any((k) => (_days[k]![key(d)] ?? 0) > 0);
    var d = DateTime.now(), n = 0;
    if (!any(d)) d = DateTime(d.year, d.month, d.day - 1);
    while (any(d)) {
      n++;
      d = DateTime(d.year, d.month, d.day - 1);
    }
    return n;
  }
}
