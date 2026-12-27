import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../screens/quran_screen.dart' show QuranData;
import 'audio_center.dart';
import 'cloud.dart';
import 'safe_prefs.dart';

String _p3(int n) => n.toString().padLeft(3, '0');

/// One recitation of the mushaf.
class Reciter {
  final String id, name, base, riwaya, style;

  /// 'a': a file for every verse; 't': whole surahs, with the time of every verse; 's': whole surahs alone.
  final String kind;
  final int timing;

  /// The surahs he recited, or null when he recited them all.
  final List<int>? has;
  final bool off, added;
  const Reciter(this.id, this.name, this.base, this.kind,
      {this.riwaya = '', this.style = '', this.timing = 0, this.has, this.off = false, this.added = false});

  static Reciter of(Map m, {bool added = false}) => Reciter('${m['i']}', '${m['n']}', '${m['b']}', '${m['k'] ?? 's'}',
      riwaya: '${m['r'] ?? ''}',
      style: '${m['s'] ?? ''}',
      timing: (m['t'] as num? ?? 0).toInt(),
      has: (m['has'] as List?)?.map((e) => (e as num).toInt()).toList(),
      off: m['off'] == 1,
      added: added);

  Map<String, dynamic> toMap() => {'i': id, 'n': name, 'b': base, 'k': kind};

  Reciter named(String n) => Reciter(id, n, base, kind, riwaya: riwaya, style: style, timing: timing, has: has, off: off, added: added);

  bool get hafs => riwaya.isEmpty;

  /// His voice can be followed on the page, verse by verse.
  bool get follows => kind == 'a' || (kind == 't' && hafs);
  bool hasSurah(int s) => has == null || has!.contains(s);

  /// What sets this recitation apart: «مرتل»، «مجود»، «ورش عن نافع»…
  String get sub => [hafs ? (style.isEmpty ? 'مرتل' : (style == 'معلم' ? 'المصحف المعلّم' : style)) : riwaya, if (has != null) '${has!.length} سورة'].join(' · ');

  String verseUrl(int s, int v) => '$base${_p3(s)}${_p3(v)}.mp3';
  String surahUrl(int s) => '$base${_p3(s)}.mp3';
}

/// The reciters of the mushaf, and which of them the reader chose. The list is inside the app; what the sheikh
/// hides, renames, brings forward or adds from his own account comes over it for everybody.
class Reciters extends ChangeNotifier {
  Reciters._();
  static final Reciters I = Reciters._();

  List<Reciter> _own = const [];
  String _id = '';
  Future<void>? _loading;

  Future<void> load() => _loading ??= () async {
        _own = [for (final e in jsonDecode(await rootBundle.loadString('assets/data/reciters.json')) as List) Reciter.of(e as Map)];
        _id = (await SharedPreferences.getInstance()).safeString('quran_reciter') ?? '';
        Cloud.instance.addListener(notifyListeners);
        notifyListeners();
      }();

  // ---- what the sheikh decided

  Map get _c => Cloud.instance.reciters;
  Set<String> get _hidden => {for (final e in _c['hidden'] as List? ?? const []) '$e'};
  Set<String> get _shown => {for (final e in _c['shown'] as List? ?? const []) '$e'};
  List<String> get _first => [for (final e in _c['first'] as List? ?? const []) '$e'];
  Map get _names => _c['names'] as Map? ?? const {};
  List<Map> get _added => [for (final e in _c['added'] as List? ?? const []) if (e is Map) e];

  static bool get canEdit => Cloud.instance.ready && Cloud.instance.isFullAdmin;

  bool hiddenNow(Reciter r) => _hidden.contains(r.id) || (r.off && !_shown.contains(r.id));

  /// All of them in order: first those the sheikh put at the head, then the app's own order.
  List<Reciter> get everything {
    final names = _names, first = _first;
    final all = [for (final e in _added) Reciter.of(e, added: true), ..._own];
    final out = [for (final r in all) names[r.id] == null ? r : r.named('${names[r.id]}')];
    if (first.isEmpty) return out;
    final head = <Reciter>[];
    for (final id in first) {
      final i = out.indexWhere((r) => r.id == id);
      if (i >= 0) head.add(out.removeAt(i));
    }
    return [...head, ...out];
  }

