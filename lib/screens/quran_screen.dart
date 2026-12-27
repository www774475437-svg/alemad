import 'dart:async';
import 'dart:convert';

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart' hide Icon;
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/day_stats.dart';
import '../services/safe_prefs.dart';

import '../data/mushaf.dart';
import '../data/repository.dart' show Repository;
import '../services/audio_center.dart';
import '../services/reciters.dart';
import '../theme.dart';
import '../widgets/common.dart' show EmptyState;
import '../widgets/common.dart' show kGoldChip;
import '../ui/kit.dart';
import '../ui/sf.dart';
import '../widgets/mushaf_page.dart';
import 'reciters_screen.dart' show pickReciter;

/// The Quran text (Uthmani script, Hafs), bundled with the app and loaded
/// only when the mushaf is first opened. Pages follow the Madinah mushaf.
class QuranData {
  QuranData._();
  static QuranData? _instance;
  static Future<QuranData>? _loading;

  late final List<String> names; // surah names
  late final List<int> counts; // verses in each surah
  late final List<int> surahPage; // first page of each surah
  late final List<int> surahStart; // global index of each surah's first verse
  late final List<int> pageStart; // global index of each page's first verse
  late final List<int> juzPage; // first page of each juz
  late final List<String> verses; // as printed, each ending with its number mark
  late final List<String> simple; // plain spelling, for search

  static const pages = 604;

  static Future<QuranData> load() => _loading ??= () async {
        final j = jsonDecode(await rootBundle.loadString('assets/data/quran.json')) as Map<String, dynamic>;
        final d = QuranData._();
        final s = j['s'] as List;
        d.names = [for (final e in s) '${(e as List)[0]}'];
        d.counts = [for (final e in s) ((e as List)[1] as num).toInt()];
        d.surahPage = [for (final e in s) ((e as List)[2] as num).toInt()];
        var acc = 0;
        d.surahStart = [
          for (final c in d.counts) (() {
            final v = acc;
            acc += c;
            return v;
          })(),
        ];
        d.pageStart = [for (final e in j['p'] as List) (e as num).toInt()];
        d.juzPage = [for (final e in j['j'] as List) (e as num).toInt()];
        d.verses = [for (final e in j['v'] as List) '$e'];
        d.simple = [for (final e in (j['e'] ?? j['v']) as List) plain('$e')];
        _instance = d;
        return d;
      }();

  /// (surah 1-based, verse 1-based) of a global verse index.
  /// The words of a verse without the number mark at its end.
  String words(int index) {
    final v = verses[index];
    // Only the LAST no-break space separates the number mark: a verse that
    // opens with the quarter mark ۞ has another one right after that mark.
    final i = v.lastIndexOf('\u00A0');
    return (i < 0 ? v : v.substring(0, i)).trim();
  }

  static const juzNames = [
    'الأول', 'الثاني', 'الثالث', 'الرابع', 'الخامس', 'السادس', 'السابع', 'الثامن', 'التاسع', 'العاشر',
    'الحادي عشر', 'الثاني عشر', 'الثالث عشر', 'الرابع عشر', 'الخامس عشر', 'السادس عشر', 'السابع عشر',
    'الثامن عشر', 'التاسع عشر', 'العشرون', 'الحادي والعشرون', 'الثاني والعشرون', 'الثالث والعشرون',
    'الرابع والعشرون', 'الخامس والعشرون', 'السادس والعشرون', 'السابع والعشرون', 'الثامن والعشرون',
    'التاسع والعشرون', 'الثلاثون',
  ];

  /// The number mark at the end of a verse (drawn by the mushaf font).
  String mark(int index) {
    final v = verses[index];
    final i = v.lastIndexOf('\u00A0');
    return i < 0 ? '' : v.substring(i);
  }

  (int, int) at(int index) {
    var lo = 0, hi = surahStart.length - 1;
    while (lo < hi) {
      final mid = (lo + hi + 1) >> 1;
      if (surahStart[mid] <= index) {
        lo = mid;
      } else {
        hi = mid - 1;
      }
    }
    return (lo + 1, index - surahStart[lo] + 1);
  }

  int indexOf(int surah, int verse) => surahStart[surah - 1] + verse - 1;

  /// Page (1-based) that holds a global verse index.
  int pageOf(int index) {
    var lo = 0, hi = pageStart.length - 1;
    while (lo < hi) {
      final mid = (lo + hi + 1) >> 1;
      if (pageStart[mid] <= index) {
        lo = mid;
      } else {
        hi = mid - 1;
      }
    }
    return lo + 1;
  }

  /// The verse that holds a quoted piece of Quran text, or null.
  int? find(String quoted) {
    final t = plain(quoted).replaceAll(RegExp(r'[^\u0621-\u064A ]'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
    if (t.length < 6) return null;
    final list = simple;
    for (var i = 0; i < list.length; i++) {
      if (list[i].contains(t)) return i;
    }
    // A quote that runs over several verses: look for its first words.
    final words = t.split(' ');
    if (words.length >= 4) {
      final head = words.take(4).join(' ');
      for (var i = 0; i < list.length; i++) {
        if (list[i].contains(head)) return i;
      }
    }
    return null;
  }

  int juzOfPage(int page) {
    var j = 1;
    for (var i = 0; i < juzPage.length; i++) {
      if (juzPage[i] <= page) j = i + 1;
    }
    return j;
  }

  static String digits(int n) => '$n';

  /// Plain letters only, for searching.
  static String plain(String s) => s
      .replaceAll(RegExp('[\\u064B-\\u065F\\u0670\\u06D6-\\u06ED\\u0640]'), '')
      .replaceAll(RegExp('[ٱأإآ]'), 'ا')
      .replaceAll('ى', 'ي')
      .replaceAll('ة', 'ه');
}

const _markColors = <String, Color>{
  'yellow': Color(0xFFFFD54F),
  'red': Color(0xFFE57373),
  'green': Color(0xFF81C784),
  'blue': Color(0xFF64B5F6),
};
const _markNames = <String, String>{'yellow': 'أصفر', 'red': 'أحمر', 'green': 'أخضر', 'blue': 'أزرق'};

/// Coloured bookmarks: verse index → colour and the time it was saved.
class QuranMarks extends ChangeNotifier {
  QuranMarks._();
  static final QuranMarks instance = QuranMarks._();
  Map<int, (String, int)> marks = {};
  bool _loaded = false;

  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    final p = await SharedPreferences.getInstance();
    try {
      final raw = jsonDecode(p.safeString('quranMarks') ?? '{}') as Map<String, dynamic>;
      marks = {
        for (final e in raw.entries)
          int.parse(e.key): ('${(e.value as List)[0]}', ((e.value as List)[1] as num).toInt()),
      };
    } catch (_) {}
    notifyListeners();
  }

  Future<void> put(int index, String? color) async {
    if (color == null) {
      marks.remove(index);
    } else {
      marks[index] = (color, DateTime.now().millisecondsSinceEpoch);
    }
    notifyListeners();
    final p = await SharedPreferences.getInstance();
    await p.setString('quranMarks', jsonEncode({for (final e in marks.entries) '${e.key}': [e.value.$1, e.value.$2]}));
  }
}

/// The mushaf: the pages of the Madinah print, turned like paper. One touch hides or brings the buttons.
class QuranScreen extends StatefulWidget {
  /// Open at the page of this verse (global index) instead of the last page read.
  final int? openAt;

