import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/cupertino.dart' show CupertinoIcons, CupertinoDatePicker, CupertinoDatePickerMode, CupertinoTheme, CupertinoThemeData, CupertinoTextThemeData;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart' hide Icon;
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config.dart';
import '../services/audio_center.dart';
import '../services/cloud.dart';
import '../services/live.dart';
import '../services/push.dart';
import '../services/safe_prefs.dart';
import '../services/site_data.dart';
import '../theme.dart';
import '../ui/cards.dart';
import '../ui/kit.dart';
import '../ui/sf.dart';
import '../widgets/common.dart';
import 'account_screens.dart' show StaffScreen;
import 'live_room.dart';
import 'rec_editor.dart';
import 'tools_screens.dart' show LiveControlScreen;

TextStyle _t(double size, FontWeight w, Color c, [double h = 1.5]) => TextStyle(fontFamily: kUiFont, fontSize: size, fontWeight: w, color: c, height: h);

const _wd = ['الاثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة', 'السبت', 'الأحد'];
const _mon = ['يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو', 'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر'];

String liveDay(DateTime d) {
  final n = DateTime.now();
  final diff = DateTime(d.year, d.month, d.day).difference(DateTime(n.year, n.month, n.day)).inDays;
  return diff == 0 ? 'اليوم' : (diff == 1 ? 'غدًا' : (diff == -1 ? 'أمس' : '${_wd[d.weekday - 1]} ${d.day} ${_mon[d.month - 1]}'));
}

String liveHour(DateTime d) => '${d.hour % 12 == 0 ? 12 : d.hour % 12}:${d.minute.toString().padLeft(2, '0')} ${d.hour < 12 ? 'ص' : 'م'}';

String span(num secs) {
  final m = (secs / 60).round();
  if (secs < 60) return '${secs.round()} ثانية';
  if (m < 60) return '$m دقيقة';
  return m % 60 == 0 ? '${m ~/ 60} ساعة' : '${m ~/ 60} ساعة و${m % 60} دقيقة';
}

String clockOf(num secs) {
  final s = secs.floor(), h = s ~/ 3600, m = s % 3600 ~/ 60, x = s % 60;
  String two(int n) => n.toString().padLeft(2, '0');
  return h > 0 ? '$h:${two(m)}:${two(x)}' : '${two(m)}:${two(x)}';
}

/// The red line above every page while the sheikh is on the air, so that whoever is inside the app knows; a press enters.
class LiveStrip extends StatelessWidget {
  final VoidCallback onOpen;
  const LiveStrip({super.key, required this.onOpen});

  /// The sections are open (not the first picture of the app), and which broadcast he put away.
  static final home = ValueNotifier<bool>(false), away = ValueNotifier<String>('');

  /// «البث» itself is open: its own card says it.
  static final here = ValueNotifier<bool>(false);

  /// The app was opened for the first time: whoever took it for the broadcast that is on now is brought into it.
  static bool first = false;
  static void enterAtFirst(BuildContext context) {
    if (!first) return;
    first = false;
    final c = Cloud.instance, till = DateTime.now().add(const Duration(seconds: 15));
    void look() {
      if (!c.liveOn && DateTime.now().isBefore(till)) return;
      c.removeListener(look);
      if (c.liveOn && context.mounted && DateTime.now().isBefore(till)) pushPage<void>(context, const LiveRoomScreen());
    }

    c.addListener(look);
    look();
  }

  static final changes = Listenable.merge([Cloud.instance, home, away, here, LiveMic.I, AudioCenter.own, AudioCenter.instance]);
  static bool get shown {
    final c = Cloud.instance;
    return home.value && !here.value && c.liveOn && !LiveMic.I.busy && AudioCenter.own.value == 0 && away.value != c.liveRoom && !(AudioCenter.instance.current?.url.startsWith('live:') ?? false);
  }

  /// It ended a little while ago: this is said for an hour and a half, until he puts it away.
  static bool get over {
    final c = Cloud.instance, z = c.liveLast;
    return home.value && !here.value && !c.liveOn && z != null && !LiveMic.I.busy && AudioCenter.own.value == 0 && away.value != 'end:${z.id}' && DateTime.now().difference(z.end).inMinutes < 90;
  }

  static void putAway() {
    final c = Cloud.instance;
    away.value = c.liveOn ? c.liveRoom : 'end:${c.liveLast?.id}';
    if (!c.liveOn) SharedPreferences.getInstance().then((p) => p.setString('liveAway', away.value));
  }

  static bool _read = false;
  static void remember() {
    if (_read) return;
    _read = true;
    SharedPreferences.getInstance().then((p) => away.value.isEmpty ? away.value = p.safeString('liveAway') ?? '' : null);
  }

  @override
  Widget build(BuildContext context) {
    final c = Cloud.instance, wait = c.livePhase == 'wait', ended = !c.liveOn, z = c.liveLast;
    final face = ended ? (isDark(context) ? const Color(0xFF2C2C2E) : const Color(0xFF48484A)) : const Color(0xFFE5342B);
    return Material(
      color: face,
      child: SafeArea(
        bottom: false,
        child: InkWell(
          onTap: onOpen,
          child: SizedBox(
            height: 46,
            child: Row(children: [
              const SizedBox(width: 14),
              const Icon(CupertinoIcons.dot_radiowaves_left_right, color: Colors.white, size: 21),
              const SizedBox(width: 9),
              Text(ended ? 'انتهى بث الشيخ' : (wait ? 'بعد قليل' : 'مباشر'), textScaler: TextScaler.noScaling, style: _t(14, FontWeight.w800, Colors.white, 1.4)),
              const SizedBox(width: 9),
              Expanded(
                  child: Text(ended ? (z?.title ?? '') : (c.liveTitle.isEmpty ? 'الشيخ يبث الآن' : c.liveTitle),
                      maxLines: 1, overflow: TextOverflow.ellipsis, textScaler: TextScaler.noScaling, style: _t(14, FontWeight.w600, Colors.white, 1.4))),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 4),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
                child: Text(ended ? (z?.can == true ? 'استمع' : 'التفاصيل') : 'ادخل', textScaler: TextScaler.noScaling, style: _t(13, FontWeight.w800, ended ? const Color(0xFF48484A) : face, 1.4)),
              ),
              IconButton(
                style: IconButton.styleFrom(backgroundColor: Colors.transparent),
                icon: const Icon(CupertinoIcons.xmark, color: Colors.white, size: 16),
                onPressed: putAway,
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// «مباشر» with a breathing dot.
class LivePill extends StatefulWidget {
  final String text;
  const LivePill({super.key, this.text = 'مباشر'});
  @override
  State<LivePill> createState() => _LivePillState();
}

class _LivePillState extends State<LivePill> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))..repeat(reverse: true);
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 4),
        decoration: BoxDecoration(color: const Color(0xFFFF3B30), borderRadius: BorderRadius.circular(14)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          FadeTransition(
              opacity: Tween(begin: .35, end: 1.0).animate(_c),
              child: Container(width: 7, height: 7, decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle))),
          const SizedBox(width: 6),
          Text(widget.text, style: _t(12.5, FontWeight.w800, Colors.white, 1.4)),
        ]),
      );
}

