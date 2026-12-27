import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show WidgetsBinding;
import 'package:http/http.dart' as http;
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'safe_prefs.dart';

import '../config.dart';
import 'day_stats.dart';
import 'progress.dart';

/// One thing to listen to: a recording of the channel, or a lesson.
class AudioItem {
  final String title, url, by, telegram;

  /// For a recording of the sheikh's site: «list key/id» (e.g. s6/698), so a
  /// moment of it can be shared as a link.
  final String ref;

  /// A recitation of the mushaf: its surah (from 1; 0 = not one), its verse when the file holds one verse alone,
  /// the place it begins at, and its end when only a piece of the file is wanted.
  final int surah, verse;
  final Duration from;
  final Duration? to;
  const AudioItem(this.title, this.url,
      {this.by = '', this.telegram = '', this.ref = '', this.surah = 0, this.verse = 0, this.from = Duration.zero, this.to});
  bool get isQuran => surah > 0;
  String get key => '${url.hashCode}';

  /// The live broadcast («live:») or the app's radio («radio:»): nothing to keep or to go back to.
  bool get isLive => url.startsWith('live:') || url.startsWith('radio:');

  /// The second copy of a recording of the sheikh's site, kept as a GitHub
  /// release file; played when the site's own file does not open.
  String? get copyUrl {
    final p = ref.split('/');
    if (p.length != 2 || p[0].isEmpty || p[1].isEmpty) return null;
    return 'https://github.com/${AppConfig.owner}/${AppConfig.repo}/releases/download/audio-${p[0]}/${p[0]}_${p[1]}.mp3';
  }
}

/// The one player of the whole app. It keeps playing when the reader goes to
/// another page, leaves the app or locks the phone (controls on the lock
/// screen and in the notifications), keeps each recording's place, the
/// chosen speed, and plays the next one by itself.
class AudioCenter extends ChangeNotifier {
  AudioCenter._();
  static final AudioCenter instance = AudioCenter._();

  /// Called once before the app starts (background playback on Android/iOS).
  static Future<void> init() async {
    try {
      await JustAudioBackground.init(
        androidNotificationChannelId: 'com.alemad.audio',
        androidNotificationChannelName: 'تسجيلات الشيخ',
        androidNotificationOngoing: true,
        androidStopForegroundOnPause: true,
      );
    } catch (_) {}
  }

  AudioPlayer? _p;
  AudioPlayer get player => _p ??= _make();

  AudioPlayer _make() {
    final p = AudioPlayer();
    p.playerStateStream.listen((s) {
      if (s.processingState == ProcessingState.completed) {
        final done = current;
        if (done != null && done.url.startsWith('cut:')) {
          notifyListeners();
          return;
        }
        if (done != null && done.isLive) {
          onLiveEnd?.call(done);
          return;
        }
        if (done != null && !done.isQuran) setHeard(done.key, true);
        _savePos(zero: true);
        _next();
      }
      notifyListeners();
    });
    return p;
  }

  List<AudioItem> queue = [];
  int index = -1;
  String? error;
  bool loading = false;
  double speed = 1.0;
  Timer? _saver;

  AudioItem? get current => index >= 0 && index < queue.length ? queue[index] : null;
  bool get playing => _p?.playing ?? false;
  bool get hasNext => index + 1 < queue.length;

  /// Asks Telegram for the playable link of a voice note (set by the recordings page).
  static Future<String?> Function(int id)? voiceLink;

  /// Where a live broadcast is heard now, and the second to begin at (set by the live service).
  static Future<(Uri, Duration)?> Function(AudioItem it)? liveLink;
  static void Function(AudioItem it)? onLiveEnd;

  /// Starts [items] at [start]; the next ones follow by themselves.
  Future<void> playQueue(List<AudioItem> items, int start) async {
    queue = List.of(items);
    index = start;
    await _load();
  }

  Future<void> play(AudioItem item) => playQueue([item], 0);

