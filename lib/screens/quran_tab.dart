import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart' hide Icon;
import 'package:shared_preferences/shared_preferences.dart';

import '../data/hijri.dart';
import '../services/prayer.dart';
import '../services/safe_prefs.dart';
import '../theme.dart';
import '../ui/kit.dart';
import '../ui/sf.dart';
import '../widgets/sky_card.dart';
import 'adhkar_screen.dart';
import 'prayer_screen.dart';
import 'quran_screen.dart';

/// «المصحف»: go on reading, the prayer and the adhkar of the hour, then the surahs and the juz.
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
          const SliverToBoxAdapter(child: PageHead(title: 'المصحف')),
          SliverToBoxAdapter(child: _goOn(context, q)),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: IntrinsicHeight(
                child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Expanded(child: _PrayerNext(onTap: () => openPrayer(context))),
                  const SizedBox(width: 12),
                  Expanded(child: _AdhkarNow(onTap: () => pushPage<void>(context, const AdhkarScreen()))),
                ]),
              ),
            ),
          ),
          if (q != null)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: Sheet(
                  margin: EdgeInsets.zero,
                  padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
                  child: Row(children: [
                    _Quick(CupertinoIcons.search, 'بحث', () async {
                      final v = await pushPage<int>(context, QuranSearchScreen(q: q));
                      if (v != null) _open(verse: v);
                    }),
                    _Quick(CupertinoIcons.bookmark_fill, 'العلامات', () async {
                      final v = await pushPage<int>(context, QuranMarksScreen(q: q));
                      if (v != null) _open(verse: v);
                    }),
                    _Quick(CupertinoIcons.checkmark_seal_fill, _hifz > 0 ? 'حفظي · $_hifz' : 'حفظي', () async {
                      final v = await pushPage<int>(context, HifzScreen(q: q, current: _page < 1 ? 1 : _page));
                      if (v != null) {
                        _open(page: v);
                      } else {
                        _read();
                      }
                    }),
                    _Quick(CupertinoIcons.person_crop_circle_fill, 'القارئ', () => pickReciter(context)),
                  ]),
                ),
              ),
            ),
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
                  ? SurahCell(q: q, i: i, onTap: () => _open(page: q.surahPage[i]))
                  : JuzCell(q: q, i: i, onTap: () => _open(page: q.juzPage[i])),
            ),
          SliverToBoxAdapter(child: SizedBox(height: barRoom(context))),
        ],
      ),
    );
  }

  /// The large card: the surah and page he stopped at, and his khatma.
  Widget _goOn(BuildContext context, QuranData? q) {
    final page = _page < 1 ? 1 : _page;
    final name = q == null ? '' : q.names[q.at(q.pageStart[page - 1]).$1 - 1];
    final k = _khatmaStart > 0;
    final from = k ? _khatmaStart : 1;
    final part = ((page - from) / (605 - from)).clamp(0.0, 1.0);
    final perDay = ((604 - from + 1) / _khatmaDays).ceil();
    final light = accentOf(context);
    return Sheet(
      onTap: () => _open(),
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(_page < 1 ? 'ابدأ القراءة' : 'أكمل القراءة',
                  style: TextStyle(fontFamily: kUiFont, color: light, fontSize: 14, fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              Text('سورة $name',
                  style: TextStyle(fontFamily: 'Amiri', color: inkOf(context), fontSize: 29, fontWeight: FontWeight.w700, height: 1.5)),
              Text(q == null ? '' : 'الصفحة $page · الجزء ${q.juzOfPage(page)}',
                  style: TextStyle(fontFamily: kUiFont, color: mutedOf(context), fontSize: 13.5)),
            ]),
          ),
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(17), gradient: toneGrad(context)),
            child: Icon(CupertinoIcons.book_fill, color: isDark(context) ? Colors.black : Colors.white, size: 27),
          ),
        ]),
        const SizedBox(height: 14),
        ProgressLine(part),
        const SizedBox(height: 8),
        Text(k ? 'الختمة: ${(part * 100).round()}% · وِردك $perDay صفحة في اليوم' : '${(part * 100).round()}% من المصحف',
            style: TextStyle(fontFamily: kUiFont, color: mutedOf(context), fontSize: 12.5)),
      ]),
    );
  }
}