/// Rings that go out from the microphone, as wide as the voice is loud ([level] 0..1).
class VoiceRings extends StatelessWidget {
  final double level, size;
  final Color color;
  final Widget child;
  const VoiceRings({super.key, required this.level, required this.color, required this.child, this.size = 190});
  @override
  Widget build(BuildContext context) => SizedBox(
        width: size,
        height: size,
        child: Stack(alignment: Alignment.center, children: [
          for (final k in const [1.0, .72])
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOut,
              width: size * (.56 + .44 * k * level),
              height: size * (.56 + .44 * k * level),
              decoration: BoxDecoration(shape: BoxShape.circle, color: color.withValues(alpha: k == 1 ? .08 : .12)),
            ),
          child,
        ]),
      );
}

Widget liveRound(BuildContext context, IconData icon, {double size = 104, Color? color, bool filled = false}) {
  final c = color ?? accentOf(context);
  return Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: filled ? c : Pal.card(context),
      border: Border.all(color: filled ? Colors.white.withValues(alpha: .5) : c.withValues(alpha: .25), width: 2),
      boxShadow: const [BoxShadow(color: Color(0x14000000), blurRadius: 16, offset: Offset(0, 5))],
    ),
    child: Icon(icon, size: size * .44, color: filled ? Colors.white : c),
  );
}

// ------------------------------------------------------------------ the section

/// «البث»: what is on now, the radio, what is coming, and what was kept.
class LiveTab extends StatefulWidget {
  final ScrollController controller;
  const LiveTab({super.key, required this.controller});
  @override
  State<LiveTab> createState() => _LiveTabState();
}

class _LiveTabState extends State<LiveTab> {
  bool get _justOver => Cloud.instance.liveLast != null && DateTime.now().difference(Cloud.instance.liveLast!.end).inMinutes < 170;
  bool _staff = false;
  @override
  void initState() {
    super.initState();
    Live.I.start();
    Live.I.load();
    Live.I.amSpeaker();
    _staff = Cloud.instance.isAdmin;
    Cloud.instance.addListener(_who);
  }

  /// Signing in as staff shows what is not published yet.
  void _who() {
    Live.I.amSpeaker();
    if (Cloud.instance.isAdmin == _staff) return;
    _staff = Cloud.instance.isAdmin;
    Live.I.load();
  }

  @override
  void dispose() {
    Cloud.instance.removeListener(_who);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: ListenableBuilder(
          listenable: Listenable.merge([Cloud.instance, Live.I, AudioCenter.instance, Push.I, LiveMic.I]),
          builder: (context, _) {
            final c = Cloud.instance, L = Live.I, staff = c.ready && c.isAdmin;
            final drafts = [for (final r in L.recs) if (!r.pub) r], past = [for (final r in L.recs) if (r.pub) r];
            return RefreshIndicator(
              onRefresh: L.load,
              child: ListView(
                controller: widget.controller,
                physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
                padding: EdgeInsets.only(top: MediaQuery.paddingOf(context).top, bottom: barRoom(context)),
                children: [
                  PageHead(title: 'البث المباشر', more: staff || L.speaker),
                  if (c.liveOn) const LiveNowCard() else ...[
                    if (_justOver) const OverCard(margin: EdgeInsets.fromLTRB(16, 6, 16, 12)),
                    if (c.liveNext != null || !_justOver) const _Quiet(),
                  ],
                  if (Live.radioOn) const RadioCard(),
                  if (staff || L.speaker) const _Staff(),
                  if (staff && drafts.isNotEmpty)
                    GroupCard(title: 'تسجيلات تنتظر النشر', children: [for (final r in drafts) _RecRow(r, staff: true)]),
                  if (past.isNotEmpty) ...[
                    for (final g in L.series)
                      if (past.any((r) => r.series == g)) _Series(g, [for (final r in past) if (r.series == g) r], staff: staff),
                    if (past.any((r) => r.series.isEmpty))
                      GroupCard(title: L.series.isEmpty ? 'البثوث المسجّلة' : 'بثوث أخرى', children: [for (final r in past) if (r.series.isEmpty) _RecRow(r, staff: staff)]),
                  ]
                  else if (L.loaded && !L.failed)
                    SoftCard(
                      margin: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                      child: Row(children: [
                        IconSquare(CupertinoIcons.waveform, color: rowTint(context, CupertinoIcons.waveform), size: 40),
                        const SizedBox(width: 13),
                        Expanded(child: Text('إذا انتهى البث ونشره الشيخ وجدت تسجيله هنا، تسمعه وتنزّله.', style: _t(13.8, FontWeight.w500, mutedOf(context), 1.7))),
                      ]),
                    ),
                  if (L.failed)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(60, 24, 60, 0),
                      child: SoftButton(label: 'أعد المحاولة', soft: true, height: 48, onTap: L.load),
                    ),
                ],
              ),
            );
          },
        ),
      );
}

/// Nothing on now: the next one if it was announced, and the bell.
class _Quiet extends StatelessWidget {
  const _Quiet();
  @override
  Widget build(BuildContext context) {
    final next = Cloud.instance.liveNext;
    return SoftCard(
      margin: const EdgeInsets.fromLTRB(16, 6, 16, 0),
      padding: const EdgeInsets.fromLTRB(18, 22, 18, 16),
      radius: 28,
      child: Column(children: [
        liveRound(context, CupertinoIcons.dot_radiowaves_left_right, size: 92),
        const SizedBox(height: 14),
        Text(next == null ? 'لا بثّ الآن' : (next.$1.isEmpty ? 'البث القادم' : next.$1), textAlign: TextAlign.center, style: _t(20, FontWeight.w800, inkOf(context))),
        const SizedBox(height: 2),
        Text(next == null ? 'حين يبدأ الشيخ درسًا أو خطبة تسمعها هنا مباشرة' : '${liveDay(next.$2)} · ${liveHour(next.$2)}',
            textAlign: TextAlign.center, style: _t(14, FontWeight.w600, next == null ? mutedOf(context) : accentOf(context), 1.7)),
        for (final w in Cloud.instance.liveWeek)
          Text('كل ${weekDay(w)} ${weekHour(w)}${'${w['t'] ?? ''}'.isEmpty ? '' : '، ${w['t']}'}', textAlign: TextAlign.center, style: _t(12.8, FontWeight.w600, mutedOf(context), 1.7)),
        if (next != null && !kIsWeb && next.$2.difference(DateTime.now()).inMinutes > 6) _Remind(next.$2, next.$1),
        if (!kIsWeb) ...[
          const SizedBox(height: 10),
          SoftButton(
            label: Push.I.live ? 'سيصلك تنبيه حين يبدأ' : 'نبّهني حين يبدأ',
            icon: Push.I.live ? CupertinoIcons.bell_fill : CupertinoIcons.bell,
            soft: Push.I.live,
            height: 50,
            onTap: () => Push.I.setLive(!Push.I.live),
          ),
        ],
      ]),
    );
  }
}

