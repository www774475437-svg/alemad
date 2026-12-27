import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart' hide Icon;
import 'package:flutter/services.dart';

import '../data/hijri.dart';
import '../services/day_stats.dart';
import '../services/prayer.dart';
import '../theme.dart';
import 'kit.dart';
import 'sf.dart';

// The app's own calm colours for the large cards: one for each thing, the same wherever it shows.
const toneAdhkar = Color(0xFFB8862F),
    toneNight = Color(0xFF4E5BA6),
    toneQuran = Color(0xFF2F6C8A),
    toneSeason = Color(0xFF8C3B6A),
    toneAsk = Color(0xFF3E7A66),
    toneMutun = Color(0xFF8A5E24),
    toneLive = Color(0xFFC0453C),
    toneStats = Color(0xFF6B4FA0),
    // what is heard, and what is a book, wherever they stand among other things
    toneLesson = Color(0xFF3A7CA5),
    toneBook = Color(0xFFC08A2E);

TextStyle _t(double size, FontWeight w, Color c, [double h = 1.45]) => TextStyle(fontFamily: kUiFont, fontSize: size, fontWeight: w, color: c, height: h);

/// A white card; with [tint] a breath of that colour melts into it from one corner.
class SoftCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding, margin;
  final VoidCallback? onTap;
  final double radius;
  final Color? tint;
  const SoftCard(
      {super.key, required this.child, this.padding = const EdgeInsets.all(16), this.margin = EdgeInsets.zero, this.onTap, this.radius = 24, this.tint});
  @override
  Widget build(BuildContext context) {
    final dark = isDark(context), face = Pal.card(context), t = tint;
    final box = Container(
      decoration: BoxDecoration(
        color: t == null ? face : null,
        gradient: t == null
            ? null
            : LinearGradient(
                begin: AlignmentDirectional.topStart,
                end: AlignmentDirectional.bottomEnd,
                colors: [Color.alphaBlend(t.withValues(alpha: dark ? .26 : .13), face), face]),
        borderRadius: BorderRadius.circular(radius),
        border: t == null ? null : Border.all(color: t.withValues(alpha: dark ? .26 : .16)),
        boxShadow: dark ? null : const [BoxShadow(color: Color(0x0A000000), blurRadius: 10, offset: Offset(0, 2))],
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: onTap == null
            ? Padding(padding: padding, child: child)
            : InkWell(
                onTap: () {
                  HapticFeedback.selectionClick();
                  onTap!();
                },
                child: Padding(padding: padding, child: child)),
      ),
    );
    return Padding(padding: margin, child: onTap == null ? box : Pulse(low: .97, child: box));
  }
}

/// A round face: a colour that deepens downwards, a bright rim, and a soft shadow under it.
class Orb extends StatelessWidget {
  final IconData? icon;
  final Color color;
  final double size;
  final Widget? child;
  const Orb(this.icon, this.color, {super.key, this.size = 50, this.child});
  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color.lerp(color, Colors.white, .18)!, color]),
          border: Border.all(color: Colors.white.withValues(alpha: isDark(context) ? .35 : .92), width: 2),
          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .14), blurRadius: 8, offset: const Offset(0, 3))],
        ),
        child: child ?? Icon(icon!, color: Colors.white, size: size * .48),
      );
}

