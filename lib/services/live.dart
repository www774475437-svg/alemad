import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleState, WidgetsBinding;
import 'package:http/http.dart' as http;
import 'package:record/record.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'audio_center.dart';
import 'cloud.dart';
import 'lesson_search.dart' show LessonSearch;
import 'live_room.dart';
import 'live_ear_stub.dart' if (dart.library.io) 'live_ear_io.dart';

/// A broadcast that was kept. The staff also see what is not published yet, and what was cut from it.
class LiveRec {
  final String id, title, base, key, series, who;
  final DateTime at;
  final int secs;
  final bool pub, tele, hasText;

  /// «write» while its words are being written out, «done», «failed», or nothing.
  final String job;
  final double full;

  /// What is kept, in the order it is heard: from, to, and the recording it is from (empty: this one).
  final List<(double, double, String)>? keep;
  final List<double> marks;
  final DateTime? gone;

  /// Heard by anyone before it is published; when it ended; and whether it was a trial that nobody saw.
  final bool open, trial;

  /// The comments of the room are shown under it to everyone.
  final bool chat;
  final DateTime? end;

  /// How many came, the most at once, what was written and asked; and how many questions still wait.
  final Map? sum;
  final int left;

  /// The message about it in the channel: {sent, follow, end, auto}.
  final Map tg;
  LiveRec(Map m, this.base)
      : id = '${m['id']}',
        title = '${m['title'] ?? ''}'.trim().isEmpty ? 'بث الشيخ سلمان العماد' : '${m['title']}'.trim(),
        key = '${m['key'] ?? ''}',
        series = '${m['series'] ?? ''}',
        who = '${m['who'] ?? ''}',
        tele = (m['tele'] as num? ?? 0) > 0,
        hasText = m['text'] == true,
        job = '${m['job'] ?? ''}',
        marks = [for (final x in m['marks'] as List? ?? const []) (x as num).toDouble()],
        open = m['open'] == true,
        chat = m['chat'] == true,
        trial = m['trial'] == true,
        end = m['end'] is num ? DateTime.fromMillisecondsSinceEpoch((m['end'] as num).toInt()) : null,
        sum = m['sum'] as Map?,
        left = (m['left'] as num? ?? 0).toInt(),
        tg = m['tg'] as Map? ?? const {},
        gone = m['gone'] is num ? DateTime.fromMillisecondsSinceEpoch((m['gone'] as num).toInt()) : null,
        at = DateTime.fromMillisecondsSinceEpoch((m['at'] as num? ?? 0).toInt()),
        secs = (m['secs'] as num? ?? 0).toInt(),
        pub = m['pub'] != false,
        full = (m['full'] as num? ?? m['secs'] as num? ?? 0).toDouble(),
        keep = m['keep'] is List ? [for (final k in m['keep'] as List) ((k[0] as num).toDouble(), (k[1] as num).toDouble(), (k as List).length > 2 ? '${k[2]}' : '')] : null;

  String get url => '$base/live/rec/$id.m4a${pub || open || key.isEmpty ? '' : '?k=$key'}';

  /// The whole of it as it was said, before any cutting (staff only).
  String get fullUrl => '$base/live/rec/$id.m4a?k=$key&full=1';
  String get _k => key.isEmpty ? '' : '?k=$key';
  AudioItem get item => AudioItem(title, url, by: who.isEmpty ? 'الشيخ سلمان بن صالح العماد' : who);

  /// Its words with their times, and what was written in the room, both as they stand after the cutting (or, [whole], before it).
  Future<Map> text({bool whole = false}) => _get('text', whole);
  Future<Map> talk({bool whole = false}) => _get('talk', whole);
  Future<Map> _get(String what, bool whole) async {
    final r = await http.get(Uri.parse('$base/live/rec/$id/$what$_k${whole ? '&full=1' : ''}')).timeout(const Duration(seconds: 25));
    if (r.statusCode != 200) throw Exception('${r.statusCode}');
    return jsonDecode(utf8.decode(r.bodyBytes)) as Map;
  }
}

