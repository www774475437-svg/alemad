import 'dart:convert';

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart' hide Icon;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/safe_prefs.dart';

import '../config.dart';
import '../data/models.dart';
import '../data/repository.dart' show normalizeArabic, Repository;
import '../services/audio_center.dart';
import '../services/cloud.dart';
import 'content_screens.dart';
import 'live_room.dart' show LiveRoomScreen;
import 'transcript_screen.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../ui/kit.dart' hide kTones;
import '../ui/sf.dart';

bool _isAudioFile(String url) =>
    RegExp(r'\.(mp3|m4a|aac|ogg|oga|opus|wav)(\?|$)', caseSensitive: false).hasMatch(url);

/// The sheikh's recorded lessons. Staff add them (title + link); direct
/// audio files play inside the app and resume where the listener stopped.
class AudioLibraryScreen extends StatelessWidget {
  const AudioLibraryScreen({super.key});

  Future<void> _edit(BuildContext context, {int? index}) async {
    final cloud = Cloud.instance;
    final old = index == null ? null : cloud.lessons[index];
    final title = TextEditingController(text: old?.title ?? '');
    final url = TextEditingController(text: old?.url ?? '');
    final group = TextEditingController(text: old?.group ?? '');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(old == null ? 'درس جديد' : 'تعديل الدرس'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: title, decoration: const InputDecoration(labelText: 'العنوان')),
              TextField(controller: group, decoration: const InputDecoration(labelText: 'السلسلة (اختياري)')),
              TextField(
                controller: url,
                textDirection: TextDirection.ltr,
                decoration: const InputDecoration(labelText: 'الرابط (ملف صوتي، أو رابط تيليجرام/يوتيوب)'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حفظ')),
        ],
      ),
    );
    if (ok != true || title.text.trim().isEmpty || !url.text.trim().startsWith('http')) return;
    final list = [...cloud.lessons];
    final l = Lesson(title.text.trim(), url.text.trim(), group.text.trim());
    if (index == null) {
      list.insert(0, l);
    } else {
      list[index] = l;
    }
    final err = await cloud.setLessons(list, index == null ? 'إضافة درس صوتي' : 'تعديل درس صوتي');
    if (context.mounted && err != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final cloud = Cloud.instance;
    return ListenableBuilder(
      listenable: cloud,
      builder: (context, _) {
        final staff = cloud.ready && cloud.isFullAdmin;
        final items = cloud.lessons;
        // Lessons grouped by their series, in the order they were added.
        final groups = <String, List<int>>{};
        for (var i = 0; i < items.length; i++) {
          groups.putIfAbsent(items[i].group.isEmpty ? 'دروس متفرقة' : items[i].group, () => []).add(i);
        }
        Widget lessonTile(int i) {
          final l = items[i];
          final playable = _isAudioFile(l.url);
          final yt = VideosScreen.videoIdFrom(l.url);
          return Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              leading: CircleAvatar(
                backgroundColor: kGold.withValues(alpha: 0.18),
                child: Icon(
                    playable ? Sf.play_arrow : (yt != null ? Sf.smart_display_outlined : Sf.open_in_new),
                    color: kGoldChip),
              ),
              title: Text(l.title, style: const TextStyle(fontWeight: FontWeight.w600)),
              trailing: staff
                  ? PopupMenuButton<String>(
                      onSelected: (v) async {
                        if (v == 'edit') {
                          _edit(context, index: i);
                        } else {
                          await cloud.setLessons([...items]..removeAt(i), 'حذف درس صوتي');
                        }
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem(value: 'edit', child: Text('تعديل')),
                        PopupMenuItem(value: 'delete', child: Text('حذف')),
                      ],
                    )
                  : null,
              onTap: () {
                if (playable) {
                  // This lesson, then the next ones of the same series.
                  final same = [
                    for (final j in groups[l.group.isEmpty ? 'دروس متفرقة' : l.group] ?? [i])
                      if (_isAudioFile(items[j].url)) items[j]
                  ];
                  final at = same.indexOf(l);
                  AudioCenter.instance.playQueue(
                      [for (final x in same) AudioItem(x.title, x.url, by: x.group)], at < 0 ? 0 : at);
                  PlayerSheet.open(context);
                } else if (yt != null) {
                  // YouTube lessons play inside the app.
                  Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => VideoPlayerScreen(video: Video(id: yt, title: l.title, published: ''))));
                } else {
                  openUrl(context, l.url);
                }
              },
            ),
          );
        }

        return Scaffold(
          appBar: AppBar(title: const Text('الدروس والتسجيلات الصوتية')),
          floatingActionButton: staff
              ? FloatingActionButton.extended(
                  icon: const Icon(Sf.add),
                  label: const Text('درس جديد'),
                  onPressed: () => _edit(context),
                )
              : null,
          body: ListView(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 90),
            children: [
              const _Recordings(),
              for (final g in groups.entries) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(6, 14, 6, 8),
                  child: Row(children: [
                    Icon(Sf.playlist_play, color: kGoldChip),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text('${g.key} (${g.value.length})',
                          style: const TextStyle(fontFamily: 'Tajawal', fontWeight: FontWeight.bold, fontSize: 17)),
                    ),
                  ]),
                ),
                for (final i in g.value) lessonTile(i),
              ],
              if (items.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Text('تُضاف سلاسل دروس الشيخ هنا بإذن الله.',
                      textAlign: TextAlign.center, style: TextStyle(color: Colors.grey)),
                ),
            ],
          ),
        );
      },
    );
  }
}