/// A large square card: a picture on top, the name, a line in its own colour, and a quiet note.
class Door extends StatelessWidget {
  final String title, line, note;
  final Color tone;
  final Widget art;
  final VoidCallback onTap;
  final double height;
  const Door({super.key, required this.title, required this.line, required this.note, required this.tone, required this.art, required this.onTap, this.height = 196});
  @override
  Widget build(BuildContext context) {
    final dark = isDark(context), face = Pal.card(context);
    return Pulse(
      low: .97,
      child: Container(
        height: height,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(28),
          gradient: LinearGradient(
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
            stops: const [0, .36, .72, 1],
            colors: [
              Color.alphaBlend(tone.withValues(alpha: dark ? .30 : .16), face),
              face,
              face,
              Color.alphaBlend(tone.withValues(alpha: dark ? .20 : .10), face),
            ],
          ),
          border: Border.all(color: dark ? Colors.white10 : tone.withValues(alpha: .16)),
          boxShadow: dark ? null : const [BoxShadow(color: Color(0x0D000000), blurRadius: 14, offset: Offset(0, 4))],
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(28),
            onTap: () {
              HapticFeedback.selectionClick();
              onTap();
            },
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 14, 12, 12),
              child: Column(children: [
                SizedBox(height: 70, width: 112, child: art),
                const SizedBox(height: 8),
                FittedBox(fit: BoxFit.scaleDown, child: Text(title, maxLines: 1, style: _t(20, FontWeight.w800, inkOf(context), 1.4))),
                FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(line, maxLines: 1, style: _t(14, FontWeight.w700, dark ? Color.lerp(tone, Colors.white, .5)! : tone, 1.6))),
                const Spacer(),
                Text(note, maxLines: 2, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: _t(11.8, FontWeight.w500, mutedOf(context), 1.5)),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

Widget doorPair(Widget a, Widget b) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: a), const SizedBox(width: 12), Expanded(child: b)]),
    );

/// Two round faces, one before the other.
class TwoOrbs extends StatelessWidget {
  final Widget front, back;
  const TwoOrbs({super.key, required this.front, required this.back});
  @override
  Widget build(BuildContext context) => Stack(clipBehavior: Clip.none, children: [
        Positioned(right: 14, top: 0, child: back),
        Positioned(left: 24, top: 10, child: front),
      ]);
}

/// The adhkar: the sun before the moon by day, the moon before the sun by night.
class AdhkarArt extends StatelessWidget {
  final bool night;
  const AdhkarArt({super.key, required this.night});
  @override
  Widget build(BuildContext context) {
    const sun = CupertinoIcons.sun_max_fill, moon = CupertinoIcons.moon_fill;
    return TwoOrbs(
        front: Orb(night ? moon : sun, night ? toneNight : toneAdhkar, size: 58), back: Orb(night ? sun : moon, night ? toneAdhkar : toneNight, size: 44));
  }
}

/// A ring that shows how much was done, with a mark or a number inside.
class RingArt extends StatelessWidget {
  final double value;
  final Color color;
  final Widget child;
  const RingArt({super.key, required this.value, required this.color, required this.child});
  @override
  Widget build(BuildContext context) => Center(
        child: SizedBox(
          width: 66,
          height: 66,
          child: Stack(alignment: Alignment.center, children: [
            SizedBox.expand(
                child: CircularProgressIndicator(
                    value: value.clamp(.015, 1), strokeWidth: 7, strokeCap: StrokeCap.round, color: color, backgroundColor: color.withValues(alpha: .16))),
            child,
          ]),
        ),
      );
}

/// A small soft tile of a colour: a mark and a word.
class TintTile extends StatelessWidget {
  final IconData icon;
  final String text;
  final Color color;
  final VoidCallback onTap;
  const TintTile(this.icon, this.text, this.color, this.onTap, {super.key});
  @override
  Widget build(BuildContext context) => Expanded(
        child: Pulse(
          low: .94,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3),
            child: Material(
              color: color.withValues(alpha: isDark(context) ? .22 : .12),
              borderRadius: BorderRadius.circular(16),
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () {
                  HapticFeedback.selectionClick();
                  onTap();
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 4),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Icon(icon, size: 22, color: isDark(context) ? Color.lerp(color, Colors.white, .3) : color),
                    const SizedBox(height: 5),
                    FittedBox(fit: BoxFit.scaleDown, child: Text(text, maxLines: 1, style: _t(13, FontWeight.w700, inkOf(context), 1.3))),
                  ]),
                ),
              ),
            ),
          ),
        ),
      );
}

