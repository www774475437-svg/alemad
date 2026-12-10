import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config.dart';

/// One passage found in a recording or an article of the sheikh.
class LessonHit {
  final String ref; // «s6_700» for a recording; an article id otherwise
  final bool audio;
  final String title, section, url, text;
  final int at; // second of the recording where the words are said, or -1
  final int duration;
  final int no; // its number in the answer's [1] [2], or 0
  const LessonHit(this.ref, this.audio, this.title, this.section, this.url, this.text, this.at, this.duration,
      [this.no = 0]);

  LessonHit numbered(int n) => LessonHit(ref, audio, title, section, url, text, at, duration, n);

  /// «list key/id», the form the player and the transcript page use.
  String get audioRef {
    final i = ref.indexOf('_');
    return i < 0 ? ref : '${ref.substring(0, i)}/${ref.substring(i + 1)}';
  }
}

/// The search over everything the sheikh said in the recordings (by the
/// minute) and wrote in his articles. It runs on the search bot's server;
/// where that server is, the build writes in `site/bot.json`.
class LessonSearch {
  static String? _base;

  static Future<String?> base() async {
    if (_base != null) return _base;
    try {
      final r = await http
          .get(Uri.parse('https://raw.githubusercontent.com/${AppConfig.owner}/${AppConfig.repo}/site/bot.json'))
          .timeout(const Duration(seconds: 12));
      if (r.statusCode == 200) {
        final u = '${(jsonDecode(utf8.decode(r.bodyBytes)) as Map)['url'] ?? ''}'.trim();
        if (u.startsWith('https://')) _base = u.endsWith('/') ? u.substring(0, u.length - 1) : u;
      }
    } catch (_) {}
    return _base;
  }

  static List<LessonHit> _hits(List list) => [
        for (final e in list)
          if (e is Map)
            LessonHit('${e['ref'] ?? ''}', e['kind'] == 'a', '${e['title'] ?? ''}', '${e['sec'] ?? ''}',
                '${e['url'] ?? ''}', '${e['text'] ?? ''}', (e['at'] as num?)?.toInt() ?? -1, (e['dur'] as num?)?.toInt() ?? 0)
      ];

  /// What the sheikh said about [q], gathered by the server's own AI from the
  /// passages it found (used where the app's AI does not run, as on the web).
  /// The hits come back with the ones the answer rests on first; their
  /// numbers [1] [2] in the answer stay those of the server's order, kept in
  /// [LessonHit.no].
  static Future<(String, List<LessonHit>)?> answer(String q) async {
    final b = await base();
    if (b == null) return null;
    try {
      final r = await http
          .get(Uri.parse('$b/api/answer').replace(queryParameters: {'q': q}))
          .timeout(const Duration(seconds: 60));
      if (r.statusCode != 200) return null;
      final m = jsonDecode(utf8.decode(r.bodyBytes)) as Map;
      final hits = _hits(m['results'] as List? ?? const []);
      final used = [for (final u in (m['used'] as List? ?? const [])) if (u is num) u.toInt()];
      final order = [
        ...used.where((i) => i >= 0 && i < hits.length),
        for (var i = 0; i < hits.length; i++) if (!used.contains(i)) i,
      ];
      return ('${m['answer'] ?? ''}'.trim(), [for (final i in order) hits[i].numbered(i + 1)]);
    } catch (_) {
      return null;
    }
  }

  /// Null when the server cannot be reached (not started yet, or no internet).
  static Future<List<LessonHit>?> search(String q, [List<String> alt = const []]) async {
    final b = await base();
    if (b == null) return null;
    try {
      final uri = Uri.parse('$b/api/search').replace(queryParameters: {'q': q, 'alt': alt});
      final r = await http.get(uri).timeout(const Duration(seconds: 25));
      if (r.statusCode != 200) return null;
      final list = (jsonDecode(utf8.decode(r.bodyBytes)) as Map)['results'] as List? ?? const [];
      return [
        for (final e in list)
          if (e is Map)
            LessonHit('${e['ref'] ?? ''}', e['kind'] == 'a', '${e['title'] ?? ''}', '${e['sec'] ?? ''}',
                '${e['url'] ?? ''}', '${e['text'] ?? ''}', (e['at'] as num?)?.toInt() ?? -1, (e['dur'] as num?)?.toInt() ?? 0)
      ];
    } catch (_) {
      return null;
    }
  }
}