/// One recording of the sheikh's channel (t.me/salmansalehalemad).
class Recording {
  final int id;
  final String kind; // v: voice note, a: audio file
  final String title, by, date, dur;
  String file = ''; // the audio file kept by the bot, when there is one
  Recording(this.id, this.kind, this.title, this.by, this.date, this.dur);

  String get telegram => 'https://t.me/$recordingsChannel/$id';

  /// Plays inside the app: voice notes always (on Android), files once the bot has them.
  bool get playable => file.isNotEmpty || (kind == 'v' && !kIsWeb);

  String get playUrl => file.isNotEmpty ? file : 'tg:$id';
}

const recordingsChannel = 'salmansalehalemad';
const _mediaBase = 'https://raw.githubusercontent.com/${AppConfig.owner}/${AppConfig.repo}/media/';

/// The list of recordings, kept on the phone so it opens at once.
class Recordings {
  static List<Recording>? _cache;

  static Future<List<Recording>> load({bool fresh = false}) async {
    if (_cache != null && !fresh) return _cache!;
    final prefs = await SharedPreferences.getInstance();
    String? body;
    try {
      final res = await http.get(Uri.parse('${_mediaBase}recordings.json')).timeout(const Duration(seconds: 15));
      if (res.statusCode == 200) {
        body = utf8.decode(res.bodyBytes);
        await prefs.setString('recordingsList', body);
      }
    } catch (_) {}
    body ??= prefs.safeString('recordingsList');
    final list = <Recording>[];
    if (body != null) {
      try {
        final j = jsonDecode(body);
        final items = (j is Map ? j['items'] : j) as List;
        for (final e in items) {
          final m = e as Map;
          list.add(Recording(((m['id'] ?? 0) as num).toInt(), '${m['k'] ?? 'v'}', '${m['t'] ?? m['title'] ?? ''}',
              '${m['b'] ?? ''}', '${m['d'] ?? m['date'] ?? ''}', '${m['u'] ?? m['dur'] ?? ''}'));
        }
      } catch (_) {}
    }
    // Files the bot took from the channel: played from our own copy.
    try {
      final res = await http.get(Uri.parse('${_mediaBase}audio.json')).timeout(const Duration(seconds: 15));
      if (res.statusCode == 200) {
        final byId = {for (final r in list) r.id: r};
        for (final e in jsonDecode(utf8.decode(res.bodyBytes)) as List) {
          final m = e as Map;
          final id = int.tryParse('${m['key']}'.split('_').last) ?? 0;
          final url = '$_mediaBase${m['file']}';
          final r = byId[id];
          if (r != null) {
            r.file = url;
          } else {
            list.add(Recording(id, 'a', '${m['title'] ?? ''}', '', '${m['date'] ?? ''}', '')..file = url);
          }
        }
        list.sort((a, b) => b.id.compareTo(a.id));
      }
    } catch (_) {}
    // The newest recordings, read straight from the channel, so a new one
    // shows within minutes instead of waiting for the list to be rebuilt.
    if (!kIsWeb) {
      try {
        list.insertAll(0, await _newest(list.isEmpty ? 0 : list.map((r) => r.id).reduce((a, b) => a > b ? a : b)));
      } catch (_) {}
    }
    if (list.isNotEmpty) _cache = list;
    return list;
  }