  /// Or at this page.
  final int? page;
  const QuranScreen({super.key, this.openAt, this.page});

  /// True while the mushaf is open: it shows its own player, so the strip at the top hides for a recitation.
  static final open = ValueNotifier<int>(0);

  @override
  State<QuranScreen> createState() => _QuranScreenState();
}

class _QuranScreenState extends State<QuranScreen> {
  QuranData? _q;
  PageController? _pages;
  int _page = 1;
  bool _bars = true;
  int _look = 0; // 0 day, 1 old paper, 2 night
  int? _sel;
  int? _heard; // the verse being recited
  int _khatmaStart = 0; // page the current khatma began at (0 = none)
  int _khatmaDays = 30;
  double? _slide;
  StreamSubscription<Duration>? _follow;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => QuranScreen.open.value++);
    Reciters.I.load();
    AudioCenter.instance.addListener(_onAudio);
    _init();
  }

  Future<void> _init() async {
    final q = await QuranData.load();
    await Mushaf.I.load();
    await QuranMarks.instance.load();
    final p = await SharedPreferences.getInstance();
    if (!mounted) return;
    final dark = Theme.of(context).brightness == Brightness.dark;
    setState(() {
      _q = q;
      _page = widget.page ??
          (widget.openAt != null ? q.pageOf(widget.openAt!) : (p.safeInt('quranPage') ?? 1).clamp(1, QuranData.pages));
      _sel = widget.openAt;
      _pages = PageController(initialPage: _page - 1);
      _look = (p.safeInt('quranLook') ?? ((p.safeBool('quranNight') ?? dark) ? 2 : 0)).clamp(0, 2);
      _khatmaStart = p.safeInt('khatmaStart') ?? 0;
      _khatmaDays = p.safeInt('khatmaDays') ?? 30;
      _heard = verseNow(q);
    });
    Mushaf.I.around(_page);
    if (widget.openAt != null) {
      Future.delayed(const Duration(seconds: 4), () {
        if (mounted) setState(() => _sel = null);
      });
    }
  }

  @override
  void dispose() {
    AudioCenter.instance.removeListener(_onAudio);
    _follow?.cancel();
    scheduleMicrotask(() => QuranScreen.open.value--);
    _pages?.dispose();
    super.dispose();
  }

  /// The page follows the reciter: his verse is lit, and the page turns with him.
  void _onAudio() {
    final q = _q;
    if (q == null || !mounted) return;
    _follow ??= AudioCenter.instance.current?.isQuran == true
        ? AudioCenter.instance.player.positionStream.listen((_) {
            // one file for the whole surah: the verse changes while nothing else does
            if (mounted && AudioCenter.instance.current?.verse == 0 && verseNow(q) != _heard) _onAudio();
          })
        : null;
    final g = verseNow(q);
    final was = _heard;
    if (g != was && g != null) {
      final p = q.pageOf(g);
      if (p != _page && (was == null || q.pageOf(was) == _page)) {
        _pages?.animateToPage(p - 1, duration: const Duration(milliseconds: 380), curve: Curves.easeOutCubic);
      }
    }
    setState(() => _heard = g);
  }

  void _goTo(int page) => _pages?.jumpToPage(page.clamp(1, QuranData.pages) - 1);

  Future<void> _push(Widget w, {bool verse = false}) async {
    final v = await Navigator.of(context).push<int>(MaterialPageRoute(builder: (_) => w));
    if (v == null || !mounted) return;
    if (verse) {
      setState(() => _sel = v);
      Future.delayed(const Duration(seconds: 4), () {
        if (mounted && _sel == v) setState(() => _sel = null);
      });
    }
    _goTo(verse ? _q!.pageOf(v) : v);
  }

  Future<void> _save() async {
    final p = await SharedPreferences.getInstance();
    p.setInt('quranLook', _look);
    p.setBool('quranNight', _look == 2);
    p.setInt('khatmaStart', _khatmaStart);
    p.setInt('khatmaDays', _khatmaDays);
  }

  void _settings() => showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        builder: (ctx) => StatefulBuilder(builder: (ctx, setS) {
          void put(VoidCallback f) {
            setState(f);
            setS(() {});
            _save();
          }

          return SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.only(bottom: 12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                GroupCard(title: 'لون الصفحة', children: [
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: LensTabs(items: const ['نهاري', 'ورقي', 'ليلي'], selected: _look, onChanged: (i) => put(() => _look = i)),
                  ),
                ]),
                GroupCard(title: 'الختمة', children: [
                  SwitchListTile(
                    title: const Text('وِرد الختمة'),
                    subtitle: Text(_khatmaStart == 0 ? 'حدّد مدة، فيظهر لك وِرد اليوم من الصفحات' : 'بدأت من صفحة $_khatmaStart'),
                    value: _khatmaStart != 0,
                    onChanged: (v) => put(() => _khatmaStart = v ? _page : 0),
                  ),
                  if (_khatmaStart != 0)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                      child: Pills<int>(
                          values: const [7, 10, 15, 30, 60, 90],
                          selected: _khatmaDays,
                          label: (d) => '$d يوماً',
                          onChanged: (d) => put(() => _khatmaDays = d)),
                    ),
                ]),
                GroupCard(title: 'القراءة والاستماع', children: [
                  GroupTile(
                      icon: CupertinoIcons.person_crop_circle_fill,
                      title: 'القارئ',
                      subtitle: Reciters.I.current.name,
                      onTap: () {
                        Navigator.pop(ctx);
                        _voice();
                      }),
                  if (!kIsWeb) const _BringMushaf(),
                ]),
              ]),
            ),
          );
        }),
      );

  /// Pages left in the khatma and how many a day.
  String? get _khatmaText {
    if (_khatmaStart == 0) return null;
    final left = QuranData.pages - _page;
    if (left <= 0) return 'أتممت الختمة، تقبّل الله منك';
    final perDay = ((QuranData.pages - _khatmaStart + 1) / _khatmaDays).ceil();
    return 'بقي $left صفحة · وِردك $perDay في اليوم';
  }

  Future<void> _listen() async {
    final q = _q!;
    final a = AudioCenter.instance;
    if (a.current?.isQuran == true) {
      await a.toggle();
      return;
    }
    // from the first verse of the page, to the end of its surah
    await listenFrom(context, q, q.pageStart[_page - 1]);
  }

  /// Another reciter, from the bar of the recitation itself: he goes on from the very verse.
  Future<void> _voice() async {
    final q = _q!, g = _heard, it = AudioCenter.instance.current;
    if (!await pickReciter(context) || !mounted) return;
    if (it == null || !it.isQuran || AudioCenter.instance.current == null) {
      toast(context, 'القارئ الآن: ${Reciters.I.current.name}');
      return;
    }
    await listenFrom(context, q, g ?? q.surahStart[it.surah - 1]);
  }

  void _toHeard() {
    final q = _q!, it = AudioCenter.instance.current;
    if (it == null || !it.isQuran) return;
    _goTo(_heard != null ? q.pageOf(_heard!) : q.surahPage[it.surah - 1]);
  }

  /// The mushaf keeps its own fixed size: the app's text size never changes it.
  @override
  Widget build(BuildContext context) {
    final look = MushafLook.all[_look];
    return Theme(
      data: buildTheme(look.night ? Brightness.dark : Brightness.light, '', Repository.instance.palette == 'black' ? 'teal' : Repository.instance.palette),
      child: MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.noScaling),
        child: AnnotatedRegion<SystemUiOverlayStyle>(
          value: look.night ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
          child: Builder(builder: (c) => _build(c, look)),
        ),
      ),
    );
  }

  Widget _build(BuildContext context, MushafLook look) {
    final q = _q;
    if (q == null) {
      return Scaffold(backgroundColor: look.bg, appBar: AppBar(backgroundColor: look.bg), body: const Center(child: CircularProgressIndicator()));
    }
    final pad = MediaQuery.paddingOf(context);
    final (surah, _) = q.at(q.pageStart[_page - 1]);
    final khatma = _khatmaText, reciting = AudioCenter.instance.current?.isQuran == true;
    final shown = _slide?.round() ?? _page;
    final (sSurah, _) = q.at(q.pageStart[shown - 1]);
    return Scaffold(
      backgroundColor: look.bg,
      body: Stack(children: [
        Positioned.fill(
          child: Padding(
            // the page keeps clear of the buttons while they are shown, and takes the whole screen without them
            padding: EdgeInsets.only(top: pad.top + (_bars ? 54 : 0), bottom: pad.bottom + (_bars ? (reciting ? 136 : 118) : 0)),
            child: GestureDetector(
              onTap: () {
                HapticFeedback.selectionClick();
                setState(() => _bars = !_bars);
              },
              child: ListenableBuilder(
                listenable: QuranMarks.instance,
                builder: (context, _) => PageView.builder(
                  controller: _pages,
                  itemCount: QuranData.pages,
                  onPageChanged: (i) async {
                    setState(() => _page = i + 1);
                    Mushaf.I.around(i + 1);
                    DayStats.I.page(i + 1);
                    final p = await SharedPreferences.getInstance();
                    p.setInt('quranPage', i + 1);
                    p.setInt('quranReadAt', DateTime.now().millisecondsSinceEpoch);
                  },
                  itemBuilder: (context, i) {
                    final (s, _) = q.at(q.pageStart[i]);
                    return MushafPage(
                      key: ValueKey(i),
                      page: i + 1,
                      look: look,
                      juz: 'الجزء ${q.juzOfPage(i + 1)}',
                      surah: 'سورة ${q.names[s - 1]}',
                      nameOf: (n) => q.names[n - 1],
                      onVerse: (g) => verseSheet(this.context, q, g),
                      tint: (g) {
                        if (g == _heard) return look.gold.withValues(alpha: look.night ? .30 : .22);
                        if (g == _sel) return look.gold.withValues(alpha: .32);
                        final m = QuranMarks.instance.marks[g];
                        return m == null ? null : (_markColors[m.$1] ?? kGold).withValues(alpha: look.night ? .30 : .40);
                      },
                    );
                  },
                ),
              ),
            ),
          ),
        ),
        // the top: the way back, where he is (it opens the index), the search and the rest
        AnimatedPositioned(
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
          top: _bars ? pad.top + 6 : -70,
          left: 12,
          right: 12,
          child: Row(children: [
            if (Navigator.of(context).canPop())
              GlassButton(CupertinoIcons.chevron_right, size: 42, tip: 'رجوع', onTap: () => Navigator.of(context).maybePop()),
            const SizedBox(width: 8),
            Expanded(
              child: Pulse(
                child: Glass(
                  radius: 21,
                  child: InkWell(
                    onTap: () => _push(_IndexScreen(q: q)),
                    child: SizedBox(
                      height: 42,
                      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                        Flexible(
                          child: SurahWord(surah, size: 27, color: inkOf(context)),
                        ),
                        const SizedBox(width: 6),
                        Icon(CupertinoIcons.chevron_down, size: 14, color: mutedOf(context)),
                      ]),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            GlassButton(CupertinoIcons.search, size: 42, tip: 'بحث في المصحف', onTap: () => _push(QuranSearchScreen(q: q), verse: true)),
          ]),
        ),
        // the bottom: a line to run through the pages, then the five places
        AnimatedPositioned(
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
          bottom: _bars ? pad.bottom + 6 : -170,
          left: 12,
          right: 12,
          child: Glass(
            radius: 30,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              if (reciting)
                _Reciting(q: q, g: _heard, onVoice: _voice, onPlace: _toHeard, away: _heard != null && q.pageOf(_heard!) != _page)
              else
                SizedBox(
                  height: 44,
                  child: Row(children: [
                    const SizedBox(width: 18),
                    SizedBox(
                        width: 116,
                        child: Text(
                            _slide != null ? '${q.names[sSurah - 1]} · $shown' : (khatma != null ? 'وِرد الختمة' : 'الصفحة $_page من 604'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontFamily: kUiFont, fontSize: 12.5, fontWeight: FontWeight.w600, color: mutedOf(context)))),
                    Expanded(
                      child: khatma != null && _slide == null
                          ? Padding(
                              padding: const EdgeInsetsDirectional.only(end: 18),
                              child: Text(khatma,
                                  textAlign: TextAlign.end,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontFamily: kUiFont, fontSize: 12.5, fontWeight: FontWeight.w700, color: accentOf(context))))
                          : SliderTheme(
                              data: SliderTheme.of(context).copyWith(
                                  trackHeight: 3.5,
                                  thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
                                  overlayShape: const RoundSliderOverlayShape(overlayRadius: 14)),
                              child: Slider(
                                value: _slide ?? _page.toDouble(),
                                min: 1,
                                max: 604,
                                onChanged: (v) => setState(() => _slide = v),
                                onChangeEnd: (v) {
                                  setState(() => _slide = null);
                                  _goTo(v.round());
                                },
                              ),
                            ),
                    ),
                    const SizedBox(width: 6),
                  ]),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 0, 6, 8),
                child: Row(children: [
                  _place(context, CupertinoIcons.list_bullet, 'الفهرس', () => _push(_IndexScreen(q: q))),
                  _place(context, reciting && AudioCenter.instance.playing ? CupertinoIcons.pause_fill : CupertinoIcons.play_fill,
                      reciting && AudioCenter.instance.playing ? 'إيقاف' : 'استماع', _listen),
                  _place(context, CupertinoIcons.book, 'التفسير', () => _push(PageTafsirScreen(q: q, page: _page))),
                  _place(context, CupertinoIcons.bookmark, 'العلامات', () => _push(QuranMarksScreen(q: q), verse: true)),
                  _place(context, CupertinoIcons.checkmark_seal, 'حفظي', () => _push(HifzScreen(q: q, current: _page))),
                  _place(context, CupertinoIcons.textformat, 'المظهر', _settings),
                ]),
              ),
            ]),
          ),
        ),
      ]),
    );
  }

  Widget _place(BuildContext context, IconData icon, String name, VoidCallback f) => Expanded(
        child: Pulse(
          low: .88,
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: () {
              HapticFeedback.selectionClick();
              f();
            },
            child: SizedBox(
              height: 54,
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(icon, size: 23, color: inkOf(context)),
                const SizedBox(height: 4),
                Text(name, maxLines: 1, style: TextStyle(fontFamily: kUiFont, fontSize: 11.5, fontWeight: FontWeight.w600, color: inkOf(context))),
              ]),
            ),
          ),
        ),
      );
}

