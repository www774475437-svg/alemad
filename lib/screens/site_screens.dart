import 'dart:convert';

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart' hide Icon;
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config.dart';
import '../services/safe_prefs.dart';

import '../data/models.dart';
import '../data/repository.dart';
import '../services/audio_center.dart';
import '../services/books_store.dart';
import '../services/site_data.dart';
import '../theme.dart';
import 'lessons_search_screen.dart';
import 'transcript_screen.dart';
import '../widgets/common.dart';
import '../widgets/source_book.dart' show openBook;
import 'audio_library.dart';
import '../ui/kit.dart' hide kTones;
import '../ui/sf.dart';

const _by = 'الشيخ سلمان بن صالح العماد';

AudioItem _item(SiteList list, SiteTrack t) => AudioItem(t.title, t.url, by: _by, ref: '${list.key}/${t.id}');

/// Plays [tracks] of [list] from [at] in the app's own player, one after the other.
void playTracks(BuildContext context, SiteList list, List<SiteTrack> tracks, int at, {int? fromSecond}) {
  final items = [for (final t in tracks) _item(list, t)];
  if (fromSecond != null) {
    AudioCenter.instance.playQueue(items, at).then((_) => AudioCenter.instance.playAt(items[at], fromSecond));
  } else {
    AudioCenter.instance.playQueue(items, at);
  }
  PlayerSheet.open(context);
}

String _size(int bytes) =>
    bytes >= 1024 * 1024 ? '${(bytes / 1024 / 1024).toStringAsFixed(1)} م.ب' : '${(bytes / 1024).round()} ك.ب';

/// How many recordings of each list were heard to the end, kept beside the lists so their rows show it at once.
class SeriesProgress extends ChangeNotifier {
  SeriesProgress._();
  static final SeriesProgress I = SeriesProgress._();
  Map<String, int> _done = {};
  bool _read = false;

  int of(String key) {
    if (!_read) {
      _read = true;
      SharedPreferences.getInstance().then((p) {
        try {
          final m = jsonDecode(p.safeString('series_done') ?? '{}') as Map;
          _done = {for (final e in m.entries) '${e.key}': (e.value as num).toInt(), ..._done};
          notifyListeners();
        } catch (_) {}
      });
    }
    return _done[key] ?? 0;
  }

  Future<void> put(String key, int n) async {
    if (_done[key] == n || (n == 0 && !_done.containsKey(key))) return;
    _done[key] = n;
    notifyListeners();
    (await SharedPreferences.getInstance()).setString('series_done', jsonEncode(_done));
  }
}

/// The sign of a field of knowledge.
IconData fieldIcon(String f) => f.contains('عقيدة') || f.contains('توحيد')
    ? CupertinoIcons.shield_lefthalf_fill
    : f.contains('تجويد') || f.contains('قرآن') || f.contains('تلاو')
        ? CupertinoIcons.book_fill
        : f.contains('فقه')
            ? CupertinoIcons.compass_fill
            : f.contains('حديث')
                ? CupertinoIcons.quote_bubble_fill
                : f.contains('سيرة')
                    ? CupertinoIcons.moon_fill
                    : f.contains('نحو') || f.contains('بلاغة')
                        ? CupertinoIcons.pencil_outline
                        : f.contains('آداب')
                            ? CupertinoIcons.heart_fill
                            : f.contains('زهد')
                                ? CupertinoIcons.drop_fill
                                : f.contains('تراجم')
                                    ? CupertinoIcons.person_crop_circle_fill
                                    : f.contains('رد')
                                        ? CupertinoIcons.shield_fill
                                        : CupertinoIcons.mic_fill;

/// The tile of a series: the sign of its field, and round it a line of how much was heard.
class SeriesMark extends StatelessWidget {
  final IconData icon;
  final double size, part;
  const SeriesMark(this.icon, {super.key, this.size = 50, this.part = 0});
  @override
  Widget build(BuildContext context) => SizedBox(
        width: size,
        height: size,
        child: Stack(alignment: Alignment.center, children: [
          if (part > 0)
            SizedBox.expand(
                child: CircularProgressIndicator(
                    value: part, strokeWidth: size * .055, strokeCap: StrokeCap.round, color: accentOf(context), backgroundColor: accentOf(context).withValues(alpha: .14))),
          Container(
            width: size * (part > 0 ? .80 : 1),
            height: size * (part > 0 ? .80 : 1),
            decoration: part > 0
                ? BoxDecoration(shape: BoxShape.circle, gradient: toneGrad(context, alpha: isDark(context) ? .20 : .11))
                : BoxDecoration(borderRadius: BorderRadius.circular(size * .3), gradient: toneGrad(context, alpha: isDark(context) ? .20 : .11)),
            child: Icon(icon, size: size * .42, color: accentOf(context)),
          ),
        ]),
      );
}