  static Future<List<Recording>> _newest(int known) async {
    final res = await http
        .get(Uri.parse('https://t.me/s/$recordingsChannel'),
            headers: {'User-Agent': 'Mozilla/5.0 (Android 13) alemad-app'})
        .timeout(const Duration(seconds: 15));
    if (res.statusCode != 200) return const [];
    final body = utf8.decode(res.bodyBytes);
    final blocks = RegExp(r'<div class="tgme_widget_message_wrap[\s\S]*?(?=<div class="tgme_widget_message_wrap|$)')
        .allMatches(body)
        .map((m) => m.group(0)!)
        .toList();
    final postRe = RegExp('data-post="$recordingsChannel/(\\d+)"');
    final textRe = RegExp(r'<div class="tgme_widget_message_text[^"]*"[^>]*>([\s\S]*?)</div>');
    String text(String b) {
      final m = textRe.firstMatch(b);
      if (m == null) return '';
      return m
          .group(1)!
          .replaceAll(RegExp(r'<br\s*/?>'), '\n')
          .replaceAll(RegExp(r'<[^>]+>'), '')
          .replaceAll('&quot;', '"')
          .replaceAll('&amp;', '&')
          .replaceAll('&nbsp;', ' ')
          .trim();
    }

    String firstLine(String t) {
      for (final l in t.split('\n')) {
        final s = l.replaceAll(RegExp(r'^[^\p{L}\p{N}(«]+|[^\p{L}\p{N})»؟?!.]+$', unicode: true), '').trim();
        if (s.length >= 4 && !s.startsWith('http')) return s.length > 110 ? '${s.substring(0, 110)}…' : s;
      }
      return '';
    }

    final out = <Recording>[];
    for (var i = 0; i < blocks.length; i++) {
      final b = blocks[i];
      final id = int.tryParse(postRe.firstMatch(b)?.group(1) ?? '') ?? 0;
      if (id <= known || !b.contains('tgme_widget_message_voice')) continue;
      var title = firstLine(text(b));
      // A voice note without words: its description is usually the next post.
      for (var j = i + 1; title.isEmpty && j < blocks.length && j <= i + 2; j++) {
        if (!blocks[j].contains('tgme_widget_message_voice')) title = firstLine(text(blocks[j]));
      }
      final dur = RegExp(r'tgme_widget_message_voice_duration[^>]*>([^<]+)<').firstMatch(b)?.group(1) ?? '';
      final date = RegExp(r'<time[^>]*datetime="([^"]+)"').firstMatch(b)?.group(1) ?? '';
      out.add(Recording(id, 'v', title.isEmpty ? 'تسجيل صوتي جديد' : title, '',
          date.length >= 10 ? date.substring(0, 10) : '', dur.trim()));
    }
    out.sort((a, b) => b.id.compareTo(a.id));
    return out;
  }