/// Starts a recitation, and says it when the chosen reciter cannot begin at that very verse.
Future<void> listenFrom(BuildContext context, QuranData q, int from, {int? toEnd, int repeat = 1}) async {
  final say = await playVerses(q, from, toEnd: toEnd, repeat: repeat);
  if (say != null && context.mounted) toast(context, say, bad: true);
}

/// The recitation while it goes on: the reciter (a press brings the others), the place, and the steps back and forth.
class _Reciting extends StatelessWidget {
  final QuranData q;
  final int? g;
  final VoidCallback onVoice, onPlace;

  /// The reader turned to another page: a green sign takes him back to the reciter's.
  final bool away;
  const _Reciting({required this.q, required this.g, required this.onVoice, required this.onPlace, this.away = false});
  @override
  Widget build(BuildContext context) {
    final a = AudioCenter.instance, it = a.current;
    if (it == null) return const SizedBox(height: 56);
    final (s, v) = g == null ? (it.surah, 0) : q.at(g!);
    Widget step(IconData i, String tip, VoidCallback f, {double size = 20}) => IconButton(
        tooltip: tip,
        padding: EdgeInsets.zero,
        style: IconButton.styleFrom(backgroundColor: Colors.transparent, minimumSize: const Size(33, 44), tapTargetSize: MaterialTapTargetSize.shrinkWrap),
        constraints: const BoxConstraints.tightFor(width: 33, height: 44),
        icon: Icon(i, size: size, color: inkOf(context)),
        onPressed: f);
    return SizedBox(
      height: 62,
      child: Stack(children: [
        Positioned.fill(
          bottom: 4,
          child: Row(children: [
        const SizedBox(width: 8),
        Expanded(
          child: Pulse(
            child: InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: () {
                HapticFeedback.selectionClick();
                onVoice();
              },
              child: Padding(
                padding: const EdgeInsetsDirectional.only(start: 6, top: 6, bottom: 6),
                child: Row(children: [
                  NameCircle(it.by, size: 34),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        Flexible(
                          child: Text(it.by,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontFamily: kUiFont, fontSize: 14, fontWeight: FontWeight.w700, height: 1.3, color: inkOf(context))),
                        ),
                        const SizedBox(width: 3),
                        Icon(CupertinoIcons.chevron_up_chevron_down, size: 11, color: accentOf(context)),
                      ]),
                      Text(a.error ?? 'سورة ${q.names[s - 1]}${v > 0 ? ' · الآية $v' : ''}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontFamily: kUiFont, fontSize: 12, height: 1.4, color: a.error != null ? kRed : mutedOf(context))),
                    ]),
                  ),
                ]),
              ),
            ),
          ),
        ),
        if (away)
          Pulse(
            low: .88,
            child: Tooltip(
              message: 'إلى موضع القارئ',
              child: GestureDetector(
                onTap: onPlace,
                child: Container(
                  width: 30,
                  height: 30,
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xFF34C759)),
                  child: const Icon(CupertinoIcons.arrow_uturn_left, size: 15, color: Colors.white),
                ),
              ),
            ),
          ),
        step(CupertinoIcons.forward_fill, 'السابقة', () => stepVerse(q, -1)),
        // the pause stands in the middle, larger than what is beside it
        a.loading
            ? const SizedBox(width: 44, height: 44, child: Center(child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.2))))
            : IconButton(
                tooltip: a.playing ? 'إيقاف' : 'تشغيل',
                padding: EdgeInsets.zero,
                style: IconButton.styleFrom(backgroundColor: Colors.transparent, minimumSize: const Size(44, 44), tapTargetSize: MaterialTapTargetSize.shrinkWrap),
                constraints: const BoxConstraints.tightFor(width: 44, height: 44),
                icon: Icon(a.playing ? CupertinoIcons.pause_fill : CupertinoIcons.play_fill, size: 28, color: inkOf(context)),
                onPressed: () {
                  HapticFeedback.selectionClick();
                  a.toggle();
                }),
        step(CupertinoIcons.backward_fill, 'التالية', () => stepVerse(q, 1)),
        Pulse(
          low: .88,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: a.close,
            child: Padding(
              padding: const EdgeInsetsDirectional.only(start: 3, end: 10, top: 8, bottom: 8),
              child: Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(shape: BoxShape.circle, color: inkOf(context).withValues(alpha: .09)),
                child: Icon(CupertinoIcons.xmark, size: 12.5, color: mutedOf(context)),
              ),
            ),
          ),
        ),
          ]),
        ),
        // how far he went in what is playing: a thin line along the lower edge
        Positioned(
          left: 24,
          right: 24,
          bottom: 1,
          child: StreamBuilder<Duration>(
            stream: a.player.positionStream,
            builder: (context, snap) {
              final all = a.player.duration?.inMilliseconds ?? 0, at = (snap.data ?? a.player.position).inMilliseconds;
              return ProgressLine(all <= 0 ? 0 : (at / all).clamp(0.0, 1.0), height: 2.5);
            },
          ),
        ),
      ]),
    );
  }
}

