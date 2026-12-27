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
import 'trusted_screens.dart' show TrustedFatwaScreen;
import '../widgets/common.dart';
import '../widgets/source_book.dart' show openBook;
import 'audio_library.dart';
import '../ui/cards.dart';
import 'live_tab.dart' show DownloadDot, span;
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

/// And its colour, the same wherever the field shows.
Color fieldTint(String f) => signTint(fieldIcon(f));
Color signTint(IconData i) => Color(switch (i) {
      CupertinoIcons.shield_lefthalf_fill => 0xFF5856D6,
      CupertinoIcons.book_fill => 0xFFAF52DE,
      CupertinoIcons.compass_fill => 0xFF34C759,
      CupertinoIcons.quote_bubble_fill => 0xFF007AFF,
      CupertinoIcons.moon_fill => 0xFF30B0C7,
      CupertinoIcons.pencil_outline => 0xFFFF9500,
      CupertinoIcons.heart_fill => 0xFFFF2D55,
      CupertinoIcons.drop_fill => 0xFF32ADE6,
      CupertinoIcons.person_crop_circle_fill => 0xFFA2845E,
      CupertinoIcons.shield_fill => 0xFFFF3B30,
      CupertinoIcons.waveform => 0xFFAF52DE,
      CupertinoIcons.doc_text_fill => 0xFF30B0C7,
      CupertinoIcons.mic_fill => 0xFF007AFF,
      Sf.mosque => 0xFF34C759,
      _ => 0xFF8E8E93,
    });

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
                    value: part, strokeWidth: size * .055, strokeCap: StrokeCap.round, color: signTint(icon), backgroundColor: signTint(icon).withValues(alpha: .16))),
          if (part > 0)
            Container(
              width: size * .78,
              height: size * .78,
              decoration: BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color.lerp(signTint(icon), Colors.white, .22)!.withValues(alpha: .9), signTint(icon).withValues(alpha: .8)])),
              child: Icon(icon, size: size * .42, color: Colors.white),
            )
          else
            IconSquare(icon, color: signTint(icon), size: size * .92),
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
  Set<int>? _pick; // choosing some to download: their numbers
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
    toast(context, failed == 0 ? (list.length == _all?.length ? 'نُزّلت السلسلة، وتُسمع الآن بلا إنترنت' : 'نُزّلت، وتُسمع الآن بلا إنترنت') : 'تعذّر تنزيل $failed، أعد المحاولة لاحقاً', bad: failed > 0);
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
    final repo = Repository.instance, seriesId = 'series:${widget.list.key}';
    final lesson = widget.list.key.startsWith('c');
    return Scaffold(
      appBar: AppBar(actions: [
        ListenableBuilder(
          listenable: repo,
          builder: (context, _) {
            final on = repo.isFavorite(seriesId);
            return TopAction(on ? CupertinoIcons.star_fill : CupertinoIcons.star,
                tip: 'المفضلة', color: on ? const Color(0xFFFF9500) : null, onTap: () {
              repo.toggleFavorite(seriesId);
              toast(context, on ? 'أُزيلت من المفضلة' : 'أُضيفت إلى «المفضلة» في المكتبة');
            });
          },
        ),
        TopAction(CupertinoIcons.square_pencil, tip: 'ملاحظاتي', onTap: () => trackNote(context, seriesId, widget.list.name)),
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
              : ListenableBuilder(
                  listenable: Listenable.merge([repo, TrackNotes.I]),
                  builder: (context, _) => CustomScrollView(slivers: [
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 0),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        Text(widget.list.name,
                            style: TextStyle(fontFamily: kUiFont, fontSize: 27, fontWeight: FontWeight.w800, height: 1.4, color: inkOf(context))),
                        const SizedBox(height: 14),
                        Center(
                          child: SizedBox(
                            width: 108,
                            height: 108,
                            child: Stack(alignment: Alignment.center, children: [
                              Container(
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: Pal.card(context),
                                  border: Border.all(color: accentOf(context).withValues(alpha: .22), width: 2),
                                  boxShadow: const [BoxShadow(color: Color(0x14000000), blurRadius: 16, offset: Offset(0, 5))],
                                ),
                              ),
                              if (done > 0)
                                SizedBox.expand(
                                    child: CircularProgressIndicator(value: done / all.length, strokeWidth: 4, strokeCap: StrokeCap.round, color: accentOf(context))),
                              ToneShade(child: Icon(widget.icon, size: 46, color: accentOf(context))),
                            ]),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text('${all.length} ${lesson ? 'درسًا' : 'تسجيلًا'}${done > 0 ? ' · سمعت $done' : ''} · الشيخ سلمان العماد',
                            textAlign: TextAlign.center, style: TextStyle(fontFamily: kUiFont, fontSize: 13.8, color: mutedOf(context))),
                        const SizedBox(height: 16),
                        Row(children: [
                          Expanded(
                            child: SoftButton(
                                height: 52,
                                label: done > 0 && done < all.length ? 'تابع' : 'تشغيل',
                                icon: CupertinoIcons.play_fill,
                                onTap: () => playTracks(context, widget.list, all, go)),
                          ),
                          const SizedBox(width: 11),
                          Expanded(
                            child: lesson
                                ? SoftButton(
                                    height: 52, soft: true, label: 'من البداية', icon: CupertinoIcons.arrow_counterclockwise, onTap: () => playTracks(context, widget.list, all, 0))
                                : SoftButton(
                                    height: 52,
                                    soft: true,
                                    label: 'عشوائي',
                                    icon: CupertinoIcons.shuffle,
                                    onTap: () => playTracks(context, widget.list, [...all]..shuffle(), 0)),
                          ),
                        ]),
                        const SizedBox(height: 22),
                        Row(children: [
                          Expanded(
                              child: Text(lesson ? 'قائمة الدروس' : 'القائمة',
                                  style: TextStyle(fontFamily: kUiFont, fontSize: 18, fontWeight: FontWeight.w800, color: inkOf(context)))),
                          if (!kIsWeb && _dlDone < 0 && all.length > 1)
                            TextButton(onPressed: () => setState(() => _pick = _pick == null ? {} : null), child: Text(_pick == null ? 'اختر' : 'إلغاء')),
                          if (!kIsWeb && _pick == null)
                            TextButton.icon(
                              icon: Icon(_dlDone >= 0 ? CupertinoIcons.stop_circle_fill : CupertinoIcons.arrow_down_circle_fill, size: 20),
                              label: Text(_dlDone >= 0 ? '$_dlDone من $_dlTotal · أوقف' : 'تحميل الكل'),
                              onPressed: () => _dlDone >= 0 ? _stop = true : _downloadAll(all),
                            ),
                        ]),
                        if (_pick != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: SoftButton(
                                height: 48,
                                icon: CupertinoIcons.arrow_down_circle_fill,
                                label: _pick!.isEmpty ? 'اضغط على ما تريد تنزيله' : 'نزّل ${_pick!.length} مما اخترت',
                                onTap: _pick!.isEmpty
                                    ? null
                                    : () {
                                        final chosen = [for (final t in all) if (_pick!.contains(t.id)) t];
                                        setState(() => _pick = null);
                                        _downloadAll(chosen);
                                      }),
                          ),
                        if (_dlDone >= 0) Padding(padding: const EdgeInsets.only(top: 4), child: ProgressLine(_dlTotal == 0 ? 0 : _dlDone / _dlTotal)),
                      ]),
                    ),
                  ),
                  if (all.length > 8)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                        child: SearchPill(
                            controller: _ctl, autofocus: false, hint: 'ابحث في ${all.length} تسجيلاً', onChanged: (v) => setState(() => _q = v)),
                      ),
                    ),
                  const SliverToBoxAdapter(child: SizedBox(height: 12)),
                  if (list.isEmpty)
                    const SliverToBoxAdapter(child: EmptyState(icon: Sf.headphones_outlined, text: 'لا نتائج'))
                  else
                    SliverList.builder(
                      itemCount: list.length,
                      itemBuilder: (context, i) => _row(context, all, list, i, cur, playing),
                    ),
                  SliverToBoxAdapter(child: SizedBox(height: MediaQuery.paddingOf(context).bottom + 32)),
                ])),
    );
  }

  /// One lesson: its number (or what it is doing now), its name with his note, then the star, the
  /// download, and the rest in a menu.
  Widget _row(BuildContext context, List<SiteTrack> all, List<SiteTrack> list, int i, String? cur, bool playing) {
    final t = list[i], it = _item(widget.list, t), heard = _heard.contains(it.key), on = cur == t.url;
    final repo = Repository.instance, id = 'track:${it.ref}', star = repo.isFavorite(id), note = TrackNotes.I.of(id);
    final tone = accentOf(context), soft = mutedOf(context);
    return ListCell(
      first: i == 0,
      last: i == list.length - 1,
      indent: 60,
      child: InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          final p = _pick;
          if (p != null) return setState(() => p.contains(t.id) ? p.remove(t.id) : p.add(t.id));
          on ? AudioCenter.instance.toggle() : playTracks(context, widget.list, list, i);
        },
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(12, 9, 2, 9),
          child: Row(children: [
            if (_pick != null)
              SizedBox(width: 36, height: 36, child: Icon(_pick!.contains(t.id) ? CupertinoIcons.checkmark_circle_fill : CupertinoIcons.circle, size: 26, color: _pick!.contains(t.id) ? tone : soft.withValues(alpha: .5)))
            else
            Container(
              width: 36,
              height: 36,
              alignment: Alignment.center,
              decoration: BoxDecoration(shape: BoxShape.circle, color: tone.withValues(alpha: on ? 1 : .11)),
              child: on
                  ? Icon(playing ? CupertinoIcons.pause_fill : CupertinoIcons.play_fill, size: 16, color: isDark(context) ? Colors.black : Colors.white)
                  : Text('${all.indexOf(t) + 1}',
                      textScaler: TextScaler.noScaling, style: TextStyle(fontFamily: kUiFont, fontSize: 13, fontWeight: FontWeight.w700, color: tone)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(t.title,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontFamily: kUiFont,
                        fontSize: 15.3,
                        height: 1.45,
                        fontWeight: on ? FontWeight.w800 : FontWeight.w600,
                        color: on ? tone : inkOf(context).withValues(alpha: heard ? .6 : 1))),
                if (heard) Text('سمعته', style: TextStyle(fontFamily: kUiFont, fontSize: 12, color: soft)),
                if (note.isNotEmpty)
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Padding(padding: const EdgeInsets.only(top: 3), child: Icon(CupertinoIcons.square_pencil, size: 13, color: tone)),
                    const SizedBox(width: 5),
                    Expanded(
                        child: Text(note, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: kUiFont, fontSize: 12.5, height: 1.5, color: soft))),
                  ]),
              ]),
            ),
            InkResponse(
              radius: 22,
              onTap: () {
                HapticFeedback.selectionClick();
                repo.toggleFavorite(id);
              },
              child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 8),
                  child: Icon(star ? CupertinoIcons.star_fill : CupertinoIcons.star, size: 20, color: star ? const Color(0xFFFF9500) : soft.withValues(alpha: .45))),
            ),
            if (!kIsWeb) DownloadDot(it, size: 27),
            Builder(
              builder: (b) => InkResponse(
                radius: 22,
                onTap: () => _menu(b, list, i, heard),
                child: Padding(padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 8), child: Icon(CupertinoIcons.ellipsis, size: 19, color: soft)),
              ),
            ),
          ]),
        ),
      ),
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
      const MenuItem('note', 'ملاحظة على الدرس', CupertinoIcons.square_pencil),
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
      case 'note':
        await trackNote(context, 'track:${it.ref}', it.title);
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
      body: ListView(padding: const EdgeInsets.fromLTRB(12, 0, 12, 120), children: [
              _AiDoor(q),
              if (q.length < 2)
                const Padding(
                    padding: EdgeInsets.only(top: 40),
                    child: EmptyState(icon: Sf.search, text: 'اكتب كلمة أو أكثر\nيبحث في عناوين الصوتيات والدروس، وفي الكتب، وفي المقالات والأجوبة')),
              if (!_ready && q.length > 1) const Padding(padding: EdgeInsets.all(16), child: LinearProgressIndicator()),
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
              if (q.length > 1 && _ready && hits.isEmpty && books.isEmpty && texts.isEmpty)
                const Padding(padding: EdgeInsets.only(top: 60), child: EmptyState(icon: Sf.search_off, text: 'لا نتائج')),
            ]),
    );
  }
}