/// On air: one press to hear it, and the room with its comments.
class LiveNowCard extends StatelessWidget {
  final EdgeInsets margin;
  const LiveNowCard({super.key, this.margin = const EdgeInsets.fromLTRB(16, 6, 16, 0)});
  @override
  Widget build(BuildContext context) {
    final c = Cloud.instance, a = AudioCenter.instance;
    final mine = a.current?.url == 'live:', since = DateTime.fromMillisecondsSinceEpoch(int.tryParse(c.liveRoom) ?? 0);
    final mins = DateTime.now().difference(since).inMinutes, wait = c.livePhase == 'wait';
    void room() => pushPage<void>(context, const LiveRoomScreen());
    return SoftCard(
      margin: margin,
      radius: 28,
      tint: const Color(0xFFFF3B30),
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      onTap: room,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          LivePill(text: wait ? 'بعد قليل' : 'مباشر'),
          const Spacer(),
          Text([if (c.liveSound && c.liveEars > 1) 'يستمع الآن ${c.liveEars}', if (wait) (c.liveBegin != null && c.liveBegin!.isAfter(DateTime.now()) ? 'يبدأ ${liveHour(c.liveBegin!)}' : 'يبدأ الآن') else if (mins >= 0 && mins < 720) mins < 1 ? 'بدأ الآن' : 'منذ ${span(mins * 60)}'].join(' · '),
              style: _t(12.8, FontWeight.w600, mutedOf(context))),
        ]),
        const SizedBox(height: 12),
        Text(c.liveTitle.isEmpty ? 'الشيخ في بث مباشر الآن' : c.liveTitle, style: _t(20, FontWeight.w800, inkOf(context))),
        Text(c.liveWho.isEmpty ? 'الشيخ سلمان بن صالح العماد' : c.liveWho, style: _t(13.8, FontWeight.w600, accentOf(context))),
        const SizedBox(height: 14),
        Row(children: [
          Expanded(
            child: SoftButton(
              height: 50,
              label: wait ? 'ادخل وانتظر' : (c.liveSound ? (mine ? 'أوقف' : 'استمع الآن') : 'شاهد الآن'),
              icon: wait ? CupertinoIcons.timer : (mine ? CupertinoIcons.stop_fill : CupertinoIcons.play_fill),
              onTap: c.liveSound && !wait ? () => Live.I.listen(Live.now) : room,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(child: SoftButton(height: 50, soft: true, label: 'المجلس', icon: CupertinoIcons.chat_bubble_2_fill, onTap: room)),
        ]),
      ]),
    );
  }
}

/// Bars that rise and fall: something is on the air here. They are livelier while it is heard.
class AirBars extends StatefulWidget {
  final Color color;
  final bool lively;
  final double height;
  const AirBars({super.key, required this.color, this.lively = false, this.height = 22});
  @override
  State<AirBars> createState() => _AirBarsState();
}

class _AirBarsState extends State<AirBars> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(seconds: 4))..repeat();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: SizedBox(
          width: 26,
          height: widget.height,
          child: AnimatedBuilder(
            animation: _c,
            builder: (context, _) => Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              for (final (i, beat) in const [3, 5, 4, 6, 3].indexed)
                Container(
                  width: 3.4,
                  height: widget.height * (.28 + (widget.lively ? .72 : .5) * (.5 + .5 * math.sin(_c.value * 2 * math.pi * (widget.lively ? beat : (beat + 1) ~/ 2) + i * 1.7))),
                  decoration: BoxDecoration(color: widget.color, borderRadius: BorderRadius.circular(2)),
                ),
            ]),
          ),
        ),
      );
}

/// «الإذاعة»: what the sheikh chose, going on by itself, the same minute for everyone. One thin line:
/// the moving bars, what is said now, and the button. A press on the words shows what comes after it.
class RadioCard extends StatelessWidget {
  final EdgeInsets margin;
  const RadioCard({super.key, this.margin = const EdgeInsets.fromLTRB(16, 12, 16, 0)});
  static const tone = Color(0xFFAF52DE);

  @override
  Widget build(BuildContext context) {
    final a = AudioCenter.instance, on = a.current?.url == 'radio:';
    return StreamBuilder<int>(
      stream: Stream.periodic(const Duration(seconds: 15), (i) => i),
      builder: (context, _) {
        final at = Live.radioNow();
        if (at == null) return const SizedBox.shrink();
        final cur = Live.radioItems[at.$1], d = (cur['d'] as num).toDouble(), ink = isDark(context) ? Color.lerp(tone, Colors.white, .45)! : tone;
        return SoftCard(
          margin: margin,
          radius: 20,
          tint: tone,
          padding: EdgeInsets.zero,
          onTap: () => _next(context),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(15, 7, 8, 6),
              child: Row(children: [
                AirBars(color: ink, lively: on && a.playing),
                const SizedBox(width: 13),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                    Text('${Live.radio.title} · تعمل الآن', maxLines: 1, overflow: TextOverflow.ellipsis, style: _t(12, FontWeight.w700, ink, 1.4)),
                    Text('${cur['t']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: _t(14.8, FontWeight.w700, inkOf(context), 1.45)),
                  ]),
                ),
                const SizedBox(width: 8),
                Pulse(
                  low: .88,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => Live.I.listen(Live.radio),
                    child: Padding(
                      padding: const EdgeInsets.all(3),
                      child: Container(
                        width: 38,
                        height: 38,
                        decoration: const BoxDecoration(shape: BoxShape.circle, color: tone),
                        child: on && a.loading
                            ? const Padding(padding: EdgeInsets.all(10), child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white))
                            : Icon(on ? CupertinoIcons.stop_fill : CupertinoIcons.play_fill, size: 18, color: Colors.white),
                      ),
                    ),
                  ),
                ),
              ]),
            ),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: FractionallySizedBox(widthFactor: (at.$2.inSeconds / d).clamp(0.02, 1.0), child: Container(height: 2.5, color: ink.withValues(alpha: .75))),
            ),
          ]),
        );
      },
    );
  }

  /// What is on, and what comes after it, each with its hour.
  static void _next(BuildContext context) => riseSheet<void>(context, Live.radio.title, line: 'تعمل على مدار الساعة، ويسمع الناس كلهم الشيء نفسه', (x, _) {
        final items = Live.radioItems, at = Live.radioNow();
        if (at == null) return const [];
        var when = DateTime.now().subtract(at.$2);
        final rows = <Widget>[];
        for (var k = 0; k < items.length && k < 24; k++) {
          final it = items[(at.$1 + k) % items.length], from = when;
          when = when.add(Duration(seconds: (it['d'] as num).round()));
          rows.add(Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(children: [
              SizedBox(width: 62, child: k == 0 ? const Align(alignment: AlignmentDirectional.centerStart, child: AirBars(color: tone, lively: true)) : Text(liveHour(from), style: _t(12.6, FontWeight.w700, mutedOf(x)))),
              Expanded(child: Text('${it['t']}', maxLines: 2, overflow: TextOverflow.ellipsis, style: _t(14.8, k == 0 ? FontWeight.w800 : FontWeight.w600, inkOf(x)))),
              const SizedBox(width: 8),
              Text(span(it['d'] as num), style: _t(12.2, FontWeight.w500, mutedOf(x))),
            ]),
          ));
        }
        return [
          RowsCard(margin: EdgeInsets.zero, indent: 16, children: rows),
          const SizedBox(height: 14),
          SoftButton(
              label: AudioCenter.instance.current?.url == 'radio:' ? 'أوقفها' : 'استمع الآن',
              icon: AudioCenter.instance.current?.url == 'radio:' ? CupertinoIcons.stop_fill : CupertinoIcons.play_fill,
              onTap: () {
                Navigator.pop(x);
                Live.I.listen(Live.radio);
              }),
        ];
      });
}