/// «نزّل المصحف»: the calligraphic pages kept on the phone, to read them without internet.
class _BringMushaf extends StatefulWidget {
  const _BringMushaf();
  @override
  State<_BringMushaf> createState() => _BringMushafState();
}

class _BringMushafState extends State<_BringMushaf> {
  int _have = 0, _size = 0;
  int? _at;
  bool _stop = false;

  @override
  void initState() {
    super.initState();
    _count();
  }

  @override
  void dispose() {
    _stop = true;
    super.dispose();
  }

  Future<void> _count() async {
    final (n, s) = await Mushaf.I.kept();
    if (mounted) {
      setState(() {
        _have = n;
        _size = s;
      });
    }
  }

  Future<void> _go() async {
    if (_at != null) {
      _stop = true;
      return;
    }
    if (_have >= 604) {
      if (await confirm(context, 'حذف خطوط الصفحات؟', 'يبقى المصحف في التطبيق، وتُجلب خطوط الصفحات عند القراءة.', yes: 'حذف', danger: true)) {
        await Mushaf.I.removeAll();
        _count();
      }
      return;
    }
    setState(() {
      _stop = false;
      _at = 0;
    });
    final ok = await Mushaf.I.bringAll((d) {
      if (mounted) setState(() => _at = d);
    }, () => _stop);
    if (!mounted) return;
    setState(() => _at = null);
    toast(context, ok ? 'صار المصحف كاملًا على هاتفك' : 'توقّف التنزيل، وبقي ما نُزّل', bad: !ok);
    _count();
  }