  List<Reciter> get visible => [for (final r in everything) if (!hiddenNow(r)) r];

  Reciter get current {
    final v = visible;
    for (final r in v) {
      if (r.id == _id) return r;
    }
    return v.isNotEmpty ? v.first : _own.first;
  }

  Future<void> choose(Reciter r) async {
    _id = r.id;
    notifyListeners();
    await (await SharedPreferences.getInstance()).setString('quran_reciter', r.id);
  }

  /// Where his decisions are written (the tests put their own here).
  @visibleForTesting
  Future<String?> Function(String, Map<String, dynamic>, String) save = (id, data, what) => Cloud.instance.setConfig(id, data, what);

  Future<String?> _put(Map<String, dynamic> change, String what) => save(
      'reciters',
      {'hidden': _hidden.toList(), 'shown': _shown.toList(), 'first': _first, 'names': Map<String, dynamic>.from(_names), 'added': [for (final e in _added) Map<String, dynamic>.from(e)], ...change},
      what);

  Future<String?> setHidden(Reciter r, bool hide) => _put({
        'hidden': hide ? {..._hidden, r.id}.toList() : (_hidden..remove(r.id)).toList(),
        'shown': !hide && r.off ? {..._shown, r.id}.toList() : (_shown..remove(r.id)).toList(),
      }, hide ? 'إخفاء القارئ ${r.name}' : 'إظهار القارئ ${r.name}');

  Future<String?> rename(Reciter r, String name) => _put({'names': {...Map<String, dynamic>.from(_names), r.id: name}}, 'تعديل اسم قارئ: $name');

  /// [by] -1 a step up, 1 a step down, 0 to the head of the list.
  Future<String?> move(Reciter r, int by) {
    final ids = [for (final x in everything) x.id];
    final at = ids.indexOf(r.id), to = by == 0 ? 0 : (at + by).clamp(0, ids.length - 1);
    ids.removeAt(at);
    ids.insert(to, r.id);
    // only the part that he arranged is written; what is after it keeps the app's own order
    final keep = [_first.length + (_first.contains(r.id) ? 0 : 1), to + 1, if (by > 0 || at < _first.length) at + 1].reduce((a, b) => a > b ? a : b);
    return _put({'first': ids.take(keep).toList()}, 'ترتيب القارئ ${r.name}');
  }

  Future<String?> add(String name, String link, bool verses) {
    var b = link.trim();
    b = b.replaceFirst(RegExp(r'\d{3}(\d{3})?\.mp3$'), '');
    if (!b.endsWith('/')) b = '$b/';
    final r = Reciter('sh:${DateTime.now().millisecondsSinceEpoch}', name.trim(), b, verses ? 'a' : 's', added: true);
    return _put({'added': [r.toMap(), for (final e in _added) Map<String, dynamic>.from(e)]}, 'إضافة القارئ ${r.name}');
  }

  Future<String?> remove(Reciter r) => _put({
        'added': [for (final e in _added) if ('${e['i']}' != r.id) Map<String, dynamic>.from(e)],
        'first': [for (final i in _first) if (i != r.id) i],
      }, 'حذف القارئ ${r.name}');

  // ---- the times of the verses

  final Map<String, List<(int, int, int)>> _times = {};

  /// (verse, start, end) in milliseconds for one surah, or null when they could not be had.
  Future<List<(int, int, int)>?> times(Reciter r, int s) async {
    if (r.timing == 0 || !r.hafs) return null;
    final key = '${r.id}/$s', kept = _times[key];
    if (kept != null) return kept;
    try {
      final u = r.timing >= 90000
          ? 'https://chromaquran.com/rt/${r.id.split(':').last}/${_p3(s)}.json'
          : 'https://www.mp3quran.net/api/v3/ayat_timing?surah=$s&read=${r.timing}';
      final res = await http.get(Uri.parse(u)).timeout(const Duration(seconds: 12));
      if (res.statusCode != 200) return null;
      final j = jsonDecode(utf8.decode(res.bodyBytes));
      final list = j is List ? j : ((j as Map)['data'] ?? j['timing'] ?? const []) as List;
      final out = [
        for (final e in list)
          if (((e as Map)['ayah'] as num).toInt() > 0) ((e['ayah'] as num).toInt(), (e['start_time'] as num).toInt(), (e['end_time'] as num).toInt()),
      ];
      return out.isEmpty ? null : _times[key] = out;
    } catch (_) {
      return null;
    }
  }