/// The broadcasts: hearing the one on now, those kept, and the radio.
class Live extends ChangeNotifier {
  Live._();
  static final I = Live._();

  static AudioItem get now => AudioItem(Cloud.instance.liveTitle.isEmpty ? 'البث المباشر' : Cloud.instance.liveTitle, 'live:', by: 'بث مباشر · الشيخ سلمان العماد');
  static AudioItem get radio => AudioItem('${Cloud.instance.radio['title'] ?? ''}'.trim().isEmpty ? 'إذاعة الشيخ' : '${Cloud.instance.radio['title']}', 'radio:', by: 'إذاعة الشيخ سلمان العماد');

  /// On air from the sheikh's phone.
  static bool get onAir => Cloud.instance.liveOn && Cloud.instance.liveSound && Cloud.instance.livePhase == 'on';
  static bool get radioOn => Cloud.instance.radio['on'] == true && radioItems.isNotEmpty;
  static List<Map> get radioItems => [
        for (final x in Cloud.instance.radio['items'] as List? ?? const [])
          if (x is Map && (x['d'] as num? ?? 0) > 0) x
      ];

  Timer? _look;
  void start() {
    AudioCenter.liveLink ??= _link;
    AudioCenter.onLiveEnd ??= _ended;
    AudioCenter.liveNext ??= (it) {
      final items = radioItems, at = _radioAt;
      return !it.url.startsWith('radio:') || at == null || items.length < 2 ? null : '${items[(at + 1) % items.length]['u']}';
    };
    _look ??= Timer.periodic(const Duration(seconds: 60), (_) {
      if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) peek();
    });
  }

  /// Asks the server itself whether a broadcast is on: what the phone remembers may be old.
  Future<Map?> peek() async {
    if (LiveMic.I.busy && LiveMic.I.trial) return null; // nobody else knows of it, the server says so too
    try {
      final b = await LessonSearch.base();
      if (b == null) return null;
      final r = await http.get(Uri.parse('$b/live/state')).timeout(const Duration(seconds: 10));
      if (r.statusCode != 200) return null;
      final j = jsonDecode(utf8.decode(r.bodyBytes)) as Map;
      Cloud.instance.liveIs(j);
      return j;
    } catch (_) {
      return null;
    }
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
      final items = radioItems, then = _radioThen;
      _radioThen = null;
      var at = radioNow();
      if (at == null) return null;
      // the clock may still stand at the last second of the one that has just ended
      if (then != null && then < items.length && at.$1 != then) at = (then, Duration.zero);
      _radioAt = at.$1;
      final u = '${items[at.$1]['u']}', kept = AudioCenter.readyFile(u);
      return (kept == null ? Uri.parse(u) : Uri.file(kept), at.$2);
    }
    final b = await LessonSearch.base();
    if (b == null) return null;
    final now = it.url == 'live:now';
    final u = await LiveEar.open('$b/live/listen?${now ? 'now=1' : 'd=${await RoomLink.device()}'}', quick: now);
    return u == null ? null : (u, Duration.zero);
  }

  /// Which of the radio's items is being heard, and which comes after it.
  int? _radioAt, _radioThen;

  /// The player reached an end: the radio goes on to its next one; the broadcast is asked for again while it lasts.
  Future<void> _ended(AudioItem it) async {
    final radio = it.url.startsWith('radio:'), n = radioItems.length;
    if (radio && _radioAt != null && n > 1) {
      _radioThen = (_radioAt! + 1) % n;
    } else {
      await Future<void>.delayed(const Duration(milliseconds: 900));
    }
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

  /// What was deleted and can still be brought back (staff).
  List<LiveRec> bin = const [];

  /// The series the broadcasts were put in, the newest first.
  List<String> get series => {for (final r in recs) if (r.series.isNotEmpty) r.series}.toList();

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
      bin = [for (final m in j['bin'] as List? ?? const []) LiveRec(m as Map, b)];
      used = (j['used'] as num? ?? 0).toInt();
      if (j['live'] is Map) Cloud.instance.liveIs(j['live'] as Map);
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

  /// Moves what was asked in a broadcast and not answered to «اسأل الشيخ». How many went, or null when it failed.
  Future<int?> leftToAsk(String id) async {
    try {
      final b = await LessonSearch.base();
      final r = await http.post(Uri.parse('$b/live/rec'), headers: await _auth(), body: jsonEncode({'id': id, 'ask': true})).timeout(const Duration(seconds: 25));
      if (r.statusCode != 200) return null;
      await load();
      return ((jsonDecode(r.body) as Map)['moved'] as num).toInt();
    } catch (_) {
      return null;
    }
  }

  /// What the message in the channel becomes when the broadcast ends: followed or left as it is, and in whose words.
  Future<bool> channelWords(String id, {bool? follow, String? end}) async {
    try {
      final b = await LessonSearch.base();
      final r = await http
          .post(Uri.parse('$b/live/tg'), headers: await _auth(), body: jsonEncode({'id': id, if (follow != null) 'follow': follow, if (end != null) 'end': end}))
          .timeout(const Duration(seconds: 15));
      return r.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  /// Whom the sheikh allowed to broadcast: [(e-mail, name)]. With [change] one is added or removed first.
  Future<List<(String, String)>?> speakers([Map<String, dynamic>? change]) async {
    try {
      final b = await LessonSearch.base(), u = Uri.parse('$b/live/speakers'), h = await _auth();
      final r = await (change == null ? http.get(u, headers: h) : http.post(u, headers: h, body: jsonEncode(change))).timeout(const Duration(seconds: 15));
      if (r.statusCode != 200) return null;
      return [for (final m in (jsonDecode(utf8.decode(r.bodyBytes)) as Map)['list'] as List? ?? const []) ('${m['email']}', '${m['name']}')];
    } catch (_) {
      return null;
    }
  }

  /// The one signed in is not of the staff, but the sheikh lets him broadcast.
  bool speaker = false;
  String? _asked;
  Future<void> amSpeaker() async {
    final u = Cloud.instance.user;
    if (u == null || Cloud.instance.isAdmin || _asked == u.uid) {
      if (u == null) speaker = false;
      return;
    }
    try {
      final b = await LessonSearch.base();
      final r = await http.get(Uri.parse('$b/live/speakers'), headers: {'authorization': 'Bearer ${await u.getIdToken()}'}).timeout(const Duration(seconds: 12));
      if (r.statusCode != 200) return;
      _asked = u.uid;
      speaker = (jsonDecode(utf8.decode(r.bodyBytes)) as Map)['me'] != null;
      notifyListeners();
    } catch (_) {}
  }
}

/// [wait]: the count before it begins. [muted]: on the air with the microphone shut. [other]: the word is with a listener.
enum MicState { off, starting, wait, on, muted, other, lost }

/// How the sheikh's voice is taken, the same for whoever speaks, so that one sound can follow another.
const _voice = RecordConfig(
  encoder: AudioEncoder.aacLc,
  bitRate: 64000,
  sampleRate: 44100,
  numChannels: 1,
  audioInterruption: AudioInterruptionMode.pauseResume,
);

/// The sheikh's own side: his voice goes out while he speaks. When the line drops nothing he says is lost:
/// it waits in the phone and goes as soon as the line is back. The broadcast itself ends only when he ends it.
class LiveMic extends ChangeNotifier {
  LiveMic._();
  static final I = LiveMic._();

  MicState state = MicState.off;
  String title = '', error = '';
  String? id;
  double level = 0;

  /// Goes on when the screen is locked or the app is left; otherwise the microphone shuts then.
  bool stay = false;

  /// Seen by nobody: he only tries how it goes.
  bool trial = false;
  bool get busy => state != MicState.off;
  bool get open => _rec != null;

  AudioRecorder? _rec;
  WebSocketChannel? _ws;
  StreamSubscription? _sound, _amp;
  final _wait = <(int, Uint8List)>[];
  final _box = BytesBuilder(copy: true);
  BytesBuilder? _aside;
  int _seq = 0, _try = 0;
  bool _open = false, _ending = false, _shut_ = false;
  Map<String, dynamic>? _room;
  Completer<Map?>? _hello, _bye;

  /// Begins a broadcast (or, with [back], returns to the one that is on). Null when it went well; «on:…» when another one is on.
  Future<String?> start(String name, {Map<String, dynamic> room = const {}, String? back}) async {
    if (busy) return null;
    if (kIsWeb) return 'ابدأ البث من التطبيق على الهاتف';
    if (Cloud.instance.user == null) return 'سجّل الدخول أولًا';
    title = name.trim();
    error = '';
    state = MicState.starting;
    _ending = false;
    _shut_ = back != null;
    _room = room;
    trial = room['trial'] == true;
    id = back;
    notifyListeners();
    try {
      final rec = AudioRecorder();
      final ok = await rec.hasPermission();
      await rec.dispose();
      if (!ok) return _fail('اسمح للتطبيق بالميكروفون من إعدادات الهاتف');
      await Live.I.stop();
      _hello = Completer();
      unawaited(_connect());
      final j = await _hello!.future.timeout(const Duration(seconds: 20), onTimeout: () => null);
      if (j == null) return _fail('تعذّر الوصول إلى خادم البث، تأكد من الاتصال');
      final e = j['error'];
      if (e == 'on') {
        await _fail('');
        return 'on:${j['id']}:${j['held'] == true ? 1 : 0}:${j['title'] ?? ''}';
      }
      if (e != null) return _fail(e == 'busy' ? 'هناك بث قائم الآن' : (e == 'ended' ? 'انتهى هذا البث' : 'لم يأذن الخادم لهذا الحساب بالبث'));
      RoomLink.I.open();
      final st = j['st'] as Map? ?? const {};
      title = '${st['title'] ?? title}';
      trial = st['trial'] == true;
      Cloud.instance.liveIs(st);
      if (st['phase'] == 'wait') {
        state = MicState.wait;
      } else if (back != null) {
        state = MicState.muted;
      } else {
        await _openMic();
      }
      notifyListeners();
      return null;
    } catch (e) {
      debugPrint('mic: $e');
      return _fail('تعذّر بدء البث');
    }
  }

  /// The count is over and he pressed: on the air.
  Future<void> begin() async {
    if (state != MicState.wait) return;
    RoomLink.I.say({'t': 'set', 'start': true});
    await Future<void>.delayed(const Duration(milliseconds: 250));
    await _openMic();
  }

  Future<void> _openMic() async {
    if (_rec != null) return;
    final rec = _rec = AudioRecorder();
    try {
      final stream = await rec.startStream(_voice);
      _sound = stream.listen(_heard);
      _amp = rec.onAmplitudeChanged(const Duration(milliseconds: 160)).listen((a) {
        level = ((a.current + 45) / 45).clamp(0.0, 1.0);
        notifyListeners();
      });
      _shut_ = false;
      state = _open ? MicState.on : MicState.lost;
      error = '';
    } catch (e) {
      debugPrint('mic open: $e');
      _rec = null;
      try {
        await rec.dispose();
      } catch (_) {}
      state = MicState.muted;
      error = 'تعذّر فتح الميكروفون، أغلق ما يستعمله ثم حاول';
    }
    notifyListeners();
  }

  Future<void> _closeMic() async {
    final rec = _rec;
    _rec = null;
    level = 0;
    if (rec == null) return;
    try {
      await rec.stop();
    } catch (_) {}
    await _sound?.cancel();
    await _amp?.cancel();
    _flush();
    try {
      await rec.dispose();
    } catch (_) {}
  }

  /// Shuts the microphone, or opens it. While it is shut the listeners see it, hear nothing, and nothing is kept.
  Future<void> mute([bool? on]) async {
    if (!busy || state == MicState.starting || state == MicState.wait) return;
    if (on ?? open) {
      _shut_ = true;
      state = MicState.muted;
      notifyListeners();
      await _closeMic();
      RoomLink.I.say({'t': 'set', 'muted': true});
    } else {
      RoomLink.I.say({'t': 'set', 'muted': false});
      await _openMic();
    }
  }

  /// The word was given to a listener, or came back: the phone's own microphone shuts, and he is heard here.
  Future<void> floor(bool given) async {
    if (!busy || state == MicState.wait) return;
    if (given && state != MicState.other) {
      state = MicState.other;
      notifyListeners();
      await _closeMic();
      await AudioCenter.instance.play(const AudioItem('المتكلم الآن', 'live:now', by: 'بث مباشر'));
    } else if (!given && state == MicState.other) {
      await Live.I.stop();
      state = MicState.muted;
      if (!_shut_) await _openMic();
      notifyListeners();
    }
  }

  /// The app was left or the screen locked.
  Future<void> away() async {
    if (!stay && open) await mute(true);
  }

  // ---- an answer spoken to one listener, that the others do not hear

  Future<bool> asideStart() async {
    if (_aside != null) return true;
    if (_rec == null) {
      final was = state, shut = _shut_;
      await _openMic();
      if (_rec == null) return false;
      state = was;
      _shut_ = shut;
      _reopen = false;
    } else {
      _flush();
      _reopen = true;
      RoomLink.I.say({'t': 'set', 'muted': true});
    }
    _aside = BytesBuilder(copy: true);
    notifyListeners();
    return true;
  }

  bool _reopen = false;
  bool get aside => _aside != null;
  Future<Uint8List> asideStop() async {
    final b = _aside?.takeBytes() ?? Uint8List(0);
    _aside = null;
    if (!_reopen) {
      final was = state;
      await _closeMic();
      state = was;
    } else {
      RoomLink.I.say({'t': 'set', 'muted': false});
    }
    notifyListeners();
    return b;
  }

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
      final ws = WebSocketChannel.connect(Uri.parse('${b.replaceFirst('http', 'ws')}/live/talk'));
      await ws.ready.timeout(const Duration(seconds: 12));
      _ws = ws;
      ws.stream.listen((m) => _say(ws, m), onDone: () => _lost(ws), onError: (_) => _lost(ws));
      ws.sink.add(jsonEncode({'token': token, 'title': title, 'id': id, if (id == null) 'room': _room}));
    } catch (_) {
      _again();
    }
  }

  void _say(WebSocketChannel ws, Object? m) {
    if (m is! String || ws != _ws) return;
    final j = jsonDecode(m) as Map;
    if (j['ok'] == true) {
      final seq = (j['seq'] as num).toInt();
      id = '${j['id']}';
      _open = true;
      _try = 0;
      _wait.removeWhere((x) => x.$1 <= seq);
      if (_seq < seq) _seq = seq;
      for (final x in _wait) {
        ws.sink.add(x.$2);
      }
      if (state == MicState.lost) state = open ? MicState.on : MicState.muted;
      if (!(_hello?.isCompleted ?? true)) _hello!.complete(j);
    } else if (j['error'] != null) {
      if (!(_hello?.isCompleted ?? true)) {
        _hello!.complete(j);
      } else {
        ended(); // it was ended from elsewhere while the line was down
      }
    } else if (j['ack'] != null) {
      final a = (j['ack'] as num).toInt();
      _wait.removeWhere((x) => x.$1 <= a);
    } else if (j.containsKey('ended')) {
      if (!(_bye?.isCompleted ?? true)) _bye!.complete(j['ended'] as Map? ?? {});
    }
    notifyListeners();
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
    if (_aside != null) {
      _aside!.add(b);
      return;
    }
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

  void rename(String name) {
    title = name.trim();
    RoomLink.I.say({'t': 'set', 'title': title});
    notifyListeners();
  }

  /// Ends it. What it gave back: the recording (id and seconds), or null when it was too short to keep.
  Future<Map?> end() async {
    _ending = true;
    await _closeMic();
    for (var i = 0; i < 24 && !_open; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
    Map? r;
    if (_open) {
      _bye = Completer();
      _ws?.sink.add('{"end":true}');
      r = await _bye!.future.timeout(const Duration(seconds: 12), onTimeout: () => null);
    }
    await _shut();
    RoomLink.I.close();
    // the server is asked, so that no phone of his still shows a broadcast that is over
    Cloud.instance.liveIs(const {'on': false});
    unawaited(Live.I.peek());
    notifyListeners();
    unawaited(Live.I.load());
    return r == null || r.isEmpty ? null : r;
  }

  /// The server says it is over (he ended it from another phone).
  void ended() {
    if (!busy || _ending) return;
    _shut().then((_) => notifyListeners());
  }

  Future<void> _shut() async {
    state = MicState.off;
    await _closeMic();
    final ws = _ws;
    _ws = null;
    try {
      await ws?.sink.close();
    } catch (_) {}
    _wait.clear();
    _box.clear();
    _aside = null;
    _open = false;
    id = null;
    level = 0;
    _seq = 0;
    _try = 0;
  }
}

/// A listener whom the sheikh let speak: his voice takes the place of the sheikh's until the word goes back.
class LiveGuest extends ChangeNotifier {
  LiveGuest._();
  static final I = LiveGuest._();
  AudioRecorder? _rec;
  WebSocketChannel? _ws;
  StreamSubscription? _sound, _amp;
  double level = 0;
  bool get on => _rec != null;

  Future<String?> start() async {
    if (on || kIsWeb) return kIsWeb ? 'الكلام مع الشيخ من التطبيق على الهاتف' : null;
    final rec = AudioRecorder();
    try {
      if (!await rec.hasPermission()) return 'اسمح للتطبيق بالميكروفون من إعدادات الهاتف';
      await Live.I.stop();
      final b = await LessonSearch.base(), token = await Cloud.instance.user?.getIdToken();
      if (b == null || token == null) return 'تعذّر الاتصال';
      final ws = _ws = WebSocketChannel.connect(Uri.parse('${b.replaceFirst('http', 'ws')}/live/talk'));
      await ws.ready.timeout(const Duration(seconds: 12));
      final hello = Completer<bool>();
      ws.stream.listen((m) {
        if (m is String && !hello.isCompleted) hello.complete((jsonDecode(m) as Map)['ok'] == true);
      }, onDone: () {
        if (!hello.isCompleted) hello.complete(false);
        stop();
      }, onError: (_) => stop());
      ws.sink.add(jsonEncode({'token': token, 'guest': true}));
      if (!await hello.future.timeout(const Duration(seconds: 12), onTimeout: () => false)) return 'انتهى الإذن بالكلام';
      _rec = rec;
      final box = BytesBuilder(copy: true);
      _sound = (await rec.startStream(_voice)).listen((x) {
        box.add(x);
        if (box.length < 1700) return;
        final d = box.takeBytes();
        ws.sink.add(Uint8List(d.length + 4)..setAll(4, d));
      });
      _amp = rec.onAmplitudeChanged(const Duration(milliseconds: 160)).listen((a) {
        level = ((a.current + 45) / 45).clamp(0.0, 1.0);
        notifyListeners();
      });
      notifyListeners();
      return null;
    } catch (e) {
      debugPrint('guest: $e');
      await stop();
      return 'تعذّر فتح الميكروفون';
    }
  }

  /// He finished, or the sheikh took the word back: he listens again.
  Future<void> stop() async {
    final rec = _rec, ws = _ws;
    _rec = null;
    _ws = null;
    if (rec == null && ws == null) return;
    level = 0;
    notifyListeners();
    try {
      await rec?.stop();
      await _sound?.cancel();
      await _amp?.cancel();
      await rec?.dispose();
      await ws?.sink.close();
    } catch (_) {}
    if (rec != null && Live.onAir) await Live.I.listen(Live.now);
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