/// A series as a row: its name, how many lessons, and what was heard of it.
class SeriesRow extends StatelessWidget {
  final SiteList list;
  final IconData icon;
  final bool lessons;
  const SeriesRow({super.key, required this.list, required this.icon, this.lessons = true});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: SeriesProgress.I,
        builder: (context, _) {
          final done = SeriesProgress.I.of(list.key);
          return InkWell(
            onTap: () {
              HapticFeedback.selectionClick();
              pushPage<void>(context, TrackListScreen(list: list, icon: icon));
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              child: Row(children: [
                SeriesMark(icon, part: list.count == 0 ? 0 : (done / list.count).clamp(0.0, 1.0)),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(list.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontFamily: kUiFont, fontSize: 16, fontWeight: FontWeight.w700, height: 1.45, color: inkOf(context))),
                    const SizedBox(height: 1),
                    Text(
                        [lessons ? '${list.count} درساً' : '${list.count} تسجيلاً', if (done > 0) done >= list.count ? 'أتممتها' : 'سمعت $done'].join(' · '),
                        style: TextStyle(fontFamily: kUiFont, fontSize: 13, color: mutedOf(context))),
                  ]),
                ),
                const SizedBox(width: 6),
                Icon(CupertinoIcons.chevron_left, size: 15, color: mutedOf(context).withValues(alpha: .5)),
              ]),
            ),
          );
        },
      );
}

/// One list of recordings (a section, or a lesson series): read when opened,
/// with a search box, what was heard of it, and «download all».
class TrackListScreen extends StatefulWidget {
  final SiteList list;

  /// Opens playing this recording (a shared moment), from [startSecond].
  final int? startId, startSecond;
  final IconData icon;
  const TrackListScreen({super.key, required this.list, this.startId, this.startSecond, this.icon = CupertinoIcons.mic_fill});

  @override
  State<TrackListScreen> createState() => _TrackListScreenState();
}

class _TrackListScreenState extends State<TrackListScreen> {
  List<SiteTrack>? _all;
  Set<String> _heard = {};
  String _q = '';
  int _dlDone = -1, _dlTotal = 0; // «download all» progress (-1 = idle)
  bool _stop = false;

  @override
  void initState() {
    super.initState();
    AudioCenter.instance.addListener(_refreshHeard);
    _load();
  }

  @override
  void dispose() {
    AudioCenter.instance.removeListener(_refreshHeard);
    _stop = true;
    super.dispose();
  }

  void _refreshHeard() {
    AudioCenter.instance.heard().then((h) {
      if (!mounted) return;
      setState(() => _heard = {...h});
      _count();
    });
  }

  void _count() {
    final all = _all;
    if (all == null || all.isEmpty) return;
    SeriesProgress.I.put(widget.list.key, all.where((t) => _heard.contains(_item(widget.list, t).key)).length);
  }

  Future<void> _load() async {
    final list = await SiteData.instance.tracks(widget.list.key);
    final heard = await AudioCenter.instance.heard();
    if (!mounted) return;
    setState(() {
      _all = list;
      _heard = {...heard};
    });
    _count();
    final id = widget.startId;
    if (id != null) {
      final at = list.indexWhere((t) => t.id == id);
      if (at >= 0) playTracks(context, widget.list, list, at, fromSecond: widget.startSecond);
    }
  }

  Future<void> _downloadAll(List<SiteTrack> list) async {
    final a = AudioCenter.instance;
    setState(() {
      _dlDone = 0;
      _dlTotal = list.length;
      _stop = false;
    });
    var failed = 0;
    for (final t in list) {
      if (_stop || !mounted) break;
      final it = _item(widget.list, t);
      if (!await a.isDownloaded(it)) {
        if (await a.download(it) != null) failed++;
      }
      if (mounted) setState(() => _dlDone++);
    }
    if (!mounted) return;
    setState(() => _dlDone = -1);
    toast(context, failed == 0 ? 'نُزّلت السلسلة، وتُسمع الآن بلا إنترنت' : 'تعذّر تنزيل $failed، أعد المحاولة لاحقاً', bad: failed > 0);
  }