  List<(int, int, int)>? timesNow(String url) {
    for (final r in _own) {
      if (r.kind == 't' && url.startsWith(r.base)) return _times['${r.id}/${int.tryParse(url.substring(r.base.length).split('.').first) ?? 0}'];
    }
    return null;
  }
}

/// Verses by the chosen reciter, from [from] to the end of [toEnd] (its surah when null).
/// Returns what should be said to the listener, or null.
Future<String?> playVerses(QuranData q, int from, {int? toEnd, int repeat = 1}) async {
  final all = Reciters.I;
  await all.load();
  final r = all.current;
  final (s, v) = q.at(from);
  if (!r.hasSurah(s)) return 'لم يقرأ ${r.name} سورة ${q.names[s - 1]} في هذا المصحف، فاختر قارئًا آخر';
  final end = toEnd ?? q.surahStart[s - 1] + q.counts[s - 1] - 1;
  final items = <AudioItem>[];
  String? say;
  if (r.kind == 'a') {
    for (var i = from; i <= end && i < q.verses.length; i++) {
      final (ss, vv) = q.at(i);
      final it = AudioItem('${q.names[ss - 1]} · الآية $vv', r.verseUrl(ss, vv), by: r.name, surah: ss, verse: vv);
      for (var k = 0; k < repeat; k++) {
        items.add(it);
      }
    }
  } else {
    final t = await all.times(r, s);
    int? at(int verse, bool stop) {
      for (final e in t ?? const <(int, int, int)>[]) {
        if (e.$1 == verse) return stop ? e.$3 : e.$2;
      }
      return null;
    }

    final a = at(v, false), b = toEnd == null ? null : at(q.at(toEnd).$2, true);
    if (toEnd != null && a != null && b != null) {
      final it = AudioItem('${q.names[s - 1]} · الآية $v', r.surahUrl(s),
          by: r.name, surah: s, verse: from == toEnd ? v : 0, from: Duration(milliseconds: a), to: Duration(milliseconds: b));
      for (var k = 0; k < repeat; k++) {
        items.add(it);
      }
    } else {
      if ((v > 1 && a == null) || toEnd != null) say = 'هذه التلاوة بالسورة كاملة، فتبدأ من أولها';
      items.add(AudioItem('سورة ${q.names[s - 1]}', r.surahUrl(s), by: r.name, surah: s, from: Duration(milliseconds: v == 1 || say != null ? 0 : a ?? 0)));
    }
  }
  await AudioCenter.instance.playQueue(items, 0);
  return say;
}

/// The verse being recited now (from 0), or null when nothing is recited or its place is not known.
int? verseNow(QuranData q) {
  final it = AudioCenter.instance.current;
  if (it == null || !it.isQuran) return null;
  if (it.verse > 0) return q.indexOf(it.surah, it.verse);
  final t = Reciters.I.timesNow(it.url);
  if (t == null) return null;
  final ms = AudioCenter.instance.player.position.inMilliseconds + (it.to == null ? 0 : it.from.inMilliseconds);
  var v = t.first.$1;
  for (final e in t) {
    if (e.$2 > ms + 60) break;
    v = e.$1;
  }
  return q.indexOf(it.surah, v.clamp(1, q.counts[it.surah - 1]));
}

/// A step to the next verse, or to the one before; by whole surahs when the places of the verses are not known.
Future<void> stepVerse(QuranData q, int by) async {
  final a = AudioCenter.instance, it = a.current;
  if (it == null) return;
  if (it.verse > 0) {
    if (by > 0 ? a.hasNext : a.index > 0) await (by > 0 ? a.next() : a.previous());
    return;
  }
  final t = Reciters.I.timesNow(it.url), g = verseNow(q);
  if (t != null && g != null) {
    final want = q.at(g).$2 + by;
    for (final e in t) {
      if (e.$1 == want) return a.player.seek(Duration(milliseconds: e.$2) - (it.to == null ? Duration.zero : it.from));
    }
  }
  final s = it.surah + by;
  if (s >= 1 && s <= 114) await playVerses(q, q.surahStart[s - 1]);
}
