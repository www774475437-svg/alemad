import 'dart:js_interop';
import 'dart:math' as math;

import 'package:web/web.dart' as web;

/// In the browser: the sound is opened at a low rate (enough to see its shape), and read a hundred times a second.
Future<List<int>?> readWave(String path, String id) async {
  try {
    final r = await web.window.fetch(path.toJS).toDart;
    final data = await r.arrayBuffer().toDart;
    final c = web.OfflineAudioContext(1.toJS, 1, 8000);
    final s = (await c.decodeAudioData(data).toDart).getChannelData(0).toDart;
    const n = 80;
    return [
      for (var i = 0; i + n <= s.length; i += n) (s.sublist(i, i + n).fold<double>(0, (a, v) => math.max(a, v.abs())) * 1000).round().clamp(0, 1000),
    ];
  } catch (_) {
    return null;
  }
}

/// The browser brings what it needs by itself while playing.
Future<String?> fetchFile(String url, String id, void Function(double) on) async => url;