  /// Asks Telegram for the playable link of a voice note.
  static Future<String?> voiceLink(int id) async {
    try {
      final res = await http
          .get(Uri.parse('https://t.me/$recordingsChannel/$id?embed=1&mode=tme'))
          .timeout(const Duration(seconds: 15));
      final m = RegExp(r'<audio[^>]+src="([^"]+)"').firstMatch(utf8.decode(res.bodyBytes));
      return m?.group(1)?.replaceAll('&amp;', '&');
    } catch (_) {
      return null;
    }
  }
}

AudioItem _item(Recording r) => AudioItem(r.title, r.playUrl, by: r.by, telegram: r.telegram);

/// Plays [r]; when [list] is given, the recordings after it follow by themselves.
void openRecording(BuildContext context, Recording r, {List<Recording>? list}) {
  if (!r.playable) {
    openUrl(context, r.telegram); // older audio files play in Telegram
    return;
  }
  AudioCenter.voiceLink ??= Recordings.voiceLink;
  final playable = (list ?? [r]).where((x) => x.playable).toList();
  final at = playable.indexWhere((x) => x.id == r.id);
  if (at < 0) {
    AudioCenter.instance.play(_item(r));
  } else {
    AudioCenter.instance.playQueue([for (final x in playable) _item(x)], at);
  }
  PlayerSheet.open(context);
}

Widget _recordingTile(BuildContext context, Recording r, [List<Recording>? list]) => Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: kGold.withValues(alpha: 0.18),
          child: Icon(r.playable ? Sf.play_arrow : Sf.send_outlined, color: kGoldChip),
        ),
        title: Text(r.title, maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(height: 1.5)),
        subtitle: Text(
          [if (r.by.isNotEmpty) r.by, if (r.dur.isNotEmpty) '⏱ ${r.dur}', r.date].join('  ·  '),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        onTap: () => openRecording(context, r, list: list),
      ),
    );

/// The sheikh's recordings from his channel: the newest five, and all of them.
class _Recordings extends StatefulWidget {
  const _Recordings();

  @override
  State<_Recordings> createState() => _RecordingsState();
}

class _RecordingsState extends State<_Recordings> {
  List<Recording> _list = [];

  @override
  void initState() {
    super.initState();
    Recordings.load().then((l) {
      if (mounted) setState(() => _list = l);
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_list.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(6, 4, 6, 8),
          child: Row(children: [
            Icon(Sf.mic_none, color: kGoldChip),
            const SizedBox(width: 6),
            Expanded(
              child: Text('التسجيلات الصوتية (${_list.length})',
                  style: const TextStyle(fontFamily: 'Tajawal', fontWeight: FontWeight.bold, fontSize: 17)),
            ),
          ]),
        ),
        for (final r in _list.take(5)) _recordingTile(context, r, _list),
        FilledButton.tonalIcon(
          icon: const Icon(Sf.library_music_outlined),
          label: Text('كل التسجيلات (${_list.length})'),
          onPressed: () =>
              Navigator.of(context).push(MaterialPageRoute(builder: (_) => const RecordingsScreen())),
        ),
        const SizedBox(height: 8),
      ],
    );
  }
}

/// «التسجيلات الصوتية»: every recording of the channel, with search.
class RecordingsScreen extends StatefulWidget {
  const RecordingsScreen({super.key});

  @override
  State<RecordingsScreen> createState() => _RecordingsScreenState();
}

class _RecordingsScreenState extends State<RecordingsScreen> {
  List<Recording>? _all;
  String _q = '';

  @override
  void initState() {
    super.initState();
    Recordings.load().then((l) {
      if (mounted) setState(() => _all = l);
    });
  }