/// What the sheikh finds on the page itself: to begin, and to come back to what he left. All the rest is in
/// «إعدادات البث» at the top, away from a hasty finger.
class _Staff extends StatelessWidget {
  const _Staff();
  @override
  Widget build(BuildContext context) {
    final c = Cloud.instance, mic = LiveMic.I;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (!kIsWeb)
          SoftButton(
            label: mic.busy ? 'ارجع إلى البث، أنت على الهواء' : 'ابدأ البث',
            icon: CupertinoIcons.mic_fill,
            color: kRed,
            onTap: () => mic.busy ? pushPage<void>(context, const MicScreen()) : beginLive(context),
          ),
        if (c.liveOn && c.liveSound && !mic.busy && !kIsWeb) ...[
          const SizedBox(height: 10),
          SoftButton(
            soft: true,
            label: 'ارجع إلى البث القائم',
            icon: CupertinoIcons.arrow_uturn_right,
            onTap: () async {
              final st = await Live.I.peek();
              if (!context.mounted) return;
              if (st == null || st['on'] != true) return toast(context, st == null ? 'تعذّر الاتصال' : 'انتهى ذلك البث');
              unawaited(pushPage<void>(context, const MicScreen()));
              await LiveMic.I.start('', back: '${st['id']}');
            },
          ),
        ],
        if (c.liveOn && !c.liveSound) ...[
          const SizedBox(height: 10),
          SoftButton(
            soft: true,
            label: 'أنهِ البث المرئي',
            icon: CupertinoIcons.stop_circle_fill,
            onTap: () async {
              final e = await c.setConfig('live', {'on': false, 'sound': false, 'title': c.liveTitle, 'room': c.liveRoom, 'url': ''}, 'إنهاء البث');
              if (context.mounted) toast(context, e ?? 'انتهى', bad: e != null);
            },
          ),
        ],
      ]),
    );
  }
}

/// «إعدادات البث»: everything of the broadcast that is not needed at the moment of beginning it.
class LiveSettingsScreen extends StatefulWidget {
  const LiveSettingsScreen({super.key});
  @override
  State<LiveSettingsScreen> createState() => _LiveSettingsScreenState();
}

class _LiveSettingsScreenState extends State<LiveSettingsScreen> {
  SharedPreferences? _p;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) {
      if (mounted) setState(() => _p = p);
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('إعدادات البث')),
        body: ListenableBuilder(
          listenable: Listenable.merge([Cloud.instance, Live.I, LiveMic.I]),
          builder: (context, _) {
            final c = Cloud.instance, mic = LiveMic.I, p = _p;
            void go(Widget w) => pushPage<void>(context, w);
            Widget onOff(IconData i, String t, String line, String key) {
              final v = p?.safeBool(key) ?? true;
              void set(bool x) => setState(() => p?.setBool(key, x));
              return GroupTile(icon: i, title: t, subtitle: line, trailing: Switch(value: v, onChanged: set), onTap: () => set(!v));
            }

            final talk = p?.safeString('liveTalk') ?? 'all';
            return ListView(padding: EdgeInsets.only(top: 4, bottom: MediaQuery.paddingOf(context).bottom + 32), children: [
              GroupCard(title: 'ابدأ', children: [
                if (!kIsWeb)
                  GroupTile(
                    icon: CupertinoIcons.mic_fill,
                    title: mic.busy ? 'ارجع إلى البث' : 'بث عادي',
                    subtitle: mic.busy ? 'أنت على الهواء' : 'يسمعه الناس، ويُحفظ تسجيله',
                    onTap: () => mic.busy ? go(const MicScreen()) : beginLive(context),
                  ),
                if (!kIsWeb && !mic.busy)
                  GroupTile(
                    icon: CupertinoIcons.eye_slash_fill,
                    title: 'بث تجريبي',
                    subtitle: 'لا يراه أحد ولا يصل به تنبيه ولا رسالة، وتسمع تسجيله وحدك',
                    onTap: () => beginLive(context, trial: true),
                  ),
                if (c.isAdmin)
                  GroupTile(icon: CupertinoIcons.play_rectangle_fill, title: 'بث مرئي من يوتيوب', subtitle: 'ضع رابط البث فيظهر داخل التطبيق', onTap: () => go(const LiveControlScreen())),
              ]),
              if (c.isAdmin && c.isFullAdmin) GroupCard(title: 'رسالة تيليجرام', children: channelTiles(context)),
              GroupCard(title: 'في كل بث', children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 13, 16, 13),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('التعليقات', style: _t(16.5, FontWeight.w500, inkOf(context))),
                    const SizedBox(height: 9),
                    LensTabs(
                        items: const ['للجميع', 'لي وحدي', 'مغلقة'],
                        height: 40,
                        selected: const ['all', 'host', 'off'].indexOf(talk).clamp(0, 2),
                        onChanged: (i) => setState(() => p?.setString('liveTalk', const ['all', 'host', 'off'][i]))),
                  ]),
                ),
                onOff(CupertinoIcons.hand_raised_fill, 'رفع اليد', 'يطلب المستمع الكلام فتأذن له أو تتركه', 'liveHands'),
                onOff(CupertinoIcons.lock_fill, 'استمر والشاشة مقفلة', 'يبقى صوتك واصلًا إذا أقفلت الهاتف أو خرجت من التطبيق', 'liveStay'),
                onOff(CupertinoIcons.headphones, 'يُسمع بعد انتهائه', 'من فاته البث سمعه فور انتهائه. أطفئه لتراجعه وتنشره أنت', 'liveOpen'),
              ]),
              if (c.isAdmin) ...[
                GroupCard(title: 'المواعيد', children: [
                  GroupTile(
                    icon: CupertinoIcons.calendar,
                    title: 'أعلن موعد البث القادم',
                    subtitle: c.liveSaid == null ? 'يظهر للناس في صفحة البث وفي الرئيسية' : '${liveDay(c.liveSaid!.$2)} · ${liveHour(c.liveSaid!.$2)}',
                    onTap: () => _announce(context),
                  ),
                  GroupTile(
                    icon: CupertinoIcons.arrow_2_circlepath,
                    title: 'موعد ثابت كل أسبوع',
                    subtitle: c.liveWeek.isEmpty ? 'مثل: كل ثلاثاء بعد المغرب' : [for (final w in c.liveWeek) '${weekDay(w)} ${weekHour(w)}'].join('، '),
                    onTap: () => go(const WeekScreen()),
                  ),
                  GroupTile(
                    icon: CupertinoIcons.antenna_radiowaves_left_right,
                    title: 'الإذاعة',
                    subtitle: c.radio['on'] == true ? 'تعمل الآن: ${Live.radioItems.length} مادة' : 'اختر مواد تُبثّ واحدة بعد أخرى كالراديو',
                    onTap: () => go(const RadioScreen()),
                  ),
                ]),
                GroupCard(title: 'من معك', children: [
                  GroupTile(
                    icon: CupertinoIcons.person_badge_plus_fill,
                    title: 'من يُؤذن له بالبث',
                    subtitle: 'شيخ أو قارئ يبث باسمه، ويُحفظ تسجيله عندك',
                    onTap: () => go(const SpeakersScreen()),
                  ),
                  if (c.canManageStaff)
                    GroupTile(icon: CupertinoIcons.person_2_fill, title: 'المشرفون والمحرّرون', subtitle: 'تضيفهم وتحذفهم أنت بالبريد', onTap: () => go(const StaffScreen())),
                  if (Live.I.bin.isNotEmpty)
                    GroupTile(
                        icon: CupertinoIcons.trash_fill, color: mutedOf(context), title: 'التسجيلات المحذوفة', subtitle: '${Live.I.bin.length} · ترجعها خلال 30 يومًا', onTap: () => go(const BinScreen())),
                ]),
              ],
            ]);
          },
        ),
      );

  Future<void> _announce(BuildContext context) async {
    final c = Cloud.instance, ctl = TextEditingController(text: c.liveSaid?.$1 ?? '');
    var at = c.liveSaid?.$2 ?? DateTime.now().add(const Duration(hours: 1));
    at = DateTime(at.year, at.month, at.day, at.hour, at.minute - at.minute % 5);
    final r = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (x) => Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(x).bottom + MediaQuery.paddingOf(x).bottom),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('موعد البث القادم', textAlign: TextAlign.center, style: _t(19, FontWeight.w800, inkOf(x))),
          const SizedBox(height: 14),
          TextField(controller: ctl, decoration: const InputDecoration(hintText: 'عنوان الدرس أو الخطبة')),
          SizedBox(
            height: 190,
            child: CupertinoTheme(
              data: CupertinoThemeData(brightness: Theme.of(x).brightness, textTheme: CupertinoTextThemeData(dateTimePickerTextStyle: _t(18, FontWeight.w600, inkOf(x)))),
              child: CupertinoDatePicker(
                  mode: CupertinoDatePickerMode.dateAndTime,
                  initialDateTime: at,
                  minimumDate: DateTime.now().subtract(const Duration(hours: 1)),
                  maximumDate: DateTime.now().add(const Duration(days: 60)),
                  minuteInterval: 5,
                  onDateTimeChanged: (d) => at = d),
            ),
          ),
          const SizedBox(height: 10),
          SoftButton(label: 'أعلن الموعد', onTap: () => Navigator.pop(x, 'ok')),
          if (c.liveSaid != null) TextButton(onPressed: () => Navigator.pop(x, 'del'), child: const Text('ألغِ الموعد', style: TextStyle(color: kRed))),
        ]),
      ),
    );
    if (r == null) return;
    final e = await c.setConfig('livenext', r == 'del' ? {'at': 0, 'title': ''} : {'at': at.millisecondsSinceEpoch, 'title': ctl.text.trim()},
        r == 'del' ? 'إلغاء موعد البث' : 'إعلان موعد البث');
    if (context.mounted) toast(context, e ?? (r == 'del' ? 'أُلغي الموعد' : 'ظهر الموعد للناس'), bad: e != null);
  }
}