  @override
  Widget build(BuildContext context) => GroupTile(
        icon: CupertinoIcons.cloud_download_fill,
        title: _have >= 604 ? 'المصحف على هاتفك' : 'نزّل خط المصحف كاملًا',
        subtitle: _at != null
            ? 'الصفحة $_at من 604، واضغط للإيقاف'
            : _have >= 604
                ? '${(_size / 1048576).round()} م.ب، واضغط للحذف'
                : 'خط مصحف المدينة لكل الصفحات بلا إنترنت (نحو 130 م.ب)${_have > 0 ? ' · عندك $_have' : ''}',
        onTap: _go,
      );
}

/// What one can do with a verse: listen, its explanation, a coloured mark, copy and share.
void verseSheet(BuildContext context, QuranData q, int index) {
  final (s, v) = q.at(index);
  HapticFeedback.mediumImpact();
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * .8),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('سورة ${q.names[s - 1]} · الآية $v',
                textAlign: TextAlign.center, style: const TextStyle(fontFamily: kUiFont, fontWeight: FontWeight.w700, fontSize: 17)),
            const SizedBox(height: 12),
            Sheet(
              margin: EdgeInsets.zero,
              padding: const EdgeInsets.fromLTRB(18, 10, 18, 14),
              child: Text(q.verses[index],
                  textDirection: TextDirection.rtl,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontFamily: 'UthmanicHafs', fontSize: 23, height: 2.0, color: inkOf(ctx))),
            ),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                child: SoftButton(
                    label: 'استمع من هنا',
                    icon: CupertinoIcons.play_fill,
                    height: 50,
                    onTap: () {
                      Navigator.pop(ctx);
                      listenFrom(context, q, index);
                    }),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: SoftButton(
                    label: 'كرّرها 5 مرات',
                    icon: CupertinoIcons.repeat,
                    soft: true,
                    height: 50,
                    onTap: () {
                      Navigator.pop(ctx);
                      listenFrom(context, q, index, toEnd: index, repeat: 5);
                    }),
              ),
            ]),
            const SizedBox(height: 14),
            _Tafsir(surah: s, verse: v),
            const SizedBox(height: 14),
            Row(children: [
              for (final e in _markColors.entries)
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 10),
                  child: Pulse(
                    low: .85,
                    child: GestureDetector(
                      onTap: () {
                        HapticFeedback.selectionClick();
                        final on = QuranMarks.instance.marks[index]?.$1 == e.key;
                        QuranMarks.instance.put(index, on ? null : e.key);
                        Navigator.pop(ctx);
                      },
                      child: CircleAvatar(
                        radius: 18,
                        backgroundColor: e.value,
                        child: QuranMarks.instance.marks[index]?.$1 == e.key
                            ? const Icon(CupertinoIcons.checkmark_alt, size: 18, color: Colors.black87)
                            : null,
                      ),
                    ),
                  ),
                ),
              const Spacer(),
              GlassButton(CupertinoIcons.doc_on_doc, size: 42, tip: 'نسخ الآية', onTap: () {
                Clipboard.setData(ClipboardData(text: '﴿${q.words(index)}﴾ [${q.names[s - 1]}: $v]'));
                Navigator.pop(ctx);
                toast(context, 'نُسخت الآية');
              }),
              const SizedBox(width: 8),
              GlassButton(CupertinoIcons.share, size: 42, tip: 'مشاركة الآية', onTap: () {
                Navigator.pop(ctx);
                // Only the verse and where it is from: no app name.
                Share.share('﴿${q.words(index)}﴾ [${q.names[s - 1]}: $v]');
              }),
            ]),
          ]),
        ),
      ),
    ),
  );
}

/// «تفسير الصفحة»: the verses of the page one under the other, each with its explanation at a touch.
class PageTafsirScreen extends StatelessWidget {
  final QuranData q;
  final int page;
  const PageTafsirScreen({super.key, required this.q, required this.page});
  @override
  Widget build(BuildContext context) {
    final a = q.pageStart[page - 1];
    final b = page < QuranData.pages ? q.pageStart[page] : q.verses.length;
    return Scaffold(
      appBar: AppBar(title: Text('تفسير الصفحة $page')),
      body: ListView.builder(
        padding: EdgeInsets.fromLTRB(0, 8, 0, MediaQuery.paddingOf(context).bottom + 24),
        itemCount: b - a,
        itemBuilder: (context, k) {
          final (s, v) = q.at(a + k);
          return Sheet(
            margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(q.verses[a + k],
                  textDirection: TextDirection.rtl,
                  style: TextStyle(fontFamily: 'UthmanicHafs', fontSize: 22, height: 2.0, color: inkOf(context))),
              const SizedBox(height: 10),
              _Tafsir(surah: s, verse: v, open: true),
            ]),
          );
        },
      ),
    );
  }
}