  @override
  Widget build(BuildContext context) {
    final all = _all;
    final q = SiteData.norm(_q.trim());
    final list = all == null
        ? const <SiteTrack>[]
        : q.isEmpty
            ? all
            : all.where((t) => SiteData.norm(t.title).contains(q)).toList();
    final done = all == null ? 0 : all.where((t) => _heard.contains(_item(widget.list, t).key)).length;
    final cur = AudioCenter.instance.current?.url;
    final playing = AudioCenter.instance.playing;
    // where to go on: what plays now, or the first one not heard yet
    var go = all == null ? -1 : all.indexWhere((t) => !_heard.contains(_item(widget.list, t).key));
    if (go < 0) go = 0;
    return Scaffold(
      appBar: AppBar(actions: [
        if (!kIsWeb && all != null && all.isNotEmpty)
          TopAction(_dlDone >= 0 ? CupertinoIcons.stop_fill : CupertinoIcons.cloud_download,
              tip: _dlDone >= 0 ? 'إيقاف التنزيل' : 'تنزيل الكل', onTap: () => _dlDone >= 0 ? _stop = true : _downloadAll(all)),
      ]),
      body: all == null
          ? const Center(child: CircularProgressIndicator())
          : all.isEmpty
              ? Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  const EmptyState(
                      icon: Sf.wifi_off_rounded, text: 'تعذّر تحميل القائمة.\nتأكد من اتصالك بالإنترنت ثم أعد المحاولة.'),
                  SizedBox(
                      width: 190,
                      child: SoftButton(
                          label: 'أعد المحاولة',
                          soft: true,
                          height: 48,
                          onTap: () {
                            setState(() => _all = null);
                            _load();
                          })),
                ])
              : CustomScrollView(slivers: [
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
                      child: Row(children: [
                        SeriesMark(widget.icon, size: 78, part: done / all.length),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(widget.list.name,
                                style: TextStyle(fontFamily: kUiFont, fontSize: 20, fontWeight: FontWeight.w800, height: 1.45, color: inkOf(context))),
                            const SizedBox(height: 3),
                            Text(_by, style: TextStyle(fontFamily: kUiFont, fontSize: 13.5, fontWeight: FontWeight.w600, color: accentOf(context))),
                            const SizedBox(height: 3),
                            Text(done > 0 ? 'سمعت $done من ${all.length}' : '${all.length} تسجيلاً',
                                style: TextStyle(fontFamily: kUiFont, fontSize: 13, color: mutedOf(context))),
                          ]),
                        ),
                      ]),
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 18, 16, 4),
                      child: SoftButton(
                        label: done > 0 && done < all.length ? 'تابع الاستماع' : 'استمع من البداية',
                        icon: CupertinoIcons.play_fill,
                        onTap: () => playTracks(context, widget.list, all, go),
                      ),
                    ),
                  ),
                  if (_dlDone >= 0)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(22, 12, 22, 0),
                        child: Row(children: [
                          Expanded(child: ProgressLine(_dlTotal == 0 ? 0 : _dlDone / _dlTotal)),
                          const SizedBox(width: 12),
                          Text('ينزل $_dlDone من $_dlTotal', style: TextStyle(fontFamily: kUiFont, fontSize: 12.5, color: mutedOf(context))),
                        ]),
                      ),
                    ),
                  if (all.length > 8)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                        child: SearchPill(
                            controller: _ctl, autofocus: false, hint: 'ابحث في ${all.length} تسجيلاً', onChanged: (v) => setState(() => _q = v)),
                      ),
                    ),
                  const SliverToBoxAdapter(child: SizedBox(height: 14)),
                  if (list.isEmpty)
                    const SliverToBoxAdapter(child: EmptyState(icon: Sf.headphones_outlined, text: 'لا نتائج'))
                  else
                    SliverList.builder(
                      itemCount: list.length,
                      itemBuilder: (context, i) {
                        final t = list[i];
                        final key = _item(widget.list, t).key;
                        final heard = _heard.contains(key);
                        final on = cur == t.url;
                        return ListCell(
                          first: i == 0,
                          last: i == list.length - 1,
                          indent: 64,
                          child: InkWell(
                            onTap: () {
                              HapticFeedback.selectionClick();
                              on ? AudioCenter.instance.toggle() : playTracks(context, widget.list, list, i);
                            },
                            child: Padding(
                              padding: const EdgeInsetsDirectional.fromSTEB(14, 11, 4, 11),
                              child: Row(children: [
                                Container(
                                  width: 38,
                                  height: 38,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                      shape: BoxShape.circle, gradient: toneGrad(context, alpha: on ? 1 : (isDark(context) ? .18 : .10))),
                                  child: on
                                      ? Icon(playing ? CupertinoIcons.pause_fill : CupertinoIcons.play_fill,
                                          size: 17, color: isDark(context) ? Colors.black : Colors.white)
                                      : heard
                                          ? Icon(CupertinoIcons.checkmark_alt, size: 18, color: accentOf(context))
                                          : Text('${i + 1}',
                                              textScaler: TextScaler.noScaling,
                                              style: TextStyle(fontFamily: kUiFont, fontSize: 13, fontWeight: FontWeight.w700, color: accentOf(context))),
                                ),
                                const SizedBox(width: 13),
                                Expanded(
                                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                    Text(t.title,
                                        maxLines: 3,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                            fontFamily: kUiFont,
                                            fontSize: 15.5,
                                            height: 1.45,
                                            fontWeight: on ? FontWeight.w800 : FontWeight.w600,
                                            color: on ? accentOf(context) : inkOf(context).withValues(alpha: heard ? .6 : 1))),
                                    if (heard) Text('سمعته', style: TextStyle(fontFamily: kUiFont, fontSize: 12, color: mutedOf(context))),
                                  ]),
                                ),
                                Builder(
                                  builder: (b) => IconButton(
                                    style: IconButton.styleFrom(backgroundColor: Colors.transparent),
                                    icon: Icon(CupertinoIcons.ellipsis, size: 19, color: mutedOf(context)),
                                    onPressed: () => _menu(b, list, i, heard),
                                  ),
                                ),
                              ]),
                            ),
                          ),
                        );
                      },
                    ),
                  SliverToBoxAdapter(child: SizedBox(height: MediaQuery.paddingOf(context).bottom + 32)),
                ]),
    );
  }

  final _ctl = TextEditingController();

  Future<void> _menu(BuildContext from, List<SiteTrack> list, int i, bool heard) async {
    final it = _item(widget.list, list[i]);
    final a = AudioCenter.instance;
    final have = !kIsWeb && await a.isDownloaded(it);
    if (!from.mounted) return;
    final v = await showGlassMenuFrom<String>(from, [
      const MenuItem('play', 'استمع', CupertinoIcons.play_fill),
      MenuItem('heard', heard ? 'لم أسمعه بعد' : 'علّمه مسموعًا', heard ? CupertinoIcons.circle : CupertinoIcons.checkmark_circle),
      if (!kIsWeb) MenuItem('down', have ? 'احذف التنزيل' : 'نزّله', have ? CupertinoIcons.trash : CupertinoIcons.cloud_download),
      const MenuItem('text', 'قراءة التفريغ', CupertinoIcons.doc_text),
      const MenuItem('share', 'مشاركة', CupertinoIcons.share),
    ]);
    if (!mounted || v == null) return;
    switch (v) {
      case 'play':
        playTracks(context, widget.list, list, i);
      case 'heard':
        await a.setHeard(it.key, !heard);
        _refreshHeard();
      case 'down':
        if (have) {
          await a.removeDownload(it);
          if (mounted) toast(context, 'حُذف التنزيل');
        } else {
          toast(context, 'بدأ التنزيل');
          final err = await a.download(it);
          if (mounted) toast(context, err ?? 'نُزّل، تسمعه الآن بلا إنترنت', bad: err != null);
        }
      case 'text':
        pushPage<void>(context, TranscriptScreen(item: it));
      case 'share':
        Share.share('${it.title}\n$_by\n${AppConfig.siteUrl}#/p/${it.ref}/0');
    }
  }
}