class _RecRow extends StatelessWidget {
  final LiveRec r;
  final bool staff;
  const _RecRow(this.r, {required this.staff});
  @override
  Widget build(BuildContext context) {
    final a = AudioCenter.instance, on = a.current?.url == r.url;
    return InkWell(
      onTap: () {
        HapticFeedback.selectionClick();
        pushPage<void>(context, staff && !r.pub ? RecScreen(r) : RecPlayScreen(r));
      },
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(14, 11, 6, 11),
        child: Row(children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(shape: BoxShape.circle, color: accentOf(context).withValues(alpha: on ? 1 : .12)),
            child: Icon(on && a.playing ? CupertinoIcons.pause_fill : CupertinoIcons.play_fill,
                size: 18, color: on ? (isDark(context) ? Colors.black : Colors.white) : accentOf(context)),
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(r.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: _t(15.8, FontWeight.w700, inkOf(context), 1.4)),
              Text([if (r.who.isNotEmpty) r.who, liveDay(r.at), span(r.secs), if (r.job == 'write') 'يُكتب كلامه', if (staff && r.trial) 'تجربة', if (staff && !r.pub && r.open) 'يسمعه الناس'].join(' · '), style: _t(12.8, FontWeight.w500, mutedOf(context))),
            ]),
          ),
          if (r.pub && !kIsWeb) DownloadDot(r.item),
          RecDots(r, staff: staff),
        ]),
      ),
    );
  }
}

/// The three dots of a recording: what anyone may do with it, and what the sheikh alone may.
class RecDots extends StatelessWidget {
  final LiveRec r;
  final bool staff, top;

  /// Told what it became, for the page that shows it.
  final VoidCallback? changed;
  const RecDots(this.r, {super.key, required this.staff, this.top = false, this.changed});

  @override
  Widget build(BuildContext context) => Builder(
        builder: (b) => IconButton(
          tooltip: 'المزيد',
          style: IconButton.styleFrom(backgroundColor: Colors.transparent),
          icon: Icon(CupertinoIcons.ellipsis, size: 21, color: top ? inkOf(context) : mutedOf(context)),
          onPressed: () async {
            final a = AudioCenter.instance, have = !kIsWeb && await a.isDownloaded(r.item);
            if (!b.mounted) return;
            final v = await showGlassMenuFrom<String>(b, [
              if (staff) MenuItem('chat', r.chat ? 'أخفِ التعليقات' : 'أظهر التعليقات', r.chat ? CupertinoIcons.eye_slash_fill : CupertinoIcons.chat_bubble_2_fill),
              if (staff) const MenuItem('edit', 'حرّر التسجيل', CupertinoIcons.scissors),
              if (r.pub && !kIsWeb) MenuItem('down', have ? 'احذف التنزيل' : 'نزّله', have ? CupertinoIcons.trash : CupertinoIcons.cloud_download),
              const MenuItem('share', 'مشاركة', CupertinoIcons.share),
            ]);
            if (v == null || !context.mounted) return;
            switch (v) {
              case 'chat':
                final e = await Live.I.edit(r.id, {'chat': !r.chat});
                if (!context.mounted) return;
                toast(context, e ?? (r.chat ? 'أُخفيت التعليقات عن الناس' : 'تظهر التعليقات الآن مع هذا التسجيل'), bad: e != null);
                changed?.call();
              case 'edit':
                await pushPage<void>(context, RecScreen(r));
              case 'down':
                final e = have ? await a.removeDownload(r.item).then((_) => null) : await a.download(r.item);
                if (context.mounted) toast(context, e ?? (have ? 'حُذف من هاتفك' : 'نُزّل، وتسمعه الآن بلا إنترنت'), bad: e != null);
              case 'share':
                await Share.share('${r.title}\nالشيخ سلمان بن صالح العماد\n${AppConfig.recLink(r.id)}');
            }
          },
        ),
      );
}

/// «ذكّرني» under the time that was announced.
class _Remind extends StatefulWidget {
  final DateTime at;
  final String title;
  const _Remind(this.at, this.title);
  @override
  State<_Remind> createState() => _RemindState();
}

class _RemindState extends State<_Remind> {
  bool _on = false;
  @override
  void initState() {
    super.initState();
    LiveReminder.isSet(widget.at).then((v) => mounted ? setState(() => _on = v) : null);
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 14),
        child: SoftButton(
            height: 50,
            soft: _on,
            label: _on ? 'سنذكّرك قبله بخمس دقائق' : 'ذكّرني به',
            icon: _on ? CupertinoIcons.checkmark_alt : CupertinoIcons.alarm,
            onTap: () async {
              setState(() => _on = !_on);
              await LiveReminder.set(_on ? widget.at : null, widget.title);
            }),
      );
}

/// The broadcasts of one series: the last ones here, all of them on its own page.
class _Series extends StatelessWidget {
  final String name;
  final List<LiveRec> list;
  final bool staff;
  const _Series(this.name, this.list, {required this.staff});
  @override
  Widget build(BuildContext context) => GroupCard(title: name, children: [
        for (final r in list.take(3)) _RecRow(r, staff: staff),
        if (list.length > 3)
          GroupTile(
              icon: CupertinoIcons.folder_fill,
              title: 'كل السلسلة',
              subtitle: '${list.length} تسجيلًا',
              onTap: () => pushPage<void>(
                  context,
                  Scaffold(
                    appBar: AppBar(title: Text(name)),
                    body: ListView(padding: const EdgeInsets.fromLTRB(0, 6, 0, 40), children: [RowsCard(children: [for (final r in list.reversed) _RecRow(r, staff: staff)])]),
                  ))),
      ]);
}

