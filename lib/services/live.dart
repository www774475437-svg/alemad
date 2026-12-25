import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:record/record.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'audio_center.dart';
import 'cloud.dart';
import 'lesson_search.dart' show LessonSearch;
import 'live_ear_stub.dart' if (dart.library.io) 'live_ear_io.dart';

/// A broadcast that was kept. The staff also see what is not published yet, and what was cut from it.
class LiveRec {
  final String id, title, base, key;
  final DateTime at;
  final int secs;
  final bool pub;
  final double full;
  final List<(double, double)>? keep;
  LiveRec(Map m, this.base)
      : id = '${m['id']}',
        title = '${m['title'] ?? ''}'.trim().isEmpty ? 'بث الشيخ سلمان العماد' : '${m['title']}'.trim(),
        key = '${m['key'] ?? ''}',
        at = DateTime.fromMillisecondsSinceEpoch((m['at'] as num? ?? 0).toInt()),
        secs = (m['secs'] as num? ?? 0).toInt(),
        pub = m['pub'] != false,
        full = (m['full'] as num? ?? m['secs'] as num? ?? 0).toDouble(),
        keep = m['keep'] is List ? [for (final k in m['keep'] as List) ((k[0] as num).toDouble(), (k[1] as num).toDouble())] : null;

  String get url => '$base/live/rec/$id.m4a${pub || key.isEmpty ? '' : '?k=$key'}';

  /// The whole of it as it was said, before any cutting (staff only).
  String get fullUrl => '$base/live/rec/$id.m4a?k=$key&full=1';
  AudioItem get item => AudioItem(title, url, by: 'الشيخ سلمان بن صالح العماد');
}

/// The broadcasts: hearing the one on now, those kept, and the radio.
class Live extends ChangeNotifier {
  Live._();
  static final I = Live._();

  static AudioItem get now => AudioItem(Cloud.instance.liveTitle.isEmpty ? 'البث المباشر' : Cloud.instance.liveTitle, 'live:', by: 'بث مباشر · الشيخ سلمان العماد');
  static AudioItem get radio => AudioItem('${Cloud.instance.radio['title'] ?? ''}'.trim().isEmpty ? 'إذاعة الشيخ' : '${Cloud.instance.radio['title']}', 'radio:', by: 'إذاعة الشيخ سلمان العماد');

  /// On air from the sheikh's phone.
  static bool get onAir => Cloud.instance.liveOn && Cloud.instance.liveSound;
  static bool get radioOn => Cloud.instance.radio['on'] == true && radioItems.isNotEmpty;
  static List<Map> get radioItems => [
        for (final x in Cloud.instance.radio['items'] as List? ?? const [])
          if (x is Map && (x['d'] as num? ?? 0) > 0) x
      ];

  void start() {
    AudioCenter.liveLink ??= _link;
    AudioCenter.onLiveEnd ??= _ended;
  }

  /// What the radio plays at this moment, and how far into it: the same for everyone, by the clock.
  static (int, Duration)? radioNow([DateTime? when]) {
    final items = radioItems;
    if (!radioOn) return null;
    final total = items.fold<double>(0, (a, x) => a + (x['d'] as num));
    var t = ((when ?? DateTime.now()).millisecondsSinceEpoch - (Cloud.instance.radio['at'] as num? ?? 0)) / 1000 % total;
    for (var i = 0; i < items.length; i++) {
      final d = (items[i]['d'] as num).toDouble();
      if (t < d) return (i, Duration(milliseconds: (t * 1000).round()));
      t -= d;
    }
    return (0, Duration.zero);
  }

  Future<(Uri, Duration)?> _link(AudioItem it) async {
    if (it.url.startsWith('radio:')) {
      final at = radioNow();
      return at == null ? null : (Uri.parse('${radioItems[at.$1]['u']}'), at.$2);
    }
    final b = await LessonSearch.base();
    if (b == null) return null;
    final u = await LiveEar.open('$b/live/listen');
    return u == null ? null : (u, Duration.zero);
  }

  /// The player reached an end: the radio goes on to its next one; the broadcast is asked for again while it lasts.
  Future<void> _ended(AudioItem it) async {
    await Future<void>.delayed(const Duration(milliseconds: 900));
    final a = AudioCenter.instance;
    if (a.current?.url != it.url) return;
    if (it.url.startsWith('radio:') ? radioOn : onAir) {
      await a.play(it);
    } else {
      await a.close();
      await LiveEar.close();
    }
  }

