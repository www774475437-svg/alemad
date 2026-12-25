import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';

/// Hearing a live broadcast. Android's player takes the long answer of the server as it is. The iPhone's
/// player wants a list of short pieces, so the app takes the one long answer itself, cuts it into pieces of
/// two seconds, and serves them to the player from inside the phone.
class LiveEar {
  static LiveEar? _one;

  static Future<Uri?> open(String from, {bool quick = false}) async {
    await close();
    if (defaultTargetPlatform != TargetPlatform.iOS && !force) return Uri.parse(from);
    final e = _one = LiveEar._(Uri.parse(from), quick);
    return e._start();
  }

  static Future<void> close() async {
    final e = _one;
    _one = null;
    await e?._stop();
  }

  /// For trying the iPhone's way elsewhere.
  static bool force = false;

  LiveEar._(this.from, this.quick);
  final Uri from;

  /// Shorter pieces, to be nearer to what is said now (the sheikh hearing one who asks).
  final bool quick;

  final _http = HttpClient()..connectionTimeout = const Duration(seconds: 12);
  HttpServer? _door;
  bool _gone = false;
  int _misses = 0;

  int get _perPiece => quick ? 22 : 86; // frames: about half a second, or two
  static const _rates = [96000, 88200, 64000, 48000, 44100, 32000, 24000, 22050, 16000, 12000, 11025, 8000, 7350];
  final _pieces = <int, (Uint8List, double)>{};
  int _next = 0, _frames = 0, _rate = 44100, _have = 0;
  Uint8List _rest = Uint8List(0);
  final _now = BytesBuilder(copy: false);
  final _first = Completer<void>();

  Future<Uri?> _start() async {
    unawaited(_take());
    try {
      await _first.future.timeout(const Duration(seconds: 20));
    } catch (_) {
      await _stop();
      return null;
    }
    if (_gone) return null;
    final d = _door = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    d.listen(_answer, onError: (_) {});
    return Uri.parse('http://127.0.0.1:${d.port}/live.m3u8');
  }

  Future<void> _stop() async {
    _gone = true;
    _http.close(force: true);
    await _door?.close(force: true);
    if (!_first.isCompleted) _first.completeError(StateError('closed'));
  }

  /// Reads the long answer, and asks again when the line drops.
  Future<void> _take() async {
    while (!_gone) {
      try {
        final q = await _http.getUrl(from);
        final r = await q.close();
        if (r.statusCode != 200) {
          await r.drain<void>();
          if (++_misses > 8) return _over();
        } else {
          _misses = 0;
          _rest = Uint8List(0);
          await for (final b in r.timeout(const Duration(seconds: 15))) {
            if (_gone) return;
            _cut(b);
          }
        }
      } catch (_) {
        if (++_misses > 20) return _over();
      }
      if (_gone) return;
      await Future<void>.delayed(Duration(milliseconds: 700 * (_misses < 5 ? 1 + _misses : 5)));
    }
  }

  bool _ended = false;
  void _over() {
    _ended = true;
    if (!_first.isCompleted) _first.completeError(StateError('off'));
  }

  void _cut(List<int> more) {
    final b = _rest.isEmpty ? Uint8List.fromList(more) : (Uint8List(_rest.length + more.length)..setAll(0, _rest)..setAll(_rest.length, more));
    var i = 0;
    while (i + 7 <= b.length) {
      if (b[i] != 0xff || (b[i + 1] & 0xf6) != 0xf0) {
        i++;
        continue;
      }
      final len = ((b[i + 3] & 3) << 11) | (b[i + 4] << 3) | (b[i + 5] >> 5);
      if (len < 8) {
        i++;
        continue;
      }
      if (i + len > b.length) break;
      final sr = (b[i + 2] >> 2) & 15;
      if (sr < _rates.length) _rate = _rates[sr];
      _now.add(Uint8List.sublistView(b, i, i + len));
      i += len;
      if (++_have == _perPiece) _seal();
    }
    _rest = Uint8List.fromList(Uint8List.sublistView(b, i));
  }

  void _seal() {
    final head = _stamp(_frames * 1024 * 90000 ~/ _rate);
    final body = _now.takeBytes();
    final all = Uint8List(head.length + body.length)
      ..setAll(0, head)
      ..setAll(head.length, body);
    _pieces[_next++] = (all, _have * 1024 / _rate);
    _frames += _have;
    _have = 0;
    _pieces.remove(_next - 16);
    if (_next >= 3 && !_first.isCompleted) _first.complete();
  }

  /// The mark at the head of each piece that tells the player its time.
  static Uint8List _stamp(int t90) {
    const owner = 'com.apple.streaming.transportStreamTimestamp';
    final size = owner.length + 1 + 8;
    List<int> safe(int n) => [(n >> 21) & 127, (n >> 14) & 127, (n >> 7) & 127, n & 127];
    final t = ByteData(8)..setUint64(0, t90 & 0x1FFFFFFFF);
    return Uint8List.fromList([
      ...ascii.encode('ID3'), 4, 0, 0, ...safe(size + 10), //
      ...ascii.encode('PRIV'), ...safe(size), 0, 0, //
      ...ascii.encode(owner), 0, ...t.buffer.asUint8List(),
    ]);
  }

  Future<void> _answer(HttpRequest q) async {
    final r = q.response;
    try {
      final path = q.uri.path;
      r.headers.set('cache-control', 'no-store');
      if (path == '/live.m3u8') {
        r.headers.contentType = ContentType('application', 'vnd.apple.mpegurl');
        final from = _next > 8 ? _next - 8 : 0;
        final s = StringBuffer('#EXTM3U\n#EXT-X-VERSION:3\n#EXT-X-TARGETDURATION:${quick ? 1 : 2}\n#EXT-X-MEDIA-SEQUENCE:$from\n');
        for (var i = from; i < _next; i++) {
          final p = _pieces[i];
          if (p != null) s.write('#EXTINF:${p.$2.toStringAsFixed(4)},\n$i.aac\n');
        }
        if (_ended) s.write('#EXT-X-ENDLIST\n');
        r.write(s);
      } else {
        final p = _pieces[int.tryParse(path.replaceAll(RegExp(r'[^0-9]'), '')) ?? -1];
        if (p == null) {
          r.statusCode = 404;
        } else {
          r.headers.contentType = ContentType('audio', 'aac');
          r.headers.contentLength = p.$1.length;
          r.add(p.$1);
        }
      }
      await r.close();
    } catch (_) {}
  }
}