/// «8:30 م»: the hour of a weekly broadcast on this phone's own clock (it is kept in the time of Makkah).
String weekHour(Map w) => liveHour(_weekAt(w));

/// «الثلاثاء»: its day there too, for an hour late at night here may be of another day.
String weekDay(Map w) => _wd[_weekAt(w).weekday - 1];
DateTime _weekAt(Map w) {
  final m = (w['m'] as num? ?? 0).toInt(), n = DateTime.now().toUtc();
  final d = DateTime.utc(n.year, n.month, n.day, m ~/ 60, m % 60);
  return d.add(Duration(days: ((w['d'] as num? ?? 1).toInt() - d.weekday) % 7)).subtract(const Duration(hours: 3)).toLocal();
}

/// The hours that come round every week.
class WeekScreen extends StatelessWidget {
  const WeekScreen({super.key});

  Future<void> _save(BuildContext context, List<Map> l, String said) async {
    final e = await Cloud.instance.setConfig('liveweek', {'list': l}, 'مواعيد البث الأسبوعية');
    if (context.mounted) toast(context, e ?? said, bad: e != null);
  }

  Future<void> _add(BuildContext context) async {
    final name = TextEditingController();
    var d = DateTime.now().weekday, at = DateTime(2026, 1, 1, 20);
    final ok = await riseSheet<bool>(context, 'موعد ثابت', line: 'الوقت بتوقيت مكة المكرمة، ويراه كل واحد بتوقيت بلده', (x, set) => [
          TextField(controller: name, decoration: const InputDecoration(hintText: 'عنوان الدرس، مثل: شرح تائية الإلبيري')),
          const SizedBox(height: 14),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final i in const [6, 7, 1, 2, 3, 4, 5]) Pills<int>(values: [i], selected: d, label: (i) => _wd[i - 1], onChanged: (v) => set(() => d = v)),
          ]),
          SizedBox(
            height: 180,
            child: CupertinoTheme(
              data: CupertinoThemeData(brightness: Theme.of(x).brightness, textTheme: CupertinoTextThemeData(dateTimePickerTextStyle: _t(18, FontWeight.w600, inkOf(x)))),
              child: CupertinoDatePicker(mode: CupertinoDatePickerMode.time, initialDateTime: at, minuteInterval: 5, onDateTimeChanged: (v) => at = v),
            ),
          ),
          const SizedBox(height: 10),
          SoftButton(label: 'أضف الموعد', onTap: () => Navigator.pop(x, true)),
        ]);
    if (ok == true && context.mounted) {
      await _save(context, [...Cloud.instance.liveWeek, {'d': d, 'm': at.hour * 60 + at.minute, 't': name.text.trim()}], 'ظهر الموعد للناس');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('موعد ثابت كل أسبوع'), actions: [TopAction(CupertinoIcons.plus, tip: 'أضف موعدًا', onTap: () => _add(context))]),
        body: ListenableBuilder(
          listenable: Cloud.instance,
          builder: (context, _) {
            final l = Cloud.instance.liveWeek;
            return ListView(padding: const EdgeInsets.fromLTRB(16, 6, 16, 40), children: [
              Padding(
                  padding: const EdgeInsets.fromLTRB(8, 0, 8, 14),
                  child: Text('يظهر للناس موعد البث القادم وحده كل أسبوع، ويطلب من شاء التذكير به. ولا يبدأ البث إلا إذا بدأته أنت.', style: _t(13.4, FontWeight.w500, mutedOf(context), 1.8))),
              if (l.isNotEmpty)
                RowsCard(margin: EdgeInsets.zero, children: [
                  for (final w in l)
                    sheetRow(context, CupertinoIcons.calendar, 'كل ${weekDay(w)} ${weekHour(w)}', '${w['t'] ?? ''}'.isEmpty ? 'بلا عنوان' : '${w['t']}', () async {
                      if (await confirm(context, 'حذف الموعد', 'لن يظهر للناس بعد الآن.', yes: 'احذفه', danger: true) && context.mounted) await _save(context, [for (final y in l) if (!identical(y, w)) y], 'حُذف الموعد');
                    }),
                ]),
              const SizedBox(height: 16),
              SoftButton(label: 'أضف موعدًا', icon: CupertinoIcons.plus, onTap: () => _add(context)),
            ]);
          },
        ),
      );
}

/// What was deleted: it can be brought back for thirty days.
class BinScreen extends StatelessWidget {
  const BinScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('المحذوفات')),
        body: ListenableBuilder(
          listenable: Live.I,
          builder: (context, _) => Live.I.bin.isEmpty
              ? const EmptyState(icon: CupertinoIcons.trash, text: 'لا شيء هنا')
              : ListView(padding: const EdgeInsets.fromLTRB(0, 6, 0, 40), children: [
                  RowsCard(children: [
                    for (final r in Live.I.bin)
                      sheetRow(context, CupertinoIcons.waveform, r.title, '${liveDay(r.at)} · ${span(r.full)} · بقي له ${30 - DateTime.now().difference(r.gone!).inDays} يومًا', () {
                        riseSheet<void>(context, r.title, (x, _) => [
                              SoftButton(
                                  label: 'أرجعه',
                                  icon: CupertinoIcons.arrow_uturn_right,
                                  onTap: () async {
                                    Navigator.pop(x);
                                    final e = await Live.I.edit(r.id, {'back': true});
                                    if (context.mounted) toast(context, e ?? 'رجع إلى التسجيلات', bad: e != null);
                                  }),
                              TextButton(
                                  onPressed: () async {
                                    Navigator.pop(x);
                                    if (!await confirm(context, 'حذف نهائي', 'يزول «${r.title}» ولا يرجع أبدًا.', yes: 'احذفه نهائيًا', danger: true)) return;
                                    final e = await Live.I.edit(r.id, {'forever': true});
                                    if (context.mounted) toast(context, e ?? 'حُذف', bad: e != null);
                                  },
                                  child: const Text('احذفه نهائيًا', style: TextStyle(color: kRed, fontFamily: kUiFont, fontWeight: FontWeight.w700))),
                            ]);
                      }),
                  ]),
                ]),
        ),
      );
}

/// Whom the sheikh lets broadcast under his own name.
class SpeakersScreen extends StatefulWidget {
  const SpeakersScreen({super.key});
  @override
  State<SpeakersScreen> createState() => _SpeakersScreenState();
}

class _SpeakersScreenState extends State<SpeakersScreen> {
  List<(String, String)>? _l;
  bool _failed = false;
  @override
  void initState() {
    super.initState();
    _do();
  }

  Future<void> _do([Map<String, dynamic>? change]) async {
    final l = await Live.I.speakers(change);
    if (!mounted) return;
    if (l == null && change != null) toast(context, 'تعذّر الحفظ، تأكد من البريد', bad: true);
    setState(() {
      _l = l ?? _l;
      _failed = l == null && _l == null;
    });
  }

