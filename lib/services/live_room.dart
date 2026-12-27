import 'dart:async';
import 'dart:convert';
import 'dart:math' show Random;
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'cloud.dart';
import 'lesson_search.dart' show LessonSearch;
import 'live.dart';
import 'safe_prefs.dart';

/// One thing written in the room.
class RoomMsg {
  final int id;
  final DateTime at;
  final double off;
  final String name, text, uid, dest, clip;

  /// Only the sheikh sees it; or it is a private answer of his.
  final bool alone, private, sheikh, mine, question;
  final double? done;
  final int? re;
  final int reports;
  RoomMsg(Map m)
      : id = (m['id'] as num).toInt(),
        at = DateTime.fromMillisecondsSinceEpoch((m['at'] as num? ?? 0).toInt()),
        off = (m['off'] as num? ?? 0).toDouble(),
        name = '${m['name'] ?? 'متابع'}',
        text = '${m['text'] ?? ''}',
        uid = '${m['uid'] ?? ''}',
        dest = '${m['dest'] ?? ''}',
        clip = '${m['clip'] ?? ''}',
        alone = m['vis'] == 'host',
        private = m['vis'] == 'one',
        sheikh = m['sheikh'] == 1,
        mine = m['mine'] == 1,
        question = m['q'] == 1,
        done = (m['done'] as num?)?.toDouble(),
        re = (m['re'] as num?)?.toInt(),
        reports = (m['rep'] as num? ?? 0).toInt();
}

/// Who is listening, as the sheikh sees them.
class RoomPerson {
  final String uid, name;
  final bool hand, mod, out;
  RoomPerson(Map m)
      : uid = '${m['uid']}',
        name = '${m['name']}',
        hand = (m['hand'] as num? ?? 0) > 0,
        mod = m['mod'] == true,
        out = m['out'] == true;
}

/// The room of the broadcast: what is written, who came in, who raised his hand, and how it stands now.
/// One line to the server for the whole app; it is kept open while a page of the room is.
class RoomLink extends ChangeNotifier {
  RoomLink._();
  static final I = RoomLink._();

  Map st = const {};
  List<RoomMsg> msgs = [];
  List<RoomPerson> people = const [];
  int guests = 0;
  bool boss = false, mod = false, out = false, hand = false, floor = false, linked = false;
  List<double> marks = const [];

  /// The last one who came in, and what the server refused.
  final joined = ValueNotifier<String>('');
  final refused = ValueNotifier<(int, String)>((0, ''));

  /// The recording's id when a broadcast of his ended.
  String? endedId;
  bool ended = false;

  WebSocketChannel? _ws;
  int _users = 0, _try = 0;
  bool _want = false;
  String? _as;

  String get phase => '${st['phase'] ?? 'on'}';
  String get talk => '${st['talk'] ?? 'all'}';
  String get mode => '${st['mode'] ?? 'dars'}';
  String get floorName => '${st['floor'] ?? ''}';
  bool get hands => st['hands'] != false;
  bool get muted => st['muted'] == true;
  bool get away => st['away'] == true;
  int get n => (st['n'] as num? ?? 0).toInt();

  /// All who came in since it began.
  int get came => (st['came'] as num? ?? 0).toInt() > n ? (st['came'] as num).toInt() : n;
  DateTime get since => DateTime.fromMillisecondsSinceEpoch((st['since'] as num? ?? 0).toInt() + _skew);
  DateTime get begin => DateTime.fromMillisecondsSinceEpoch((st['begin'] as num? ?? 0).toInt() + _skew);
  int _skew = 0; // this phone's clock less the server's
  List<RoomMsg> get questions => [for (final m in msgs) if (m.question) m]..sort((a, b) => (a.done == null ? 0 : 1) != (b.done == null ? 0 : 1) ? (a.done == null ? -1 : 1) : a.id - b.id);
  int get handCount => people.where((p) => p.hand).length;

  /// A page of the room opened (each [enter] needs its [leave]).
  void enter() {
    _users++;
    open();
  }

  void leave() {
    _users--;
    if (_users <= 0 && !LiveMic.I.busy && !LiveGuest.I.on) close();
  }

  void open() {
    if (_want && _ws != null) return;
    if (!_want) {
      msgs = [];
      people = const [];
      marks = const [];
      ended = false;
      endedId = null;
      hand = floor = out = mod = boss = false;
      _try = 0;
    }
    _want = true;
    if (!_who) {
      _who = true;
      Cloud.instance.addListener(_changed);
    }
    _connect();
  }

  bool _who = false;

  /// Signing in while in the room: he comes in again under his name.
  void _changed() {
    if (!_want || _ws == null || _as == (Cloud.instance.user?.uid ?? '')) return;
    final w = _ws;
    _ws = null;
    w?.sink.close();
    _connect();
  }

  void close() {
    _want = false;
    linked = false;
    final w = _ws;
    _ws = null;
    try {
      w?.sink.close();
    } catch (_) {}
    st = const {};
  }