/// The head of a card: a filled square, the name, a quiet line, and what stands at the end.
class CardHead extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title, line;
  final Widget? end;
  const CardHead({super.key, required this.icon, required this.color, required this.title, this.line = '', this.end});
  @override
  Widget build(BuildContext context) => Row(children: [
        IconSquare(icon, color: color, size: 46),
        const SizedBox(width: 13),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: _t(18, FontWeight.w800, inkOf(context), 1.4)),
            if (line.isNotEmpty) Text(line, maxLines: 2, overflow: TextOverflow.ellipsis, style: _t(12.8, FontWeight.w500, mutedOf(context), 1.55)),
          ]),
        ),
        const SizedBox(width: 6),
        end ?? Icon(CupertinoIcons.chevron_left, size: 17, color: mutedOf(context).withValues(alpha: .6)),
      ]);
}

// ------------------------------------------------------------------ the prayers

IconData prayerIcon(int i) => switch (i) {
      0 => CupertinoIcons.sunrise,
      1 => CupertinoIcons.sunrise_fill,
      2 => CupertinoIcons.sun_max_fill,
      3 => CupertinoIcons.sun_min_fill,
      4 => CupertinoIcons.sunset_fill,
      _ => CupertinoIcons.moon_fill,
    };

/// The next prayer with its countdown, and the five times under it.
class PrayerCard extends StatefulWidget {
  final VoidCallback onTap;
  final EdgeInsets margin;
  const PrayerCard({super.key, required this.onTap, this.margin = const EdgeInsets.fromLTRB(16, 12, 16, 0)});
  @override
  State<PrayerCard> createState() => _PrayerCardState();
}

class _PrayerCardState extends State<PrayerCard> {
  Timer? _tick;
  @override
  void initState() {
    super.initState();
    Prayer.instance.load();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && TickerMode.of(context)) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  static String _hm(DateTime t, {bool mark = false}) {
    final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
    return '$h:${t.minute.toString().padLeft(2, '0')}${mark ? (t.hour < 12 ? ' ص' : ' م') : ''}';
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Prayer.instance,
        builder: (context, _) {
          final p = Prayer.instance, now = DateTime.now(), tone = accentOf(context), soft = mutedOf(context);
          final next = p.next(now: now), times = p.timesOf(now);
          final h = Hijri.from(now);
          final date = '${h.day} ${Hijri.months[(h.month - 1).clamp(0, 11)]} ${h.year}';
          if (next == null || times == null) {
            return SoftCard(
              margin: widget.margin,
              onTap: widget.onTap,
              child: CardHead(icon: Sf.mosque, color: rowTint(context, Sf.mosque), title: 'أوقات الصلاة والقبلة', line: 'حدّد مدينتك لتظهر الأوقات · $date'),
            );
          }
          final d = next.$2.difference(now);
          String two(int n) => n.toString().padLeft(2, '0');
          final today = next.$2.day == now.day;
          return SoftCard(
            margin: widget.margin,
            onTap: widget.onTap,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                IconSquare(prayerIcon(next.$1), color: const Color(0xFF5856D6), size: 46),
                const SizedBox(width: 13),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('الصلاة القادمة', style: _t(12.5, FontWeight.w600, soft)),
                    FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text('${Prayer.names[next.$1]}  ${_hm(next.$2, mark: true)}', style: _t(20, FontWeight.w800, inkOf(context)))),
                  ]),
                ),
                Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Text('بعد', style: _t(12.5, FontWeight.w600, soft)),
                  Text('${two(d.inHours)}:${two(d.inMinutes % 60)}:${two(d.inSeconds % 60)}',
                      textDirection: TextDirection.ltr,
                      style: _t(20, FontWeight.w800, tone).copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
                ]),
              ]),
              const SizedBox(height: 12),
              Row(children: [
                for (final i in const [0, 2, 3, 4, 5])
                  Expanded(
                    child: Container(
                      margin: const EdgeInsets.symmetric(horizontal: 2),
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      decoration: BoxDecoration(
                          color: today && i == next.$1 ? tone.withValues(alpha: .13) : Colors.transparent, borderRadius: BorderRadius.circular(13)),
                      child: Column(children: [
                        Text(Prayer.names[i], maxLines: 1, style: _t(12.5, FontWeight.w700, today && i == next.$1 ? tone : soft)),
                        const SizedBox(height: 2),
                        Text(_hm(times[i]), style: _t(14.5, FontWeight.w800, today && i == next.$1 ? tone : inkOf(context))),
                      ]),
                    ),
                  ),
              ]),
              const SizedBox(height: 8),
              Row(children: [
                Icon(CupertinoIcons.location_fill, size: 12, color: soft),
                const SizedBox(width: 5),
                Expanded(child: Text(p.place, maxLines: 1, overflow: TextOverflow.ellipsis, style: _t(12, FontWeight.w500, soft))),
                Text(date, style: _t(12, FontWeight.w500, soft)),
              ]),
            ]),
          );
        },
      );
}

