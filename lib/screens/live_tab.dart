import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons, CupertinoDatePicker, CupertinoDatePickerMode, CupertinoTheme, CupertinoThemeData, CupertinoTextThemeData;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart' hide Icon;
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';

import '../services/audio_center.dart';
import '../services/cloud.dart';
import '../services/live.dart';
import '../services/push.dart';
import '../services/safe_prefs.dart';
import '../services/site_data.dart';
import '../services/telegram_out.dart';
import '../theme.dart';
import '../ui/cards.dart';
import '../ui/kit.dart' hide kTones;
import '../ui/sf.dart';
import '../widgets/common.dart';
import 'account_screens.dart' show AccountScreen;
import 'tools_screens.dart' show LiveControlScreen, youtubeId;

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

Widget _round(BuildContext context, IconData icon, {double size = 104, Color? color, bool filled = false}) {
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
  bool _staff = false;
  @override
  void initState() {
    super.initState();
    Live.I.start();
    Live.I.load();
    _staff = Cloud.instance.isAdmin;
    Cloud.instance.addListener(_who);
  }

  /// Signing in as staff shows what is not published yet.
  void _who() {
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
                  const PageHead(title: 'البث المباشر'),
                  c.liveOn ? const LiveNowCard() : const _Quiet(),
                  if (Live.radioOn) const RadioCard(),
                  if (staff) const _Staff(),
                  if (staff && drafts.isNotEmpty)
                    GroupCard(title: 'تسجيلات تنتظر النشر', children: [for (final r in drafts) _RecRow(r, staff: true)]),
                  if (past.isNotEmpty)
                    GroupCard(title: 'البثوث المسجّلة', children: [for (final r in past) _RecRow(r, staff: staff)])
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
        _round(context, CupertinoIcons.dot_radiowaves_left_right, size: 92),
        const SizedBox(height: 14),
        Text(next == null ? 'لا بثّ الآن' : (next.$1.isEmpty ? 'البث القادم' : next.$1), textAlign: TextAlign.center, style: _t(20, FontWeight.w800, inkOf(context))),
        const SizedBox(height: 2),
        Text(next == null ? 'حين يبدأ الشيخ درسًا أو خطبة تسمعها هنا مباشرة' : '${liveDay(next.$2)} · ${liveHour(next.$2)}',
            textAlign: TextAlign.center, style: _t(14, FontWeight.w600, next == null ? mutedOf(context) : accentOf(context), 1.7)),
        if (!kIsWeb) ...[
          const SizedBox(height: 14),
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
    final mins = DateTime.now().difference(since).inMinutes;
    void room() => pushPage<void>(context, const LiveRoomScreen());
    return SoftCard(
      margin: margin,
      radius: 28,
      tint: const Color(0xFFFF3B30),
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      onTap: room,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          const LivePill(),
          const Spacer(),
          Text([if (c.liveSound && c.liveEars > 1) 'يستمع ${c.liveEars}', if (mins >= 0 && mins < 720) mins < 1 ? 'بدأ الآن' : 'منذ ${span(mins * 60)}'].join(' · '),
              style: _t(12.8, FontWeight.w600, mutedOf(context))),
        ]),
        const SizedBox(height: 12),
        Text(c.liveTitle.isEmpty ? 'الشيخ في بث مباشر الآن' : c.liveTitle, style: _t(20, FontWeight.w800, inkOf(context))),
        Text('الشيخ سلمان بن صالح العماد', style: _t(13.8, FontWeight.w600, accentOf(context))),
        const SizedBox(height: 14),
        Row(children: [
          Expanded(
            child: SoftButton(
              height: 50,
              label: c.liveSound ? (mine ? 'أوقف' : 'استمع الآن') : 'شاهد الآن',
              icon: mine ? CupertinoIcons.stop_fill : CupertinoIcons.play_fill,
              onTap: c.liveSound ? () => Live.I.listen(Live.now) : room,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(child: SoftButton(height: 50, soft: true, label: 'المجلس', icon: CupertinoIcons.chat_bubble_2_fill, onTap: room)),
        ]),
      ]),
    );
  }
}