/// The tafsirs of one verse, fetched when asked (needs internet):
/// الميسر، السعدي، ابن كثير. The reader's last choice is remembered.
class _Tafsir extends StatefulWidget {
  final int surah, verse;

  /// Opens by itself with the last book chosen.
  final bool open;
  const _Tafsir({required this.surah, required this.verse, this.open = false});

  @override
  State<_Tafsir> createState() => _TafsirState();
}

class _TafsirState extends State<_Tafsir> {
  static const _books = [
    ('muyassar', 'التفسير الميسر'),
    ('saadi', 'تفسير السعدي'),
    ('kathir', 'تفسير ابن كثير'),
  ];
  static final _cache = <String, String>{};
  String? _which;
  String? _text;
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.open) {
      SharedPreferences.getInstance().then((p) {
        final w = p.safeString('tafsir_book');
        if (mounted) _load(_books.any((b) => b.$1 == w) ? w! : 'muyassar');
      });
    }
  }

  String _url(String w) => switch (w) {
        'saadi' =>
          'https://cdn.jsdelivr.net/gh/spa5k/tafsir_api@main/tafsir/ar-tafseer-al-saddi/${widget.surah}/${widget.verse}.json',
        'kathir' =>
          'https://cdn.jsdelivr.net/gh/spa5k/tafsir_api@main/tafsir/ar-tafsir-ibn-kathir/${widget.surah}/${widget.verse}.json',
        _ =>
          'https://cdn.jsdelivr.net/gh/fawazahmed0/quran-api@1/editions/ara-kingfahadquranc/${widget.surah}/${widget.verse}.json',
      };

  static String _clean(String t) => t
      .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
      .replaceAll(RegExp(r'<[^>]+>'), '')
      .replaceAll('&nbsp;', ' ')
      .replaceAll(RegExp(r'\n{3,}'), '\n\n')
      .trim();

  Future<void> _load(String w) async {
    final key = '$w:${widget.surah}:${widget.verse}';
    SharedPreferences.getInstance().then((p) => p.setString('tafsir_book', w));
    setState(() {
      _which = w;
      _error = null;
      _text = _cache[key];
      _loading = _text == null;
    });
    if (_text != null) return;
    try {
      final res = await http.get(Uri.parse(_url(w))).timeout(const Duration(seconds: 15));
      final t = _clean('${(jsonDecode(utf8.decode(res.bodyBytes)) as Map)['text'] ?? ''}');
      if (res.statusCode != 200 || t.isEmpty) throw Exception();
      _cache[key] = t;
      if (mounted && _which == w) setState(() => _text = t);
    } catch (_) {
      if (mounted && _which == w) setState(() => _error = 'تعذّر جلب التفسير، تأكد من الاتصال بالإنترنت');
    }
    if (mounted && _which == w) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      LensTabs(
          items: const ['الميسّر', 'السعدي', 'ابن كثير'],
          height: 40,
          selected: _books.indexWhere((b) => b.$1 == _which),
          onChanged: (i) => _load(_books[i].$1)),
      if (_loading)
        const Padding(padding: EdgeInsets.all(14), child: Center(child: CircularProgressIndicator())),
      if (_error != null)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: Colors.red)),
        ),
      if (_text != null && !_loading)
        Container(
          margin: const EdgeInsets.only(top: 10),
          padding: const EdgeInsets.all(12),
          constraints: widget.open ? null : const BoxConstraints(maxHeight: 320),
          decoration: BoxDecoration(gradient: toneGrad(context, alpha: isDark(context) ? .12 : .06), borderRadius: BorderRadius.circular(20)),
          child: SingleChildScrollView(
            physics: widget.open ? const NeverScrollableScrollPhysics() : null,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(_books.firstWhere((b) => b.$1 == _which).$2,
                  style: const TextStyle(fontWeight: FontWeight.bold, color: kGoldChip)),
              const SizedBox(height: 4),
              SelectableText(_text!, style: const TextStyle(height: 1.9, fontSize: 16)),
            ]),
          ),
        ),
    ]);
  }
}

/// The index: the surahs and the juz. Pressing one returns its page.
class _IndexScreen extends StatefulWidget {
  final QuranData q;
  const _IndexScreen({required this.q});
  @override
  State<_IndexScreen> createState() => _IndexScreenState();
}

class _IndexScreenState extends State<_IndexScreen> {
  int _tab = 0;

  Future<void> _ask() async {
    final t = await askText(context, 'انتقل إلى صفحة', hint: 'من 1 إلى 604', type: TextInputType.number);
    final n = int.tryParse(t ?? '');
    if (n != null && n > 0 && n <= 604 && mounted) Navigator.pop(context, n);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('فهرس المصحف'), actions: [TopAction(CupertinoIcons.number, tip: 'انتقل إلى صفحة', onTap: _ask)]),
        body: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: LensTabs(items: const ['السور', 'الأجزاء'], selected: _tab, onChanged: (i) => setState(() => _tab = i)),
          ),
          Expanded(
            child: ListView.builder(
              key: ValueKey(_tab),
              padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom + 24),
              itemCount: _tab == 0 ? 114 : 30,
              itemBuilder: (context, i) => _tab == 0
                  ? SurahCell(q: widget.q, i: i, onTap: () => Navigator.pop(context, widget.q.surahPage[i]))
                  : JuzCell(q: widget.q, i: i, onTap: () => Navigator.pop(context, widget.q.juzPage[i])),
            ),
          ),
        ]),
      );
}

/// The surahs that came down in Madinah, as the printed mushaf names them.
const _madani = {2, 3, 4, 5, 8, 9, 13, 22, 24, 33, 47, 48, 49, 55, 57, 58, 59, 60, 61, 62, 63, 64, 65, 66, 76, 98, 99, 110};

/// The number of a surah in a soft tile.
class _NumTile extends StatelessWidget {
  final int n;
  const _NumTile(this.n);
  @override
  Widget build(BuildContext context) => Container(
        width: 36,
        height: 36,
        alignment: Alignment.center,
        decoration: BoxDecoration(gradient: toneGrad(context, alpha: isDark(context) ? .20 : .11), borderRadius: BorderRadius.circular(11)),
        child: Text('$n', style: TextStyle(fontFamily: kUiFont, fontSize: 14, fontWeight: FontWeight.w700, color: accentOf(context))),
      );
}

class SurahCell extends StatelessWidget {
  final QuranData q;
  final int i;
  final VoidCallback onTap;