  Future<void> _add() async {
    final name = TextEditingController(), mail = TextEditingController();
    final ok = await riseSheet<bool>(context, 'أذن بالبث', line: 'يدخل التطبيق بهذا البريد فيظهر له زر البث. اسمه يظهر للناس، وتسجيله عندك أنت.', (x, _) => [
          TextField(controller: name, decoration: const InputDecoration(labelText: 'الاسم الذي يظهر', hintText: 'القارئ فلان')),
          const SizedBox(height: 10),
          TextField(controller: mail, keyboardType: TextInputType.emailAddress, textDirection: TextDirection.ltr, decoration: const InputDecoration(labelText: 'بريده في التطبيق')),
          const SizedBox(height: 16),
          SoftButton(label: 'أذنت له', onTap: () => Navigator.pop(x, true)),
        ]);
    if (ok == true && mail.text.contains('@')) await _do({'email': mail.text.trim(), 'name': name.text.trim()});
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('من يُؤذن له بالبث'), actions: [TopAction(CupertinoIcons.plus, tip: 'أضف', onTap: _add)]),
        body: _failed
            ? const EmptyState(icon: CupertinoIcons.wifi_slash, text: 'تعذّر الاتصال')
            : ListView(padding: const EdgeInsets.fromLTRB(16, 6, 16, 40), children: [
                Padding(
                    padding: const EdgeInsets.fromLTRB(8, 0, 8, 14),
                    child: Text('مثل شيخ يلقي درسًا، أو قارئ يسمّع القرآن. يبدأ البث من هاتفه، ولا يرى تسجيلاتك ولا يعدّل شيئًا غير بثه.', style: _t(13.4, FontWeight.w500, mutedOf(context), 1.8))),
                if (_l == null) const Center(child: Padding(padding: EdgeInsets.all(30), child: CircularProgressIndicator())),
                if (_l != null && _l!.isNotEmpty)
                  RowsCard(margin: EdgeInsets.zero, children: [
                    for (final s in _l!)
                      sheetRow(context, CupertinoIcons.person_fill, s.$2, s.$1, () async {
                        if (await confirm(context, 'إلغاء الإذن', 'لن يستطيع «${s.$2}» أن يبث بعد الآن.', yes: 'ألغه', danger: true)) await _do({'email': s.$1, 'del': true});
                      }),
                  ]),
                const SizedBox(height: 16),
                SoftButton(label: 'أضف من تأذن له', icon: CupertinoIcons.plus, soft: _l?.isNotEmpty ?? false, onTap: _add),
              ]),
      );
}

/// Keeps a recording on the phone: an arrow, then a ring while it comes, then a mark.
class DownloadDot extends StatefulWidget {
  final AudioItem item;
  final double size;
  const DownloadDot(this.item, {super.key, this.size = 30});
  @override
  State<DownloadDot> createState() => _DownloadDotState();
}

class _DownloadDotState extends State<DownloadDot> {
  bool _have = false;
  @override
  void initState() {
    super.initState();
    _look();
    AudioCenter.instance.addListener(_look);
  }

  @override
  void didUpdateWidget(DownloadDot o) {
    super.didUpdateWidget(o);
    if (o.item.url != widget.item.url) _look();
  }

  @override
  void dispose() {
    AudioCenter.instance.removeListener(_look);
    super.dispose();
  }

  bool _was = false;
  Future<void> _look() async {
    final busy = AudioCenter.instance.downloading.contains(widget.item.key);
    if (busy != _was && mounted) setState(() => _was = busy);
    final h = await AudioCenter.instance.isDownloaded(widget.item);
    if (mounted && h != _have) setState(() => _have = h);
  }

  @override
  Widget build(BuildContext context) {
    final a = AudioCenter.instance, busy = a.downloading.contains(widget.item.key), tone = accentOf(context), s = widget.size;
    return InkResponse(
      radius: s * .9,
      onTap: busy
          ? null
          : () async {
              HapticFeedback.selectionClick();
              if (_have) {
                if (await confirm(context, 'حذف التنزيل', 'يبقى لك الاستماع إليه من الإنترنت.', yes: 'احذف', danger: true)) await a.removeDownload(widget.item);
                return;
              }
              final e = await a.download(widget.item);
              if (context.mounted) toast(context, e ?? 'نُزّل، تسمعه الآن بلا إنترنت', bad: e != null);
            },
      child: Padding(
        padding: const EdgeInsets.all(5),
        child: SizedBox(
          width: s,
          height: s,
          child: busy
              ? Padding(padding: const EdgeInsets.all(4), child: CircularProgressIndicator(strokeWidth: 2.4, color: tone))
              : Container(
                  decoration: BoxDecoration(shape: BoxShape.circle, color: _have ? const Color(0xFF34C759).withValues(alpha: .16) : tone),
                  child: Icon(_have ? CupertinoIcons.checkmark_alt : CupertinoIcons.arrow_down,
                      size: s * .54, color: _have ? const Color(0xFF34C759) : (isDark(context) ? Colors.black : Colors.white)),
                ),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------------ the radio

/// The staff choose what the radio plays, in the order they like, and turn it on.
class RadioScreen extends StatefulWidget {
  const RadioScreen({super.key});
  @override
  State<RadioScreen> createState() => _RadioScreenState();
}

class _RadioScreenState extends State<RadioScreen> {
  late final List<Map<String, dynamic>> _items = [for (final x in Cloud.instance.radio['items'] as List? ?? const []) Map<String, dynamic>.from(x as Map)];
  late String _title = '${Cloud.instance.radio['title'] ?? ''}';
  late bool _on = Cloud.instance.radio['on'] == true;
  bool _changed = false;
  int _busy = 0;

  double get _total => _items.fold(0, (a, x) => a + ((x['d'] as num?) ?? 0));

  Future<void> _save({bool? on}) async {
    if ((on ?? _on) && _items.isEmpty) return toast(context, 'أضف مادة واحدة على الأقل', bad: true);
    if (on != null) _on = on;
    final e = await Cloud.instance.setConfig(
        'radio', {'on': _on, 'title': _title, 'at': DateTime.now().millisecondsSinceEpoch, 'items': _items}, _on ? 'تشغيل الإذاعة' : 'إيقاف الإذاعة');
    if (!mounted) return;
    setState(() => _changed = e != null);
    toast(context, e ?? (_on ? 'الإذاعة تعمل الآن عند الناس' : 'توقفت الإذاعة'), bad: e != null);
  }

  Future<void> _add() async {
    final got = await pushPage<List<(String, String)>>(context, const PickTracks());
    if (got == null) return;
    setState(() => _busy += got.length);
    for (final (t, u) in got) {
      final rec = [for (final r in Live.I.recs) if (r.url == u) r];
      final d = rec.isNotEmpty ? rec.first.secs.toDouble() : await mp3Seconds(u);
      if (!mounted) return;
      setState(() {
        _busy--;
        if (d != null && d > 5) {
          _items.add({'t': t, 'u': u, 'd': d.roundToDouble()});
          _changed = true;
        }
      });
      if (d == null) toast(context, 'تعذّر فتح «$t»', bad: true);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('الإذاعة'), actions: [
          if (_items.length > 2)
            TopAction(CupertinoIcons.shuffle,
                tip: 'اخلط الترتيب',
                onTap: () => setState(() {
                      _items.shuffle();
                      _changed = true;
                    })),
          TopAction(CupertinoIcons.plus, tip: 'أضف مواد', onTap: _add),
        ]),
        body: ReorderableListView.builder(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 40),
          buildDefaultDragHandles: false,
          header: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SoftCard(
              padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
              child: Row(children: [
                const IconSquare(CupertinoIcons.antenna_radiowaves_left_right, color: Color(0xFFAF52DE), size: 42),
                const SizedBox(width: 13),
                Expanded(
                  child: InkWell(
                    onTap: () async {
                      final n = await askText(context, 'اسم الإذاعة', initial: _title, hint: 'إذاعة الشيخ');
                      if (n != null) {
                        setState(() {
                          _title = n.trim();
                          _changed = true;
                        });
                      }
                    },
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(_title.isEmpty ? 'إذاعة الشيخ' : _title, style: _t(17, FontWeight.w800, inkOf(context))),
                      Text(_items.isEmpty ? 'اضغط لتغيير الاسم' : '${_items.length} مادة · ${span(_total)} ثم تُعاد', style: _t(12.8, FontWeight.w500, mutedOf(context))),
                    ]),
                  ),
                ),
                Switch(value: _on, onChanged: (v) => _save(on: v)),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 10, 8, 12),
              child: Text('تُبثّ المواد بهذا الترتيب واحدة بعد أخرى، ويسمع الناس كلهم الشيء نفسه في الوقت نفسه. اسحب من الطرف لتغيّر الترتيب.',
                  style: _t(13, FontWeight.w500, mutedOf(context), 1.7)),
            ),
            if (_items.isEmpty && _busy == 0) Padding(padding: const EdgeInsets.only(top: 10), child: SoftButton(label: 'اختر المواد', icon: CupertinoIcons.plus, onTap: _add)),
          ]),
          footer: Column(children: [
            if (_busy > 0) Padding(padding: const EdgeInsets.all(16), child: Text('تُضاف $_busy…', style: _t(14, FontWeight.w600, mutedOf(context)))),
            if (_changed && _items.isNotEmpty)
              Padding(
                  padding: const EdgeInsets.only(top: 18),
                  child: SoftButton(label: _on ? 'احفظ وابدأ من الأول' : 'احفظ وشغّل الإذاعة', icon: CupertinoIcons.play_fill, onTap: _busy > 0 ? null : () => _save(on: true))),
          ]),
          itemCount: _items.length,
          onReorder: (a, b) => setState(() {
            _items.insert(b > a ? b - 1 : b, _items.removeAt(a));
            _changed = true;
          }),
          itemBuilder: (context, i) => Padding(
            key: ValueKey('${_items[i]['u']}$i'),
            padding: const EdgeInsets.only(bottom: 8),
            child: SoftCard(
              radius: 20,
              padding: const EdgeInsetsDirectional.fromSTEB(14, 8, 4, 8),
              child: Row(children: [
                Text('${i + 1}', style: _t(15, FontWeight.w800, accentOf(context))),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${_items[i]['t']}', maxLines: 2, overflow: TextOverflow.ellipsis, style: _t(15, FontWeight.w600, inkOf(context), 1.4)),
                    Text(span(_items[i]['d'] as num), style: _t(12.5, FontWeight.w500, mutedOf(context))),
                  ]),
                ),
                IconButton(
                    style: IconButton.styleFrom(backgroundColor: Colors.transparent),
                    icon: Icon(CupertinoIcons.minus_circle_fill, size: 21, color: kRed.withValues(alpha: .8)),
                    onPressed: () => setState(() {
                          _items.removeAt(i);
                          _changed = true;
                        })),
                ReorderableDragStartListener(
                    index: i, child: Padding(padding: const EdgeInsets.all(10), child: Icon(CupertinoIcons.line_horizontal_3, size: 20, color: mutedOf(context)))),
              ]),
            ),
          ),
        ),
      );
}