/// The AI's own place in the search: he chooses where it looks, and what he wrote goes with him.
class _AiDoor extends StatelessWidget {
  final String q;
  const _AiDoor(this.q);

  @override
  Widget build(BuildContext context) {
    final tone = accentOf(context);
    Widget way(IconData i, Color c, String t, String line, Widget page) => InkWell(
          onTap: () {
            FocusScope.of(context).unfocus();
            pushPage<void>(context, page);
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(children: [
              IconSquare(i, color: c, size: 38),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(t, style: TextStyle(fontFamily: kUiFont, fontSize: 15.5, fontWeight: FontWeight.w700, height: 1.4, color: inkOf(context))),
                  Text(line, style: TextStyle(fontFamily: kUiFont, fontSize: 12.6, fontWeight: FontWeight.w500, height: 1.5, color: mutedOf(context))),
                ]),
              ),
              Icon(CupertinoIcons.chevron_left, size: 16, color: mutedOf(context)),
            ]),
          ),
        );
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 4),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
          child: Row(children: [
            Icon(CupertinoIcons.lightbulb_fill, size: 18, color: tone),
            const SizedBox(width: 7),
            Expanded(
              child: Text(q.length < 2 ? 'ابحث بالذكاء الاصطناعي في' : 'ابحث بالذكاء الاصطناعي عن «$q» في',
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: kUiFont, fontSize: 14.8, fontWeight: FontWeight.w700, color: tone)),
            ),
          ]),
        ),
        RowsCard(margin: EdgeInsets.zero, indent: 64, children: [
          way(CupertinoIcons.mic_fill, const Color(0xFF007AFF), 'دروس الشيخ وتفريغاتها ومقالاته', 'يجيبك من كلام الشيخ، ويدلّك على الدقيقة التي قاله فيها', LessonsSearchScreen(initial: q)),
          way(CupertinoIcons.book_fill, const Color(0xFFA2845E), 'كتب العلماء الثقات', 'يبحث في كتبهم ويأتيك بالنص والكتاب والصفحة', TrustedFatwaScreen(initial: q)),
        ]),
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