  Future<void> listen(AudioItem it) async {
    start();
    final a = AudioCenter.instance;
    if (a.current?.url == it.url && a.error == null) {
      // a broadcast is never «paused»: coming back to it means what is said now
      a.playing ? await stop() : await a.play(it);
    } else {
      await a.play(it);
    }
  }

  Future<void> stop() async {
    await AudioCenter.instance.close();
    await LiveEar.close();
  }

  // ------------------------------------------------------------ what was kept

  List<LiveRec> recs = const [];
  bool loaded = false, failed = false;
  int used = 0;

  static Future<Map<String, String>> _auth() async {
    final u = Cloud.instance.user;
    if (u == null || !Cloud.instance.isAdmin) return const {};
    return {'authorization': 'Bearer ${await u.getIdToken()}'};
  }

  Future<void> load() async {
    try {
      final b = await LessonSearch.base();
      if (b == null) throw Exception('no address');
      final r = await http.get(Uri.parse('$b/live/list'), headers: await _auth()).timeout(const Duration(seconds: 15));
      final j = jsonDecode(utf8.decode(r.bodyBytes)) as Map;
      recs = [for (final m in j['items'] as List? ?? const []) LiveRec(m as Map, b)];
      used = (j['used'] as num? ?? 0).toInt();
      failed = false;
    } catch (_) {
      failed = true;
    }
    loaded = true;
    notifyListeners();
  }

  /// Changes a kept broadcast: its title, what is kept of it, published or not, or deletes it. Null when done.
  Future<String?> edit(String id, Map<String, dynamic> change) async {
    try {
      final b = await LessonSearch.base();
      final r = await http
          .post(Uri.parse('$b/live/rec'), headers: await _auth(), body: jsonEncode({'id': id, ...change}))
          .timeout(const Duration(seconds: 20));
      if (r.statusCode != 200) return r.statusCode == 403 ? 'هذا للشيخ ومن يأذن له' : 'تعذّر الحفظ';
      await load();
      return null;
    } catch (_) {
      return 'تعذّر الاتصال بالخادم';
    }
  }
}

enum MicState { off, starting, on, paused, lost }

/// The sheikh's own side: his voice goes out while he speaks. When the line drops nothing he says is lost:
/// it waits in the phone and goes as soon as the line is back.
class LiveMic extends ChangeNotifier {
  LiveMic._();
  static final I = LiveMic._();

  MicState state = MicState.off;
  String title = '', error = '';
  String? id;
  DateTime? since;
  int ears = 0;
  double level = 0;
  bool get busy => state != MicState.off;

  AudioRecorder? _rec;
  WebSocketChannel? _ws;
  StreamSubscription? _sound, _amp;
  final _wait = <(int, Uint8List)>[];
  final _box = BytesBuilder(copy: true);
  int _seq = 0, _try = 0, _told = -1;
  bool _open = false, _ending = false;
  Timer? _beat;
  Completer<Map?>? _hello, _bye;

  Future<String?> start(String name) async {
    if (busy) return null;
    if (kIsWeb) return 'ابدأ البث من التطبيق على الهاتف';
    if (Cloud.instance.user == null || !Cloud.instance.isAdmin) return 'هذا للشيخ ومن يأذن له';
    title = name.trim();
    error = '';
    state = MicState.starting;
    _ending = false;
    notifyListeners();
    try {
      final rec = _rec = AudioRecorder();
      if (!await rec.hasPermission()) return _fail('اسمح للتطبيق بالميكروفون من إعدادات الهاتف');
      await Live.I.stop();
      _hello = Completer();
      unawaited(_connect());
      final j = await _hello!.future.timeout(const Duration(seconds: 20), onTimeout: () => null);
      if (j == null) return _fail('تعذّر الوصول إلى خادم البث، تأكد من الاتصال');
      if (j['error'] != null) return _fail(j['error'] == 'busy' ? 'هناك بث قائم الآن من هاتف آخر' : 'لم يأذن الخادم لهذا الحساب بالبث');
      final stream = await rec.startStream(const RecordConfig(
        encoder: AudioEncoder.aacLc,
        bitRate: 64000,
        sampleRate: 44100,
        numChannels: 1,
        audioInterruption: AudioInterruptionMode.pauseResume,
      ));
      _sound = stream.listen(_heard);
      _amp = rec.onAmplitudeChanged(const Duration(milliseconds: 160)).listen((a) {
        level = ((a.current + 45) / 45).clamp(0.0, 1.0);
        notifyListeners();
      });
      state = MicState.on;
      final err = await Cloud.instance.setConfig('live', _card(true), 'بدء بث مباشر');
      if (err != null) error = 'البث يعمل، لكن تعذّر إظهاره للناس: $err';
      _beat = Timer.periodic(const Duration(seconds: 45), (_) {
        if (_told != ears) Cloud.instance.liveCount(_told = ears);
      });
      notifyListeners();
      return null;
    } catch (e) {
      debugPrint('mic: $e');
      return _fail('تعذّر بدء البث');
    }
  }