/// «الإذاعة»: what the sheikh chose, going on by itself, the same minute for everyone.
class RadioCard extends StatelessWidget {
  final EdgeInsets margin;
  const RadioCard({super.key, this.margin = const EdgeInsets.fromLTRB(16, 12, 16, 0)});
  @override
  Widget build(BuildContext context) {
    final a = AudioCenter.instance, on = a.current?.url == 'radio:';
    return StreamBuilder<int>(
      stream: Stream.periodic(const Duration(seconds: 15), (i) => i),
      builder: (context, _) {
        final at = Live.radioNow();
        if (at == null) return const SizedBox.shrink();
        final items = Live.radioItems, cur = items[at.$1], next = items[(at.$1 + 1) % items.length];
        final d = (cur['d'] as num).toDouble();
        return SoftCard(
          margin: margin,
          onTap: () => Live.I.listen(Live.radio),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            CardHead(
              icon: CupertinoIcons.antenna_radiowaves_left_right,
              color: const Color(0xFFAF52DE),
              title: Live.radio.title,
              line: 'إذاعة تعمل على مدار الساعة',
              end: on && a.loading
                  ? const SizedBox(width: 40, height: 40, child: Padding(padding: EdgeInsets.all(9), child: CircularProgressIndicator(strokeWidth: 2.4)))
                  : Orb(on ? CupertinoIcons.stop_fill : CupertinoIcons.play_fill, accentOf(context), size: 46),
            ),
            const SizedBox(height: 12),
            Text('${cur['t']}', maxLines: 2, overflow: TextOverflow.ellipsis, style: _t(15, FontWeight.w700, inkOf(context))),
            const SizedBox(height: 8),
            ProgressLine((at.$2.inSeconds / d).clamp(0.0, 1.0), height: 4),
            if (items.length > 1) ...[
              const SizedBox(height: 8),
              Text('بعده: ${next['t']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: _t(12.8, FontWeight.w500, mutedOf(context))),
            ],
          ]),
        );
      },
    );
  }
}

/// What the sheikh and his staff have: begin, set a time, the radio, a YouTube broadcast.
class _Staff extends StatelessWidget {
  const _Staff();
  @override
  Widget build(BuildContext context) {
    final c = Cloud.instance, mic = LiveMic.I;
    return GroupCard(title: 'للشيخ', children: [
      if (!kIsWeb)
        GroupTile(
          icon: CupertinoIcons.mic_fill,
          title: mic.busy ? 'ارجع إلى البث' : 'ابدأ بثًّا صوتيًّا الآن',
          subtitle: mic.busy ? 'أنت على الهواء' : 'محاضرة أو خطبة، ويُحفظ التسجيل',
          onTap: () => mic.busy ? pushPage<void>(context, const MicScreen()) : _begin(context),
        ),
      GroupTile(
        icon: CupertinoIcons.calendar,
        title: 'أعلن موعد البث القادم',
        subtitle: c.liveNext == null ? 'يظهر للناس في هذه الصفحة وفي الرئيسية' : '${liveDay(c.liveNext!.$2)} · ${liveHour(c.liveNext!.$2)}',
        onTap: () => _announce(context),
      ),
      GroupTile(
        icon: CupertinoIcons.antenna_radiowaves_left_right,
        color: const Color(0xFFAF52DE),
        title: 'الإذاعة',
        subtitle: c.radio['on'] == true ? 'تعمل الآن: ${Live.radioItems.length} مادة' : 'اختر مواد تُبثّ واحدة بعد أخرى كالراديو',
        onTap: () => pushPage<void>(context, const RadioScreen()),
      ),
      GroupTile(icon: CupertinoIcons.play_rectangle_fill, title: 'بث مرئي من يوتيوب', subtitle: 'ضع رابط البث فيظهر داخل التطبيق', onTap: () => pushPage<void>(context, const LiveControlScreen())),
      if (c.liveOn && !mic.busy)
        GroupTile(
          icon: CupertinoIcons.stop_circle_fill,
          color: kRed,
          title: 'أخفِ البث عن الناس',
          subtitle: 'إذا انقطع البث وبقي ظاهرًا',
          onTap: () async {
            final e = await c.setConfig('live', {'on': false, 'sound': c.liveSound, 'title': c.liveTitle, 'room': c.liveRoom, 'url': c.liveUrl}, 'إنهاء البث');
            if (context.mounted) toast(context, e ?? 'انتهى', bad: e != null);
          },
        ),
    ]);
  }

  Future<void> _begin(BuildContext context) async {
    final next = Cloud.instance.liveNext;
    final name = await askText(context, 'عنوان البث', initial: next?.$1 ?? '', hint: 'مثل: شرح كتاب التوحيد');
    if (name == null || !context.mounted) return;
    unawaited(pushPage<void>(context, const MicScreen()));
    final e = await LiveMic.I.start(name);
    if (e != null) {
      if (context.mounted) toast(context, e, bad: true);
    } else {
      await TelegramOut.queueText('الشيخ في بث مباشر الآن${name.trim().isEmpty ? '' : ': ${name.trim()}'}\n\nاستمعوا من التطبيق، خانة «البث».');
      if (next != null) await Cloud.instance.setConfig('livenext', {'at': 0, 'title': ''}, 'بدأ البث المعلن');
    }
  }

