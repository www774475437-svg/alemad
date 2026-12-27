import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart' hide Icon;
import 'package:shared_preferences/shared_preferences.dart';

import '../services/audio_center.dart';
import '../services/cloud.dart';
import '../services/safe_prefs.dart';
import '../theme.dart';
import '../ui/cards.dart';
import '../ui/kit.dart';
import '../ui/sf.dart';
import 'adhkar_screen.dart';
import 'hijri_screen.dart';
import 'prayer_screen.dart';
import 'quran_screen.dart';
import 'reciters_screen.dart';
import 'tools_screens.dart' show ZakatScreen;
import 'trusted_screens.dart';

/// «تصفح»: the mushaf where he stopped, the prayer and the adhkar, what he did of his days, then the surahs and the juz.
class QuranTab extends StatefulWidget {
  final ScrollController controller;
  const QuranTab({super.key, required this.controller});
  @override
  State<QuranTab> createState() => _QuranTabState();
}

class _QuranTabState extends State<QuranTab> {
  QuranData? _q;
  int _page = 0, _tab = 0;
  int _khatmaStart = 0, _khatmaDays = 30, _hifz = 0;

  @override
  void initState() {
    super.initState();
    _read();
  }

  Future<void> _read() async {
    final q = await QuranData.load();
    final p = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _q = q;
      _page = p.safeInt('quranPage') ?? 0;
      _khatmaStart = p.safeInt('khatmaStart') ?? 0;
      _khatmaDays = p.safeInt('khatmaDays') ?? 30;
      _hifz = RegExp(r'"\d+":').allMatches(p.safeString('hifz') ?? '').length;
    });
  }

  Future<void> _open({int? page, int? verse}) async {
    await pushPage<void>(context, QuranScreen(page: page, openAt: verse));
    _read();
  }

  @override
  Widget build(BuildContext context) {
    final q = _q;
    final top = MediaQuery.paddingOf(context).top;
    return Scaffold(
      body: CustomScrollView(
        controller: widget.controller,
        slivers: [
          SliverToBoxAdapter(child: SizedBox(height: top)),
          const SliverToBoxAdapter(child: PageHead(title: 'تصفح')),
          SliverToBoxAdapter(
            child: SearchDoor(
              hint: 'سورة أو كلمة أو رقم صفحة',
              margin: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              onTap: () async {
                if (q == null) return;
                final v = await pushPage<int>(context, QuranSearchScreen(q: q));
                if (v != null) _open(verse: v);
              },
            ),
          ),
          SliverToBoxAdapter(child: _goOn(context, q)),
          if (q != null)
            SliverToBoxAdapter(
              child: Sheet(
                margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                padding: const EdgeInsets.fromLTRB(8, 15, 8, 12),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  QuickSign(CupertinoIcons.person_crop_circle_fill, 'القرّاء', const Color(0xFFAF52DE), () => pushPage<void>(context, const RecitersScreen())),
                  QuickSign(CupertinoIcons.checkmark_seal_fill, _hifz > 0 ? 'حفظي · $_hifz' : 'حفظي', const Color(0xFF34C759), () async {
                    final v = await pushPage<int>(context, HifzScreen(q: q, current: _page < 1 ? 1 : _page));
                    if (v != null) {
                      _open(page: v);
                    } else {
                      _read();
                    }
                  }),
                  QuickSign(CupertinoIcons.bookmark_fill, 'العلامات', const Color(0xFFFF9500), () async {
                    final v = await pushPage<int>(context, QuranMarksScreen(q: q));
                    if (v != null) _open(verse: v);
                  }),
                  QuickSign(CupertinoIcons.book_fill, 'التفسير', const Color(0xFF007AFF), () => pushPage<void>(context, PageTafsirScreen(q: q, page: _page < 1 ? 1 : _page))),
                ]),
              ),
            ),
          SliverToBoxAdapter(child: PrayerCard(onTap: () => openPrayer(context))),
          SliverToBoxAdapter(child: _adhkar(context)),
          SliverToBoxAdapter(
            child: SoftCard(
              margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              onTap: () => pushPage<void>(context, const TrustedScholarsScreen()),
              child: const CardHead(icon: CupertinoIcons.person_2_fill, color: Color(0xFFA2845E), title: 'المشايخ الثقات', line: 'كتبهم وعلومهم، والبحث فيها'),
            ),
          ),
          const SliverToBoxAdapter(child: StatCards()),
          const SliverToBoxAdapter(child: _DailyVerse()),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 12),
              child: LensTabs(items: const ['السور', 'الأجزاء'], selected: _tab, onChanged: (i) => setState(() => _tab = i)),
            ),
          ),
          if (q == null)
            const SliverToBoxAdapter(child: SizedBox(height: 200, child: Center(child: CircularProgressIndicator())))
          else
            SliverList.builder(
              itemCount: _tab == 0 ? 114 : 30,
              itemBuilder: (context, i) => _tab == 0
                  ? SurahCell(q: q, i: i, here: _page > 0 && q.at(q.pageStart[_page - 1]).$1 == i + 1, onTap: () => _open(page: q.surahPage[i]))
                  : JuzCell(q: q, i: i, here: _page > 0 && q.juzOfPage(_page) == i + 1, onTap: () => _open(page: q.juzPage[i])),
            ),
          SliverToBoxAdapter(child: SizedBox(height: barRoom(context))),
        ],
      ),
    );
  }

  /// The adhkar of the hour, and beside them the Hijri days and what he did.
  Widget _adhkar(BuildContext context) {
    final h = DateTime.now().hour, c = Cloud.instance;
    final now = h >= 4 && h < 12 ? 'أذكار الصباح' : (h >= 15 && h < 21 ? 'أذكار المساء' : (h >= 21 || h < 4 ? 'أذكار النوم' : 'حصن المسلم كاملًا'));
    void go(Widget w) => pushPage<void>(context, w);
    return SoftCard(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      padding: const EdgeInsets.fromLTRB(13, 14, 13, 13),
      onTap: () => go(const AdhkarScreen()),
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 3),
          child: CardHead(icon: CupertinoIcons.leaf_arrow_circlepath, color: const Color(0xFF34C759), title: 'الأذكار', line: now),
        ),
        const SizedBox(height: 12),
        Row(children: [
          TintTile(CupertinoIcons.calendar, 'الهجري', const Color(0xFFAF52DE), () => go(const HijriScreen())),
          TintTile(CupertinoIcons.chart_bar_fill, 'الإحصائيات', const Color(0xFFFF9500), () => go(const StatsScreen())),
          if (c.zakatOn || c.isAdmin) TintTile(CupertinoIcons.plus_slash_minus, 'الزكاة', const Color(0xFF007AFF), () => go(const ZakatScreen())),
        ]),
      ]),
    );
  }

  /// He goes on hearing from where he stopped, without opening the page.
  Future<void> _hear(QuranData q) async {
    final a = AudioCenter.instance;
    if (a.current?.isQuran == true) return a.toggle();
    await listenFrom(context, q, q.pageStart[(_page < 1 ? 1 : _page) - 1]);
  }

  /// The card of the surah and page he stopped at, and his khatma.
  Widget _goOn(BuildContext context, QuranData? q) {
    final page = _page < 1 ? 1 : _page;
    final name = q == null ? '' : q.names[q.at(q.pageStart[page - 1]).$1 - 1];
    final k = _khatmaStart > 0;
    final from = k ? _khatmaStart : 1;
    final part = ((page - from) / (605 - from)).clamp(0.0, 1.0);
    final perDay = ((604 - from + 1) / _khatmaDays).ceil();
    return SoftCard(
      onTap: () => _open(),
      radius: 26,
      tint: toneQuran,
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.fromLTRB(18, 13, 14, 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(_page < 1 ? 'ابدأ القراءة' : 'أكمل القراءة',
                  style: TextStyle(fontFamily: kUiFont, color: accentOf(context), fontSize: 13, height: 1.35, fontWeight: FontWeight.w700)),
              Text('سورة $name',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontFamily: kUiFont, color: inkOf(context), fontSize: 20, fontWeight: FontWeight.w800, height: 1.5)),
              Text(q == null ? '' : 'الصفحة $page · الجزء ${q.juzOfPage(page)}${k ? ' · وِردك $perDay' : ''}',
                  style: TextStyle(fontFamily: kUiFont, color: mutedOf(context), fontSize: 12.8, height: 1.4)),
            ]),
          ),
          ListenableBuilder(
            listenable: AudioCenter.instance,
            builder: (context, _) {
              final a = AudioCenter.instance, on = a.current?.isQuran == true && a.playing;
              return GlassButton(on ? CupertinoIcons.pause_fill : CupertinoIcons.play_fill,
                  size: 46, color: accentOf(context), tip: on ? 'إيقاف' : 'استمع من هنا', onTap: q == null ? null : () => _hear(q));
            },
          ),
        ]),
        const SizedBox(height: 11),
        Row(children: [
          Expanded(child: ProgressLine(part)),
          const SizedBox(width: 10),
          Text('${(part * 100).round()}%', style: TextStyle(fontFamily: kUiFont, color: mutedOf(context), fontSize: 12, fontWeight: FontWeight.w700)),
        ]),
      ]),
    );
  }
}