/// «أكمل من حيث توقفت»: the last two recordings he left in the middle, and the last piece he read.
class ContinueListeningCard extends StatefulWidget {
  /// On the lessons' page the recordings alone.
  final bool reading;
  const ContinueListeningCard({super.key, this.reading = false});

  @override
  State<ContinueListeningCard> createState() => _ContinueListeningCardState();
}

class _ContinueListeningCardState extends State<ContinueListeningCard> {
  List<(AudioItem, int, int)> _l = const [];
  String? _was;

  @override
  void initState() {
    super.initState();
    _read();
    AudioCenter.instance.addListener(_moved);
  }

  @override
  void dispose() {
    AudioCenter.instance.removeListener(_moved);
    super.dispose();
  }

  void _moved() {
    final a = AudioCenter.instance, now = '${a.current?.url}${a.playing}';
    if (now == _was) return;
    _was = now;
    _read();
  }

  Future<void> _read() async {
    final l = await AudioCenter.unfinished();
    if (mounted) setState(() => _l = l);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Repository.instance,
        builder: (context, _) {
          final repo = Repository.instance, now = AudioCenter.instance.current?.url;
          final l = [for (final x in _l) if (x.$1.url != now) x].take(2).toList();
          final f = !widget.reading || repo.lastFatwaId.isEmpty ? null : repo.findById(repo.lastFatwaId);
          if (l.isEmpty && f == null) return const SizedBox.shrink();
          Widget row({required Widget face, required String title, required Widget under, required VoidCallback onTap, VoidCallback? forget}) => InkWell(
                onTap: onTap,
                child: Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(14, 9, 4, 9),
                  child: Row(children: [
                    face,
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontFamily: kUiFont, fontSize: 15.2, height: 1.45, fontWeight: FontWeight.w700, color: inkOf(context))),
                        under,
                      ]),
                    ),
                    if (forget != null)
                      IconButton(
                          tooltip: 'أزله من هنا',
                          style: IconButton.styleFrom(backgroundColor: Colors.transparent),
                          icon: Icon(CupertinoIcons.xmark, size: 14, color: mutedOf(context).withValues(alpha: .7)),
                          onPressed: forget)
                    else
                      const SizedBox(width: 12),
                  ]),
                ),
              );
          final small = TextStyle(fontFamily: kUiFont, fontSize: 12.2, height: 1.5, fontWeight: FontWeight.w500, color: mutedOf(context));
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const GroupHead('أكمل من حيث توقفت'),
            RowsCard(indent: 66, children: [
              for (final (it, pos, dur) in l)
                row(
                  face: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(shape: BoxShape.circle, gradient: toneGrad(context)),
                    child: Icon(CupertinoIcons.play_fill, size: 17, color: isDark(context) ? Colors.black : Colors.white),
                  ),
                  title: it.title,
                  under: Row(children: [
                    if (dur > 0) ...[Expanded(child: ProgressLine((pos / dur).clamp(0.0, 1.0), height: 3.5)), const SizedBox(width: 10)],
                    Text(dur > pos ? 'بقي ${span(dur - pos)}' : 'توقفت عند ${PlayerSheet.fmt(Duration(seconds: pos))}', style: small),
                  ]),
                  onTap: () {
                    AudioCenter.instance.play(it);
                    PlayerSheet.open(context);
                  },
                  forget: () => AudioCenter.forget(it.url).then((_) => _read()),
                ),
              if (f != null)
                row(
                  face: const IconSquare(CupertinoIcons.doc_text_fill, color: Color(0xFF30B0C7), size: 40),
                  title: f.title,
                  under: Text('آخر ما قرأت', style: small),
                  onTap: () => openFatwa(context, f),
                ),
            ]),
          ]);
        },
      );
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