  @override
  Widget build(BuildContext context) {
    final all = _all;
    final q = normalizeArabic(_q.trim());
    final shown = all == null || q.isEmpty
        ? (all ?? <Recording>[])
        : all.where((r) => normalizeArabic('${r.title} ${r.by}').contains(q)).toList();
    return Scaffold(
      appBar: AppBar(title: const Text('التسجيلات الصوتية')),
      body: all == null
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
                  child: TextField(
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Sf.search),
                      hintText: 'ابحث في عناوين التسجيلات',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    onChanged: (v) => setState(() => _q = v),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                  child: Text('${shown.length} تسجيلاً', style: const TextStyle(color: Colors.grey)),
                ),
                Expanded(
                  child: ListView.builder(
                    padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
                    itemCount: shown.length,
                    itemBuilder: (context, i) => _recordingTile(context, shown[i], shown),
                  ),
                ),
              ],
            ),
    );
  }
}

Widget _btn(BuildContext context, IconData i, double size, VoidCallback? f) => Pulse(
      low: .85,
      child: IconButton(
        style: IconButton.styleFrom(backgroundColor: Colors.transparent),
        icon: Icon(i, size: size, color: inkOf(context).withValues(alpha: f == null ? .25 : 1)),
        onPressed: f,
      ),
    );

/// The full player: opened from a recording, a lesson or the bar at the top.
class PlayerSheet extends StatelessWidget {
  const PlayerSheet({super.key});

  static void open(BuildContext context) => showModalBottomSheet(
        context: context,
        showDragHandle: true,
        isScrollControlled: true,
        builder: (_) => const PlayerSheet(),
      );

  static String fmt(Duration d) {
    final h = d.inHours, m = d.inMinutes % 60, s = d.inSeconds % 60;
    final mm = m.toString().padLeft(2, '0'), ss = s.toString().padLeft(2, '0');
    return h > 0 ? '$h:$mm:$ss' : '$mm:$ss';
  }