  bool _busy = false;
  Future<void> _connect() async {
    if (_busy || !_want) return;
    _busy = true;
    try {
      final b = await LessonSearch.base(), u = Cloud.instance.user;
      final token = await u?.getIdToken();
      final ws = WebSocketChannel.connect(Uri.parse('${b!.replaceFirst('http', 'ws')}/live/room'));
      await ws.ready.timeout(const Duration(seconds: 12));
      if (!_want) {
        await ws.sink.close();
        return;
      }
      _ws = ws;
      _as = u?.uid ?? '';
      ws.stream.listen((m) => _hear(ws, m), onDone: () => _lost(ws), onError: (_) => _lost(ws));
      ws.sink.add(jsonEncode({'t': 'hi', 'token': token, 'name': Cloud.instance.nameToShow, 'quiet': _try > 0, 'd': await device()}));
    } catch (_) {
      _later();
    } finally {
      _busy = false;
    }
  }

  void _lost(WebSocketChannel ws) {
    if (ws != _ws) return;
    _ws = null;
    linked = false;
    notifyListeners();
    _later();
  }

  void _later() {
    if (!_want) return;
    _try++;
    Future.delayed(Duration(milliseconds: 700 * (_try > 8 ? 8 : _try)), () {
      if (_want && _ws == null) _connect();
    });
  }

  void say(Map<String, dynamic> m) => _ws?.sink.add(jsonEncode(m));

  void _set(Map x) {
    st = x;
    final now = (x['now'] as num?)?.toInt();
    if (now != null) _skew = DateTime.now().millisecondsSinceEpoch - now;
    Cloud.instance.liveIs(x);
    if (boss) LiveMic.I.floor(floorName.isNotEmpty);
  }

  void _hear(WebSocketChannel ws, Object? raw) {
    if (raw is! String || ws != _ws) return;
    final j = jsonDecode(raw) as Map;
    switch (j['t']) {
      case 'hi':
        linked = true;
        _try = 0;
        boss = j['boss'] == true;
        mod = j['mod'] == true;
        out = j['out'] == true;
        msgs = [for (final m in j['msgs'] as List? ?? const []) RoomMsg(m as Map)];
        marks = [for (final x in j['marks'] as List? ?? const []) (x as num).toDouble()];
        _set(j['st'] as Map);
        if (hand) say({'t': 'hand', 'on': true});
      case 'st':
        final was = phase;
        _set(j);
        if (was == 'wait' && phase == 'on' && !boss) onStart?.call();
      case 'n':
        st = {...st, 'n': j['n'], if (j['came'] != null) 'came': j['came']};
        Cloud.instance.liveIs(st);
      case 'm':
        final m = RoomMsg(j['m'] as Map), i = msgs.indexWhere((x) => x.id == m.id);
        i < 0 ? msgs.add(m) : msgs[i] = m;
        if (msgs.length > 600) msgs.removeAt(0);
      case 'del':
        msgs.removeWhere((x) => x.id == j['id']);
      case 'in':
        joined.value = '';
        joined.value = '${j['name']}';
      case 'who':
        people = [for (final p in j['list'] as List) RoomPerson(p as Map)];
        guests = (j['guests'] as num? ?? 0).toInt();
      case 'marks':
        marks = [for (final x in j['list'] as List) (x as num).toDouble()];
      case 'you':
        if (j['mod'] is bool) mod = j['mod'] == true;
        if (j['out'] is bool) out = j['out'] == true;
        if (j['floor'] is bool) {
          floor = j['floor'] == true;
          hand = false;
          if (!floor) LiveGuest.I.stop();
        }
      case 'no':
        refused.value = (refused.value.$1 + 1, '${j['why']}');
      case 'end':
        ended = true;
        endedId = j['id'] as String?;
        final mine = boss;
        close();
        ended = true;
        Cloud.instance.liveIs(const {'on': false});
        LiveGuest.I.stop();
        if (mine) LiveMic.I.ended();
        Live.I.load();
    }
    notifyListeners();
  }

  /// The count ended and the sheikh began: whoever waits in the room hears him at once.
  VoidCallback? onStart;

  void setHand(bool on) {
    hand = on;
    say({'t': 'hand', 'on': on});
    notifyListeners();
  }

  /// Sends a page to show the listeners ([what] «photo»), or an answer spoken to one of them. The id of what was sent, or null.
  Future<String?> put(String what, Uint8List data) async {
    try {
      final b = await LessonSearch.base();
      final r = await http.post(Uri.parse('$b/live/put?what=$what'), headers: {'authorization': 'Bearer ${await Cloud.instance.user?.getIdToken()}'}, body: data).timeout(const Duration(seconds: 40));
      return r.statusCode == 200 ? '${(jsonDecode(r.body) as Map)['id']}' : null;
    } catch (_) {
      return null;
    }
  }

  /// A number of this phone, made once, so that one listener is counted once.
  static Future<String> device() async {
    final p = await SharedPreferences.getInstance();
    var d = p.safeString('liveDevice') ?? '';
    if (d.isEmpty) {
      final r = Random.secure();
      d = [for (var i = 0; i < 16; i++) r.nextInt(36).toRadixString(36)].join();
      await p.setString('liveDevice', d);
    }
    return d;
  }

  static Future<String> link(String id, String kind) async => '${await LessonSearch.base()}/live/got/$id.$kind';
}