/// One search in everything: recordings and lessons, books, and the written
/// answers and articles.
class EverythingSearchScreen extends StatefulWidget {
  const EverythingSearchScreen({super.key});

  @override
  State<EverythingSearchScreen> createState() => _EverythingSearchScreenState();
}

class _EverythingSearchScreenState extends State<EverythingSearchScreen> {
  String _q = '';
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    SiteData.instance.loadTitles().then((_) {
      if (mounted) setState(() => _ready = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    final q = _q.trim();
    final nq = SiteData.norm(q);
    final hits = q.length < 2 ? const <SiteHit>[] : SiteData.instance.search(q);
    final books = q.length < 2
        ? const <Book>[]
        : SiteData.instance.books.where((b) => SiteData.norm(b.title).contains(nq)).take(12).toList();
    final texts = q.length < 2 ? const <Fatwa>[] : Repository.instance.search(q).take(15).toList();
    Widget head(String t, int n) => Padding(
          padding: const EdgeInsets.fromLTRB(4, 14, 4, 6),
          child: Text('$t ($n)', style: const TextStyle(fontFamily: kUiFont, fontWeight: FontWeight.bold, fontSize: 16)),
        );
    return Scaffold(
      appBar: AppBar(
        title: TextField(
          autofocus: true,
          onChanged: (v) => setState(() => _q = v),
          style: TextStyle(color: Theme.of(context).appBarTheme.foregroundColor),
          cursorColor: kGold,
          decoration: InputDecoration(
            hintText: 'ابحث في الصوتيات والدروس والكتب والمقالات',
            hintStyle: TextStyle(color: (Theme.of(context).appBarTheme.foregroundColor ?? Colors.white).withValues(alpha: .6)),
            border: InputBorder.none,
          ),
        ),
      ),
      body: q.length < 2
          ? const EmptyState(icon: Sf.search, text: 'اكتب كلمة أو أكثر\nيبحث في عناوين الصوتيات والدروس، وفي الكتب، وفي المقالات والأجوبة')
          : ListView(padding: const EdgeInsets.fromLTRB(12, 0, 12, 120), children: [
              if (!_ready) const Padding(padding: EdgeInsets.all(16), child: LinearProgressIndicator()),
              Card(
                margin: const EdgeInsets.only(top: 8, bottom: 2),
                child: ListTile(
                  leading: const Icon(Sf.lightbulb_outline_rounded, color: kGoldChip),
                  title: Text('ابحث داخل الدروس عن «$q»', maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: const Text('يجد الدقيقة التي ورد فيها الكلام'),
                  onTap: () => Navigator.of(context)
                      .push(MaterialPageRoute(builder: (_) => LessonsSearchScreen(initial: q))),
                ),
              ),
              if (hits.isNotEmpty) head('الصوتيات والدروس', hits.length),
              for (final h in hits)
                Card(
                  margin: const EdgeInsets.only(bottom: 6),
                  child: ListTile(
                    dense: true,
                    leading: const Icon(Sf.play_circle_outline, color: kGoldChip),
                    title: Text(h.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, height: 1.5)),
                    subtitle: Text(h.list.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                    onTap: () async {
                      final tracks = await SiteData.instance.tracks(h.list.key);
                      if (!context.mounted || h.at >= tracks.length) return;
                      playTracks(context, h.list, tracks, h.at);
                    },
                  ),
                ),
              if (books.isNotEmpty) head('الكتب', books.length),
              for (final b in books)
                Card(
                  margin: const EdgeInsets.only(bottom: 6),
                  child: ListTile(
                    dense: true,
                    leading: const Icon(Sf.menu_book_rounded, color: kGoldChip),
                    title: Text(b.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, height: 1.5)),
                    onTap: () => openBook(context, b),
                  ),
                ),
              if (texts.isNotEmpty) head('المقالات والأجوبة', texts.length),
              for (final f in texts)
                Card(
                  margin: const EdgeInsets.only(bottom: 6),
                  child: ListTile(
                    dense: true,
                    leading: const Icon(Sf.article_outlined, color: kGoldChip),
                    title: Text(f.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, height: 1.5)),
                    onTap: () => openFatwa(context, f),
                  ),
                ),
              if (_ready && hits.isEmpty && books.isEmpty && texts.isEmpty)
                const Padding(padding: EdgeInsets.only(top: 60), child: EmptyState(icon: Sf.search_off, text: 'لا نتائج')),
            ]),
    );
  }
}

/// «المساحة»: what was downloaded to the phone (recordings and books), each
/// with its size, to delete and free space.
class StorageScreen extends StatefulWidget {
  const StorageScreen({super.key});

