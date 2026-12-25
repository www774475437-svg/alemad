import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

/// A word of a mushaf line: the verse it belongs to (from 0), its Uthmani spelling, its glyph in the
/// font of its page, and whether it is the number that closes the verse.
class MWord {
  final int g;
  final String t, c;
  final bool end;
  const MWord(this.g, this.t, this.c, this.end);
}

/// One of the fifteen lines: 'w' words, 's' the name of a surah, 'b' the basmala, '' empty.
class MLine {
  final String kind;
  final int surah;
  final List<MWord> words;
  const MLine(this.kind, {this.surah = 0, this.words = const []});
}

Map<String, dynamic> _open(Uint8List b) =>
    jsonDecode(utf8.decode(const GZipDecoder().decodeBytes(b))) as Map<String, dynamic>;
Uint8List _pack(Uint8List b) => Uint8List.fromList(gzip.encode(b));
Uint8List _unpack(Uint8List b) => Uint8List.fromList(gzip.decode(b));

/// The Madinah mushaf, line by line: which words stand on which of the fifteen lines of each page.
/// It is inside the app, so it opens without internet; the calligraphic font of each page comes the
/// first time the page is read, and stays on the phone.
class Mushaf {
  Mushaf._();
  static final Mushaf I = Mushaf._();

  List<List<MLine>> pages = const [];
  String basmala = '';
  List<String> basmalaGlyphs = const [];
  Future<void>? _loading;

  Future<void> load() => _loading ??= _load();

  Future<void> _load() async {
    final d = await rootBundle.load('assets/data/mushaf.json.gz');
    final m = await compute(_open, d.buffer.asUint8List(d.offsetInBytes, d.lengthInBytes));
    basmala = '${m['b'] ?? ''}';
    basmalaGlyphs = [for (final r in '${(m['bg'] as List).first}'.runes) String.fromCharCode(r)];
    pages = [
      for (final p in m['p'] as List)
        [
          for (final l in p as List)
            if (l == null)
              const MLine('')
            else if ((l as List)[0] == 's')
              MLine('s', surah: (l[1] as num).toInt())
            else if (l[0] == 'b')
              const MLine('b')
            else
              MLine('w', words: [
                for (final w in l[1] as List)
                  MWord(((w as List)[0] as num).toInt(), '${w[1]}', '${w.length > 3 ? w[3] : ''}', w[2] == 1),
              ]),
        ],
    ];
  }

  // ---- the font of each page
  final Set<int> _ready = {};
  final Map<int, Future<bool>> _coming = {};
  final Map<int, DateTime> _failed = {};
  static String family(int page) => 'QCF$page';
  bool ready(int page) => _ready.contains(page);

  static const _bases = [
    'https://static.qurancdn.com/fonts/quran/hafs/v2/ttf/p%d.ttf',
    'https://verses.quran.foundation/fonts/quran/hafs/v2/ttf/p%d.ttf',
    'https://raw.githubusercontent.com/quran/quran.com-frontend-next/production/public/fonts/quran/hafs/v2/ttf/p%d.ttf',
  ];

  static Future<Directory> _dir() async => Directory('${(await getApplicationSupportDirectory()).path}/mushaf');

  Future<Uint8List?> _font(int page, {bool keepOnly = false}) async {
    File? z;
    if (!kIsWeb) {
      try {
        final dir = await _dir();
        z = File('${dir.path}/p$page.ttf.gz');
        if (await z.exists() && await z.length() > 5000) {
          if (keepOnly) return Uint8List(0);
          return await compute(_unpack, await z.readAsBytes());
        }
        await dir.create(recursive: true);
      } catch (_) {}
    }
    for (final b in _bases) {
      try {
        final r = await http.get(Uri.parse(b.replaceFirst('%d', '$page'))).timeout(const Duration(seconds: 20));
        if (r.statusCode != 200 || r.bodyBytes.length < 20000) continue;
        if (z != null) {
          try {
            // written whole beside its place, then moved, so a cut download never stays
            final tmp = File('${z.path}.part');
            await tmp.writeAsBytes(await compute(_pack, r.bodyBytes), flush: true);
            await tmp.rename(z.path);
          } catch (_) {}
        }
        return r.bodyBytes;
      } catch (_) {}
    }
    return null;
  }

  /// Brings the calligraphic font of [page]; false when it could not come (the page is then written in the
  /// app's own mushaf font, in the very same lines).
  Future<bool> ensure(int page) {
    if (page < 1 || page > 604) return Future.value(false);
    if (_ready.contains(page)) return Future.value(true);
    final f = _failed[page];
    if (f != null && DateTime.now().difference(f).inSeconds < 20) return Future.value(false);
    return _coming.putIfAbsent(page, () async {
      try {
        final b = await _font(page);
        if (b == null) {
          _failed[page] = DateTime.now();
          return false;
        }
        await (FontLoader(family(page))..addFont(Future.value(ByteData.sublistView(b)))).load();
        _ready.add(page);
        return true;
      } catch (_) {
        _failed[page] = DateTime.now();
        return false;
      } finally {
        _coming.remove(page);
      }
    });
  }

  /// The pages around [page], one after another.
  Future<void> around(int page) async {
    for (final p in [page, page + 1, page - 1, page + 2]) {
      await ensure(p);
    }
  }

  /// How many pages have their font on the phone, and their size.
  Future<(int, int)> kept() async {
    if (kIsWeb) return (0, 0);
    try {
      final dir = await _dir();
      if (!await dir.exists()) return (0, 0);
      var n = 0, size = 0;
      await for (final f in dir.list()) {
        if (f is File && f.path.endsWith('.gz')) {
          n++;
          size += await f.length();
        }
      }
      return (n, size);
    } catch (_) {
      return (0, 0);
    }
  }

  /// The whole mushaf to the phone, a few pages at a time. True when every page came.
  Future<bool> bringAll(void Function(int done) onPage, bool Function() stop) async {
    var done = 0, failed = 0;
    for (var p = 1; p <= 604; p += 6) {
      if (stop()) return false;
      final r = await Future.wait([for (var k = p; k < p + 6 && k <= 604; k++) _font(k, keepOnly: true)]);
      done += r.where((x) => x != null).length;
      failed += r.where((x) => x == null).length;
      if (failed > 12) return false; // no network: stop, and what came stays
      onPage(done);
    }
    return failed == 0;
  }

  Future<void> removeAll() async {
    try {
      final dir = await _dir();
      if (await dir.exists()) await dir.delete(recursive: true);
    } catch (_) {}
  }
}