  @override
  Widget build(BuildContext context) {
    final a = AudioCenter.instance;
    return ListenableBuilder(
      listenable: a,
      builder: (context, _) {
        final it = a.current;
        if (it == null) return const SizedBox(height: 120, child: Center(child: Text('لا يوجد تسجيل يعمل')));
        final p = a.player;
        final small = TextStyle(fontFamily: kUiFont, fontSize: 12.5, fontWeight: FontWeight.w600, color: mutedOf(context));
        final quran = it.url.contains('everyayah.com');
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              AnimatedScale(
                scale: a.playing ? 1 : .9,
                duration: const Duration(milliseconds: 380),
                curve: Curves.easeOutBack,
                child: Container(
                  width: 128,
                  height: 128,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(38),
                    color: Pal.card(context),
                  ),
                  child: Icon(quran ? CupertinoIcons.book_fill : CupertinoIcons.mic_fill, size: 54, color: accentOf(context)),
                ),
              ),
              const SizedBox(height: 20),
              Text(it.title,
                  textAlign: TextAlign.center,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontFamily: kUiFont, fontSize: 19, fontWeight: FontWeight.w800, height: 1.5, color: inkOf(context))),
              Text([it.by.isEmpty ? 'الشيخ سلمان بن صالح العماد' : it.by, if (a.queue.length > 1) '${a.index + 1} من ${a.queue.length}'].join(' · '),
                  textAlign: TextAlign.center,
                  style: TextStyle(fontFamily: kUiFont, fontSize: 13.5, height: 1.6, fontWeight: FontWeight.w600, color: accentOf(context))),
              const SizedBox(height: 8),
              if (a.error != null)
                Column(children: [
                  Text(a.error!, textAlign: TextAlign.center, style: const TextStyle(fontFamily: kUiFont, color: kRed)),
                  if (it.telegram.isNotEmpty)
                    TextButton.icon(
                      icon: const Icon(Sf.send_outlined),
                      label: const Text('استمع في تيليجرام'),
                      onPressed: () => openUrl(context, it.telegram),
                    ),
                ])
              else if (a.loading)
                const Padding(padding: EdgeInsets.all(18), child: CircularProgressIndicator())
              else
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: StreamBuilder<Duration>(
                    stream: p.positionStream,
                    builder: (context, snap) {
                      final pos = snap.data ?? Duration.zero;
                      final total = p.duration ?? Duration.zero;
                      final max = total.inMilliseconds.toDouble();
                      return Column(children: [
                        Slider(
                          value: max <= 0 ? 0 : pos.inMilliseconds.clamp(0, max.toInt()).toDouble(),
                          max: max <= 0 ? 1 : max,
                          onChanged: max <= 0 ? null : (v) => p.seek(Duration(milliseconds: v.toInt())),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 22),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [Text(fmt(pos), style: small), Text(total > pos ? '-${fmt(total - pos)}' : '', style: small)],
                          ),
                        ),
                      ]);
                    },
                  ),
                ),
              const SizedBox(height: 10),
              Directionality(
                textDirection: TextDirection.ltr,
                child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
                  _btn(context, CupertinoIcons.backward_end_fill, 24, a.index > 0 ? a.previous : null),
                  _btn(context, CupertinoIcons.gobackward_15, 30, () => a.seekBy(-15)),
                  Pulse(
                    low: .88,
                    child: GestureDetector(
                      onTap: a.toggle,
                      child: Container(
                        width: 74,
                        height: 74,
                        decoration: BoxDecoration(shape: BoxShape.circle, gradient: toneGrad(context)),
                        child: Icon(a.playing ? CupertinoIcons.pause_fill : CupertinoIcons.play_fill,
                            size: 34, color: isDark(context) ? Colors.black : Colors.white),
                      ),
                    ),
                  ),
                  _btn(context, CupertinoIcons.goforward_15, 30, () => a.seekBy(15)),
                  _btn(context, CupertinoIcons.forward_end_fill, 24, a.hasNext ? a.next : null),
                ]),
              ),
              const SizedBox(height: 14),
              Wrap(alignment: WrapAlignment.center, spacing: 6, children: [
                TextButton(onPressed: a.nextSpeed, child: Text('السرعة ×${a.speed}')),
                TextButton.icon(
                  icon: Icon(a.sleepAt == null ? Sf.bedtime_outlined : Sf.bedtime),
                  label: Text(a.sleepAt == null
                      ? 'مؤقت النوم'
                      : 'يتوقف بعد ${a.sleepAt!.difference(DateTime.now()).inMinutes + 1} د'),
                  onPressed: () => _sleepMenu(context, a),
                ),
                TextButton.icon(
                  icon: const Icon(Sf.bookmark_add_outlined),
                  label: const Text('علامة هنا'),
                  onPressed: () => _addAudioMark(context, a),
                ),
                TextButton.icon(
                  icon: const Icon(Sf.share_outlined),
                  label: const Text('شارك هذه الدقيقة'),
                  onPressed: () {
                    final sec = a.player.position.inSeconds;
                    final link = it.ref.isEmpty ? '' : '\n${AppConfig.siteUrl}#/p/${it.ref}/$sec';
                    Share.share('🎧 ${it.title}\nمن الدقيقة ${fmt(Duration(seconds: sec))}$link\n\n📱 تطبيق «سلمان العماد»');
                  },
                ),
                if (it.ref.isNotEmpty)
                  TextButton.icon(
                    icon: const Icon(Sf.article_outlined),
                    label: const Text('قراءة التفريغ'),
                    onPressed: () => Navigator.of(context)
                        .push(MaterialPageRoute(builder: (_) => TranscriptScreen(item: it))),
                  ),
                if (!kIsWeb) _DownloadButton(item: it),
                TextButton.icon(
                  icon: const Icon(Sf.close),
                  label: const Text('إغلاق'),
                  onPressed: () {
                    a.close();
                    Navigator.of(context).maybePop();
                  },
                ),
              ]),
            ]),
          ),
        );
      },
    );
  }
}

class _DownloadButton extends StatefulWidget {
  final AudioItem item;
  const _DownloadButton({required this.item});

  @override
  State<_DownloadButton> createState() => _DownloadButtonState();
}

class _DownloadButtonState extends State<_DownloadButton> {
  bool? _have;