  @override
  State<StorageScreen> createState() => _StorageScreenState();
}

class _StorageScreenState extends State<StorageScreen> {
  List<(String, String, int)>? _audio;
  List<(String, int)> _books = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (kIsWeb) return;
    final a = [...await AudioCenter.instance.downloads()];
    final b = [...await BooksStore.downloaded()];
    if (mounted) {
      setState(() {
        _audio = a..sort((x, y) => y.$3.compareTo(x.$3));
        _books = b..sort((x, y) => y.$2.compareTo(x.$2));
      });
    }
  }

  String _bookTitle(String id) {
    for (final b in Repository.instance.books) {
      if (b.id == id) return b.title;
    }
    return 'كتاب محفوظ';
  }

  Future<void> _clear() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('حذف كل ما نُزّل؟'),
        content: const Text('تُحذف الصوتيات والكتب المنزّلة من هاتفك، وتبقى في التطبيق لتسمعها وتقرأها بالإنترنت أو تنزّلها مرة أخرى.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('حذف الكل')),
        ],
      ),
    );
    if (ok != true) return;
    for (final a in _audio ?? const <(String, String, int)>[]) {
      await AudioCenter.instance.removeDownloadKey(a.$1);
    }
    for (final b in _books) {
      await BooksStore.deleteId(b.$1);
    }
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final audio = _audio;
    final total = (audio ?? const []).fold<int>(0, (a, e) => a + e.$3) + _books.fold<int>(0, (a, e) => a + e.$2);
    return Scaffold(
      appBar: AppBar(title: const Text('المساحة')),
      body: kIsWeb
          ? const EmptyState(icon: Sf.sd_storage_outlined, text: 'التنزيل للاستماع بلا إنترنت في تطبيق الجوال.\nفي الموقع لا يُحفظ شيء على جهازك.')
          : audio == null
              ? const Center(child: CircularProgressIndicator())
              : ListView(padding: const EdgeInsets.fromLTRB(12, 12, 12, 120), children: [
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('المحفوظ على هاتفك: ${_size(total)}',
                            style: const TextStyle(fontFamily: kUiFont, fontSize: 18, fontWeight: FontWeight.bold)),
                        const SizedBox(height: 4),
                        Text('${audio.length} تسجيلاً · ${_books.length} كتاباً', style: TextStyle(color: Pal.muted(context))),
                        if (total > 0) ...[
                          const SizedBox(height: 10),
                          OutlinedButton.icon(
                              icon: const Icon(Sf.delete_sweep_outlined), label: const Text('حذف الكل'), onPressed: _clear),
                        ],
                      ]),
                    ),
                  ),
                  if (total == 0)
                    const Padding(
                      padding: EdgeInsets.only(top: 50),
                      child: EmptyState(
                          icon: Sf.sd_storage_outlined,
                          text: 'لم تنزّل شيئاً بعد.\nالتطبيق لا يحفظ على هاتفك إلا ما تنزّله أنت.'),
                    ),
                  if (audio.isNotEmpty)
                    const Padding(
                        padding: EdgeInsets.fromLTRB(4, 14, 4, 6),
                        child: Text('الصوتيات', style: TextStyle(fontFamily: kUiFont, fontWeight: FontWeight.bold, fontSize: 16))),
                  for (final a in audio)
                    Card(
                      margin: const EdgeInsets.only(bottom: 6),
                      child: ListTile(
                        leading: const Icon(Sf.headphones_rounded, color: kGoldChip),
                        title: Text(a.$2, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(height: 1.5)),
                        subtitle: Text(_size(a.$3)),
                        trailing: IconButton(
                          tooltip: 'حذف',
                          icon: const Icon(Sf.delete_outline),
                          onPressed: () async {
                            await AudioCenter.instance.removeDownloadKey(a.$1);
                            _load();
                          },
                        ),
                      ),
                    ),
                  if (_books.isNotEmpty)
                    const Padding(
                        padding: EdgeInsets.fromLTRB(4, 14, 4, 6),
                        child: Text('الكتب', style: TextStyle(fontFamily: kUiFont, fontWeight: FontWeight.bold, fontSize: 16))),
                  for (final b in _books)
                    Card(
                      margin: const EdgeInsets.only(bottom: 6),
                      child: ListTile(
                        leading: const Icon(Sf.menu_book_rounded, color: kGoldChip),
                        title: Text(_bookTitle(b.$1), maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(height: 1.5)),
                        subtitle: Text(_size(b.$2)),
                        trailing: IconButton(
                          tooltip: 'حذف',
                          icon: const Icon(Sf.delete_outline),
                          onPressed: () async {
                            await BooksStore.deleteId(b.$1);
                            _load();
                          },
                        ),
                      ),
                    ),
                ]),
    );
  }
}