  Future<void> _load() async {
    final it = current;
    if (it == null) return;
    error = null;
    loading = true;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      speed = prefs.safeDouble('audio_speed') ?? 1.0;
      final local = it.isLive ? null : await _localFile(it);
      final tag = MediaItem(
          id: it.url, title: it.title, artist: it.by.isEmpty ? 'الشيخ سلمان بن صالح العماد' : it.by, album: 'سلمان العماد');
      if (it.isLive) {
        final at = await liveLink?.call(it);
        if (at == null) throw Exception('not on air');
        await player.setAudioSource(AudioSource.uri(at.$1, tag: tag), initialPosition: at.$2 > Duration.zero ? at.$2 : null);
      } else if (local != null) {
        await player.setAudioSource(AudioSource.file(local, tag: tag));
      } else {
        var url = it.url;
        if (url.startsWith('tg:')) {
          final link = await voiceLink?.call(int.parse(url.substring(3)));
          if (link == null) throw Exception('no link');
          url = link;
        }
        try {
          final src = AudioSource.uri(Uri.parse(url), tag: tag);
          await player.setAudioSource(it.to == null ? src : ClippingAudioSource(child: src, start: it.from, end: it.to, tag: tag));
        } catch (_) {
          final copy = it.copyUrl;
          if (copy == null) rethrow;
          await player.setAudioSource(AudioSource.uri(Uri.parse(copy), tag: tag));
        }
      }
      if (it.isQuran && it.to == null && it.from > Duration.zero) await player.seek(it.from);
      final pos = it.isLive || it.isQuran ? 0 : prefs.safeInt('audio_pos_${it.key}') ?? 0;
      if (pos > 3) await player.seek(Duration(seconds: pos - 2));
      await player.setSpeed(it.isLive ? 1 : speed);
      loading = false;
      notifyListeners();
      unawaited(player.play());
      Progress.listened();
      _saver?.cancel();
      _saver = Timer.periodic(const Duration(seconds: 10), (_) {
        _savePos();
        if (playing) {
          Progress.addListen(10);
          DayStats.I.listened(10);
        }
      });
    } catch (_) {
      loading = false;
      error = it.isLive ? 'تعذّر الوصول إلى البث، تأكد من الاتصال بالإنترنت' : 'تعذّر تشغيل التسجيل، تأكد من الاتصال بالإنترنت';
      notifyListeners();
    }
  }

  /// Pages now open that show the whole player themselves: the slim bar above is not drawn over them.
  static final own = ValueNotifier<int>(0);
  static void ownPage(bool open) => WidgetsBinding.instance.addPostFrameCallback((_) => own.value += open ? 1 : -1);

  /// The editor of a recording: pieces of files on the phone, heard one after another as they will be after the cutting.
  Future<void> playCut(AudioItem it, List<(String, Duration, Duration)> pieces, {int piece = 0, Duration at = Duration.zero, bool go = true}) async {
    _saver?.cancel();
    queue = [it];
    index = 0;
    error = null;
    final tag = MediaItem(id: it.url, title: it.title, artist: 'تحرير التسجيل', album: 'سلمان العماد');
    await player.setSpeed(1);
    await player.setAudioSource(
        // ignore: deprecated_member_use
        ConcatenatingAudioSource(children: [for (final p in pieces) ClippingAudioSource(child: AudioSource.uri(p.$1.startsWith('http') ? Uri.parse(p.$1) : Uri.file(p.$1)), start: p.$2, end: p.$3, tag: tag)]),
        initialIndex: piece,
        initialPosition: at);
    notifyListeners();
    if (go) unawaited(player.play());
  }

  Future<void> toggle() async {
    if (current == null) return;
    if (playing) {
      await player.pause();
      await _savePos();
    } else {
      unawaited(player.play());
    }
    notifyListeners();
  }

  // ---- Sleep timer (only when the listener chooses it)
  Timer? _sleep;
  DateTime? sleepAt;

  /// Stops playing after [minutes]; 0 cancels the timer.
  void setSleep(int minutes) {
    _sleep?.cancel();
    sleepAt = null;
    if (minutes > 0) {
      sleepAt = DateTime.now().add(Duration(minutes: minutes));
      _sleep = Timer(Duration(minutes: minutes), () async {
        sleepAt = null;
        if (playing) {
          await player.pause();
          await _savePos();
        }
        notifyListeners();
      });
    }
    notifyListeners();
  }

  /// Plays [item] from second [sec] (an audio bookmark).
  Future<void> playAt(AudioItem item, int sec) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('audio_pos_${item.key}', sec + 2);
    if (current?.url == item.url) {
      await player.seek(Duration(seconds: sec));
      if (!playing) unawaited(player.play());
      notifyListeners();
      return;
    }
    await play(item);
  }

  Future<void> seekBy(int seconds) async {
    final p = player.position + Duration(seconds: seconds);
    await player.seek(p.isNegative ? Duration.zero : p);
  }

  Future<void> nextSpeed() async {
    const speeds = [1.0, 1.25, 1.5, 2.0, 0.75];
    speed = speeds[(speeds.indexOf(speed) + 1) % speeds.length];
    await player.setSpeed(speed);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble('audio_speed', speed);
    notifyListeners();
  }

  Future<void> _next() async {
    if (!hasNext) {
      notifyListeners();
      return;
    }
    index++;
    await _load();
  }

  Future<void> next() => _next();

  Future<void> previous() async {
    if (index <= 0) return;
    await _savePos();
    index--;
    await _load();
  }

  /// Stops and hides the bar.
  Future<void> close() async {
    await _savePos();
    _saver?.cancel();
    try {
      await _p?.stop();
    } catch (_) {}
    queue = [];
    index = -1;
    notifyListeners();
  }

  Future<void> _savePos({bool zero = false}) async {
    final it = current;
    if (it == null || _p == null || it.isLive || it.isQuran) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt('audio_pos_${it.key}', zero ? 0 : _p!.position.inSeconds);
      // «أكمل الاستماع»: what was playing last, and where.
      if (!it.url.startsWith('tg:')) {
        await prefs.setString(
            'audio_last',
            jsonEncode({
              't': it.title,
              'u': it.url,
              'by': it.by,
              'pos': zero ? 0 : _p!.position.inSeconds,
              'dur': _p!.duration?.inSeconds ?? 0,
            }));
      }
    } catch (_) {}
  }

  /// The recording one stopped at, with the second, or null.
  static Future<(AudioItem, int, int)?> lastPlayed() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.safeString('audio_last');
      if (raw == null) return null;
      final m = jsonDecode(raw) as Map;
      final pos = (m['pos'] as num? ?? 0).toInt(), dur = (m['dur'] as num? ?? 0).toInt();
      if (pos < 20 || (dur > 0 && pos > dur - 20)) return null; // not begun, or finished
      return (AudioItem('${m['t']}', '${m['u']}', by: '${m['by'] ?? ''}'), pos, dur);
    } catch (_) {
      return null;
    }
  }

  // ------------------------------------------------------------ heard
  Set<String>? _heard;

  /// The recordings listened to the end (or marked so by hand).
  Future<Set<String>> heard() async {
    if (_heard != null) return _heard!;
    final prefs = await SharedPreferences.getInstance();
    return _heard = (prefs.safeStringList('audio_heard') ?? const []).toSet();
  }

  Future<void> setHeard(String key, bool on) async {
    final h = await heard();
    if (on ? !h.add(key) : !h.remove(key)) return;
    try {
      (await SharedPreferences.getInstance()).setStringList('audio_heard', h.toList());
    } catch (_) {}
    notifyListeners();
  }

  // ------------------------------------------------------------ offline
  static Future<String> _dir() async {
    final base = await getApplicationDocumentsDirectory();
    return '${base.path}/recordings';
  }

  Future<String?> _localFile(AudioItem it) async {
    if (kIsWeb) return null;
    try {
      final f = File('${await _dir()}/${it.key}.audio');
      return await f.exists() && await f.length() > 1000 ? f.path : null;
    } catch (_) {
      return null;
    }
  }

  Future<bool> isDownloaded(AudioItem it) async => await _localFile(it) != null;

  final Set<String> downloading = {};

  /// Keeps a recording on the phone, to listen without internet.
  Future<String?> download(AudioItem it) async {
    if (kIsWeb) return 'التنزيل في التطبيق فقط';
    if (downloading.contains(it.key)) return null;
    downloading.add(it.key);
    notifyListeners();
    try {
      var url = it.url;
      if (url.startsWith('tg:')) {
        url = await voiceLink?.call(int.parse(url.substring(3))) ?? '';
        if (url.isEmpty) throw Exception('no link');
      }
      final res = await http.get(Uri.parse(url)).timeout(const Duration(minutes: 5));
      if (res.statusCode != 200 || res.bodyBytes.length < 1000) throw Exception('bad');
      final dir = Directory(await _dir());
      if (!await dir.exists()) await dir.create(recursive: true);
      await File('${dir.path}/${it.key}.audio').writeAsBytes(res.bodyBytes);
      await _names((m) => m[it.key] = it.title);
      return null;
    } catch (_) {
      return 'تعذّر التنزيل، تأكد من الاتصال';
    } finally {
      downloading.remove(it.key);
      notifyListeners();
    }
  }

  Future<void> removeDownload(AudioItem it) => removeDownloadKey(it.key);

  Future<void> removeDownloadKey(String key) async {
    try {
      final f = File('${await _dir()}/$key.audio');
      if (await f.exists()) await f.delete();
      await _names((m) => m.remove(key));
    } catch (_) {}
    notifyListeners();
  }

  /// The titles of what was downloaded, by key (for the storage page).
  static Future<Map<String, dynamic>> _names([void Function(Map<String, dynamic>)? change]) async {
    final prefs = await SharedPreferences.getInstance();
    Map<String, dynamic> m = {};
    try {
      m = jsonDecode(prefs.safeString('audio_dl_names') ?? '{}') as Map<String, dynamic>;
    } catch (_) {}
    if (change != null) {
      change(m);
      await prefs.setString('audio_dl_names', jsonEncode(m));
    }
    return m;
  }

  /// Every recording kept on the phone: (key, title, size in bytes).
  Future<List<(String, String, int)>> downloads() async {
    if (kIsWeb) return const [];
    final out = <(String, String, int)>[];
    try {
      final dir = Directory(await _dir());
      if (!await dir.exists()) return out;
      final names = await _names();
      await for (final e in dir.list()) {
        if (e is! File || !e.path.endsWith('.audio')) continue;
        final key = e.uri.pathSegments.last.replaceAll('.audio', '');
        out.add((key, '${names[key] ?? 'تسجيل محفوظ'}', await e.length()));
      }
    } catch (_) {}
    return out;
  }
}