  @override
  void initState() {
    super.initState();
    _check();
  }

  @override
  void didUpdateWidget(covariant _DownloadButton old) {
    super.didUpdateWidget(old);
    if (old.item.url != widget.item.url) _check();
  }

  Future<void> _check() async {
    final v = await AudioCenter.instance.isDownloaded(widget.item);
    if (mounted) setState(() => _have = v);
  }

  @override
  Widget build(BuildContext context) {
    final a = AudioCenter.instance;
    if (a.downloading.contains(widget.item.key)) {
      return const TextButton(onPressed: null, child: Text('جارٍ التنزيل…'));
    }
    if (_have == true) {
      return TextButton.icon(
        icon: const Icon(Sf.download_done),
        label: const Text('محفوظ بلا إنترنت'),
        onPressed: () async {
          await a.removeDownload(widget.item);
          _check();
        },
      );
    }
    return TextButton.icon(
      icon: const Icon(Sf.download_outlined),
      label: const Text('نزّله'),
      onPressed: () async {
        final err = await a.download(widget.item);
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err ?? 'نُزّل، تسمعه الآن بلا إنترنت')));
        _check();
      },
    );
  }
}

/// The slim bar at the top of every page while something plays: read and
/// listen together; tap it for the player, ✕ to stop.
class NowPlayingBar extends StatelessWidget {
  const NowPlayingBar({super.key});

  @override
  Widget build(BuildContext context) {
    final a = AudioCenter.instance;
    return ListenableBuilder(
      listenable: a,
      builder: (context, _) {
        final it = a.current;
        if (it == null) return const SizedBox.shrink();
        final ink = inkOf(context);
        return Material(
          color: Pal.card(context),
          child: SafeArea(
            bottom: false,
            child: InkWell(
              onTap: () {
                final ctx = playerNavKey?.currentContext;
                if (ctx == null) return;
                // the live voice: back to its own page
                it.url.startsWith('live:') && Cloud.instance.liveOn ? Navigator.of(ctx).push(MaterialPageRoute<void>(builder: (_) => const LiveRoomScreen())) : PlayerSheet.open(ctx);
              },
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                SizedBox(
                  height: 48,
                  child: Row(children: [
                    const SizedBox(width: 14),
                    Icon(a.playing ? CupertinoIcons.waveform : CupertinoIcons.headphones, color: accentOf(context), size: 21),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(it.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textScaler: TextScaler.noScaling,
                          style: TextStyle(fontFamily: kUiFont, color: ink, fontSize: 14.5, fontWeight: FontWeight.w600)),
                    ),
                    if (a.loading)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: accentOf(context))),
                      )
                    else
                      IconButton(
                        // No tooltips here: this bar sits above the pages' overlay.
                        style: IconButton.styleFrom(backgroundColor: Colors.transparent),
                        icon: Icon(a.playing ? CupertinoIcons.pause_fill : CupertinoIcons.play_fill, color: ink, size: 23),
                        onPressed: a.toggle,
                      ),
                    IconButton(
                      style: IconButton.styleFrom(backgroundColor: Colors.transparent),
                      icon: Icon(CupertinoIcons.xmark, color: mutedOf(context), size: 17),
                      onPressed: a.close,
                    ),
                    const SizedBox(width: 4),
                  ]),
                ),
                StreamBuilder<Duration>(
                  stream: a.player.positionStream,
                  builder: (context, snap) {
                    final t = a.player.duration?.inMilliseconds ?? 0;
                    return ProgressLine(t <= 0 ? 0 : (snap.data?.inMilliseconds ?? 0) / t, height: 2.5);
                  },
                ),
              ]),
            ),
          ),
        );
      },
    );
  }
}

/// Set by main.dart: where the bar opens the player.
GlobalKey<NavigatorState>? playerNavKey;