/// «أكمل الاستماع»: back to the recording one stopped at, at the same minute.
class ContinueListeningCard extends StatefulWidget {
  const ContinueListeningCard({super.key});

  @override
  State<ContinueListeningCard> createState() => _ContinueListeningCardState();
}

class _ContinueListeningCardState extends State<ContinueListeningCard> {
  (AudioItem, int, int)? _last;

  @override
  void initState() {
    super.initState();
    AudioCenter.lastPlayed().then((v) {
      if (mounted) setState(() => _last = v);
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = _last;
    if (l == null) return const SizedBox.shrink();
    final at = PlayerSheet.fmt(Duration(seconds: l.$2));
    return Sheet(
      margin: const EdgeInsets.fromLTRB(16, 14, 16, 0),
      padding: const EdgeInsets.fromLTRB(16, 13, 16, 13),
      onTap: () {
        AudioCenter.instance.play(l.$1);
        PlayerSheet.open(context);
      },
      child: Row(children: [
        Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(shape: BoxShape.circle, gradient: toneGrad(context)),
          child: Icon(CupertinoIcons.play_fill, size: 20, color: isDark(context) ? Colors.black : Colors.white),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('أكمل الاستماع', style: TextStyle(fontFamily: kUiFont, fontSize: 12.8, fontWeight: FontWeight.w700, color: accentOf(context))),
            Text(l.$1.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontFamily: kUiFont, fontSize: 16, height: 1.5, fontWeight: FontWeight.w700, color: inkOf(context))),
            Text('توقفت عند $at', style: TextStyle(fontFamily: kUiFont, fontSize: 12.8, color: mutedOf(context))),
          ]),
        ),
      ]),
    );
  }
}