/// Choosing recordings: by searching everything, or from a series.
class PickTracks extends StatefulWidget {
  const PickTracks({super.key});
  @override
  State<PickTracks> createState() => _PickTracksState();
}

class _PickTracksState extends State<PickTracks> {
  final _ctl = TextEditingController();
  final _chosen = <String, String>{}; // address → title
  SiteList? _list;
  List<SiteTrack>? _tracks;
  String _q = '';

  @override
  void initState() {
    super.initState();
    SiteData.instance.loadTitles().then((_) => mounted ? setState(() {}) : null);
  }

  Future<void> _open(SiteList l) async {
    setState(() {
      _list = l;
      _tracks = null;
    });
    final t = await SiteData.instance.tracks(l.key);
    if (mounted) setState(() => _tracks = t);
  }

  void _flip(String url, String title) => setState(() {
        if (_chosen.remove(url) == null) _chosen[url] = title;
      });

  Widget _row(String title, bool on, VoidCallback tap, {String sub = '', bool folder = false}) => InkWell(
        onTap: tap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(children: [
            Icon(folder ? CupertinoIcons.folder_fill : (on ? CupertinoIcons.checkmark_circle_fill : CupertinoIcons.circle),
                size: 24, color: on || folder ? accentOf(context) : mutedOf(context).withValues(alpha: .5)),
            const SizedBox(width: 13),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: _t(15.5, FontWeight.w600, inkOf(context), 1.4)),
                if (sub.isNotEmpty) Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: _t(12.5, FontWeight.w500, mutedOf(context))),
              ]),
            ),
            if (folder) Icon(CupertinoIcons.chevron_left, size: 16, color: mutedOf(context).withValues(alpha: .6)),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final site = SiteData.instance;
    final rows = <Widget>[];
    if (_q.trim().length >= 2) {
      for (final h in site.search(_q.trim())) {
        final k = '${h.list.key}#${h.at}';
        rows.add(_row(h.title, _chosen.keys.any((u) => _byHit[k] == u), () async {
          final t = await site.tracks(h.list.key);
          if (h.at < t.length) {
            _byHit[k] = t[h.at].url;
            _flip(t[h.at].url, t[h.at].title);
          }
        }, sub: h.list.name));
      }
    } else if (_list != null) {
      for (final t in _tracks ?? const <SiteTrack>[]) {
        rows.add(_row(t.title, _chosen.containsKey(t.url), () => _flip(t.url, t.title)));
      }
    } else {
      for (final r in Live.I.recs.where((r) => r.pub)) {
        rows.add(_row(r.title, _chosen.containsKey(r.url), () => _flip(r.url, r.title), sub: 'من البثوث المسجّلة'));
      }
      for (final g in [...site.audio, ...site.lessons]) {
        for (final l in g.lists) {
          rows.add(_row(l.name, false, () => _open(l), sub: '${g.name} · ${l.count}', folder: true));
        }
      }
    }
    return PopScope(
      canPop: _list == null || _q.isNotEmpty,
      onPopInvokedWithResult: (did, _) {
        if (!did) setState(() => _list = null);
      },
      child: Scaffold(
        appBar: AppBar(title: Text(_list != null && _q.isEmpty ? _list!.name : 'اختر المواد')),
        body: Stack(children: [
          ListView(padding: EdgeInsets.fromLTRB(16, 6, 16, _chosen.isEmpty ? 40 : 120), children: [
            SearchPill(controller: _ctl, autofocus: false, hint: 'ابحث في كل التسجيلات', onChanged: (v) => setState(() => _q = v)),
            const SizedBox(height: 14),
            if (_list != null && _tracks == null && _q.isEmpty)
              const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()))
            else if (rows.isNotEmpty)
              RowsCard(margin: EdgeInsets.zero, indent: 53, children: rows),
          ]),
          if (_chosen.isNotEmpty)
            Positioned(
              left: 20,
              right: 20,
              bottom: 20 + MediaQuery.paddingOf(context).bottom,
              child: SoftButton(label: 'أضف ${_chosen.length} إلى الإذاعة', icon: CupertinoIcons.plus, onTap: () => Navigator.pop(context, [for (final e in _chosen.entries) (e.value, e.key)])),
            ),
        ]),
      ),
    );
  }

  final _byHit = <String, String>{};
}