class _Quick extends StatelessWidget {
  final IconData icon;
  final String name;
  final VoidCallback onTap;
  const _Quick(this.icon, this.name, this.onTap);
  @override
  Widget build(BuildContext context) => Expanded(
        child: Pulse(
          low: .9,
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: onTap,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(gradient: toneGrad(context, alpha: isDark(context) ? .20 : .11), borderRadius: BorderRadius.circular(15)),
                child: Icon(icon, size: 22, color: accentOf(context)),
              ),
              const SizedBox(height: 7),
              Text(name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontFamily: kUiFont, fontSize: 12.5, fontWeight: FontWeight.w600, color: inkOf(context))),
            ]),
          ),
        ),
      );
}

/// The next prayer, over the sky of the hour.
class _PrayerNext extends StatefulWidget {
  final VoidCallback onTap;
  const _PrayerNext({required this.onTap});
  @override
  State<_PrayerNext> createState() => _PrayerNextState();
}

class _PrayerNextState extends State<_PrayerNext> {
  @override
  void initState() {
    super.initState();
    Prayer.instance.load();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Prayer.instance,
        builder: (context, _) => StreamBuilder<int>(
          stream: Stream.periodic(const Duration(seconds: 20), (i) => i),
          builder: (context, _) {
            final now = DateTime.now();
            final next = Prayer.instance.next(now: now);
            final h = Hijri.from(now);
            return _HourCard(
              color: const Color(0xFF5856D6),
              icon: Sf.mosque,
              head: next == null ? 'أوقات الصلاة' : 'صلاة ${Prayer.names[next.$1]}',
              big: next == null ? 'حدّد مدينتك' : prayerClock(next.$2),
              foot: next == null ? '${h.day} ${Hijri.months[(h.month - 1).clamp(0, 11)]}' : 'بعد ${prayerLeft(next.$2.difference(now))}',
              onTap: widget.onTap,
            );
          },
        ),
      );
}

/// The adhkar that suit the hour.
class _AdhkarNow extends StatelessWidget {
  final VoidCallback onTap;
  const _AdhkarNow({required this.onTap});
  @override
  Widget build(BuildContext context) {
    final h = DateTime.now().hour;
    final morning = h >= 4 && h < 12, evening = h >= 15 && h < 21;
    return _HourCard(
      color: morning ? const Color(0xFFFF9500) : const Color(0xFF007AFF),
      icon: morning ? CupertinoIcons.sun_max_fill : CupertinoIcons.moon_fill,
      head: 'الأذكار',
      big: morning ? 'أذكار الصباح' : (evening ? 'أذكار المساء' : (h >= 21 || h < 4 ? 'أذكار النوم' : 'حصن المسلم')),
      foot: 'وعدّاد التسبيح',
      onTap: onTap,
    );
  }
}

class _HourCard extends StatelessWidget {
  final Color color;
  final IconData icon;
  final String head, big, foot;
  final VoidCallback onTap;
  const _HourCard({required this.color, required this.icon, required this.head, required this.big, required this.foot, required this.onTap});
  @override
  Widget build(BuildContext context) => Sheet(
        margin: EdgeInsets.zero,
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        onTap: onTap,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(
                child: Text(head,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontFamily: kUiFont, color: mutedOf(context), fontSize: 13.5, fontWeight: FontWeight.w600))),
            IconSquare(icon, color: color, size: 30),
          ]),
          const SizedBox(height: 10),
          FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(big, style: TextStyle(fontFamily: kUiFont, color: inkOf(context), fontSize: 21, fontWeight: FontWeight.w800, height: 1.4))),
          Text(foot, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: kUiFont, color: mutedOf(context), fontSize: 12.5)),
        ]),
      );
}