/// On Fridays, the newest sermon sits at the top of home.
class FridayKhutbaCard extends StatelessWidget {
  const FridayKhutbaCard({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: SiteData.instance,
        builder: (context, _) {
          final k = SiteData.instance.khutba;
          final list = SiteData.instance.listOf('s6');
          if (k == null || list == null || DateTime.now().weekday != DateTime.friday) return const SizedBox.shrink();
          return Sheet(
            margin: const EdgeInsets.fromLTRB(16, 14, 16, 0),
            padding: const EdgeInsets.all(18),
            onTap: () => playTracks(context, list, [k], 0),
            child: Row(children: [
              const IconSquare(Sf.mosque_rounded, color: Color(0xFF34C759), size: 46),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('خطبة الجمعة', style: TextStyle(fontFamily: kUiFont, color: accentOf(context), fontWeight: FontWeight.w700, fontSize: 13)),
                  const SizedBox(height: 3),
                  Text(k.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontFamily: kUiFont, color: inkOf(context), fontWeight: FontWeight.w800, fontSize: 16.5, height: 1.5)),
                ]),
              ),
              const SizedBox(width: 10),
              Icon(CupertinoIcons.play_circle_fill, color: accentOf(context), size: 38),
            ]),
          );
        },
      );
}

/// «الصوتيات»: the sheikh's recitations, sermons, lectures and refutations,
/// from his official site, played inside the app.
class SiteAudioTab extends StatelessWidget {
  const SiteAudioTab({super.key});

  static IconData _icon(String group) => group.contains('تلاو')
      ? Sf.menu_book_rounded
      : group.contains('رد')
          ? Sf.shield_outlined
          : Sf.mic_rounded;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: SiteData.instance,
        builder: (context, _) {
          final groups = SiteData.instance.audio;
          final channel = Row(mainAxisSize: MainAxisSize.min, children: [
            IconButton(
              tooltip: 'بحث',
              icon: const Icon(Sf.search_rounded),
              onPressed: () =>
                  Navigator.of(context).push(MaterialPageRoute(builder: (_) => const EverythingSearchScreen())),
            ),
            IconButton(
              tooltip: 'المساحة',
              icon: const Icon(Sf.sd_storage_outlined),
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const StorageScreen())),
            ),
            IconButton(
              tooltip: 'تسجيلات القناة',
              icon: const Icon(Sf.send_rounded),
              onPressed: () =>
                  Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AudioLibraryScreen())),
            ),
          ]);
          if (groups.isEmpty) {
            return Scaffold(
              appBar: AppBar(title: const Text('الصوتيات'), actions: [channel]),
              body: const EmptyState(
                  icon: Sf.headphones_outlined, text: 'تُحمَّل قائمة الصوتيات…\nتأكد من اتصالك بالإنترنت ثم عُد بعد قليل.'),
            );
          }
          return DefaultTabController(
            length: groups.length,
            child: Scaffold(
              appBar: AppBar(
                title: Text('الصوتيات (${SiteData.instance.audioCount})'),
                actions: [channel],
                bottom: TabBar(isScrollable: groups.length > 3, tabs: [for (final g in groups) Tab(text: g.name)]),
              ),
              body: TabBarView(children: [
                for (final g in groups)
                  ListView(padding: const EdgeInsets.fromLTRB(0, 14, 0, 40), children: [
                    RowsCard(indent: 78, children: [for (final l in g.lists) SeriesRow(list: l, icon: _icon(g.name), lessons: false)]),
                  ]),
              ]),
            ),
          );
        },
      );
}

/// The lessons of the site: the fields of knowledge as chips on top, and
/// under them the books of the chosen field, each opening in place.
class SiteLessonsView extends StatefulWidget {
  /// The field shown first.
  final int initial;
  const SiteLessonsView({super.key, this.initial = 0});

  @override
  State<SiteLessonsView> createState() => _SiteLessonsViewState();
}

