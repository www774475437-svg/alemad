import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:just_waveform/just_waveform.dart';
import 'package:path_provider/path_provider.dart';

/// How loud the sound is, a hundred times in each second (0…1000), read by the phone itself. Kept for the next time.
Future<List<int>?> readWave(String path, String id) async {
  try {
    final out = File('${(await getTemporaryDirectory()).path}/live_$id.wave');
    if (out.existsSync()) out.deleteSync();
    Waveform? w;
    await for (final p in JustWaveform.extract(audioInFile: File(path), waveOutFile: out, zoom: const WaveformZoom.pixelsPerSecond(100))) {
      w = p.waveform ?? w;
    }
    if (w == null) return null;
    final top = w.flags == 0 ? 32768 : 128;
    return [for (var i = 0; i < w.length; i++) ((w.getPixelMax(i) - w.getPixelMin(i)).abs() * 500 / top).round().clamp(0, 1000)];
  } catch (_) {
    return null;
  }
}

/// Brings the whole recording to the phone, so that cutting and hearing do not wait for the line.
Future<String?> fetchFile(String url, String id, void Function(double) on) async {
  final f = File('${(await getTemporaryDirectory()).path}/live_$id.m4a');
  final c = http.Client();
  try {
    final r = await c.send(http.Request('GET', Uri.parse(url))).timeout(const Duration(seconds: 25));
    if (r.statusCode != 200) return null;
    final size = r.contentLength ?? 0;
    if (size > 0 && f.existsSync() && f.lengthSync() == size) return f.path;
    final part = File('${f.path}.part'), s = part.openWrite();
    var n = 0;
    await for (final b in r.stream.timeout(const Duration(seconds: 30))) {
      s.add(b);
      n += b.length;
      if (size > 0) on(n / size);
    }
    await s.close();
    if (size > 0 && n != size) return null;
    await part.rename(f.path);
    return f.path;
  } catch (_) {
    return null;
  } finally {
    c.close();
  }
}