  /// He stopped here: the row is marked.
  final bool here, bare;
  const SurahCell({super.key, required this.q, required this.i, required this.onTap, this.here = false, this.bare = false});
  @override
  Widget build(BuildContext context) => _cell(context, i, 114, _NumTile(i + 1), 'سورة ${q.names[i]}',
      '${_madani.contains(i + 1) ? 'مدنية' : 'مكية'} · ${_verses(q.counts[i])}', q.surahPage[i], onTap, here: here, bare: bare);
}

String _verses(int n) => n % 100 >= 3 && n % 100 <= 10 ? '$n آيات' : '$n آية';

class JuzCell extends StatelessWidget {
  final QuranData q;
  final int i;
  final VoidCallback onTap;
  final bool here;
  const JuzCell({super.key, required this.q, required this.i, required this.onTap, this.here = false});
  @override
  Widget build(BuildContext context) {
    final (s, v) = q.at(q.pageStart[q.juzPage[i] - 1]);
    return _cell(context, i, 30, _NumTile(i + 1), 'الجزء ${QuranData.juzNames[i]}', 'من ${q.names[s - 1]}، الآية $v', q.juzPage[i], onTap, here: here);
  }
}

Widget _cell(BuildContext context, int i, int n, Widget lead, String title, String sub, int page, VoidCallback onTap, {bool here = false, bool bare = false}) {
  final row = Material(
    color: here ? accentOf(context).withValues(alpha: isDark(context) ? .16 : .08) : Colors.transparent,
    child: InkWell(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
        child: Row(children: [
          lead,
          const SizedBox(width: 13),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Flexible(
                    child: Text(title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontFamily: kUiFont, fontSize: 16.5, fontWeight: FontWeight.w700, height: 1.35, color: inkOf(context)))),
                if (here) ...[const SizedBox(width: 7), Icon(CupertinoIcons.bookmark_fill, size: 13, color: accentOf(context))],
              ]),
              Text(here ? '$sub · وقفت هنا' : sub,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontFamily: kUiFont, fontSize: 12.4, height: 1.35, color: here ? accentOf(context) : mutedOf(context))),
            ]),
          ),
          Text('$page', style: TextStyle(fontFamily: kUiFont, fontSize: 13.5, fontWeight: FontWeight.w600, color: mutedOf(context))),
          const SizedBox(width: 6),
          Icon(CupertinoIcons.chevron_left, size: 13, color: mutedOf(context).withValues(alpha: .5)),
        ]),
      ),
    ),
  );
  return bare ? row : ListCell(first: i == 0, last: i == n - 1, indent: 65, child: row);
}

class QuranSearchScreen extends StatefulWidget {
  final QuranData q;
  const QuranSearchScreen({required this.q});

  @override
  State<QuranSearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<QuranSearchScreen> {
  static List<String>? _plain;
  final _ctl = TextEditingController();
  List<int> _hits = [];
  List<int> _surahs = [];
  int _page = 0;
  String _query = '';

  void _run(String text) {
    final q = widget.q;
    _plain ??= q.simple;
    final words = QuranData.plain(text).split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    setState(() {
      _query = text;
      final n = int.tryParse(text.trim().replaceFirst(RegExp(r'^(صفحة|الصفحة|ص)\s*'), '')) ?? 0;
      _page = n >= 1 && n <= 604 ? n : 0;
      final name = QuranData.plain(text).trim().replaceFirst(RegExp(r'^سوره\s+'), '');
      _surahs = name.length < 2 ? [] : [for (var i = 0; i < 114; i++) if (QuranData.plain(q.names[i]).contains(name)) i];
      _hits = words.isEmpty || QuranData.plain(text).trim().length < 2
          ? []
          : [
              for (var i = 0; i < _plain!.length; i++)
                if (words.every(_plain![i].contains)) i,
            ];
    });
  }

  @override
  Widget build(BuildContext context) {
    final q = widget.q;
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Padding(
          padding: const EdgeInsetsDirectional.only(end: 14),
          child: SearchPill(controller: _ctl, hint: 'سورة أو كلمة أو رقم صفحة', onChanged: _run),
        ),
      ),
      body: _page == 0 && _query.trim().length < 2
          ? const EmptyState(icon: Sf.search, text: 'اكتب اسم السورة، أو كلمة من الآية،\nأو رقم الصفحة')
          : _hits.isEmpty && _surahs.isEmpty && _page == 0
              ? const EmptyState(icon: Sf.search_off, text: 'لا شيء بهذه الكلمات')
              : ListView.builder(
                  itemCount: _hits.length + 1,
                  itemBuilder: (context, n) {
                    if (n == 0) {
                      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        if (_page > 0)
                          GroupCard(children: [
                            GroupTile(
                                icon: CupertinoIcons.book_fill,
                                title: 'الصفحة $_page',
                                subtitle: 'سورة ${q.names[q.at(q.pageStart[_page - 1]).$1 - 1]} · الجزء ${q.juzOfPage(_page)}',
                                onTap: () => Navigator.pop(context, q.pageStart[_page - 1])),
                          ]),
                        if (_surahs.isNotEmpty)
                          RowsCard(indent: 68, children: [for (final i in _surahs) SurahCell(q: q, i: i, bare: true, onTap: () => Navigator.pop(context, q.surahStart[i]))]),
                        if (_hits.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(26, 14, 26, 10),
                            child: Text('${_hits.length} آية', style: TextStyle(fontFamily: kUiFont, color: mutedOf(context))),
                          ),
                      ]);
                    }
                    final i = _hits[n - 1];
                    final (s, v) = q.at(i);
                    return Sheet(
                      margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                      padding: const EdgeInsets.fromLTRB(18, 10, 18, 12),
                      onTap: () => Navigator.pop(context, i),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(q.verses[i], style: TextStyle(fontFamily: 'UthmanicHafs', fontSize: 20.5, height: 2.0, color: inkOf(context))),
                        Text('${q.names[s - 1]} · $v',
                            style: TextStyle(fontFamily: kUiFont, fontSize: 13, fontWeight: FontWeight.w700, color: accentOf(context))),
                      ]),
                    );
                  },
                ),
    );
  }
}

class QuranMarksScreen extends StatelessWidget {
  final QuranData q;
  const QuranMarksScreen({required this.q});