/// «آية اليوم»: one verse a day; a press opens its page.
class _DailyVerse extends StatelessWidget {
  const _DailyVerse();

  @override
  Widget build(BuildContext context) => FutureBuilder<QuranData>(
        future: QuranData.load(),
        builder: (context, snap) {
          final q = snap.data;
          if (q == null) return const SizedBox.shrink();
          final day = DateTime.now().difference(DateTime(2024)).inDays;
          var i = (day * 2459) % q.verses.length;
          // A verse of a fitting length for a small card.
          for (var n = 0; n < 60; n++) {
            final len = q.words(i).length;
            if (len >= 40 && len <= 220) break;
            i = (i + 1) % q.verses.length;
          }
          final (s, v) = q.at(i);
          return Sheet(
            margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
            onTap: () => pushPage<void>(context, QuranScreen(openAt: i)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Icon(CupertinoIcons.book, color: accentOf(context), size: 17),
                const SizedBox(width: 7),
                Text('آية اليوم', style: TextStyle(fontFamily: kUiFont, color: accentOf(context), fontSize: 13.5, fontWeight: FontWeight.w700)),
                const Spacer(),
                Text('${q.names[s - 1]} · $v', style: TextStyle(fontFamily: kUiFont, color: mutedOf(context), fontSize: 12.5)),
              ]),
              const SizedBox(height: 8),
              Text(q.words(i),
                  textDirection: TextDirection.rtl,
                  style: TextStyle(fontFamily: 'UthmanicHafs', fontSize: 22, height: 1.95, color: inkOf(context))),
            ]),
          );
        },
      );
}