/// One text of a level: its name, who wrote it as printed on its title page, and the page it begins at.
typedef Matn = (String name, String by, int page);
const _sh = 'الشيخ سلمان العماد', _mw = 'الإمام محمد بن عبد الوهاب';

/// What each level holds, as printed in it.
const _mutunOf = <int, List<Matn>>{
  1: [('ثلاثة الأصول وأدلتها', _mw, 11), ('تحفة الأطفال', 'سليمان الجمزوري', 53), ('الأربعون النووية', 'يحيى بن شرف النووي', 75), ('المعين في ترتيب الأربعين', '', 138)],
  2: [
    ('القصيدة اللامية', 'منسوبة لشيخ الإسلام ابن تيمية', 10),
    ('نواقض الإسلام', _mw, 16),
    ('القواعد الأربع', _mw, 24),
    ('المنظومة الحائية', 'أبو بكر بن أبي داود السجستاني', 35),
    ('نظم المهمات في الوضوء والصلاة', _sh, 46),
    ('المنظومة البيقونية', 'عمر بن محمد البيقوني', 72),
    ('المقدمة الآجرومية', 'محمد بن محمد الصنهاجي', 81),
  ],
  3: [
    ('المقدمة الجزرية', 'محمد بن محمد ابن الجزري', 9),
    ('نخبة الفكر', 'الحافظ ابن حجر', 53),
    ('الإدلاء بنظم قواعد الإملاء', _sh, 81),
    ('نظم القواعد المثلى', _sh, 100),
    ('منظومة القواعد الفقهية', 'عبد الرحمن بن ناصر السعدي', 111),
  ],
  4: [('كتاب التوحيد', _mw, 9), ('المفيد في ترتيب أبواب التوحيد', '', 203)],
  5: [
    ('تسهيل الطرقات في نظم الورقات', 'شرف الدين العمريطي', 10),
    ('متن الرحبية', 'محمد بن علي الرحبي', 80),
    ('فتح المغيث بنظم جمل المواريث', _sh, 129),
    ('القصيدة السلفية', _sh, 160),
  ],
  6: [
    ('العقيدة الطحاوية', 'أبو جعفر الطحاوي', 10),
    ('تحفة الطلاب بنظم غرر الآداب', _sh, 52),
    ('منظومة التفسير', 'عبد العزيز الزمزمي', 77),
    ('الأرجوزة الميئية', 'ابن أبي العز الحنفي', 153),
  ],
  7: [
    ('بلغة البلاغة', _sh, 10),
    ('الدليل إلى علمي الخليل', _sh, 60),
    ('مفاتيح الشعر', 'عبد العزيز بن سرايا الحلي', 86),
    ('التعريف بأهم قواعد التصريف', _sh, 93),
    ('نظم مثلث قطرب', 'عبد الوهاب المهلبي', 137),
    ('تذكرة بأحوال الآخرة', _sh, 158),
  ],
};
String _mutunCount(int n) => n == 2 ? 'متنان' : '$n متون';