/// «مؤقت النوم»: off unless the listener picks a time.
void _sleepMenu(BuildContext context, AudioCenter a) {
  showModalBottomSheet(
    context: context,
    builder: (c) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const Padding(
          padding: EdgeInsets.only(bottom: 6),
          child: Text('أوقف الصوت بعد', style: TextStyle(fontFamily: kUiFont, fontSize: 18, fontWeight: FontWeight.bold)),
        ),
        for (final m in const [15, 30, 45, 60])
          ListTile(
            leading: const Icon(Sf.bedtime_outlined),
            title: Text('$m دقيقة'),
            onTap: () {
              a.setSleep(m);
              Navigator.pop(c);
            },
          ),
        if (a.sleepAt != null)
          ListTile(
            leading: const Icon(Sf.close),
            title: const Text('إلغاء المؤقت'),
            onTap: () {
              a.setSleep(0);
              Navigator.pop(c);
            },
          ),
      ]),
    ),
  );
}

String _clock(int sec) {
  final h = sec ~/ 3600, m = (sec % 3600) ~/ 60, s = sec % 60;
  String two(int v) => v.toString().padLeft(2, '0');
  return h > 0 ? '$h:${two(m)}:${two(s)}' : '${two(m)}:${two(s)}';
}

/// Saves this minute of the lesson with a short title or note.
Future<void> _addAudioMark(BuildContext context, AudioCenter a) async {
  final it = a.current;
  if (it == null) return;
  final sec = a.player.position.inSeconds;
  final c = TextEditingController();
  final ok = await showDialog<bool>(
    context: context,
    builder: (d) => AlertDialog(
      title: Text('علامة عند ${_clock(sec)}'),
      content: TextField(
        controller: c,
        autofocus: true,
        maxLength: 120,
        decoration: const InputDecoration(hintText: 'عنوان أو ملاحظة قصيرة (اختياري)'),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d), child: const Text('إلغاء')),
        FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('احفظ')),
      ],
    ),
  );
  if (ok != true) return;
  Repository.instance.addAudioMark(it.url, it.title, sec, c.text);
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('حُفظت العلامة في «علاماتي الصوتية»')));
  }
}

/// «علاماتي الصوتية»: the minutes saved from lessons, back with one tap.
class AudioMarksScreen extends StatelessWidget {
  const AudioMarksScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('علاماتي الصوتية')),
      body: ListenableBuilder(
        listenable: Repository.instance,
        builder: (context, _) {
          final list = Repository.instance.audioMarks;
          if (list.isEmpty) {
            return const EmptyState(
                icon: Sf.bookmark_border_rounded,
                text: 'لا علامات بعد.\nأثناء الاستماع اضغط «علامة هنا» لتحفظ الدقيقة وترجع إليها.');
          }
          return ListView.builder(
            padding: const EdgeInsets.only(top: 6, bottom: 24),
            itemCount: list.length,
            itemBuilder: (context, i) {
              final m = list[i];
              final sec = ((m['sec'] ?? 0) as num).toInt();
              final at = ((m['at'] ?? 0) as num).toInt();
              final note = '${m['note'] ?? ''}';
              return Card(
                margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                  leading: CircleAvatar(
                    backgroundColor: Pal.soft(context),
                    child: Icon(Sf.play_arrow_rounded, color: Pal.accent(context)),
                  ),
                  title: Text(note.isEmpty ? '${m['title']}' : note, maxLines: 2, overflow: TextOverflow.ellipsis),
                  subtitle: Text('${note.isEmpty ? '' : '${m['title']}  ·  '}${_clock(sec)}',
                      maxLines: 1, overflow: TextOverflow.ellipsis),
                  trailing: IconButton(
                    tooltip: 'حذف',
                    icon: const Icon(Sf.delete_outline),
                    onPressed: () => Repository.instance.removeAudioMark(at),
                  ),
                  onTap: () {
                    AudioCenter.instance.playAt(AudioItem('${m['title']}', '${m['u']}'), sec);
                    PlayerSheet.open(context);
                  },
                ),
              );
            },
          );
        },
      ),
    );
  }
}