// ------------------------------------------------------------------ what was done

const statTitles = ['القراءة', 'الاستماع', 'الأذكار'];
const statUnits = ['صفحة', 'دقيقة', 'ذكرًا'];
const statIcons = [CupertinoIcons.doc_text_fill, CupertinoIcons.mic_fill, CupertinoIcons.sun_haze_fill];
const statTones = [toneMutun, toneQuran, toneStats];
const _dayNames = ['اثنين', 'ثلاثاء', 'أربعاء', 'خميس', 'جمعة', 'سبت', 'أحد'];

/// The three cards of the week, side by side, and three small numbers under them.
class StatCards extends StatefulWidget {
  const StatCards({super.key});
  @override
  State<StatCards> createState() => _StatCardsState();
}

class _StatCardsState extends State<StatCards> {
  final _pc = PageController(viewportFraction: .87);
  int _at = 0;
  @override
  void initState() {
    super.initState();
    DayStats.I.load();
  }

  @override
  void dispose() {
    _pc.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: DayStats.I,
        builder: (context, _) => Column(children: [
          SizedBox(
            height: 232,
            child: PageView.builder(
              controller: _pc,
              padEnds: false,
              itemCount: 3,
              onPageChanged: (i) => setState(() => _at = i),
              itemBuilder: (context, k) => Padding(
                padding: EdgeInsetsDirectional.fromSTEB(k == 0 ? 16 : 5, 12, k == 2 ? 16 : 5, 8),
                child: WeekCard(kind: k, onTap: () => pushPage<void>(context, StatsScreen(kind: k))),
              ),
            ),
          ),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (var i = 0; i < 3; i++)
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                margin: const EdgeInsets.symmetric(horizontal: 3),
                width: i == _at ? 18 : 6,
                height: 6,
                decoration:
                    BoxDecoration(color: i == _at ? accentOf(context) : mutedOf(context).withValues(alpha: .3), borderRadius: BorderRadius.circular(3)),
              ),
          ]),
          const Padding(padding: EdgeInsets.fromLTRB(16, 12, 16, 0), child: StatThree()),
        ]),
      );
}