  Future<void> _announce(BuildContext context) async {
    final c = Cloud.instance, ctl = TextEditingController(text: c.liveNext?.$1 ?? '');
    var at = c.liveNext?.$2 ?? DateTime.now().add(const Duration(hours: 1));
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
          if (c.liveNext != null) TextButton(onPressed: () => Navigator.pop(x, 'del'), child: const Text('ألغِ الموعد', style: TextStyle(color: kRed))),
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
        staff && !r.pub ? pushPage<void>(context, RecScreen(r)) : (on ? a.toggle() : a.play(r.item));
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
              Text('${liveDay(r.at)} · ${span(r.secs)}', style: _t(12.8, FontWeight.w500, mutedOf(context))),
            ]),
          ),
          if (r.pub && !kIsWeb) DownloadDot(r.item),
          if (staff)
            IconButton(
                style: IconButton.styleFrom(backgroundColor: Colors.transparent),
                icon: Icon(CupertinoIcons.scissors, size: 20, color: accentOf(context)),
                onPressed: () => pushPage<void>(context, RecScreen(r)))
          else
            IconButton(
                style: IconButton.styleFrom(backgroundColor: Colors.transparent),
                icon: Icon(CupertinoIcons.share, size: 19, color: mutedOf(context)),
                onPressed: () => Share.share('${r.title}\nالشيخ سلمان بن صالح العماد\n${r.url}')),
        ]),
      ),
    );
  }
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

// ------------------------------------------------------------------ the room

/// The broadcast on its own page, with what the listeners write.
class LiveRoomScreen extends StatefulWidget {
  const LiveRoomScreen({super.key});
  @override
  State<LiveRoomScreen> createState() => _LiveRoomScreenState();
}

class _LiveRoomScreenState extends State<LiveRoomScreen> {
  YoutubePlayerController? _yt;

  @override
  void initState() {
    super.initState();
    Live.I.start();
    final c = Cloud.instance;
    final id = c.liveSound ? null : youtubeId(c.liveUrl);
    if (id != null) {
      _yt = YoutubePlayerController.fromVideoId(videoId: id, autoPlay: true, params: const YoutubePlayerParams(origin: kYoutubeOrigin, showFullscreenButton: true));
    } else if (Live.onAir && AudioCenter.instance.current?.url != 'live:' && !LiveMic.I.busy) {
      WidgetsBinding.instance.addPostFrameCallback((_) => Live.I.listen(Live.now));
    }
  }

  @override
  void dispose() {
    _yt?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('البث المباشر')),
        body: ListenableBuilder(
          listenable: Listenable.merge([Cloud.instance, AudioCenter.instance]),
          builder: (context, _) {
            final c = Cloud.instance, a = AudioCenter.instance, on = a.current?.url == 'live:';
            if (!c.liveOn) {
              return const EmptyState(icon: CupertinoIcons.dot_radiowaves_left_right, text: 'انتهى البث.\nتجد تسجيله في «البث» بعد أن ينشره الشيخ.');
            }
            return Column(children: [
              if (_yt != null)
                YoutubePlayer(controller: _yt!, aspectRatio: 16 / 9)
              else
                SoftCard(
                  margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                  radius: 28,
                  child: Row(children: [
                    GestureDetector(
                      onTap: () => Live.I.listen(Live.now),
                      child: on && a.loading
                          ? const SizedBox(width: 70, height: 70, child: Padding(padding: EdgeInsets.all(18), child: CircularProgressIndicator()))
                          : _round(context, on ? CupertinoIcons.stop_fill : CupertinoIcons.play_fill, size: 70, filled: true),
                    ),
                    const SizedBox(width: 15),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(children: [
                          const LivePill(),
                          const SizedBox(width: 9),
                          if (c.liveEars > 1) Text('يستمع ${c.liveEars}', style: _t(12.5, FontWeight.w600, mutedOf(context))),
                        ]),
                        const SizedBox(height: 6),
                        Text(c.liveTitle.isEmpty ? 'مجلس الشيخ' : c.liveTitle, maxLines: 2, overflow: TextOverflow.ellipsis, style: _t(17, FontWeight.w800, inkOf(context), 1.4)),
                        if (on && a.error != null) Text(a.error!, style: _t(12.8, FontWeight.w600, kRed)),
                      ]),
                    ),
                  ]),
                ),
              Expanded(child: LiveTalk(room: c.liveRoom)),
              if (c.liveTalk)
                const LiveWrite()
              else
                Padding(padding: const EdgeInsets.fromLTRB(20, 8, 20, 24), child: Text('أغلق الشيخ التعليقات في هذا البث', style: _t(13.5, FontWeight.w600, mutedOf(context)))),
            ]);
          },
        ),
      );
}

