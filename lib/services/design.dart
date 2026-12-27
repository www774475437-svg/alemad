import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'cloud.dart';
import 'safe_prefs.dart';

/// How large a button stands on its page: a small sign, a rectangle, a large square, or the width of the page.
enum BtnSize { small, wide, big, full }

/// One button as the sheikh made it. What he left alone is null, and then the button keeps its own.
class Btn {
  final String id;
  final BtnSize size;
  final int? color, color2;
  final bool line, round;
  final String name, icon;
  const Btn(this.id, {this.size = BtnSize.small, this.color, this.color2, this.line = false, this.round = false, this.name = '', this.icon = ''});

  static Btn of(Map m) => Btn('${m['id']}',
      size: BtnSize.values[((m['s'] as num?)?.toInt() ?? 0).clamp(0, BtnSize.values.length - 1)],
      color: (m['c'] as num?)?.toInt(),
      color2: (m['c2'] as num?)?.toInt(),
      line: m['l'] == true,
      round: m['r'] == true,
      name: '${m['n'] ?? ''}',
      icon: '${m['i'] ?? ''}');

  Map<String, dynamic> toMap() => {
        'id': id,
        if (size != BtnSize.small) 's': size.index,
        if (color != null) 'c': color,
        if (color2 != null) 'c2': color2,
        if (line) 'l': true,
        if (round) 'r': true,
        if (name.isNotEmpty) 'n': name,
        if (icon.isNotEmpty) 'i': icon,
      };

  Btn copy({BtnSize? size, int? Function()? color, int? Function()? color2, bool? line, bool? round, String? name, String? icon}) => Btn(id,
      size: size ?? this.size,
      color: color == null ? this.color : color(),
      color2: color2 == null ? this.color2 : color2(),
      line: line ?? this.line,
      round: round ?? this.round,
      name: name ?? this.name,
      icon: icon ?? this.icon);

  /// Columns and rows it takes, on a page of [cols] columns.
  (int, int) span(int cols) => switch (size) { BtnSize.small => (1, 1), BtnSize.wide => (2, 1), BtnSize.big => (2, 2), BtnSize.full => (cols, 1) };
}

/// The whole arrangement: the buttons of each page, the rows of the home page and the bar at the foot.
class Plan {
  static const pages = {'home': 'الرئيسية', 'lessons': 'الدروس', 'library': 'المكتبة', 'quran': 'تصفح'};

  /// The first design: the sections of the sheikh's site, all in front of him. What stands in the bar is not repeated here.
  static const first = {
    'home': ['bio', 'reads', 'khutab', 'talks', 'replies', 'articles', 'fatwas', 'poems', 'books', 'docs', 'videos', 'scholars'],
    'lessons': ['asklessons', 'quiz', 'timetable', 'mostread', 'downloads'],
    'library': ['articles', 'poems', 'docs', 'picked'],
    'quran': ['reciters', 'hifz', 'marks', 'tafsir'],
  };
  static const rowNames = {
    'mutun': 'مفتاح العلوم',
    'radio': 'الإذاعة',
    'friday': 'خطبة الجمعة هذا الأسبوع',
    'continue': 'أكمل من حيث توقفت',
    'board': 'أزرار الأقسام',
    'season': 'بقي لرمضان',
    'reads': 'جديد التلاوات',
    'khutab': 'جديد الخطب',
    'talks': 'جديد المحاضرات',
    'replies': 'جديد الردود',
    'fields': 'الدروس',
    'articles': 'المقالات والتنبيهات',
    'poems': 'القصائد الشعرية',
    'fatwas': 'جديد الفتاوى',
    'books': 'المؤلفات',
    'videos': 'أحدث المرئيات',
    'prayer': 'أوقات الصلاة',
    'stats': 'الإحصائيات',
  };

  /// These stand in another page, and come to the home page only when he asks for them.
  static const rowsAsked = {'prayer', 'stats'};
  static const barNames = {'home': 'الرئيسية', 'lessons': 'الدروس', 'live': 'البث', 'ask': 'اسأل الشيخ', 'quran': 'تصفح', 'library': 'المكتبة'};

  /// These two stay whatever is arranged: the way home, and the broadcast.
  static const barFixed = {'home', 'live'};

  final Map<String, List<Btn>> boards;
  final List<String> rows, bar;
  final Set<String> rowsOff, barOff;
  Plan._(this.boards, this.rows, this.rowsOff, this.bar, this.barOff);

  static List<String> _order(Object? said, Iterable<String> all) {
    final l = <String>[for (final x in said as List? ?? const []) if (all.contains('$x')) '$x'];
    final out = {...l}.toList(), names = all.toList();
    // a row that came with a later version stands after the one it follows in the app's own order
    for (var i = 0; i < names.length; i++) {
      if (out.contains(names[i])) continue;
      out.insert(i == 0 ? 0 : out.indexOf(names[i - 1]) + 1, names[i]);
    }
    return out;
  }