  Map<String, dynamic> _card(bool on) => {
        'on': on,
        'sound': true,
        'title': title,
        'room': '${since?.millisecondsSinceEpoch ?? DateTime.now().millisecondsSinceEpoch}',
        'url': '',
        'n': ears,
        'talk': Cloud.instance.liveTalk,
      };

  Future<String> _fail(String why) async {
    await _shut();
    error = why;
    notifyListeners();
    return why;
  }

  Future<void> _connect() async {
    if (_ending && _wait.isEmpty) return;
    try {
      final b = await LessonSearch.base();
      final token = await Cloud.instance.user?.getIdToken();
      if (b == null || token == null) throw Exception('no way');
      final ws = WebSocketChannel.connect(Uri.parse('${b.replaceFirst('https', 'wss')}/live/talk'));
      await ws.ready.timeout(const Duration(seconds: 12));
      _ws = ws;
      ws.stream.listen((m) => _say(ws, m), onDone: () => _lost(ws), onError: (_) => _lost(ws));
      ws.sink.add(jsonEncode({'token': token, 'title': title, 'id': id}));
    } catch (_) {
      _again();
    }
  }

  void _say(WebSocketChannel ws, Object? m) {
    if (m is! String || ws != _ws) return;
    final j = jsonDecode(m) as Map;
    if (j['ok'] == true) {
      final seq = (j['seq'] as num).toInt();
      if (id != null && id != '${j['id']}') seqFrom(seq); // the server had closed the old one: a new recording began
      id = '${j['id']}';
      since ??= DateTime.fromMillisecondsSinceEpoch((j['since'] as num).toInt());
      _open = true;
      _try = 0;
      _wait.removeWhere((x) => x.$1 <= seq);
      if (_seq < seq) _seq = seq;
      for (final x in _wait) {
        ws.sink.add(x.$2);
      }
      if (state == MicState.lost) state = MicState.on;
      if (!(_hello?.isCompleted ?? true)) _hello!.complete(j);
    } else if (j['error'] != null) {
      if (!(_hello?.isCompleted ?? true)) _hello!.complete(j);
    } else if (j['ack'] != null) {
      final a = (j['ack'] as num).toInt();
      _wait.removeWhere((x) => x.$1 <= a);
    } else if (j.containsKey('ended')) {
      if (!(_bye?.isCompleted ?? true)) _bye!.complete(j['ended'] as Map? ?? {});
    }
    if (j['n'] != null) ears = (j['n'] as num).toInt();
    notifyListeners();
  }

  /// What still waits is numbered again after [seq].
  void seqFrom(int seq) {
    final left = [for (final x in _wait) x.$2];
    _wait.clear();
    _seq = seq;
    for (final d in left) {
      ByteData.sublistView(d).setUint32(0, ++_seq);
      _wait.add((_seq, d));
    }
  }

  void _lost(WebSocketChannel ws) {
    if (ws != _ws) return;
    _open = false;
    _ws = null;
    if (!busy) return;
    if (state == MicState.on) state = MicState.lost;
    notifyListeners();
    _again();
  }

  void _again() {
    if (!busy || (_hello != null && !_hello!.isCompleted && _try > 2)) return;
    _try++;
    Future.delayed(Duration(milliseconds: 600 * (_try > 8 ? 8 : _try)), () {
      if (busy && _ws == null) _connect();
    });
  }

  void _heard(Uint8List b) {
    _box.add(b);
    if (_box.length < 3400) return; // a little under half a second in each message
    _flush();
  }