/// What was written in the room, newest at the foot. The staff remove what should not stay.
class LiveTalk extends StatelessWidget {
  final String room;
  const LiveTalk({super.key, required this.room});
  @override
  Widget build(BuildContext context) => StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: Cloud.instance.ready
            ? FirebaseFirestore.instance.collection('liveComments').where('room', isEqualTo: room).orderBy(FieldPath.documentId).limitToLast(60).snapshots()
            : null,
        builder: (context, snap) {
          final docs = (snap.data?.docs ?? const []).reversed.toList();
          if (docs.isEmpty) {
            return Center(child: Text('لا تعليقات بعد', style: _t(14, FontWeight.w500, mutedOf(context))));
          }
          return ListView.builder(
            reverse: true,
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            itemCount: docs.length,
            itemBuilder: (context, i) {
              final m = docs[i].data();
              final name = '${m['name'] ?? ''}'.trim();
              return Align(
                alignment: AlignmentDirectional.centerStart,
                child: GestureDetector(
                  onLongPress: !Cloud.instance.isAdmin
                      ? null
                      : () async {
                          if (await confirm(context, 'حذف التعليق', '${m['text']}', yes: 'احذف', danger: true)) await docs[i].reference.delete();
                        },
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.fromLTRB(14, 9, 14, 10),
                    decoration: BoxDecoration(color: Pal.card(context), borderRadius: BorderRadius.circular(20)),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(name.isEmpty ? 'متابع' : name, style: _t(12.5, FontWeight.w700, accentOf(context), 1.4)),
                      Text('${m['text'] ?? ''}', style: _t(15, FontWeight.w500, inkOf(context), 1.6)),
                    ]),
                  ),
                ),
              );
            },
          );
        },
      );
}

/// One comment a minute, by whoever is signed in; his name may be hidden.
class LiveWrite extends StatefulWidget {
  const LiveWrite({super.key});
  @override
  State<LiveWrite> createState() => _LiveWriteState();
}

class _LiveWriteState extends State<LiveWrite> {
  final _text = TextEditingController();
  bool _hide = false;
  int _wait = 0;
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) {
      final left = 60 - (DateTime.now().millisecondsSinceEpoch - (p.safeInt('liveLast') ?? 0)) ~/ 1000;
      if (left > 0) _count(left);
      if (mounted) setState(() => _hide = p.safeBool('liveHideName') ?? false);
    });
  }

  void _count(int s) {
    _wait = s;
    _tick?.cancel();
    _tick = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      setState(() => _wait--);
      if (_wait <= 0) t.cancel();
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    _text.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _text.text.trim(), c = Cloud.instance;
    if (text.isEmpty) return;
    if (c.user == null) {
      unawaited(pushPage<void>(context, const AccountScreen()));
      return;
    }
    if (_wait > 0) return toast(context, 'بين كل تعليقين دقيقة، بقي $_wait ثانية');
    try {
      final ms = DateTime.now().millisecondsSinceEpoch.toString().padLeft(14, '0');
      await FirebaseFirestore.instance.collection('liveComments').doc('${ms}_${c.user!.uid}').set({
        'room': c.liveRoom,
        'uid': c.user!.uid,
        'name': _hide ? '' : (c.user!.displayName ?? ''),
        'text': text.length > 400 ? text.substring(0, 400) : text,
        'at': FieldValue.serverTimestamp(),
      });
      _text.clear();
      (await SharedPreferences.getInstance()).setInt('liveLast', DateTime.now().millisecondsSinceEpoch);
      _count(60);
    } catch (_) {
      if (mounted) toast(context, 'تعذّر الإرسال', bad: true);
    }
  }

  @override
  Widget build(BuildContext context) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 6, 14, 10),
          child: Row(children: [
            GlassButton(_hide ? CupertinoIcons.eye_slash_fill : CupertinoIcons.person_crop_circle_fill, size: 46, tip: _hide ? 'اسمك مخفي' : 'اسمك ظاهر', onTap: () {
              setState(() => _hide = !_hide);
              SharedPreferences.getInstance().then((p) => p.setBool('liveHideName', _hide));
              toast(context, _hide ? 'تكتب الآن بلا اسم' : 'يظهر اسمك مع تعليقك');
            }),
            const SizedBox(width: 9),
            Expanded(
              child: TextField(
                controller: _text,
                minLines: 1,
                maxLines: 3,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => _send(),
                decoration: InputDecoration(
                  hintText: Cloud.instance.user == null ? 'سجّل الدخول لتكتب' : 'اكتب تعليقك أو سؤالك',
                  filled: true,
                  fillColor: Pal.card(context),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
                  enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
                  focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
                ),
              ),
            ),
            const SizedBox(width: 9),
            _wait > 0
                ? SizedBox(width: 46, child: Center(child: Text('$_wait', style: _t(15, FontWeight.w800, mutedOf(context)))))
                : GlassButton(CupertinoIcons.arrow_up, size: 46, color: accentOf(context), onTap: _send),
          ]),
        ),
      );
}