  static String _when(int ms) {
    final t = DateTime.fromMillisecondsSinceEpoch(ms);
    final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
    return '${t.day}/${t.month}/${t.year} · $h:${t.minute.toString().padLeft(2, '0')} ${t.hour < 12 ? 'ص' : 'م'}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('علاماتي في المصحف')),
      body: ListenableBuilder(
        listenable: QuranMarks.instance,
        builder: (context, _) {
          final items = QuranMarks.instance.marks.entries.toList()..sort((a, b) => b.value.$2.compareTo(a.value.$2));
          if (items.isEmpty) {
            return const EmptyState(
                icon: Sf.bookmarks_outlined, text: 'لا علامات بعد.\nاضغط مطولاً على أي آية واختر لوناً.');
          }
          return ListView.builder(
            itemCount: items.length,
            itemBuilder: (context, n) {
              final e = items[n];
              final (s, v) = q.at(e.key);
              return ListCell(
                first: n == 0,
                last: n == items.length - 1,
                indent: 56,
                child: ListTile(
                leading: CircleAvatar(radius: 12, backgroundColor: _markColors[e.value.$1] ?? kGold),
                title: Text('سورة ${q.names[s - 1]} · الآية ${QuranData.digits(v)}'),
                subtitle: Text('${_markNames[e.value.$1] ?? ''} · حُفظت ${_when(e.value.$2)}'),
                trailing: IconButton(
                  tooltip: 'حذف العلامة',
                  icon: const Icon(Sf.delete_outline),
                  onPressed: () => QuranMarks.instance.put(e.key, null),
                ),
                onTap: () => Navigator.pop(context, e.key),
              ));
            },
          );
        },
      ),
    );
  }
}


/// «حفظي»: the pages the reader has memorized, by juz, and what to review
/// today (the pages reviewed longest ago). Kept on the phone only.
class HifzScreen extends StatefulWidget {
  final QuranData q;
  final int current;
  const HifzScreen({super.key, required this.q, required this.current});

  @override
  State<HifzScreen> createState() => _HifzScreenState();
}

class _HifzScreenState extends State<HifzScreen> {
  Map<int, int> _pages = {}; // page -> last reviewed (ms)
  int _perDay = 5;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) {
      final raw = p.safeString('hifz') ?? '{}';
      final m = Map<String, dynamic>.from(jsonDecode(raw) as Map);
      if (!mounted) return;
      setState(() {
        _pages = {for (final e in m.entries) int.parse(e.key): (e.value as num).toInt()};
        _perDay = p.safeInt('hifzPerDay') ?? 5;
      });
    });
  }

  Future<void> _save() async {
    final p = await SharedPreferences.getInstance();
    await p.setString('hifz', jsonEncode({for (final e in _pages.entries) '${e.key}': e.value}));
    await p.setInt('hifzPerDay', _perDay);
  }

  void _toggle(int page) {
    setState(() => _pages.containsKey(page) ? _pages.remove(page) : _pages[page] = DateTime.now().millisecondsSinceEpoch);
    _save();
  }

  (int, int) _juzRange(int j) {
    final start = widget.q.juzPage[j];
    final end = j + 1 < widget.q.juzPage.length ? widget.q.juzPage[j + 1] - 1 : QuranData.pages;
    return (start, end);
  }

  @override
  Widget build(BuildContext context) {
    final today = [..._pages.entries]..sort((a, b) => a.value.compareTo(b.value));
    final dayAgo = DateTime.now().subtract(const Duration(hours: 20)).millisecondsSinceEpoch;
    final due = today.where((e) => e.value < dayAgo).take(_perDay).toList();
    return Scaffold(
      appBar: AppBar(title: const Text('حفظي')),
      body: ListView(padding: EdgeInsets.fromLTRB(16, 6, 16, MediaQuery.paddingOf(context).bottom + 24), children: [
        Card(
          margin: const EdgeInsets.only(bottom: 14),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('حفظت ${QuranData.digits(_pages.length)} صفحة من ${QuranData.digits(QuranData.pages)}',
                  style: const TextStyle(fontFamily: 'Tajawal', fontWeight: FontWeight.bold, fontSize: 17)),
              const SizedBox(height: 8),
              ProgressLine(_pages.length / QuranData.pages, height: 7),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                icon: Icon(_pages.containsKey(widget.current) ? Sf.check_circle : Sf.add_circle_outline),
                label: Text(_pages.containsKey(widget.current)
                    ? 'الصفحة ${QuranData.digits(widget.current)} محفوظة'
                    : 'علّم الصفحة ${QuranData.digits(widget.current)} محفوظة'),
                onPressed: () => _toggle(widget.current),
              ),
            ]),
          ),
        ),
        if (_pages.isNotEmpty) ...[
          Row(children: [
            const Text('مراجعة اليوم', style: TextStyle(fontFamily: 'Tajawal', fontWeight: FontWeight.bold, fontSize: 16)),
            const Spacer(),
            DropdownButton<int>(
              value: _perDay,
              underline: const SizedBox(),
              items: [for (final n in const [3, 5, 10, 20]) DropdownMenuItem(value: n, child: Text('$n صفحات'))],
              onChanged: (v) {
                setState(() => _perDay = v ?? 5);
                _save();
              },
            ),
          ]),
          if (due.isEmpty)
            const Padding(padding: EdgeInsets.all(8), child: Text('راجعت ما عليك اليوم، بارك الله فيك.', style: TextStyle(color: Colors.grey)))
          else
            for (final e in due)
              ListTile(
                leading: Icon(Sf.menu_book, color: accentOf(context)),
                title: Text('صفحة ${QuranData.digits(e.key)}'),
                subtitle: Text('الجزء ${QuranData.digits(widget.q.juzOfPage(e.key))}'),
                onTap: () => Navigator.pop(context, e.key),
                trailing: TextButton(
                  onPressed: () {
                    setState(() => _pages[e.key] = DateTime.now().millisecondsSinceEpoch);
                    _save();
                  },
                  child: const Text('راجعتها'),
                ),
              ),
          const Divider(height: 24),
        ],
        const Text('الأجزاء', style: TextStyle(fontFamily: 'Tajawal', fontWeight: FontWeight.bold, fontSize: 16)),
        for (var j = 0; j < widget.q.juzPage.length; j++)
          Builder(builder: (context) {
            final (a, b) = _juzRange(j);
            final n = [for (var p = a; p <= b; p++) p].where(_pages.containsKey).length;
            final total = b - a + 1;
            return Card(
              margin: const EdgeInsets.only(top: 8),
              child: ExpansionTile(
              title: Text('الجزء ${QuranData.digits(j + 1)}'),
              subtitle: Padding(padding: const EdgeInsets.only(top: 6), child: ProgressLine(n / total)),
              shape: const Border(),
              trailing: Text('${QuranData.digits(n)}/${QuranData.digits(total)}'),
              children: [
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: Wrap(spacing: 6, runSpacing: 6, children: [
                    for (var p = a; p <= b; p++)
                      FilterChip(
                        label: Text(QuranData.digits(p)),
                        selected: _pages.containsKey(p),
                        selectedColor: accentOf(context).withValues(alpha: .20),
                        onSelected: (_) => _toggle(p),
                      ),
                  ]),
                ),
              ],
            ));
          }),
      ]),
    );
  }
}