/// The mark of «مفتاح العلوم»: the icon of «مكتبة العلماء السلفية», as it is.
class MiftahMark extends StatelessWidget {
  final double size;
  const MiftahMark({super.key, this.size = 56});
  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        clipBehavior: Clip.antiAlias,
        decoration: ShapeDecoration(
          color: const Color(0xFFFCF9F2),
          shape: ContinuousRectangleBorder(borderRadius: BorderRadius.circular(size * .5), side: BorderSide(color: Colors.black.withValues(alpha: isDark(context) ? 0 : .08))),
          shadows: [BoxShadow(color: Colors.black.withValues(alpha: isDark(context) ? .3 : .1), blurRadius: size * .2, offset: Offset(0, size * .06))],
        ),
        child: Image.asset('assets/images/miftah.webp', fit: BoxFit.cover, filterQuality: FilterQuality.medium),
      );
}

/// The number of a level, all in the paper and ink of the mark.
class _LevelMark extends StatelessWidget {
  final int n;
  final double size;
  final IconData? icon;
  const _LevelMark(this.n, {this.size = 44, this.icon});
  @override
  Widget build(BuildContext context) {
    final dark = isDark(context), ink = dark ? const Color(0xFFF2E9D8) : const Color(0xFF1B1A18);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: ShapeDecoration(
        color: dark ? const Color(0xFF3A352C) : const Color(0xFFF5EEDF),
        shape: ContinuousRectangleBorder(borderRadius: BorderRadius.circular(size * .5)),
      ),
      child: icon != null
          ? Icon(icon, size: size * .42, color: ink)
          : Text('$n', textScaler: TextScaler.noScaling, style: TextStyle(fontFamily: kUiFont, color: ink, fontSize: size * .44, height: 1.2, fontWeight: FontWeight.w800)),
    );
  }
}