// ------------------------------------------------------------------ the sheikh on air

class MicScreen extends StatefulWidget {
  const MicScreen({super.key});
  @override
  State<MicScreen> createState() => _MicScreenState();
}

class _MicScreenState extends State<MicScreen> {
  Timer? _tick;
  bool _ending = false;
  @override
  void initState() {
    super.initState();
    WakelockPlus.enable();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    WakelockPlus.disable();
    super.dispose();
  }

  Future<void> _end() async {
    if (!await confirm(context, 'إنهاء البث', 'ينتهي البث عند الناس، ويُحفظ التسجيل لتقصّه وتنشره.', yes: 'أنهِ البث', danger: true)) return;
    setState(() => _ending = true);
    final r = await LiveMic.I.end();
    if (!mounted) return;
    await Live.I.load();
    if (!mounted) return;
    final rec = [for (final x in Live.I.recs) if (x.id == '${r?['id']}') x];
    if (rec.isEmpty) {
      Navigator.pop(context);
    } else {
      unawaited(Navigator.of(context).pushReplacement(MaterialPageRoute<void>(builder: (_) => RecScreen(rec.first))));
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([LiveMic.I, Cloud.instance]),
        builder: (context, _) {
          final m = LiveMic.I, st = m.state;
          final color = st == MicState.on ? const Color(0xFFFF3B30) : mutedOf(context);
          final word = _ending
              ? 'يُحفظ التسجيل…'
              : switch (st) {
                  MicState.starting => 'يتهيأ البث…',
                  MicState.on => 'أنت على الهواء',
                  MicState.paused => 'صوتك متوقف مؤقتًا',
                  MicState.lost => 'انقطع الاتصال، وصوتك محفوظ حتى يعود',
                  MicState.off => m.error.isEmpty ? 'انتهى البث' : m.error,
                };
          return Scaffold(
            appBar: AppBar(title: Text(m.title.isEmpty ? 'البث المباشر' : m.title), actions: [
              if (m.busy)
                TopAction(CupertinoIcons.pencil, tip: 'العنوان', onTap: () async {
                  final n = await askText(context, 'عنوان البث', initial: m.title);
                  if (n != null) m.rename(n);
                }),
              if (m.busy)
                TopAction(Cloud.instance.liveTalk ? CupertinoIcons.chat_bubble_2_fill : CupertinoIcons.chat_bubble_2,
                    tip: Cloud.instance.liveTalk ? 'أغلق التعليقات' : 'افتح التعليقات', onTap: () async {
                  final c = Cloud.instance, open = !c.liveTalk;
                  await c.setConfig('live', {'on': true, 'sound': true, 'title': m.title, 'room': c.liveRoom, 'url': '', 'n': m.ears, 'talk': open}, open ? 'فتح تعليقات البث' : 'إغلاق تعليقات البث');
                  if (context.mounted) toast(context, open ? 'فُتحت التعليقات' : 'أُغلقت التعليقات');
                }),
            ]),
            body: SafeArea(
              child: Column(children: [
                const SizedBox(height: 6),
                VoiceRings(level: st == MicState.on ? m.level : 0, color: color, child: _round(context, CupertinoIcons.mic_fill, size: 106, color: color, filled: st == MicState.on)),
                const SizedBox(height: 8),
                Text(m.since == null ? '00:00' : clockOf(DateTime.now().difference(m.since!).inSeconds),
                    textDirection: TextDirection.ltr,
                    style: _t(38, FontWeight.w700, inkOf(context), 1.3).copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
                Text(word, textAlign: TextAlign.center, style: _t(15, FontWeight.w700, st == MicState.lost || (st == MicState.off && m.error.isNotEmpty) ? kRed : color)),
                if (m.busy) Text(m.ears == 0 ? 'لم يدخل أحد بعد' : 'يستمع الآن ${m.ears}', style: _t(13.5, FontWeight.w600, mutedOf(context), 1.8)),
                const SizedBox(height: 14),
                if (m.busy && st != MicState.starting)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Row(children: [
                      Expanded(
                        child: SoftButton(
                            soft: true,
                            label: st == MicState.paused ? 'تابع' : 'إيقاف مؤقت',
                            icon: st == MicState.paused ? CupertinoIcons.mic_fill : CupertinoIcons.pause_fill,
                            onTap: _ending ? null : m.pause),
                      ),
                      const SizedBox(width: 12),
                      Expanded(child: SoftButton(color: const Color(0xFFFF3B30), label: 'إنهاء البث', icon: CupertinoIcons.stop_fill, onTap: _ending ? null : _end)),
                    ]),
                  ),
                if (st == MicState.off)
                  Padding(padding: const EdgeInsets.symmetric(horizontal: 60), child: SoftButton(soft: true, label: 'رجوع', onTap: () => Navigator.pop(context))),
                const SizedBox(height: 10),
                if (m.busy) Expanded(child: LiveTalk(room: Cloud.instance.liveRoom)),
              ]),
            ),
          );
        },
      );
}

// ------------------------------------------------------------------ after the broadcast

/// A kept broadcast: name it, cut from it, hear it after the cutting, then publish it.
/// Nothing is lost by cutting: the whole of it can be brought back.
class RecScreen extends StatefulWidget {
  final LiveRec rec;
  const RecScreen(this.rec, {super.key});
  @override
  State<RecScreen> createState() => _RecScreenState();
}

class _RecScreenState extends State<RecScreen> {
  late LiveRec r = widget.rec;
  late List<(double, double)> _keep = r.keep ?? [(0, r.full)];
  final _back = <List<(double, double)>>[];
  double? _from; // the beginning of what is to be cut out
  double _pos = 0;
  bool _busy = false, _changed = false;
  StreamSubscription? _sub;