class StatThree extends StatelessWidget {
  const StatThree({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: DayStats.I,
        builder: (context, _) {
          final s = DayStats.I;
          Widget one(IconData i, int n, String t, Color c) => Expanded(
                child: SoftCard(
                  tint: c,
                  radius: 20,
                  padding: const EdgeInsets.fromLTRB(8, 11, 8, 9),
                  child: Column(children: [
                    Icon(i, size: 21, color: isDark(context) ? Color.lerp(c, Colors.white, .35) : c),
                    const SizedBox(height: 3),
                    Text('$n', style: _t(19, FontWeight.w800, inkOf(context), 1.3)),
                    FittedBox(fit: BoxFit.scaleDown, child: Text(t, maxLines: 1, style: _t(11.8, FontWeight.w600, mutedOf(context)))),
                  ]),
                ),
              );
          return Row(children: [
            one(CupertinoIcons.book_fill, s.today(0), 'صفحة اليوم', toneMutun),
            const SizedBox(width: 9),
            one(CupertinoIcons.headphones, s.today(1), 'دقيقة استماع', toneQuran),
            const SizedBox(width: 9),
            one(CupertinoIcons.flame_fill, s.streak, 'أيام متتالية', const Color(0xFFFF9500)),
          ]);
        },
      );
}

class _Bars extends StatelessWidget {
  final List<int> v;
  final List<String> names;
  final Color tone;
  final double height;
  const _Bars(this.v, this.names, this.tone, {this.height = 60});
  @override
  Widget build(BuildContext context) {
    final top = v.fold<int>(1, math.max);
    return Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
      for (var i = 0; i < v.length; i++)
        Expanded(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (v[i] > 0 && v.length <= 12) FittedBox(child: Text('${v[i]}', style: _t(11, FontWeight.w800, inkOf(context), 1.2))),
            const SizedBox(height: 3),
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 1.5),
              width: v.length <= 12 ? 21 : null,
              height: v[i] == 0 ? 4 : 8 + height * v[i] / top,
              decoration: BoxDecoration(
                color: v[i] == 0 ? tone.withValues(alpha: .16) : (i == v.length - 1 ? tone : tone.withValues(alpha: .55)),
                borderRadius: BorderRadius.circular(v.length <= 12 ? 7 : 3),
              ),
            ),
            const SizedBox(height: 5),
            SizedBox(
                height: 16,
                child: FittedBox(fit: BoxFit.scaleDown, child: Text(names[i], maxLines: 1, style: _t(10.5, FontWeight.w600, mutedOf(context), 1.4)))),
          ]),
        ),
    ]);
  }
}

class WeekCard extends StatelessWidget {
  final int kind;
  final VoidCallback? onTap;
  const WeekCard({super.key, required this.kind, this.onTap});
  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final days = [for (var i = 6; i >= 0; i--) DateTime(now.year, now.month, now.day - i)];
    final v = [for (final d in days) DayStats.I.on(kind, d)];
    final total = v.fold(0, (a, b) => a + b);
    final tone = isDark(context) ? Color.lerp(statTones[kind], Colors.white, .45)! : statTones[kind];
    return SoftCard(
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(16, 14, 14, 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          IconSquare(statIcons[kind], color: statTones[kind], size: 36),
          const SizedBox(width: 10),
          Expanded(child: Text(statTitles[kind], style: _t(17, FontWeight.w800, inkOf(context)))),
          if (onTap != null) ...[
            Text('الإحصائيات', style: _t(12.5, FontWeight.w700, tone)),
            const SizedBox(width: 3),
            Icon(CupertinoIcons.chevron_left, size: 14, color: tone),
          ],
        ]),
        const SizedBox(height: 6),
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text('$total', style: _t(25, FontWeight.w800, inkOf(context), 1.2)),
          const SizedBox(width: 6),
          Flexible(
              child: Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: Text('${statUnits[kind]} في سبعة أيام',
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: _t(12.5, FontWeight.w600, mutedOf(context))))),
        ]),
        const Spacer(),
        _Bars(v, [for (final d in days) _dayNames[d.weekday - 1]], tone, height: 46),
      ]),
    );
  }
}