/// «مفتاح العلوم» at the head of the home page: the first three levels, then «المزيد» with an arrow.
class MutunHead extends StatelessWidget {
  const MutunHead({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: SiteData.instance,
        builder: (context, _) {
          final levels = SiteData.instance.levels;
          if (levels.length < 3) return const SizedBox.shrink();
          void all() => pushPage<void>(context, const MutunTab());
          Widget cell(Widget top, String name, VoidCallback tap) => Expanded(
                child: Pulse(
                  low: .94,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () {
                      HapticFeedback.selectionClick();
                      tap();
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        top,
                        const SizedBox(height: 7),
                        FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(name, maxLines: 1, style: TextStyle(fontFamily: kUiFont, fontSize: 13, height: 1.4, fontWeight: FontWeight.w700, color: inkOf(context)))),
                      ]),
                    ),
                  ),
                ),
              );
          return SoftCard(
            margin: const EdgeInsets.fromLTRB(16, 14, 16, 0),
            radius: 26,
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            onTap: all,
            child: Column(children: [
              Row(children: [
                const MiftahMark(size: 58),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('مفتاح العلوم', style: TextStyle(fontFamily: kUiFont, fontSize: 20, height: 1.4, fontWeight: FontWeight.w800, color: inkOf(context))),
                    Text('ثلاثون متنًا في سبعة مستويات', style: TextStyle(fontFamily: kUiFont, fontSize: 13.5, height: 1.5, color: mutedOf(context))),
                  ]),
                ),
                Icon(CupertinoIcons.chevron_left, size: 17, color: mutedOf(context).withValues(alpha: .6)),
              ]),
              const Padding(padding: EdgeInsets.only(top: 14, bottom: 4), child: RowLine(indent: 0)),
              Row(children: [
                for (final b in levels.take(3)) cell(_LevelMark(b.level, size: 50), _levelNames[b.level.clamp(0, 7)], () => pushPage<void>(context, LevelScreen(b))),
                cell(const _LevelMark(0, size: 50, icon: CupertinoIcons.arrow_left), 'المزيد', all),
              ]),
            ]),
          );
        },
      );
}