  AudioItem get _item => AudioItem(r.title, r.fullUrl, by: 'تحرير التسجيل');
  bool get _mine => AudioCenter.instance.current?.url == r.fullUrl;

  @override
  void initState() {
    super.initState();
    _sub = AudioCenter.instance.player.positionStream.listen((p) {
      if (!_mine || !mounted) return;
      var t = p.inMilliseconds / 1000;
      // while playing, what was cut is passed over, so he hears it as it will be
      if (AudioCenter.instance.playing && _from == null) {
        for (final k in _keep) {
          if (t < k.$1 - .05) {
            AudioCenter.instance.player.seek(Duration(milliseconds: (k.$1 * 1000).round()));
            t = k.$1;
            break;
          }
          if (t < k.$2) break;
          if (k == _keep.last && t >= k.$2) AudioCenter.instance.player.pause();
        }
      }
      setState(() => _pos = t);
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    if (_mine) AudioCenter.instance.close();
    super.dispose();
  }

  Future<void> _seek(double t) async {
    setState(() => _pos = t.clamp(0, r.full));
    if (_mine) await AudioCenter.instance.player.seek(Duration(milliseconds: (_pos * 1000).round()));
  }

  Future<void> _play() async {
    final a = AudioCenter.instance;
    if (_mine) return a.toggle();
    final at = _pos;
    await a.play(_item);
    if (at > 0) await a.player.seek(Duration(milliseconds: (at * 1000).round()));
  }

  void _set(List<(double, double)> k) {
    HapticFeedback.mediumImpact();
    if (k.isEmpty) return toast(context, 'لا يبقى من التسجيل شيء', bad: true);
    setState(() {
      _back.add(_keep);
      _keep = k;
      _from = null;
      _changed = true;
    });
  }

  /// Takes [a]..[b] out of what is kept.
  void _cut(double a, double b) {
    final out = <(double, double)>[];
    for (final k in _keep) {
      if (k.$2 <= a || k.$1 >= b) {
        out.add(k);
      } else {
        if (a - k.$1 > .3) out.add((k.$1, a));
        if (k.$2 - b > .3) out.add((b, k.$2));
      }
    }
    _set(out);
  }

  double get _left => _keep.fold(0, (a, k) => a + k.$2 - k.$1);

  Future<bool> _save({bool? pub, String? title}) async {
    setState(() => _busy = true);
    final whole = _keep.length == 1 && _keep.first.$1 < .1 && _keep.first.$2 > r.full - .1;
    final e = await Live.I.edit(r.id, {
      if (_changed) 'keep': whole ? null : [for (final k in _keep) [k.$1, k.$2]],
      if (pub != null) 'pub': pub,
      if (title != null) 'title': title,
    });
    if (!mounted) return false;
    setState(() {
      _busy = false;
      if (e == null) {
        _changed = false;
        r = Live.I.recs.firstWhere((x) => x.id == r.id, orElse: () => r);
      }
    });
    toast(context, e ?? (pub == true ? 'نُشر للناس' : (pub == false ? 'أُخفي عن الناس' : 'حُفظ')), bad: e != null);
    return e == null;
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: AudioCenter.instance,
        builder: (context, _) {
          final a = AudioCenter.instance, tone = accentOf(context), soft = mutedOf(context), playing = _mine && a.playing;
          Widget act(IconData i, String t, VoidCallback? f, [Color? c]) => Opacity(
              opacity: f == null ? .4 : 1, child: IgnorePointer(ignoring: f == null, child: Row(children: [TintTile(i, t, c ?? tone, f ?? () {})])));
          return Scaffold(
            appBar: AppBar(title: const Text('التسجيل'), actions: [
              TopAction(CupertinoIcons.trash, tip: 'حذف', color: kRed, onTap: () async {
                if (!await confirm(context, 'حذف التسجيل', 'يُحذف «${r.title}» من الخادم ولا يرجع.', yes: 'احذف', danger: true)) return;
                final e = await Live.I.edit(r.id, {'del': true});
                if (!context.mounted) return;
                if (e == null) Navigator.pop(context);
                toast(context, e ?? 'حُذف', bad: e != null);
              }),
            ]),
            body: ListView(padding: const EdgeInsets.fromLTRB(16, 6, 16, 40), children: [
              SoftCard(
                onTap: () async {
                  final n = await askText(context, 'عنوان التسجيل', initial: r.title);
                  if (n != null && n.trim().isNotEmpty) await _save(title: n.trim());
                },
                child: Row(children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(r.title, style: _t(18, FontWeight.w800, inkOf(context))),
                      Text('${liveDay(r.at)} ${liveHour(r.at)} · ${span(r.full)}', style: _t(13, FontWeight.w500, soft)),
                    ]),
                  ),
                  Icon(CupertinoIcons.pencil, size: 20, color: tone),
                ]),
              ),
              const SizedBox(height: 12),
              SoftCard(
                padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
                child: Column(children: [
                  Text(clockOf(_pos), textDirection: TextDirection.ltr, style: _t(32, FontWeight.w700, inkOf(context), 1.3).copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
                  Text(_left < r.full - .5 ? 'يبقى ${clockOf(_left)} من ${clockOf(r.full)}' : 'المدة ${clockOf(r.full)}', style: _t(13, FontWeight.w600, soft)),
                  const SizedBox(height: 14),
                  LayoutBuilder(builder: (context, box) {
                    void at(double dx) => _seek(dx / box.maxWidth * r.full);
                    return Directionality(
                      textDirection: TextDirection.ltr,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTapDown: (d) => at(d.localPosition.dx),
                        onHorizontalDragUpdate: (d) => at(d.localPosition.dx),
                        child: CustomPaint(size: Size(box.maxWidth, 74), painter: _Strip(r.full, _keep, _pos, _from, tone, soft.withValues(alpha: .25), inkOf(context))),
                      ),
                    );
                  }),
                  const SizedBox(height: 14),
                  Directionality(
                    textDirection: TextDirection.ltr,
                    child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
                      GlassButton(CupertinoIcons.gobackward_15, size: 48, onTap: () => _seek(_pos - 15)),
                      GlassButton(CupertinoIcons.minus, size: 42, tip: 'ثانية إلى الوراء', onTap: () => _seek(_pos - 1)),
                      GestureDetector(
                        onTap: _play,
                        child: _mine && a.loading
                            ? const SizedBox(width: 68, height: 68, child: Padding(padding: EdgeInsets.all(18), child: CircularProgressIndicator()))
                            : _round(context, playing ? CupertinoIcons.pause_fill : CupertinoIcons.play_fill, size: 68, filled: true),
                      ),
                      GlassButton(CupertinoIcons.plus, size: 42, tip: 'ثانية إلى الأمام', onTap: () => _seek(_pos + 1)),
                      GlassButton(CupertinoIcons.goforward_15, size: 48, onTap: () => _seek(_pos + 15)),
                    ]),
                  ),
                ]),
              ),
              const SizedBox(height: 12),
              SoftCard(
                padding: const EdgeInsets.fromLTRB(12, 14, 12, 12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
                    child: Text(_from == null ? 'قف بالخط على الموضع، ثم اختر' : 'حُدّد أول المقطع عند ${clockOf(_from!)}. انتقل إلى آخره ثم اضغط «احذف إلى هنا».',
                        style: _t(13.5, FontWeight.w600, _from == null ? soft : tone, 1.6)),
                  ),
                  Row(children: [
                    Expanded(child: act(CupertinoIcons.arrow_right_to_line, 'البداية هنا', _pos < .3 ? null : () => _cut(0, _pos), const Color(0xFF34C759))),
                    Expanded(child: act(CupertinoIcons.arrow_left_to_line, 'النهاية هنا', _pos > r.full - .3 || _pos < .3 ? null : () => _cut(_pos, r.full), const Color(0xFF007AFF))),
                    Expanded(
                        child: _from == null
                            ? act(CupertinoIcons.scissors, 'احذف من هنا', () => setState(() => _from = _pos), const Color(0xFFFF9500))
                            : act(CupertinoIcons.scissors, 'احذف إلى هنا', (_pos - _from!).abs() < .3 ? null : () => _cut(_from! < _pos ? _from! : _pos, _from! < _pos ? _pos : _from!), kRed)),
                  ]),
                  if (_back.isNotEmpty || _from != null || r.keep != null) ...[
                    const SizedBox(height: 6),
                    Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
                      if (_from != null || _back.isNotEmpty)
                        TextButton.icon(
                            icon: const Icon(CupertinoIcons.arrow_uturn_right, size: 17),
                            label: const Text('تراجع'),
                            onPressed: () => setState(() {
                                  if (_from != null) {
                                    _from = null;
                                  } else {
                                    _keep = _back.removeLast();
                                    _changed = true;
                                  }
                                })),
                      TextButton(onPressed: () => _set([(0, r.full)]), child: const Text('أرجع التسجيل كاملًا')),
                    ]),
                  ],
                ]),
              ),
              const SizedBox(height: 16),
              if (_busy)
                const Center(child: Padding(padding: EdgeInsets.all(12), child: CircularProgressIndicator()))
              else ...[
                SoftButton(
                    label: r.pub ? (_changed ? 'احفظ القص' : 'منشور للناس') : 'انشره للناس',
                    icon: r.pub ? CupertinoIcons.checkmark_alt : CupertinoIcons.paperplane_fill,
                    onTap: r.pub && !_changed ? null : () => _save(pub: r.pub ? null : true)),
                const SizedBox(height: 10),
                if (!r.pub && _changed) SoftButton(soft: true, label: 'احفظ القص دون نشر', onTap: _save),
                if (r.pub) SoftButton(soft: true, label: 'أخفه عن الناس', icon: CupertinoIcons.eye_slash_fill, onTap: () => _save(pub: false)),
              ],
            ]),
          );
        },
      );
}