  void _flush() {
    if (_box.isEmpty) return;
    final b = _box.takeBytes();
    final d = Uint8List(b.length + 4)..setAll(4, b);
    ByteData.sublistView(d).setUint32(0, ++_seq);
    _wait.add((_seq, d));
    // an hour and a half without a line at all: the oldest gives way
    while (_wait.length > 13000) {
      _wait.removeAt(0);
    }
    if (_open) _ws?.sink.add(d);
  }

  Future<void> pause() async {
    if (state == MicState.paused) {
      await _rec?.resume();
      state = _open ? MicState.on : MicState.lost;
    } else {
      await _rec?.pause();
      level = 0;
      state = MicState.paused;
    }
    notifyListeners();
  }

  void rename(String name) {
    title = name.trim();
    _ws?.sink.add(jsonEncode({'title': title}));
    Cloud.instance.setConfig('live', _card(true), 'تعديل عنوان البث');
    notifyListeners();
  }

  /// Ends it. What it gave back: the recording (id and seconds), or null when it was too short to keep.
  Future<Map?> end() async {
    _ending = true;
    try {
      await _rec?.stop();
    } catch (_) {}
    await _sound?.cancel();
    _flush();
    for (var i = 0; i < 24 && !_open; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
    Map? r;
    if (_open) {
      _bye = Completer();
      _ws?.sink.add('{"end":true}');
      r = await _bye!.future.timeout(const Duration(seconds: 12), onTimeout: () => null);
    }
    await Cloud.instance.setConfig('live', _card(false), 'إنهاء البث المباشر');
    await _shut();
    notifyListeners();
    unawaited(Live.I.load());
    return r == null || r.isEmpty ? null : r;
  }

  Future<void> _shut() async {
    state = MicState.off;
    _beat?.cancel();
    await _amp?.cancel();
    await _sound?.cancel();
    try {
      await _rec?.dispose();
    } catch (_) {}
    _rec = null;
    final ws = _ws;
    _ws = null;
    try {
      await ws?.sink.close();
    } catch (_) {}
    _wait.clear();
    _box.clear();
    _open = false;
    id = null;
    since = null;
    ears = 0;
    level = 0;
    _seq = 0;
    _try = 0;
    _told = -1;
  }
}

/// How long an mp3 is, from its first bytes and its size, without loading it.
Future<double?> mp3Seconds(String url) async {
  try {
    final r = await http.get(Uri.parse(url), headers: {'range': 'bytes=0-131071'}).timeout(const Duration(seconds: 20));
    final size = int.tryParse((r.headers['content-range'] ?? '').split('/').last) ?? int.tryParse(r.headers['content-length'] ?? '') ?? r.bodyBytes.length;
    final b = r.bodyBytes;
    var i = 0;
    if (b.length > 10 && b[0] == 0x49 && b[1] == 0x44 && b[2] == 0x33) {
      i = 10 + ((b[6] & 127) << 21 | (b[7] & 127) << 14 | (b[8] & 127) << 7 | (b[9] & 127));
      if (i > b.length - 400) return size / 8000; // a large picture at the head: 64 kbit as a guess
    }
    const v1 = [0, 32, 40, 48, 56, 64, 80, 96, 112, 128, 160, 192, 224, 256, 320], v2 = [0, 8, 16, 24, 32, 40, 48, 56, 64, 80, 96, 112, 128, 144, 160];
    const rates = [44100, 48000, 32000];
    for (final start = i; i < b.length - 200; i++) {
      if (b[i] != 0xff || (b[i + 1] & 0xe6) != 0xe2) continue; // layer three
      final ver = (b[i + 1] >> 3) & 3, br = b[i + 2] >> 4, sr = (b[i + 2] >> 2) & 3;
      if (ver == 1 || br == 0 || br == 15 || sr == 3) continue;
      final rate = rates[sr] ~/ (ver == 3 ? 1 : (ver == 2 ? 2 : 4)), per = ver == 3 ? 1152 : 576;
      final kbit = (ver == 3 ? v1 : v2)[br];
      final mono = (b[i + 3] >> 6) == 3;
      final x = i + 4 + (ver == 3 ? (mono ? 17 : 32) : (mono ? 9 : 17));
      final tag = String.fromCharCodes(b.sublist(x, x + 4));
      if ((tag == 'Xing' || tag == 'Info') && b[x + 7] & 1 == 1) {
        return ByteData.sublistView(b).getUint32(x + 8) * per / rate;
      }
      return (size - start) / (kbit * 125);
    }
  } catch (_) {}
  return null;
}