  static Set<String> _off(Object? said, Iterable<String> all) => {for (final x in said as List? ?? const []) if (all.contains('$x')) '$x'};

  factory Plan.of(Map m) {
    final b = m['boards'] as Map? ?? const {};
    return Plan._({
      for (final p in pages.keys)
        p: b[p] is List
            ? [for (final x in b[p] as List) if (x is Map && known.contains('${x['id']}')) Btn.of(x)]
            : [for (final id in first[p]!) Btn(id)],
    }, _order(m['rows'], rowNames.keys), {..._off(m['rowsOff'], rowNames.keys), for (final r in rowsAsked) if (!(m['rows'] as List? ?? const []).contains(r)) r}, _order(m['bar'], barNames.keys)..remove('home')..insert(0, 'home'),
        _off(m['barOff'], barNames.keys).difference(barFixed));
  }

  Map<String, dynamic> toMap() => {
        'boards': {for (final e in boards.entries) e.key: [for (final x in e.value) x.toMap()]},
        'rows': rows,
        'rowsOff': rowsOff.toList(),
        'bar': bar,
        'barOff': barOff.toList(),
      };

  /// A copy that can be changed without touching this one.
  Plan clone() => Plan.of(jsonDecode(jsonEncode(toMap())) as Map);

  List<String> get rowsShown => [for (final r in rows) if (!rowsOff.contains(r)) r];
  List<String> get barShown => [for (final r in bar) if (!barOff.contains(r)) r];

  /// Every button the app has (lib/ui/board.dart says what each opens).
  static const known = {
    'bio', 'reads', 'khutab', 'talks', 'replies', 'articles', 'fatwas', 'poems', 'books', 'docs', 'videos', 'scholars', //
    'asklessons', 'quiz', 'timetable', 'mostread', 'downloads', 'picked', 'reciters', 'hifz', 'marks', 'tafsir', //
    'lessons', 'ask', 'mushaf', 'adhkar', 'prayer', 'hijri', 'stats', 'saved', 'notebook', 'channel', 'accounts',
  };
}

/// Where each button goes: [(column, row, columns, rows)], in their order, each in the first place that holds it.
(List<(int, int, int, int)>, int) packButtons(List<Btn> items, int cols) {
  final taken = <(int, int)>{}, out = <(int, int, int, int)>[];
  var rows = 0;
  for (final b in items) {
    final (w0, h) = b.span(cols);
    final w = w0 > cols ? cols : w0;
    for (var y = 0;; y++) {
      var at = -1;
      for (var x = 0; x + w <= cols && at < 0; x++) {
        var free = true;
        for (var i = x; i < x + w && free; i++) {
          for (var j = y; j < y + h && free; j++) {
            free = !taken.contains((i, j));
          }
        }
        if (free) at = x;
      }
      if (at < 0) continue;
      for (var i = at; i < at + w; i++) {
        for (var j = y; j < y + h; j++) {
          taken.add((i, j));
        }
      }
      out.add((at, y, w, h));
      if (y + h > rows) rows = y + h;
      break;
    }
  }
  return (out, rows);
}

/// The look of the app: what the sheikh arranged for everyone, and which of the two designs this reader likes.
class Design extends ChangeNotifier {
  Design._() {
    Cloud.instance.addListener(_said);
    SharedPreferences.getInstance().then((p) {
      second = p.safeString('homeDesign') == 'second';
      notifyListeners();
    });
  }
  static final I = Design._();

  /// The large cards of 2.2.0 in place of the buttons of the first design.
  bool second = false;
  Future<void> choose(bool v) async {
    second = v;
    notifyListeners();
    await (await SharedPreferences.getInstance()).setString('homeDesign', v ? 'second' : 'first');
  }

  static bool get canEdit => Cloud.instance.ready && Cloud.instance.isFullAdmin;

  Map _raw = const {};
  Plan _plan = Plan.of(const {});
  Plan get plan => _plan;
  void _said() {
    final d = Cloud.instance.design;
    if (identical(d, _raw)) return;
    _raw = d;
    try {
      _plan = Plan.of(d);
    } catch (e) {
      debugPrint('design: $e'); // whatever is written there, the app opens
      _plan = Plan.of(const {});
    }
    notifyListeners();
  }

  @visibleForTesting
  Future<String?> Function(String, Map<String, dynamic>, String) save = (id, data, what) => Cloud.instance.setConfig(id, data, what);

  /// Everyone sees it from now on. Null [p]: as the app came.
  Future<String?> put(Plan? p) => save('design', p?.toMap() ?? {}, p == null ? 'إرجاع تصميم التطبيق إلى الأصل' : 'تعديل تصميم التطبيق');
}