/// «الإحصائيات»: by week, month or year, for each of the three.
class StatsScreen extends StatefulWidget {
  final int kind;
  const StatsScreen({super.key, this.kind = 0});
  @override
  State<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends State<StatsScreen> {
  late int kind = widget.kind;
  int span = 0;
  @override
  void initState() {
    super.initState();
    DayStats.I.load();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('الإحصائيات')),
        body: ListenableBuilder(
          listenable: DayStats.I,
          builder: (context, _) {
            final s = DayStats.I, now = DateTime.now();
            final v = <int>[], names = <String>[];
            if (span == 2) {
              for (var m = 11; m >= 0; m--) {
                final a = DateTime(now.year, now.month - m), n = DateTime(a.year, a.month + 1, 0).day;
                v.add([for (var d = 1; d <= n; d++) s.on(kind, DateTime(a.year, a.month, d))].fold(0, (x, y) => x + y));
                names.add('${a.month}');
              }
            } else {
              final n = span == 0 ? 7 : 30;
              for (var i = n - 1; i >= 0; i--) {
                final d = DateTime(now.year, now.month, now.day - i);
                v.add(s.on(kind, d));
                names.add(span == 0 ? _dayNames[d.weekday - 1] : (i % 5 == 0 ? '${d.day}' : ''));
              }
            }
            final total = v.fold(0, (a, b) => a + b), best = v.fold(0, math.max), active = v.where((x) => x > 0).length;
            final tone = isDark(context) ? Color.lerp(statTones[kind], Colors.white, .45)! : statTones[kind];
            final per = span == 2 ? 'شهر' : 'يوم';
            Widget num_(String n, String t, IconData i, Color c) => Expanded(
                  child: SoftCard(
                    padding: const EdgeInsets.all(14),
                    child: Row(children: [
                      IconSquare(i, color: c, size: 36),
                      const SizedBox(width: 11),
                      Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        FittedBox(fit: BoxFit.scaleDown, child: Text(n, style: _t(20, FontWeight.w800, inkOf(context), 1.3))),
                        Text(t, maxLines: 1, overflow: TextOverflow.ellipsis, style: _t(12, FontWeight.w600, mutedOf(context))),
                      ])),
                    ]),
                  ),
                );
            return ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 40), children: [
              LensTabs(items: statTitles, selected: kind, onChanged: (i) => setState(() => kind = i)),
              const SizedBox(height: 14),
              SoftCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Text('$total', style: _t(34, FontWeight.w800, inkOf(context), 1.2)),
                    const SizedBox(width: 8),
                    Padding(padding: const EdgeInsets.only(bottom: 6), child: Text(statUnits[kind], style: _t(14, FontWeight.w600, mutedOf(context)))),
                  ]),
                  const SizedBox(height: 14),
                  SizedBox(height: 176, child: Align(alignment: Alignment.bottomCenter, child: _Bars(v, names, tone, height: 118))),
                  const SizedBox(height: 14),
                  LensTabs(items: const ['أسبوع', 'شهر', 'سنة'], selected: span, height: 38, onChanged: (i) => setState(() => span = i)),
                ]),
              ),
              const SizedBox(height: 12),
              Row(children: [
                num_('$best', 'أكثر $per', CupertinoIcons.chart_bar_fill, statTones[kind]),
                const SizedBox(width: 12),
                num_(active == 0 ? '0' : (total / active).toStringAsFixed(total / active >= 10 ? 0 : 1), 'المعدل في ال$per', CupertinoIcons.equal_circle_fill,
                    const Color(0xFF5856D6)),
              ]),
              const SizedBox(height: 12),
              Row(children: [
                num_('$active', span == 2 ? 'أشهر فيها عمل' : 'أيام فيها عمل', CupertinoIcons.calendar, const Color(0xFF34C759)),
                const SizedBox(width: 12),
                num_('${s.streak}', 'أيام متتالية', CupertinoIcons.flame_fill, const Color(0xFFFF9500)),
              ]),
              const SizedBox(height: 16),
              Text('تُحسب على هاتفك وحده ولا تُرسل إلى أحد.', textAlign: TextAlign.center, style: _t(12.5, FontWeight.w500, mutedOf(context))),
            ]);
          },
        ),
      );
}