TextStyle _mt(BuildContext c, double size, FontWeight w, {bool muted = false, double h = 1.45}) =>
    TextStyle(fontFamily: kUiFont, fontSize: size, height: h, fontWeight: w, color: muted ? mutedOf(c) : inkOf(c));

/// A small heading over a card.
class _Over extends StatelessWidget {
  final String text;
  const _Over(this.text);
  @override
  Widget build(BuildContext context) =>
      Padding(padding: const EdgeInsets.fromLTRB(28, 22, 28, 8), child: Text(text, style: _mt(context, 14, FontWeight.w700, muted: true)));
}

/// «مفتاح العلوم»: the whole set, then its seven levels in one list.
class MutunBody extends StatelessWidget {
  const MutunBody({super.key});
  @override
  Widget build(BuildContext context) {
    final levels = SiteData.instance.levels;
    final whole = SiteData.instance.wholeSet;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SoftCard(
        margin: const EdgeInsets.symmetric(horizontal: 16),
        radius: 26,
        padding: const EdgeInsets.fromLTRB(18, 24, 18, 18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Center(child: MiftahMark(size: 92)),
          const SizedBox(height: 14),
          Text('مفتاح العلوم', textAlign: TextAlign.center, style: _mt(context, 25, FontWeight.w800, h: 1.4)),
          const SizedBox(height: 2),
          Text('سلّم المتون الذي رتّبه الشيخ لطالب العلم،\nيُحفظ ويُدرس مستوى بعد مستوى.', textAlign: TextAlign.center, style: _mt(context, 14, FontWeight.w400, muted: true, h: 1.7)),
          if (whole != null) ...[
            const SizedBox(height: 16),
            SoftButton(label: 'اقرأ المجموع كاملًا', icon: CupertinoIcons.book, height: 50, onTap: () => openBook(context, whole)),
          ],
        ]),
      ),
      const _Over('المستويات'),
      RowsCard(indent: 74, children: [
        for (final b in levels)
          InkWell(
            onTap: () => pushPage<void>(context, LevelScreen(b)),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 13, 14, 13),
              child: Row(children: [
                _LevelMark(b.level, size: 46),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Expanded(child: Text('المستوى ${_levelNames[b.level.clamp(0, 7)]}', style: _mt(context, 16.5, FontWeight.w800, h: 1.4))),
                      Text(_mutunCount((_mutunOf[b.level] ?? const []).length), style: _mt(context, 13, FontWeight.w500, muted: true)),
                    ]),
                    Text([for (final m in _mutunOf[b.level] ?? const <Matn>[]) m.$1].join('، '), maxLines: 1, overflow: TextOverflow.ellipsis, style: _mt(context, 13, FontWeight.w400, muted: true, h: 1.6)),
                  ]),
                ),
                const SizedBox(width: 8),
                Icon(CupertinoIcons.chevron_left, size: 15, color: mutedOf(context).withValues(alpha: .55)),
              ]),
            ),
          ),
      ]),
    ]);
  }
}

/// One level: reading it from where he stopped, and its texts, each opening at its own page.
class LevelScreen extends StatefulWidget {
  final Book book;
  const LevelScreen(this.book, {super.key});
  @override
  State<LevelScreen> createState() => _LevelScreenState();
}

class _LevelScreenState extends State<LevelScreen> {
  int _at = 0;
  @override
  void initState() {
    super.initState();
    _where();
  }

  Future<void> _where() async {
    final p = await SharedPreferences.getInstance();
    if (mounted) setState(() => _at = p.safeInt('book_page_${widget.book.id}') ?? 0);
  }