/// The strip of the recording: what is kept in the app's colour, what was cut pale, and the line he stands at.
class _Strip extends CustomPainter {
  final double full, pos;
  final List<(double, double)> keep;
  final double? from;
  final Color tone, pale, ink;
  const _Strip(this.full, this.keep, this.pos, this.from, this.tone, this.pale, this.ink);
  @override
  void paint(Canvas c, Size s) {
    const step = 5.0;
    final n = (s.width / step).floor();
    for (var i = 0; i < n; i++) {
      final t = (i + .5) / n * full;
      final on = keep.any((k) => t >= k.$1 && t <= k.$2);
      final cut = from != null && t >= (from! < pos ? from! : pos) && t <= (from! < pos ? pos : from!);
      final h = s.height * (.22 + .5 * ((i * 7919 % 97) / 97) * (.55 + .45 * ((i * 31 % 23) / 23)));
      c.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset((i + .5) * step, s.height / 2), width: 3, height: on ? h : 4), const Radius.circular(2)),
          Paint()..color = cut ? const Color(0xFFFF3B30) : (on ? tone.withValues(alpha: t <= pos ? 1 : .45) : pale));
    }
    final x = (pos / full).clamp(0.0, 1.0) * s.width;
    c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x - 1.2, 0, 2.4, s.height), const Radius.circular(2)), Paint()..color = ink);
    c.drawCircle(Offset(x, 3), 5, Paint()..color = ink);
  }

  @override
  bool shouldRepaint(_Strip o) => true;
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
        appBar: AppBar(title: const Text('الإذاعة'), actions: [TopAction(CupertinoIcons.plus, tip: 'أضف مواد', onTap: _add)]),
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