class _SiteLessonsViewState extends State<SiteLessonsView> {
  late int _at = widget.initial;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: SiteData.instance,
        builder: (context, _) {
          final fields = SiteData.instance.lessons;
          if (fields.isEmpty) {
            return const EmptyState(icon: Sf.school_outlined, text: 'تُحمَّل قائمة الدروس…');
          }
          final at = _at.clamp(0, fields.length - 1);
          final f = fields[at];
          return Column(children: [
            const SizedBox(height: 6),
            Pills<int>(
                scroll: true,
                values: [for (var i = 0; i < fields.length; i++) i],
                selected: at,
                label: (i) => fields[i].name,
                onChanged: (i) => setState(() => _at = i)),
            Expanded(
              child: ListView(
                key: ValueKey(f.name),
                padding: const EdgeInsets.only(top: 10, bottom: 40),
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 0, 24, 10),
                    child: Text('${f.lists.length} شرحاً · ${f.count} درساً', style: TextStyle(fontFamily: kUiFont, color: mutedOf(context), fontSize: 13)),
                  ),
                  RowsCard(indent: 78, children: [for (final c in f.lists) SeriesRow(key: ValueKey(c.key), list: c, icon: fieldIcon(f.name))]),
                ],
              ),
            ),
          ]);
        },
      );
}

const _levelNames = ['', 'الأول', 'الثاني', 'الثالث', 'الرابع', 'الخامس', 'السادس', 'السابع'];

/// «المتون العلمية»: «مفتاح العلوم» with its seven levels, as the sheikh
/// ordered them.
class MutunTab extends StatelessWidget {
  const MutunTab({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('المتون العلمية')),
        body: ListenableBuilder(
          listenable: SiteData.instance,
          builder: (context, _) {
            final levels = SiteData.instance.levels;
            final whole = SiteData.instance.wholeSet;
            if (levels.isEmpty && whole == null) {
              return const EmptyState(icon: Sf.auto_stories_outlined, text: 'تُحمَّل المتون…');
            }
            return const SingleChildScrollView(padding: EdgeInsets.fromLTRB(0, 10, 0, 40), child: MutunBody());
          },
        ),
      );
}

/// «مفتاح العلوم»: the whole set, then its seven levels.
class MutunBody extends StatelessWidget {
  const MutunBody({super.key});
  @override
  Widget build(BuildContext context) {
    final levels = SiteData.instance.levels;
    final whole = SiteData.instance.wholeSet;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Sheet(
        padding: const EdgeInsets.all(20),
        onTap: whole == null ? null : () => openBook(context, whole),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('مفتاح العلوم', style: TextStyle(fontFamily: kUiFont, color: inkOf(context), fontSize: 23, fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              Text('سلّم المتون الذي رتّبه الشيخ لطالب العلم في سبعة مستويات، يُحفظ ويُدرس مستوى بعد مستوى.',
                  style: TextStyle(fontFamily: kUiFont, color: mutedOf(context), height: 1.7, fontSize: 13.8)),
              if (whole != null) ...[
                const SizedBox(height: 10),
                Text('اقرأ المجموع كاملًا (30 متنًا)', style: TextStyle(fontFamily: kUiFont, color: accentOf(context), fontSize: 14, fontWeight: FontWeight.w700)),
              ],
            ]),
          ),
          const SizedBox(width: 12),
          const SeriesMark(CupertinoIcons.book_fill, size: 64),
        ]),
      ),
      const SizedBox(height: 14),
      RowsCard(children: [
        for (final b in levels)
          InkWell(
            onTap: () => openBook(context, b),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(children: [
                Container(
                  width: 44,
                  height: 44,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), gradient: toneGrad(context, alpha: isDark(context) ? .20 : .11)),
                  child: Text('${b.level}', style: TextStyle(fontFamily: kUiFont, fontSize: 19, fontWeight: FontWeight.w800, color: accentOf(context))),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('المستوى ${_levelNames[b.level.clamp(0, 7)]}',
                        style: TextStyle(fontFamily: kUiFont, fontSize: 16.5, fontWeight: FontWeight.w700, color: inkOf(context))),
                    Text('متون هذا المستوى', style: TextStyle(fontFamily: kUiFont, color: mutedOf(context), fontSize: 13)),
                  ]),
                ),
                Icon(CupertinoIcons.chevron_left, size: 15, color: mutedOf(context).withValues(alpha: .5)),
              ]),
            ),
          ),
      ]),
    ]);
  }
}


/// Opens a shared moment: waits for the index, then the list plays it.
class ClipOpener extends StatefulWidget {
  final String listKey;
  final int id, second;
  const ClipOpener({super.key, required this.listKey, required this.id, required this.second});

  @override
  State<ClipOpener> createState() => _ClipOpenerState();
}

class _ClipOpenerState extends State<ClipOpener> {
  @override
  void initState() {
    super.initState();
    SiteData.instance.load();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: SiteData.instance,
        builder: (context, _) {
          final list = SiteData.instance.listOf(widget.listKey);
          if (list == null) {
            return Scaffold(appBar: AppBar(), body: const Center(child: CircularProgressIndicator()));
          }
          return TrackListScreen(list: list, startId: widget.id, startSecond: widget.second);
        },
      );
}