  Future<void> _read([int? page]) async {
    await openBook(context, widget.book, startPage: page);
    if (mounted) _where();
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.book.level, mutun = _mutunOf[n] ?? const <Matn>[];
    Book? near(int d) {
      for (final b in SiteData.instance.levels) {
        if (b.level == n + d) return b;
      }
      return null;
    }

    final prev = near(-1), next = near(1), resumed = _at > 1;
    Widget go(Book b, bool forward) => Expanded(
          child: SoftButton(
              soft: true,
              height: 50,
              label: 'المستوى ${_levelNames[b.level.clamp(0, 7)]}',
              icon: forward ? CupertinoIcons.arrow_left : CupertinoIcons.arrow_right,
              onTap: () => Navigator.of(context).pushReplacement(MaterialPageRoute<void>(builder: (_) => LevelScreen(b)))),
        );
    return Scaffold(
      appBar: AppBar(title: Text('المستوى ${_levelNames[n.clamp(0, 7)]}')),
      body: ListView(padding: const EdgeInsets.fromLTRB(0, 6, 0, 40), children: [
        SoftCard(
          margin: const EdgeInsets.symmetric(horizontal: 16),
          radius: 26,
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
          child: Column(children: [
            Row(children: [
              const MiftahMark(size: 66),
              const SizedBox(width: 15),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('مفتاح العلوم', style: _mt(context, 13.5, FontWeight.w600, muted: true)),
                  Text('المستوى ${_levelNames[n.clamp(0, 7)]}', style: _mt(context, 22, FontWeight.w800, h: 1.4)),
                  Text(_mutunCount(mutun.length), style: _mt(context, 13.5, FontWeight.w400, muted: true)),
                ]),
              ),
            ]),
            const SizedBox(height: 16),
            SoftButton(label: resumed ? 'أكمل من صفحة $_at' : 'اقرأ المستوى', icon: CupertinoIcons.book, height: 50, onTap: _read),
          ]),
        ),
        const _Over('متون هذا المستوى'),
        RowsCard(indent: 56, children: [
          for (var i = 0; i < mutun.length; i++)
            InkWell(
              onTap: () => _read(mutun[i].$3),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 13, 14, 13),
                child: Row(children: [
                  SizedBox(width: 26, child: Text('${i + 1}', textAlign: TextAlign.center, style: _mt(context, 17, FontWeight.w700, muted: true))),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(mutun[i].$1, style: _mt(context, 16, FontWeight.w700)),
                      if (mutun[i].$2.isNotEmpty) Text(mutun[i].$2, style: _mt(context, 13, FontWeight.w400, muted: true, h: 1.6)),
                    ]),
                  ),
                  const SizedBox(width: 10),
                  Text('صفحة ${mutun[i].$3}', style: _mt(context, 12.5, FontWeight.w500, muted: true)),
                  const SizedBox(width: 7),
                  Icon(CupertinoIcons.chevron_left, size: 14, color: mutedOf(context).withValues(alpha: .55)),
                ]),
              ),
            ),
        ]),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 0),
          child: Row(children: [
            if (prev != null) go(prev, false),
            if (prev != null && next != null) const SizedBox(width: 10),
            if (next != null) go(next, true),
          ]),
        ),
      ]),
    );
  }
}

// ------------------------------------------------------------------ his notes on a lesson

/// Short notes the listener writes on a lesson or a series, kept on his phone.
class TrackNotes extends ChangeNotifier {
  TrackNotes._() {
    SharedPreferences.getInstance().then((p) {
      try {
        (jsonDecode(p.safeString('trackNotes') ?? '{}') as Map).forEach((k, v) => _m['$k'] = '$v');
      } catch (_) {}
      notifyListeners();
    });
  }
  static final I = TrackNotes._();
  final _m = <String, String>{};
  String of(String id) => _m[id] ?? '';
  Future<void> put(String id, String text) async {
    text.trim().isEmpty ? _m.remove(id) : _m[id] = text.trim();
    notifyListeners();
    (await SharedPreferences.getInstance()).setString('trackNotes', jsonEncode(_m));
  }
}

Future<void> trackNote(BuildContext context, String id, String title) async {
  final had = TrackNotes.I.of(id);
  final t = await askText(context, 'ملاحظتك على «$title»', initial: had, hint: 'اكتب ما تريد تذكّره', lines: 5);
  if (t == null) return;
  await TrackNotes.I.put(id, t);
  if (context.mounted && t.trim() != had) toast(context, t.trim().isEmpty ? 'حُذفت الملاحظة' : 'حُفظت الملاحظة');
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
