import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart' hide Icon;
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';

import '../config.dart';
import '../data/models.dart' show Book;
import '../services/audio_center.dart';
import '../services/cloud.dart';
import '../services/live.dart';
import '../services/live_room.dart';
import '../services/notifications.dart';
import '../services/push.dart';
import '../services/safe_prefs.dart';
import '../services/site_data.dart';
import '../services/telegram_out.dart';
import '../theme.dart';
import '../ui/cards.dart';
import '../ui/kit.dart';
import '../ui/sf.dart';
import '../widgets/common.dart';
import '../widgets/source_book.dart' show openBook;
import 'account_screens.dart' show AccountScreen;
import 'live_tab.dart' show LivePill, LiveStrip, VoiceRings, clockOf, liveDay, liveHour, liveRound, span;
import 'rec_editor.dart' show RecPlayScreen, RecScreen;
import 'tools_screens.dart' show youtubeId;

TextStyle _t(double size, FontWeight w, Color c, [double h = 1.5]) => TextStyle(fontFamily: kUiFont, fontSize: size, fontWeight: w, color: c, height: h);
const _live = Color(0xFFFF3B30);

/// A sheet of the app's own look that rises from the foot.
Future<T?> riseSheet<T>(BuildContext context, String title, List<Widget> Function(BuildContext x, StateSetter set) rows, {String? line}) => showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: Pal.bg(context),
      builder: (x) => StatefulBuilder(
        builder: (x, set) => ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(x).height * .86),
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(18, 0, 18, 18 + MediaQuery.viewInsetsOf(x).bottom + MediaQuery.paddingOf(x).bottom),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(title, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: _t(19, FontWeight.w800, inkOf(x))),
              if (line != null) Text(line, textAlign: TextAlign.center, style: _t(13.4, FontWeight.w500, mutedOf(x), 1.7)),
              const SizedBox(height: 14),
              ...rows(x, set),
            ]),
          ),
        ),
      ),
    );

/// One row of a sheet: a mark, a name, and what it does under it.
Widget sheetRow(BuildContext context, IconData icon, String title, String line, VoidCallback onTap, {Color? color, bool on = false}) => InkWell(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        child: Row(children: [
          IconSquare(icon, color: color ?? rowTint(context, icon), size: 38),
          const SizedBox(width: 13),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: _t(15.8, FontWeight.w700, color == kRed ? kRed : inkOf(context), 1.4)),
              if (line.isNotEmpty) Text(line, style: _t(12.8, FontWeight.w500, mutedOf(context), 1.6)),
            ]),
          ),
          if (on) Icon(CupertinoIcons.checkmark_alt, size: 20, color: accentOf(context)),
        ]),
      ),
    );

// ------------------------------------------------------------------ before it begins

/// How a broadcast is set before it begins.
class LivePlan {
  String title, mode, talk, series;
  bool hands, stay, open, trial;
  int minutes;
  LivePlan({this.title = '', this.mode = 'dars', this.talk = 'all', this.series = '', this.hands = true, this.stay = false, this.open = false, this.trial = false, this.minutes = 0});
}

const _modes = ['dars', 'khutba', 'quran'];
String _modeName(String m) => switch (m) { 'khutba' => 'خطبة', 'quran' => 'تسميع قرآن', _ => 'درس' };
String _talkName(String t) => switch (t) { 'host' => 'لي وحدي', 'off' => 'مغلقة', _ => 'يراها الجميع' };

/// What he chooses before the broadcast; a sermon shuts the comments and the hands with one press.
Future<LivePlan?> planLive(BuildContext context, {String title = ''}) async {
  final prefs = await SharedPreferences.getInstance();
  if (!context.mounted) return null;
  final p = LivePlan(title: title, stay: prefs.safeBool('liveStay') ?? true, open: prefs.safeBool('liveOpen') ?? true, talk: prefs.safeString('liveTalk') ?? 'all', hands: prefs.safeBool('liveHands') ?? true), name = TextEditingController(text: title);
  return riseSheet<LivePlan>(context, 'بث جديد', (x, set) {
    Widget head(String s, [String? line]) => Padding(
          padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(s, style: _t(14.5, FontWeight.w700, inkOf(x))),
            if (line != null) Text(line, style: _t(12.6, FontWeight.w500, mutedOf(x), 1.6)),
          ]),
        );
    return [
      TextField(controller: name, decoration: const InputDecoration(hintText: 'عنوان الدرس أو الخطبة')),
      head('نوع البث'),
      Pills<String>(
          values: _modes,
          selected: p.mode,
          label: _modeName,
          onChanged: (v) => set(() {
                p.mode = v;
                p.talk = v == 'khutba' ? 'off' : prefs.safeString('liveTalk') ?? 'all';
                p.hands = v != 'khutba' && (prefs.safeBool('liveHands') ?? true);
                if (v == 'khutba') p.stay = true;
              })),
      head('متى يبدأ', p.minutes == 0 ? null : 'يظهر للناس عدّ تنازلي ويصلهم تنبيه، ولا يبدأ البث حتى تضغط أنت'),
      Pills<int>(values: const [0, 5, 10, 30], selected: p.minutes, label: (m) => m == 0 ? 'الآن' : 'بعد $m ${m == 30 ? 'دقيقة' : 'دقائق'}', onChanged: (v) => set(() => p.minutes = v)),
      const SizedBox(height: 12),
      // the rest is set once in «إعدادات البث»; here it is changed for this broadcast alone
      Theme(
        data: Theme.of(x).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: const EdgeInsets.symmetric(horizontal: 4),
          childrenPadding: EdgeInsets.zero,
          expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
          title: Text('خيارات هذا البث', style: _t(14.5, FontWeight.w700, inkOf(x))),
          subtitle: Text([switch (p.talk) { 'host' => 'التعليقات لك وحدك', 'off' => 'التعليقات مغلقة', _ => 'التعليقات مفتوحة' }, if (p.hands) 'رفع اليد', if (p.open) 'يُسمع بعد انتهائه', if (p.series.isNotEmpty) p.series].join(' · '),
              maxLines: 1, overflow: TextOverflow.ellipsis, style: _t(12.6, FontWeight.w500, mutedOf(x), 1.6)),
          children: [
      head('التعليقات', switch (p.talk) { 'host' => 'يكتب الناس، ولا يرى ما كتبوه إلا أنت ومشرفوك', 'off' => 'لا يكتب أحد أثناء البث', _ => 'يكتب الناس ويرى بعضهم تعليق بعض' }),
      Pills<String>(values: const ['all', 'host', 'off'], selected: p.talk, label: _talkName, onChanged: (v) => set(() => p.talk = v)),
      const SizedBox(height: 10),
      RowsCard(margin: EdgeInsets.zero, indent: 16, children: [
        SwitchListTile(
            title: Text('رفع اليد', style: _t(15.5, FontWeight.w700, inkOf(x))),
            subtitle: Text('يطلب المستمع الكلام فتأذن له أو تتركه', style: _t(12.6, FontWeight.w500, mutedOf(x), 1.6)),
            value: p.hands,
            onChanged: (v) => set(() => p.hands = v)),
        SwitchListTile(
            title: Text('استمر والشاشة مقفلة', style: _t(15.5, FontWeight.w700, inkOf(x))),
            subtitle: Text(p.stay ? 'يبقى الميكروفون مفتوحًا إذا أقفلت الهاتف' : 'إذا أقفلت الهاتف أو خرجت أُغلق الميكروفون وبقي البث', style: _t(12.6, FontWeight.w500, mutedOf(x), 1.6)),
            value: p.stay,
            onChanged: (v) => set(() => p.stay = v)),
        openSwitch(x, p.open, (v) => set(() => p.open = v)),
      ]),
      head('السلسلة', 'يُحفظ التسجيل فيها مع إخوته'),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final s in {'', ...Live.I.series.take(8), if (p.series.isNotEmpty) p.series})
          Pills<String>(values: [s], selected: p.series, label: (s) => s.isEmpty ? 'بلا سلسلة' : s, onChanged: (v) => set(() => p.series = v)),
        Pills<String>(
            values: const ['+'],
            selected: '',
            label: (_) => 'سلسلة جديدة',
            onChanged: (_) async {
              final n = await askText(x, 'سلسلة جديدة', hint: 'مثل: شرح تائية الإلبيري');
              if (n != null && n.trim().isNotEmpty) set(() => p.series = n.trim());
            }),
      ]),
          ],
        ),
      ),
      const SizedBox(height: 20),
      SoftButton(
          label: p.minutes == 0 ? 'ابدأ البث' : 'ابدأ العدّ',
          icon: p.minutes == 0 ? CupertinoIcons.mic_fill : CupertinoIcons.timer,
          color: _live,
          onTap: () {
            p.title = name.text.trim();
            Navigator.pop(x, p);
          }),
    ];
  });
}

/// «الاستماع قبل النشر»: what it does, with an example under it.
Widget openSwitch(BuildContext x, bool on, ValueChanged<bool> change) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SwitchListTile(
          title: Text('يُسمع بعد انتهائه قبل أن تنشره', style: _t(15.5, FontWeight.w700, inkOf(x))),
          subtitle: Text(on ? 'من فاته البث سمعه كاملًا من التطبيق فور انتهائه' : 'لا يسمعه أحد بعد انتهائه حتى تراجعه وتنشره أنت', style: _t(12.6, FontWeight.w500, mutedOf(x), 1.6)),
          value: on,
          onChanged: change),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
        child: Container(
          padding: const EdgeInsets.fromLTRB(13, 9, 13, 10),
          decoration: BoxDecoration(color: accentOf(x).withValues(alpha: .08), borderRadius: BorderRadius.circular(16)),
          child: Text(
              'مثال: درس من 8:00 إلى 9:00، ودخل طالب الساعة 9:10. ${on ? 'يفتح التطبيق فيسمع الدرس كله.' : 'يقرأ «انتهى بث الشيخ»، وينتظر حتى تنشره.'}\nافتحه للدروس، وأغلقه إن أردت أن تراجع كلامك أولًا.',
              style: _t(12.8, FontWeight.w600, inkOf(x), 1.75)),
        ),
      ),
    ]);

/// From the first press to being on the air.
/// A [trial] asks for nothing: it begins at once, and nobody sees it.
Future<void> beginLive(BuildContext context, {bool trial = false}) async {
  final c = Cloud.instance, next = c.liveSaid, week = c.weekNext;
  final p = trial ? LivePlan(title: 'بث تجريبي', trial: true) : await planLive(context, title: next?.$1 ?? (week != null && week.$2.difference(DateTime.now()).inMinutes < 90 ? week.$1 : ''));
  if (p == null || !context.mounted) return;
  LiveMic.I.stay = p.stay;
  final nav = Navigator.of(context);
  unawaited(nav.push(MaterialPageRoute<void>(builder: (_) => const MicScreen())));
  final e = await LiveMic.I.start(p.title, room: {
    'mode': p.mode,
    'talk': p.talk,
    'hands': p.hands,
    'series': p.series,
    'open': p.open,
    if (p.trial) 'trial': true,
    if (p.minutes > 0) 'begin': DateTime.now().add(Duration(minutes: p.minutes)).millisecondsSinceEpoch,
  });
  if (e != null && e.startsWith('on:')) {
    final parts = e.split(':');
    if (!nav.mounted) return;
    final back = await confirm(nav.context, 'هناك بث قائم', '«${parts.skip(3).join(':').isEmpty ? 'بث الشيخ' : parts.skip(3).join(':')}» ما زال يعمل${parts[2] == '1' ? ' من هاتف آخر' : ''}. ارجع إليه لتكمله أو تنهيه.', yes: 'ارجع إليه');
    if (back) await LiveMic.I.start('', back: parts[1]);
    if (!LiveMic.I.busy && nav.mounted) nav.pop();
    return;
  }
  if (e == null && !p.trial && Cloud.instance.isAdmin) {
    if (p.minutes == 0) unawaited(autoCall());
    if (next != null) await Cloud.instance.setConfig('livenext', {'at': 0, 'title': ''}, 'بدأ البث المعلن');
  }
}

/// «لدى الشيخ بث مباشر بعنوان …»: the title is said only when there is one.
String _titled(String t) => t.trim().isEmpty ? '' : ' بعنوان: «${t.trim()}»';

/// What a listener sends to his friends.
void shareLive() {
  final c = Cloud.instance, who = c.liveWho.isEmpty ? 'الشيخ سلمان العماد' : c.liveWho;
  Share.share('لدى $who بث مباشر الآن${_titled(c.liveTitle)}.\nأنصحك بالدخول إليه:\n${AppConfig.liveLink}');
}

DateTime? _calledAt;

/// The broadcast whose message was sent, by hand or by itself.
String? _calledFor;
bool get _called => _calledAt != null && LiveMic.I.id != null && _calledFor == LiveMic.I.id;

/// The words of the message when a broadcast begins: his own if he wrote any.
String startWords(String title) {
  final c = Cloud.instance, own = c.tgWords.trim();
  return own.isEmpty ? 'بدأ الشيخ سلمان العماد البث المباشر${_titled(title)}.' : '$own${title.trim().isEmpty ? '' : '\n«${title.trim()}»'}';
}

/// The broadcast began: his channel is told by itself, unless he turned that off or sent a message already.
Future<void> autoCall() async {
  final c = Cloud.instance, m = LiveMic.I, id = m.id;
  if (id == null || m.trial || !c.isAdmin || !c.tgStart || _calledFor == id) return;
  _calledFor = id;
  for (var i = 0; i < 4; i++) {
    if (i > 0) await Future<void>.delayed(Duration(seconds: 5 * i));
    if (m.id != id) return; // it was ended meanwhile
    if (!await Live.I.channelWords(id, follow: c.tgEnd, end: c.tgEndWords.trim())) continue;
    if (await TelegramOut.queueLive(startWords(m.title), rec: id) == null) {
      _calledAt = DateTime.now();
      return;
    }
  }
  if (_calledFor == id) _calledFor = null; // the line was bad: the button is there for him
}

/// «رسالة تيليجرام»: both messages, each with its switch and its words.
List<Widget> channelTiles(BuildContext context) {
  final c = Cloud.instance;
  Future<void> put({bool? start, bool? end, String? words, String? endWords}) async {
    final e = await c.setConfig('livetg', {'start': start ?? c.tgStart, 'end': end ?? c.tgEnd, 'words': words ?? c.tgWords, 'endWords': endWords ?? c.tgEndWords}, 'رسالة البث في القناة');
    if (e != null && context.mounted) toast(context, e, bad: true);
  }

  Future<void> write(bool begin) async {
    final own = begin ? c.tgWords : c.tgEndWords;
    final n = await askText(context, begin ? 'رسالة بدء البث' : 'رسالة انتهاء البث',
        initial: own.isNotEmpty ? own : (begin ? 'بدأ الشيخ سلمان العماد البث المباشر.' : 'لقد انتهى الشيخ سلمان العماد من البث المباشر.'), lines: 4);
    if (n == null) return;
    final t = n.trim();
    begin ? await put(words: t == 'بدأ الشيخ سلمان العماد البث المباشر.' ? '' : t) : await put(endWords: t == 'لقد انتهى الشيخ سلمان العماد من البث المباشر.' ? '' : t);
  }

  return [
    GroupTile(
        icon: CupertinoIcons.paperplane_fill,
        title: 'حين يبدأ البث',
        subtitle: 'تصل إلى قناتك رسالة أن البث بدأ، ومعها رابطه',
        trailing: Switch(value: c.tgStart, onChanged: (v) => put(start: v)),
        onTap: () => put(start: !c.tgStart)),
    if (c.tgStart)
      GroupTile(icon: CupertinoIcons.pencil_outline, title: 'كلام رسالة البدء', subtitle: c.tgWords.isEmpty ? startWords('عنوان الدرس') : c.tgWords, onTap: () => write(true)),
    GroupTile(
        icon: CupertinoIcons.arrow_2_circlepath,
        title: 'حين ينتهي البث',
        subtitle: 'تتعدّل الرسالة نفسها وحدها، فتقول إن البث انتهى',
        trailing: Switch(value: c.tgEnd, onChanged: (v) => put(end: v)),
        onTap: () => put(end: !c.tgEnd)),
    if (c.tgEnd)
      GroupTile(
          icon: CupertinoIcons.pencil_outline,
          title: 'كلام رسالة الانتهاء',
          subtitle: c.tgEndWords.isEmpty ? 'لقد انتهى الشيخ سلمان العماد من البث المباشر، ثم وقت بدايته ونهايته وأين التسجيل' : c.tgEndWords,
          onTap: () => write(false)),
  ];
}

/// The call to the broadcast: the sheikh picks a wording, changes it as he likes, ticks the links, and sends it himself.
Future<bool> callToLive(BuildContext context, {required String title, required bool waiting}) async {
  const sheikh = 'الشيخ سلمان العماد';
  final t = _titled(title);
  final words = [
    if (waiting) 'يبدأ بعد قليل بث مباشر ل$sheikh$t.\nادخلوا من التطبيق.'.replaceFirst('لالشيخ', 'للشيخ'),
    if (!waiting) startWords(title),
    'ادخلوا البث المباشر الآن على التطبيق.\nلدى $sheikh بث مباشر$t.',
    'ننصحكم بالدخول إلى البث المباشر للشيخ سلمان العماد$t.',
  ];
  final id = LiveMic.I.id ?? '${RoomLink.I.st['id'] ?? ''}';
  var pick = 0, live = true, app = false, follow = Cloud.instance.tgEnd, busy = false;
  final text = TextEditingController(text: words[0]);
  final ok = await riseSheet<bool>(context, 'أرسل إلى قناة تيليجرام', line: 'لا يُرسل شيء حتى تضغط «أرسل»', (x, set) => [
        RowsCard(margin: EdgeInsets.zero, indent: 16, children: [
          for (final (i, w) in words.indexed)
            InkWell(
              onTap: () => set(() {
                pick = i;
                text.text = w;
              }),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 11, 14, 11),
                child: Row(children: [
                  Expanded(child: Text(w.replaceAll('\n', ' '), maxLines: 2, overflow: TextOverflow.ellipsis, style: _t(14, FontWeight.w600, inkOf(x), 1.6))),
                  const SizedBox(width: 10),
                  Icon(i == pick ? CupertinoIcons.checkmark_circle_fill : CupertinoIcons.circle, size: 23, color: i == pick ? accentOf(x) : mutedOf(x)),
                ]),
              ),
            ),
        ]),
        const SizedBox(height: 14),
        TextField(controller: text, minLines: 3, maxLines: 7, decoration: const InputDecoration(labelText: 'عدّلها كما تحب')),
        const SizedBox(height: 14),
        RowsCard(margin: EdgeInsets.zero, indent: 16, children: [
          CheckboxListTile(
              title: Text('رابط البث المباشر', style: _t(15.2, FontWeight.w700, inkOf(x))),
              subtitle: Text('يفتح البث في التطبيق، على الآيفون والسامسونج', style: _t(12.6, FontWeight.w500, mutedOf(x), 1.6)),
              value: live,
              onChanged: (v) => set(() => live = v ?? true)),
          CheckboxListTile(
              title: Text('رابط التطبيق', style: _t(15.2, FontWeight.w700, inkOf(x))),
              subtitle: Text('لمن لم يحمّله بعد', style: _t(12.6, FontWeight.w500, mutedOf(x), 1.6)),
              value: app,
              onChanged: (v) => set(() => app = v ?? false)),
          CheckboxListTile(
              title: Text('تتغيّر وحدها إذا انتهى البث', style: _t(15.2, FontWeight.w700, inkOf(x))),
              subtitle: Text('تصير: انتهى البث، ووقت بدايته ونهايته بتوقيت مكة، وأين التسجيل. وتستطيع تغيير كلامها حينها', style: _t(12.6, FontWeight.w500, mutedOf(x), 1.6)),
              value: follow,
              onChanged: (v) => set(() => follow = v ?? true)),
        ]),
        const SizedBox(height: 18),
        SoftButton(
            label: busy ? 'يُرسل…' : 'أرسل إلى القناة',
            icon: CupertinoIcons.paperplane_fill,
            onTap: busy
                ? null
                : () async {
                    if (text.text.trim().isEmpty) return;
                    if (_called && !await confirm(x, 'أرسلتها من قبل', 'أُرسلت رسالة عن هذا البث في ${liveHour(_calledAt!)}. أترسل أخرى؟', yes: 'أرسل أخرى')) return;
                    set(() => busy = true);
                    final set_ = id.isEmpty || await Live.I.channelWords(id, follow: follow, end: Cloud.instance.tgEndWords.trim());
                    final e = !set_ && !follow ? 'تعذّر الإرسال، تأكد من الاتصال' : await TelegramOut.queueLive(text.text.trim(), live: live, app: app, rec: id);
                    if (!x.mounted) return;
                    if (e != null) {
                      set(() => busy = false);
                      return toast(x, e, bad: true);
                    }
                    _calledAt = DateTime.now();
                    _calledFor = id;
                    Navigator.pop(x, true);
                  }),
        TextButton(
            onPressed: () => Share.share([text.text.trim(), if (live) AppConfig.liveLink, if (app) 'التطبيق: ${AppConfig.appLink}'].join('\n')),
            child: Text('أرسلها في مكان آخر', style: _t(14, FontWeight.w700, accentOf(x)))),
      ]);
  if (ok == true && context.mounted) toast(context, 'تصل إلى القناة خلال دقيقتين');
  return ok == true;
}

/// The message that was sent about a broadcast: what it says now that it ended, in the words he likes.
Future<void> channelAfter(BuildContext context, LiveRec r) async {
  var follow = r.tg['follow'] != false, busy = false;
  final auto = '${r.tg['auto'] ?? ''}', own = '${r.tg['end'] ?? ''}', text = TextEditingController(text: own.isEmpty ? auto : own);
  await riseSheet<void>(context, 'رسالة القناة', line: 'هي نفسها التي أرسلتها، تتغيّر في مكانها', (x, set) => [
        RowsCard(margin: EdgeInsets.zero, indent: 16, children: [
          SwitchListTile(
              title: Text('تقول إن البث انتهى', style: _t(15.5, FontWeight.w700, inkOf(x))),
              subtitle: Text(follow ? 'ومعها رابط يفتح التسجيل في التطبيق إن كان متاحًا' : 'لا يتغيّر فيها شيء من الآن', style: _t(12.6, FontWeight.w500, mutedOf(x), 1.6)),
              value: follow,
              onChanged: (v) => set(() => follow = v)),
        ]),
        if (follow) ...[
          const SizedBox(height: 14),
          TextField(controller: text, minLines: 5, maxLines: 12, onChanged: (_) => set(() {}), decoration: const InputDecoration(labelText: 'عدّلها كما تحب')),
          const SizedBox(height: 8),
          Text(text.text.trim() == auto ? 'إذا نشرت التسجيل تغيّر آخرها وحده، فتقول إنه في التطبيق أو في القناة أيضًا.' : 'هذا كلامك أنت، فلا يتغيّر بعد ذلك إلا بيدك.', style: _t(12.6, FontWeight.w500, mutedOf(x), 1.7)),
          if (text.text.trim() != auto) TextButton(onPressed: () => set(() => text.text = auto), child: Text('ارجع إلى الكلام الأول', style: _t(13.8, FontWeight.w700, accentOf(x)))),
        ],
        const SizedBox(height: 14),
        SoftButton(
            label: busy ? 'يُحفظ…' : 'احفظ',
            onTap: busy
                ? null
                : () async {
                    set(() => busy = true);
                    final t = text.text.trim(), ok = await Live.I.channelWords(r.id, follow: follow, end: t == auto ? '' : t);
                    if (!x.mounted) return;
                    if (!ok) {
                      set(() => busy = false);
                      return toast(x, 'تعذّر الحفظ، تأكد من الاتصال', bad: true);
                    }
                    Navigator.pop(x);
                    toast(context, 'تتغيّر في القناة خلال دقيقتين');
                    unawaited(Live.I.load());
                  }),
      ]);
}

/// The broadcast is over: said plainly, with what can be heard of it, so that nobody waits in an empty room.
class LiveOver extends StatelessWidget {
  /// Which one, when he came by its own link.
  final String id;
  const LiveOver({super.key, this.id = ''});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('البث المباشر')),
        body: ListView(padding: const EdgeInsets.fromLTRB(16, 20, 16, 40), children: [OverCard(id: id)]),
      );
}

class OverCard extends StatefulWidget {
  final String id;
  final EdgeInsets margin;
  const OverCard({super.key, this.id = '', this.margin = EdgeInsets.zero});
  @override
  State<OverCard> createState() => _OverCardState();
}

class _OverCardState extends State<OverCard> {
  @override
  void initState() {
    super.initState();
    if (!Live.I.loaded || Live.I.recs.every((r) => r.id != Cloud.instance.liveLast?.id)) Live.I.load();
    // he has read it here: the line above the pages need not say it again
    WidgetsBinding.instance.addPostFrameCallback((_) => LiveStrip.over ? LiveStrip.putAway() : null);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([Cloud.instance, Live.I, Push.I]),
        builder: (context, _) {
          final z = Cloud.instance.liveLast, id = widget.id.isEmpty ? z?.id ?? '' : widget.id, last = z != null && z.id == id ? z : null, next = Cloud.instance.liveNext;
          final rec = [for (final r in Live.I.recs) if (r.id == id && (r.pub || r.open)) r];
          final none = widget.id.isEmpty && last == null && rec.isEmpty; // he came with no broadcast to speak of
          final title = last?.title.isNotEmpty == true ? last!.title : (rec.isEmpty ? '' : rec.first.title);
          return SoftCard(
            margin: widget.margin,
            radius: 28,
            padding: const EdgeInsets.fromLTRB(18, 22, 18, 18),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Center(child: liveRound(context, CupertinoIcons.dot_radiowaves_left_right, size: 84, color: mutedOf(context))),
              const SizedBox(height: 14),
              Text(none ? 'لا بثّ الآن' : 'انتهى بث الشيخ', textAlign: TextAlign.center, style: _t(21, FontWeight.w800, inkOf(context))),
              if (title.isNotEmpty) Text(title, textAlign: TextAlign.center, style: _t(16, FontWeight.w700, accentOf(context), 1.6)),
              if (last != null) Text('بدأ ${liveHour(last.at)} وانتهى ${liveHour(last.end)}', textAlign: TextAlign.center, style: _t(13.6, FontWeight.w600, mutedOf(context), 1.7)),
              const SizedBox(height: 12),
              if (rec.isNotEmpty)
                SoftButton(label: 'استمع إليه من أوله', icon: CupertinoIcons.play_fill, onTap: () => pushPage<void>(context, RecPlayScreen(rec.first)))
              else
                Text(none ? 'إذا بدأ الشيخ درسًا أو خطبة سمعته هنا مباشرة.' : last?.can == true ? 'يُجهَّز التسجيل…' : 'يراجعه الشيخ ثم ينشر تسجيله هنا إن شاء الله.', textAlign: TextAlign.center, style: _t(14.4, FontWeight.w600, inkOf(context), 1.8)),
              if (next != null) ...[
                const SizedBox(height: 12),
                Text('البث القادم: ${[if (next.$1.isNotEmpty) next.$1, '${liveDay(next.$2)} ${liveHour(next.$2)}'].join('، ')}', textAlign: TextAlign.center, style: _t(13.8, FontWeight.w700, accentOf(context), 1.7)),
              ],
              if (!kIsWeb && !Push.I.live) ...[
                const SizedBox(height: 12),
                SoftButton(soft: true, height: 48, label: 'نبّهني حين يبدأ البث القادم', icon: CupertinoIcons.bell, onTap: () => Push.I.setLive(true)),
              ],
            ]),
          );
        },
      );
}

/// Where the link of the broadcast leads: it waits a moment for the news of the broadcast, then enters. With an [id],
/// to that one: its room while it is on, and its recording after that.
class LiveDoor extends StatefulWidget {
  final String id;
  const LiveDoor({super.key, this.id = ''});
  @override
  State<LiveDoor> createState() => _LiveDoorState();
}

class _LiveDoorState extends State<LiveDoor> {
  bool _late = false;
  Timer? _t;
  @override
  void initState() {
    super.initState();
    _t = Timer(const Duration(seconds: 9), () => mounted ? setState(() => _late = true) : null);
    _look();
  }

  /// What the server says of it; when it cannot be reached, what the phone knows is waited for.
  Future<void> _look() async {
    final st = await Live.I.peek();
    if (st == null || !mounted) return;
    if (st['on'] == true && (widget.id.isEmpty || st['id'] == widget.id)) return;
    if (widget.id.isNotEmpty) await Live.I.load();
    if (!mounted) return;
    setState(() {
      _late = true;
      _in = false;
      _other = st['on'] == true;
      for (final r in Live.I.recs) {
        if (r.id == widget.id && (r.pub || r.open)) _rec = r;
      }
    });
  }

  LiveRec? _rec;
  bool _other = false; // another broadcast is on now, not the one of this link

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  bool _in = false; // once in, the room itself says that it ended
  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: Cloud.instance,
      builder: (context, _) {
        if (_rec != null) return RecPlayScreen(_rec!);
        if (Cloud.instance.liveOn && !_other) _in = true;
        if (_late && !_in) return LiveOver(id: widget.id);
        return _in ? const LiveRoomScreen() : Scaffold(appBar: AppBar(title: const Text('البث المباشر')), body: const Center(child: CircularProgressIndicator()));
      });
}

// ------------------------------------------------------------------ the room, as a listener sees it

class LiveRoomScreen extends StatefulWidget {
  const LiveRoomScreen({super.key});
  @override
  State<LiveRoomScreen> createState() => _LiveRoomScreenState();
}

class _LiveRoomScreenState extends State<LiveRoomScreen> {
  YoutubePlayerController? _yt;
  Timer? _tick;
  bool _remind = false;

  @override
  void initState() {
    super.initState();
    AudioCenter.ownPage(true);
    Live.I.start();
    final c = Cloud.instance, r = RoomLink.I;
    final id = c.liveSound ? null : youtubeId(c.liveUrl);
    if (id != null) {
      _yt = YoutubePlayerController.fromVideoId(videoId: id, autoPlay: true, params: const YoutubePlayerParams(origin: kYoutubeOrigin, showFullscreenButton: true));
    } else {
      r.enter();
      r.onStart = _hear;
      r.refused.addListener(_no);
      if (Live.onAir) WidgetsBinding.instance.addPostFrameCallback((_) => _hear());
    }
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  void _hear() {
    if (AudioCenter.instance.current?.url != 'live:' && !LiveMic.I.busy && !LiveGuest.I.on) Live.I.listen(Live.now);
  }

  void _no() {
    if (mounted) toast(context, RoomLink.I.refused.value.$2, bad: true);
  }

  @override
  void dispose() {
    AudioCenter.ownPage(false);
    _tick?.cancel();
    if (_yt == null) {
      RoomLink.I.refused.removeListener(_no);
      RoomLink.I.onStart = null;
      RoomLink.I.leave();
    }
    _yt?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('البث المباشر'), actions: [
          if (Cloud.instance.liveOn) const TopAction(CupertinoIcons.share_up, tip: 'شارك البث', onTap: shareLive),
          if (RoomLink.I.boss && !LiveMic.I.busy && !kIsWeb)
            TopAction(CupertinoIcons.mic_fill, tip: 'ارجع إلى إدارة البث', onTap: () async {
              final id = '${RoomLink.I.st['id']}';
              unawaited(Navigator.of(context).pushReplacement(MaterialPageRoute<void>(builder: (_) => const MicScreen())));
              await LiveMic.I.start('', back: id);
            }),
        ]),
        body: ListenableBuilder(
          listenable: Listenable.merge([Cloud.instance, AudioCenter.instance, RoomLink.I, LiveGuest.I]),
          builder: (context, _) {
            final c = Cloud.instance, r = RoomLink.I;
            if (!c.liveOn || r.ended) {
              return ListView(padding: const EdgeInsets.fromLTRB(16, 20, 16, 40), children: const [OverCard()]);
            }
            if (_yt != null) return Column(children: [YoutubePlayer(controller: _yt!, aspectRatio: 16 / 9), const Spacer()]);
            return Column(children: [
              r.phase == 'wait' ? _count(context) : _head(context),
              const ShownPage(),
              if (r.floor || LiveGuest.I.on) const _Speak(),
              Expanded(child: Stack(children: [const RoomTalk(), Positioned(left: 0, right: 0, bottom: 6, child: IgnorePointer(child: _JoinLine()))])),
              const RoomWrite(),
            ]);
          },
        ),
      );

  /// The count: the broadcast begins when the sheikh presses, not by itself.
  Widget _count(BuildContext context) {
    final r = RoomLink.I, left = r.begin.difference(DateTime.now()).inSeconds;
    return SoftCard(
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      radius: 28,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(left > 0 ? 'يبدأ البث بعد' : 'حان الموعد، ننتظر الشيخ', textAlign: TextAlign.center, style: _t(14, FontWeight.w600, mutedOf(context))),
        if (left > 0)
          Text(clockOf(left), textAlign: TextAlign.center, textDirection: TextDirection.ltr, style: _t(46, FontWeight.w800, inkOf(context), 1.25).copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
        Text(Cloud.instance.liveTitle.isEmpty ? 'الشيخ سلمان العماد' : Cloud.instance.liveTitle, textAlign: TextAlign.center, style: _t(17, FontWeight.w800, inkOf(context))),
        if (r.n > 1) Text('ينتظر ${r.n}', textAlign: TextAlign.center, style: _t(13, FontWeight.w600, accentOf(context))),
        if (left > 420 && !kIsWeb) ...[
          const SizedBox(height: 10),
          SoftButton(
              soft: true,
              height: 46,
              label: _remind ? 'سيصلك التنبيه' : 'ذكّرني قبله بخمس دقائق',
              icon: _remind ? CupertinoIcons.bell_fill : CupertinoIcons.bell,
              onTap: () async {
                setState(() => _remind = !_remind);
                await LiveReminder.set(_remind ? r.begin : null, Cloud.instance.liveTitle);
              }),
        ],
      ]),
    );
  }

  Widget _head(BuildContext context) {
    final c = Cloud.instance, a = AudioCenter.instance, r = RoomLink.I, on = a.current?.url == 'live:';
    final quiet = r.muted || r.away;
    return SoftCard(
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      radius: 28,
      child: Column(children: [
        Row(children: [
          GestureDetector(
            onTap: () => Live.I.listen(Live.now),
            child: on && a.loading
                ? const SizedBox(width: 66, height: 66, child: Padding(padding: EdgeInsets.all(18), child: CircularProgressIndicator()))
                : liveRound(context, on ? CupertinoIcons.stop_fill : CupertinoIcons.play_fill, size: 66, filled: true),
          ),
          const SizedBox(width: 15),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                const LivePill(),
                const SizedBox(width: 9),
                Expanded(
                    child: Text(r.st['since'] == null ? '' : clockOf(DateTime.now().difference(r.since).inSeconds.clamp(0, 86400)),
                        style: _t(12.8, FontWeight.w600, mutedOf(context)).copyWith(fontFeatures: const [FontFeature.tabularFigures()]))),
                const LiveCount(),
              ]),
              const SizedBox(height: 6),
              Text(c.liveTitle.isEmpty ? 'مجلس الشيخ' : c.liveTitle, maxLines: 2, overflow: TextOverflow.ellipsis, style: _t(17, FontWeight.w800, inkOf(context), 1.4)),
              Text(c.liveWho.isEmpty ? 'الشيخ سلمان بن صالح العماد' : c.liveWho, style: _t(12.8, FontWeight.w600, accentOf(context))),
              if (on && a.error != null) Text(a.error!, style: _t(12.8, FontWeight.w600, kRed)),
            ]),
          ),
        ]),
        if (quiet || r.floorName.isNotEmpty) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
            decoration: BoxDecoration(color: (r.floorName.isNotEmpty ? const Color(0xFF34C759) : _live).withValues(alpha: .12), borderRadius: BorderRadius.circular(16)),
            child: Row(children: [
              Icon(r.floorName.isNotEmpty ? CupertinoIcons.person_crop_circle_fill_badge_checkmark : CupertinoIcons.mic_slash_fill, size: 19, color: r.floorName.isNotEmpty ? const Color(0xFF34C759) : _live),
              const SizedBox(width: 9),
              Expanded(
                  child: Text(r.floorName.isNotEmpty ? 'يتكلم الآن: ${r.floorName}' : (r.away ? 'انقطع اتصال الشيخ، والبث باقٍ حتى يعود' : 'الشيخ كتم صوته قليلًا'), style: _t(13.4, FontWeight.w700, inkOf(context)))),
            ]),
          ),
        ],
      ]),
    );
  }
}

/// «انضم فلان»: passes over the comments for a moment.
class _JoinLine extends StatefulWidget {
  @override
  State<_JoinLine> createState() => _JoinLineState();
}

class _JoinLineState extends State<_JoinLine> {
  String _name = '';
  Timer? _off;
  @override
  void initState() {
    super.initState();
    RoomLink.I.joined.addListener(_in);
  }

  void _in() {
    if (RoomLink.I.joined.value.isEmpty) return;
    _off?.cancel();
    setState(() => _name = RoomLink.I.joined.value);
    _off = Timer(const Duration(seconds: 3), () => mounted ? setState(() => _name = '') : null);
  }

  @override
  void dispose() {
    _off?.cancel();
    RoomLink.I.joined.removeListener(_in);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedOpacity(
        opacity: _name.isEmpty ? 0 : 1,
        duration: const Duration(milliseconds: 260),
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 18),
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 6),
            decoration: BoxDecoration(color: accentOf(context).withValues(alpha: .92), borderRadius: BorderRadius.circular(16)),
            child: Text('انضم ${_name.isEmpty ? '…' : _name}', maxLines: 1, overflow: TextOverflow.ellipsis, style: _t(12.8, FontWeight.w700, isDark(context) ? Colors.black : Colors.white, 1.4)),
          ),
        ),
      );
}

/// The sheikh gave him the word.
class _Speak extends StatefulWidget {
  const _Speak();
  @override
  State<_Speak> createState() => _SpeakState();
}

class _SpeakState extends State<_Speak> {
  bool _busy = false;
  @override
  Widget build(BuildContext context) {
    final g = LiveGuest.I;
    return SoftCard(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      tint: const Color(0xFF34C759),
      padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(g.on ? 'أنت تتكلم، والناس يسمعونك' : 'أذن لك الشيخ بالكلام', style: _t(15.5, FontWeight.w800, inkOf(context))),
            Text(g.on ? 'اضغط «انتهيت» إذا فرغت' : 'يسمعك كل من في البث، ويُحفظ كلامك في التسجيل', style: _t(12.6, FontWeight.w500, mutedOf(context), 1.6)),
          ]),
        ),
        const SizedBox(width: 10),
        SizedBox(
          width: 108,
          child: SoftButton(
              height: 44,
              color: g.on ? _live : const Color(0xFF34C759),
              label: _busy ? '…' : (g.on ? 'انتهيت' : 'تكلم'),
              onTap: _busy
                  ? null
                  : () async {
                      setState(() => _busy = true);
                      if (g.on) {
                        await g.stop();
                        RoomLink.I.setHand(false);
                      } else {
                        final e = await g.start();
                        if (e != null && context.mounted) toast(context, e, bad: true);
                      }
                      if (mounted) setState(() => _busy = false);
                    }),
        ),
      ]),
    );
  }
}

/// The page or the book the sheikh shows them.
class ShownPage extends StatelessWidget {
  const ShownPage({super.key});
  @override
  Widget build(BuildContext context) {
    final r = RoomLink.I, book = r.st['book'] as Map?, photo = r.st['photo'] as String?;
    if (book == null && photo == null) return const SizedBox.shrink();
    return Column(children: [
      if (photo != null)
        FutureBuilder<String>(
          future: RoomLink.link(photo, 'jpg'),
          builder: (context, s) => s.data == null
              ? const SizedBox.shrink()
              : GestureDetector(
                  onTap: () => pushPage<void>(
                      context,
                      Scaffold(
                          appBar: AppBar(title: const Text('الصفحة المعروضة')),
                          body: InteractiveViewer(maxScale: 6, child: Center(child: Image.network(s.data!))))),
                  child: Container(
                    margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    height: MediaQuery.sizeOf(context).height * .2,
                    width: double.infinity,
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(borderRadius: BorderRadius.circular(22), color: Pal.card(context)),
                    child: Image.network(s.data!, fit: BoxFit.cover, alignment: Alignment.topCenter, errorBuilder: (_, __, ___) => const SizedBox.shrink()),
                  ),
                ),
        ),
      if (book != null)
        SoftCard(
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
          onTap: () {
            for (final b in SiteData.instance.books) {
              if (b.url == book['u']) {
                openBook(context, b, startPage: (book['p'] as num?)?.toInt());
                return;
              }
            }
          },
          child: Row(children: [
            IconSquare(CupertinoIcons.book_fill, color: accentOf(context), size: 38),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${book['t']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: _t(14.8, FontWeight.w700, inkOf(context))),
                Text('يقرأ الشيخ من صفحة ${book['p']} · اضغط لتتابع معه', style: _t(12.4, FontWeight.w500, mutedOf(context))),
              ]),
            ),
            Icon(CupertinoIcons.chevron_left, size: 15, color: mutedOf(context)),
          ]),
        ),
    ]);
  }
}

// ------------------------------------------------------------------ what is written

/// What was written, the newest at the foot. Pressing one opens what can be done with it.
class RoomTalk extends StatelessWidget {
  final bool Function(RoomMsg m)? only;
  final String empty;
  const RoomTalk({super.key, this.only, this.empty = 'لا تعليقات بعد'});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: RoomLink.I,
        builder: (context, _) {
          final r = RoomLink.I, l = [for (final m in r.msgs) if (only == null || only!(m)) m].reversed.toList();
          if (l.isEmpty) {
            return Center(child: Text(r.linked ? (r.talk == 'off' && !r.boss ? 'التعليقات مغلقة في هذا البث' : empty) : 'يتصل…', style: _t(14, FontWeight.w500, mutedOf(context))));
          }
          return ListView.builder(
            reverse: true,
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            itemCount: l.length,
            itemBuilder: (context, i) => TalkBubble(l[i], onTap: () => _press(context, l[i])),
          );
        },
      );

  void _press(BuildContext context, RoomMsg m) {
    final r = RoomLink.I;
    if (r.boss || r.mod) {
      _manage(context, m);
    } else if (!m.mine && !m.sheikh) {
      riseSheet<void>(context, m.name, line: m.text, (x, _) => [
            RowsCard(margin: EdgeInsets.zero, children: [
              sheetRow(x, CupertinoIcons.exclamationmark_bubble_fill, 'أبلغ عن هذا التعليق', 'يراه الشيخ ومشرفوه فيحذفونه إن كان فيه إساءة', () {
                r.say({'t': 'report', 'id': m.id});
                Navigator.pop(x);
                toast(context, 'وصل بلاغك، جزاك الله خيرًا');
              }, color: kRed),
            ]),
          ]);
    }
  }

  static void _manage(BuildContext context, RoomMsg m) {
    final r = RoomLink.I;
    void go(BuildContext x, Map<String, dynamic> o, [String? said]) {
      r.say(o);
      Navigator.pop(x);
      if (said != null) toast(context, said);
    }

    riseSheet<void>(context, m.sheikh ? 'كلامك' : m.name, line: m.text.isEmpty ? null : m.text, (x, _) => [
          RowsCard(margin: EdgeInsets.zero, children: [
            if (r.boss && !m.sheikh) ...[
              sheetRow(x, CupertinoIcons.lock_fill, 'ردّ خاص', 'يراه صاحب التعليق وحده', () async {
                Navigator.pop(x);
                final t = await askText(context, 'ردّ خاص على ${m.name}', lines: 4);
                if (t != null && t.trim().isNotEmpty) r.say({'t': 'reply', 'id': m.id, 'text': t.trim()});
              }, color: const Color(0xFF5E5CE6)),
              if (!kIsWeb && LiveMic.I.busy)
                sheetRow(x, CupertinoIcons.mic_circle_fill, 'ردّ صوتي خاص', 'تكلّمه هو وحده، ولا يسمع الناس شيئًا حتى تفرغ', () {
                  Navigator.pop(x);
                  _voice(context, m);
                }, color: const Color(0xFF5E5CE6)),
              sheetRow(x, CupertinoIcons.arrowshape_turn_up_left_fill, 'ردّ أمام الجميع', '', () async {
                Navigator.pop(x);
                final t = await askText(context, 'ردّ على ${m.name}', lines: 4);
                if (t != null && t.trim().isNotEmpty) r.say({'t': 'reply', 'id': m.id, 'text': t.trim(), 'open': true});
              }),
            ],
            if (!m.sheikh && !m.question) sheetRow(x, CupertinoIcons.question_circle_fill, 'اعرضه على الشيخ سؤالًا', 'يصير في خانة «الأسئلة» أمامه', () => go(x, {'t': 'ask', 'id': m.id}, 'صار في الأسئلة'), color: const Color(0xFFFF9500)),
            if (m.question) sheetRow(x, CupertinoIcons.question_circle, 'أخرجه من الأسئلة', '', () => go(x, {'t': 'ask', 'id': m.id, 'on': false})),
            if (r.boss && r.people.any((p) => p.uid == m.uid))
              sheetRow(x, CupertinoIcons.person_crop_circle_fill_badge_checkmark, 'أعطه الكلمة', 'يتكلم ويسمعه الناس، وترجع إليك متى شئت', () => go(x, {'t': 'floor', 'uid': m.uid}), color: const Color(0xFF34C759)),
          ]),
          const SizedBox(height: 12),
          RowsCard(margin: EdgeInsets.zero, children: [
            if (!m.sheikh) sheetRow(x, CupertinoIcons.nosign, 'أوقف كتابته في هذا البث', '', () => go(x, {'t': 'out', 'uid': m.uid}, 'لن يكتب في هذا البث'), color: kRed),
            sheetRow(x, CupertinoIcons.trash_fill, 'احذف التعليق', '', () => go(x, {'t': 'del', 'id': m.id}), color: kRed),
          ]),
        ]);
  }

  static Future<void> _voice(BuildContext context, RoomMsg m) async {
    if (!await LiveMic.I.asideStart()) {
      if (context.mounted) toast(context, 'تعذّر فتح الميكروفون', bad: true);
      return;
    }
    if (!context.mounted) return;
    final began = DateTime.now();
    final send = await showModalBottomSheet<bool>(
      context: context,
      isDismissible: false,
      enableDrag: false,
      backgroundColor: Pal.bg(context),
      builder: (x) => Padding(
        padding: EdgeInsets.fromLTRB(20, 24, 20, 20 + MediaQuery.paddingOf(x).bottom),
        child: StreamBuilder<int>(
          stream: Stream.periodic(const Duration(milliseconds: 200), (i) => i),
          builder: (x, _) => Column(mainAxisSize: MainAxisSize.min, children: [
            Text('ردّ صوتي على ${m.name}', style: _t(18, FontWeight.w800, inkOf(x))),
            Text('لا يسمعك الآن أحد غيره', style: _t(13.5, FontWeight.w600, mutedOf(x))),
            VoiceRings(level: LiveMic.I.level, color: const Color(0xFF5E5CE6), size: 150, child: liveRound(x, CupertinoIcons.mic_fill, size: 84, color: const Color(0xFF5E5CE6), filled: true)),
            Text(clockOf(DateTime.now().difference(began).inSeconds), textDirection: TextDirection.ltr, style: _t(26, FontWeight.w700, inkOf(x))),
            const SizedBox(height: 14),
            Row(children: [
              Expanded(child: SoftButton(soft: true, label: 'إلغاء', onTap: () => Navigator.pop(x, false))),
              const SizedBox(width: 12),
              Expanded(child: SoftButton(label: 'أرسل', icon: CupertinoIcons.paperplane_fill, onTap: () => Navigator.pop(x, true))),
            ]),
          ]),
        ),
      ),
    );
    final data = await LiveMic.I.asideStop();
    if (send != true || data.length < 4000) return;
    final id = await RoomLink.I.put('voice', data);
    if (id != null) RoomLink.I.say({'t': 'reply', 'id': m.id, 'clip': id, 'text': ''});
    if (context.mounted) toast(context, id == null ? 'تعذّر الإرسال' : 'وصله ردّك', bad: id == null);
  }
}

/// One comment. [dim]: not reached yet while the recording is played again.
class TalkBubble extends StatelessWidget {
  final RoomMsg m;
  final VoidCallback? onTap;
  const TalkBubble(this.m, {super.key, this.onTap});
  @override
  Widget build(BuildContext context) {
    final r = RoomLink.I, tone = accentOf(context), boss = r.boss || r.mod;
    final tag = m.private ? 'ردّ خاص' : (m.alone ? (m.mine ? 'لا يراه إلا الشيخ' : 'لك وحدك') : '');
    RoomMsg? to;
    if (m.re != null) {
      for (final x in r.msgs) {
        if (x.id == m.re) to = x;
      }
    }
    final color = m.private || m.alone ? const Color(0xFF5E5CE6) : (m.sheikh ? tone : null);
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          margin: const EdgeInsets.only(bottom: 8),
          constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * .86),
          padding: const EdgeInsets.fromLTRB(14, 9, 14, 10),
          decoration: BoxDecoration(
            color: color == null ? Pal.card(context) : Color.alphaBlend(color.withValues(alpha: .11), Pal.card(context)),
            borderRadius: BorderRadius.circular(20),
            border: boss && m.reports > 0 ? Border.all(color: kRed, width: 1.4) : null,
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(mainAxisSize: MainAxisSize.min, children: [
              Flexible(child: Text(m.sheikh ? 'الشيخ' : (m.mine ? 'أنت' : m.name), maxLines: 1, overflow: TextOverflow.ellipsis, style: _t(12.6, FontWeight.w800, color ?? tone, 1.4))),
              if (tag.isNotEmpty) Text(' · $tag', style: _t(11.8, FontWeight.w600, mutedOf(context), 1.4)),
              if (m.question) ...[const SizedBox(width: 6), Icon(m.done != null ? CupertinoIcons.checkmark_circle_fill : CupertinoIcons.question_circle_fill, size: 15, color: m.done != null ? const Color(0xFF34C759) : const Color(0xFFFF9500))],
              if (boss && m.reports > 0) Text('  بلاغ ${m.reports}', style: _t(11.8, FontWeight.w800, kRed, 1.4)),
            ]),
            if (to != null)
              Padding(
                padding: const EdgeInsets.only(top: 2, bottom: 2),
                child: Text('ردًّا على: ${to.text}', maxLines: 1, overflow: TextOverflow.ellipsis, style: _t(12.2, FontWeight.w500, mutedOf(context), 1.4)),
              ),
            if (m.text.isNotEmpty) Text(m.text, style: _t(15.2, FontWeight.w500, inkOf(context), 1.55)),
            if (m.clip.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: InkWell(
                  onTap: () async => AudioCenter.instance.play(AudioItem('ردّ الشيخ', await RoomLink.link(m.clip, 'aac'))),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(CupertinoIcons.play_circle_fill, size: 30, color: color ?? tone),
                    const SizedBox(width: 8),
                    Text('استمع إلى الردّ', style: _t(13.8, FontWeight.w700, inkOf(context))),
                  ]),
                ),
              ),
          ]),
        ),
      ),
    );
  }
}

/// Where a listener writes and raises his hand.
class RoomWrite extends StatefulWidget {
  const RoomWrite({super.key});
  @override
  State<RoomWrite> createState() => _RoomWriteState();
}

class _RoomWriteState extends State<RoomWrite> {
  final _text = TextEditingController();
  bool _hide = false;
  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) => mounted ? setState(() => _hide = p.safeBool('liveHideName') ?? false) : null);
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  bool _in() {
    if (Cloud.instance.user != null || RoomLink.I.boss) return true;
    pushPage<void>(context, const AccountScreen());
    return false;
  }

  void _send() {
    final t = _text.text.trim();
    if (t.isEmpty || !_in()) return;
    if (!RoomLink.I.linked) return toast(context, 'لا اتصال الآن، حاول بعد قليل', bad: true);
    RoomLink.I.say({'t': 'say', 'text': t, 'hide': _hide});
    _text.clear();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: RoomLink.I,
        builder: (context, _) {
          final r = RoomLink.I, shut = (r.talk == 'off' || r.out) && !r.boss, soft = mutedOf(context);
          return SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 6, 14, 10),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                if (r.talk == 'host' && !r.boss && !r.mod)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                      const Icon(CupertinoIcons.lock_fill, size: 13, color: Color(0xFF5E5CE6)),
                      const SizedBox(width: 6),
                      Text('ما تكتبه هنا يصل إلى الشيخ وحده', style: _t(12.6, FontWeight.w700, const Color(0xFF5E5CE6), 1.4)),
                    ]),
                  ),
                Row(children: [
                  if (!r.boss)
                    _Small(_hide ? CupertinoIcons.eye_slash_fill : CupertinoIcons.person_crop_circle_fill, _hide ? 'بلا اسم' : 'باسمك', () {
                      setState(() => _hide = !_hide);
                      SharedPreferences.getInstance().then((p) => p.setBool('liveHideName', _hide));
                      toast(context, _hide ? 'تكتب الآن بلا اسم' : 'يظهر اسمك مع تعليقك');
                    }),
                  if (!r.boss) const SizedBox(width: 8),
                  Expanded(
                    child: shut
                        ? Text(r.out ? 'أوقف المشرف كتابتك في هذا البث' : 'التعليقات مغلقة في هذا البث', textAlign: TextAlign.center, style: _t(13.4, FontWeight.w600, soft))
                        : TextField(
                            controller: _text,
                            minLines: 1,
                            maxLines: 3,
                            maxLength: 400,
                            textInputAction: TextInputAction.send,
                            onSubmitted: (_) => _send(),
                            decoration: InputDecoration(
                              counterText: '',
                              hintText: Cloud.instance.user == null && !r.boss ? 'سجّل الدخول لتكتب' : (r.boss ? 'اكتب للجميع' : 'اكتب تعليقك أو سؤالك'),
                              filled: true,
                              fillColor: Pal.card(context),
                              contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
                              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
                              focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
                            ),
                          ),
                  ),
                  const SizedBox(width: 8),
                  if (!shut) GlassButton(CupertinoIcons.arrow_up, size: 46, color: accentOf(context), onTap: _send),
                  if (!r.boss && r.hands && !kIsWeb && r.phase == 'on') ...[
                    const SizedBox(width: 8),
                    _Small(CupertinoIcons.hand_raised_fill, r.hand ? 'يدك مرفوعة' : 'ارفع يدك', () {
                      if (!_in()) return;
                      r.setHand(!r.hand);
                      toast(context, r.hand ? 'رأى الشيخ يدك، فإن أذن لك ظهر لك زر «تكلم»' : 'أنزلت يدك');
                    }, on: r.hand),
                  ],
                ]),
              ]),
            ),
          );
        },
      );
}

class _Small extends StatelessWidget {
  final IconData icon;
  final String text;
  final VoidCallback onTap;
  final bool on;
  const _Small(this.icon, this.text, this.onTap, {this.on = false});
  @override
  Widget build(BuildContext context) {
    final c = on ? const Color(0xFFFF9500) : accentOf(context);
    return Pulse(
      child: GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 25, color: c),
          Text(text, style: _t(10.8, FontWeight.w700, on ? c : mutedOf(context), 1.5)),
        ]),
      ),
    );
  }
}

// ------------------------------------------------------------------ the sheikh on the air

/// All that the sheikh needs while he speaks: his voice above, who writes and who asks in the middle, and
/// the things he presses at the foot, each with its name under it.
class MicScreen extends StatefulWidget {
  const MicScreen({super.key});
  @override
  State<MicScreen> createState() => _MicScreenState();
}

class _MicScreenState extends State<MicScreen> with WidgetsBindingObserver {
  Timer? _tick;
  bool _ending = false, _rang = false;
  int _tab = 0, _hint = -1;

  static const _hints = [
    ('الميكروفون', 'الزر الكبير في الوسط يكتم صوتك ويفتحه. ما دمت كاتمًا لا يسمع الناس شيئًا، ولا يدخل ذلك في التسجيل.', CupertinoIcons.mic_fill),
    ('علّم هنا', 'اضغطه عند فائدة مهمة، فتجد موضعها بعد البث لتقصّها مقطعًا وتنشره.', CupertinoIcons.flag_fill),
    ('اعرض', 'صوّر صفحة من كتابك، أو اختر كتابًا من المكتبة ورقم الصفحة، فيراها المستمعون معك.', CupertinoIcons.book_fill),
    ('القناة', 'رسالة بدء البث تصل إلى قناتك وحدها، ومن هنا ترسل غيرها. وإعدادات البث كلها في الزر الذي في الأعلى.', CupertinoIcons.paperplane_fill),
    ('التعليقات والأسئلة', 'اضغط على أي تعليق لترد عليه ردًّا خاصًا، مكتوبًا أو صوتيًا، أو لتجعله سؤالًا، أو لتعطي صاحبه الكلمة.', CupertinoIcons.chat_bubble_2_fill),
    ('البث لا ينتهي وحده', 'إذا انقطع اتصالك أو خرجت من التطبيق بقي البث قائمًا حتى ترجع إليه. لا ينتهي إلا بزر «إنهاء».', CupertinoIcons.stop_circle_fill),
  ];

  @override
  void initState() {
    super.initState();
    AudioCenter.ownPage(true);
    WakelockPlus.enable();
    WidgetsBinding.instance.addObserver(this);
    RoomLink.I.enter();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      if (LiveMic.I.state == MicState.wait && !_rang && RoomLink.I.st['begin'] != null && !RoomLink.I.begin.isAfter(DateTime.now())) {
        _rang = true;
        HapticFeedback.heavyImpact();
        AppAlerts.show('انتهى العدّ', 'الناس ينتظرون، اضغط «ابدأ الآن»');
      }
      setState(() {});
    });
    SharedPreferences.getInstance().then((p) {
      if (mounted && p.safeBool('liveHints') != true) setState(() => _hint = 0);
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.paused) LiveMic.I.away();
  }

  @override
  void dispose() {
    AudioCenter.ownPage(false);
    _tick?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    RoomLink.I.leave();
    WakelockPlus.disable();
    super.dispose();
  }

  Future<void> _end() async {
    final wait = LiveMic.I.state == MicState.wait;
    if (!await confirm(context, wait ? 'إلغاء البث' : 'إنهاء البث', wait ? 'يختفي العدّ عند الناس.' : LiveMic.I.trial ? 'تنتهي التجربة، وتسمع تسجيلها وحدك.' : 'ينتهي البث عند الناس، ويُحفظ التسجيل لتقصّه وتنشره.', yes: wait ? 'ألغه' : 'أنهِ البث', danger: true)) return;
    setState(() => _ending = true);
    final r = await LiveMic.I.end();
    if (!mounted) return;
    await Live.I.load();
    if (!mounted) return;
    final rec = [for (final x in Live.I.recs) if (x.id == '${r?['id']}') x];
    if (rec.isEmpty) {
      Navigator.pop(context);
    } else {
      unawaited(Navigator.of(context).pushReplacement(MaterialPageRoute<void>(builder: (_) => RecScreen(rec.first, fresh: true))));
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([LiveMic.I, RoomLink.I]),
        builder: (context, _) {
          final m = LiveMic.I, r = RoomLink.I;
          if (!m.busy) return _off(context);
          return Scaffold(
            appBar: AppBar(
              title: Text(m.title.isEmpty ? (m.trial ? 'بث تجريبي' : 'البث المباشر') : m.title),
              actions: [
                TopAction(CupertinoIcons.slider_horizontal_3, tip: 'إعدادات البث', onTap: () => _settings(context)),
              ],
            ),
            body: SafeArea(
              child: Column(children: [
                m.state == MicState.wait ? _count(context) : _voice(context),
                if (m.trial)
                  Container(
                    margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(color: const Color(0xFF34C759).withValues(alpha: .13), borderRadius: BorderRadius.circular(18)),
                    child: Row(children: [
                      const Icon(CupertinoIcons.eye_slash_fill, size: 20, color: Color(0xFF34C759)),
                      const SizedBox(width: 10),
                      Expanded(child: Text('تجربة لا يراها أحد. تكلّم وجرّب الأزرار، ثم اضغط «إنهاء» لتسمع نفسك.', style: _t(13.4, FontWeight.w700, inkOf(context), 1.6))),
                    ]),
                  ),
                if (_hint >= 0 && _hint < _hints.length && m.state != MicState.starting) _teach(context),
                const ShownPage(),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
                  child: LensTabs(
                    items: ['التعليقات', 'الأسئلة${r.questions.where((q) => q.done == null).isEmpty ? '' : ' ${r.questions.where((q) => q.done == null).length}'}', 'الحضور${r.n == 0 ? '' : ' ${r.n}'}'],
                    selected: _tab,
                    onChanged: (i) => setState(() => _tab = i),
                    height: 40,
                  ),
                ),
                Expanded(
                  child: switch (_tab) {
                    0 => Stack(children: [const RoomTalk(), Positioned(left: 0, right: 0, bottom: 4, child: IgnorePointer(child: _JoinLine()))]),
                    1 => const _Questions(),
                    _ => const _People(),
                  },
                ),
                if (_tab == 0) const RoomWrite(),
                if (MediaQuery.viewInsetsOf(context).bottom == 0) _bar(context),
              ]),
            ),
          );
        },
      );

  Widget _off(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('البث المباشر')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(40),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Center(child: liveRound(context, CupertinoIcons.dot_radiowaves_left_right, size: 96)),
              const SizedBox(height: 16),
              Text(LiveMic.I.error.isEmpty ? 'انتهى البث' : LiveMic.I.error, textAlign: TextAlign.center, style: _t(17, FontWeight.w700, LiveMic.I.error.isEmpty ? inkOf(context) : kRed)),
              const SizedBox(height: 18),
              SoftButton(soft: true, label: 'رجوع', onTap: () => Navigator.pop(context)),
            ]),
          ),
        ),
      );

  Widget _teach(BuildContext context) {
    final h = _hints[_hint];
    void next(int to) {
      setState(() => _hint = to);
      if (to >= _hints.length) SharedPreferences.getInstance().then((p) => p.setBool('liveHints', true));
    }

    return SoftCard(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      tint: accentOf(context),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Icon(h.$3, size: 20, color: accentOf(context)),
          const SizedBox(width: 9),
          Expanded(child: Text(h.$1, style: _t(15, FontWeight.w800, inkOf(context)))),
          Text('${_hint + 1} من ${_hints.length}', style: _t(12, FontWeight.w600, mutedOf(context))),
        ]),
        Text(h.$2, style: _t(13.4, FontWeight.w500, inkOf(context), 1.7)),
        Row(mainAxisAlignment: MainAxisAlignment.end, children: [
          if (_hint < _hints.length - 1) TextButton(onPressed: () => next(_hints.length), child: Text('تخطَّ', style: _t(13.4, FontWeight.w600, mutedOf(context)))),
          TextButton(onPressed: () => next(_hint + 1), child: Text(_hint < _hints.length - 1 ? 'التالي' : 'فهمت', style: _t(13.8, FontWeight.w800, accentOf(context)))),
        ]),
      ]),
    );
  }

  Widget _count(BuildContext context) {
    final r = RoomLink.I, left = r.st['begin'] == null ? 0 : r.begin.difference(DateTime.now()).inSeconds;
    return SoftCard(
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      radius: 28,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(left > 0 ? 'يبدأ بعد' : 'انتهى العدّ، والناس ينتظرونك', textAlign: TextAlign.center, style: _t(14, FontWeight.w700, left > 0 ? mutedOf(context) : _live)),
        Text(clockOf(left > 0 ? left : 0), textAlign: TextAlign.center, textDirection: TextDirection.ltr, style: _t(44, FontWeight.w800, inkOf(context), 1.25).copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
        Text(r.n == 0 ? 'لم يدخل أحد بعد' : 'ينتظر ${r.n}', textAlign: TextAlign.center, style: _t(13.4, FontWeight.w600, mutedOf(context))),
        const SizedBox(height: 10),
        SoftButton(label: 'ابدأ الآن', icon: CupertinoIcons.mic_fill, color: _live, height: 50, onTap: () => LiveMic.I.begin().then((_) => autoCall())),
        TextButton(
            onPressed: () => r.say({'t': 'set', 'begin': (left > 0 ? r.begin : DateTime.now()).add(const Duration(minutes: 5)).millisecondsSinceEpoch}),
            child: Text('زد 5 دقائق', style: _t(13.8, FontWeight.w700, accentOf(context)))),
      ]),
    );
  }

  Widget _voice(BuildContext context) {
    final m = LiveMic.I, r = RoomLink.I, st = m.state;
    final (word, color) = _ending
        ? ('يُحفظ التسجيل…', mutedOf(context))
        : switch (st) {
            MicState.starting => ('يتهيأ البث…', mutedOf(context)),
            MicState.on => ('أنت على الهواء', _live),
            MicState.muted => (m.error.isNotEmpty ? m.error : 'الميكروفون مغلق، والبث ما زال قائمًا', _live),
            MicState.other => ('يتكلم الآن: ${r.floorName}', const Color(0xFF34C759)),
            MicState.lost => ('انقطع الاتصال، وصوتك محفوظ حتى يعود', kRed),
            _ => ('', mutedOf(context)),
          };
    return SoftCard(
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      radius: 26,
      padding: const EdgeInsets.fromLTRB(14, 12, 16, 12),
      child: Row(children: [
        VoiceRings(
            level: m.open ? m.level : 0,
            color: color,
            size: 74,
            child: liveRound(context, st == MicState.other ? CupertinoIcons.person_crop_circle_fill_badge_checkmark : (m.open ? CupertinoIcons.mic_fill : CupertinoIcons.mic_slash_fill), size: 46, color: color, filled: m.open)),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(r.st['since'] == null ? '00:00' : clockOf(DateTime.now().difference(r.since).inSeconds.clamp(0, 86400)),
                textDirection: TextDirection.ltr, style: _t(28, FontWeight.w800, inkOf(context), 1.25).copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
            Text(word, style: _t(13.6, FontWeight.w700, color, 1.5)),
          ]),
        ),
        const LiveCount(),
        if (r.handCount > 0 || st == MicState.other) const SizedBox(width: 10),
        if (st == MicState.other) SizedBox(width: 112, child: SoftButton(height: 42, label: 'خذ الكلمة', onTap: () => r.say({'t': 'floor'})))
        else if (r.handCount > 0)
          Pulse(
            child: GestureDetector(
              onTap: () => setState(() => _tab = 2),
              child: Column(children: [
                const Icon(CupertinoIcons.hand_raised_fill, size: 26, color: Color(0xFFFF9500)),
                Text('${r.handCount}', style: _t(13, FontWeight.w800, const Color(0xFFFF9500), 1.4)),
              ]),
            ),
          ),
      ]),
    );
  }

  /// The things he presses.
  Widget _bar(BuildContext context) {
    final m = LiveMic.I, wait = m.state == MicState.wait || m.state == MicState.starting, r = RoomLink.I;
    Widget b(IconData i, String t, VoidCallback? f, {Color? c}) => Expanded(
          child: Opacity(
            opacity: f == null ? .35 : 1,
            child: Pulse(
              child: InkResponse(
                onTap: f == null
                    ? null
                    : () {
                        HapticFeedback.selectionClick();
                        f();
                      },
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Icon(i, size: 25, color: c ?? inkOf(context)),
                  const SizedBox(height: 3),
                  Text(t, maxLines: 1, style: _t(11.6, FontWeight.w700, c ?? inkOf(context), 1.4)),
                ]),
              ),
            ),
          ),
        );
    return Container(
      margin: const EdgeInsets.fromLTRB(14, 2, 14, 8),
      padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
      decoration: BoxDecoration(color: Pal.card(context), borderRadius: BorderRadius.circular(30), boxShadow: const [BoxShadow(color: Color(0x12000000), blurRadius: 14, offset: Offset(0, 4))]),
      child: Row(children: [
        b(
            CupertinoIcons.flag_fill,
            r.marks.isEmpty ? 'علّم هنا' : 'علّم هنا ${r.marks.length}',
            wait
                ? null
                : () {
                    r.say({'t': 'mark'});
                    toast(context, 'عُلّم الموضع، تجده بعد البث');
                  }),
        b(CupertinoIcons.book_fill, 'اعرض', () => _show(context)),
        Expanded(
          child: Pulse(
            child: GestureDetector(
              onTap: wait || _ending || m.state == MicState.other ? null : m.mute,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Container(
                  width: 58,
                  height: 58,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: wait || m.state == MicState.other ? mutedOf(context).withValues(alpha: .3) : (m.open ? accentOf(context) : _live)),
                  child: Icon(m.open ? CupertinoIcons.mic_fill : CupertinoIcons.mic_slash_fill, size: 27, color: isDark(context) && m.open ? Colors.black : Colors.white),
                ),
                const SizedBox(height: 3),
                Text(m.open ? 'اكتم' : 'افتح الصوت', style: _t(11.6, FontWeight.w800, m.open ? inkOf(context) : _live, 1.4)),
              ]),
            ),
          ),
        ),
        if (m.trial || !Cloud.instance.isAdmin)
          b(CupertinoIcons.person_2_fill, 'الحضور', () => setState(() => _tab = 2))
        else
          b(_called ? CupertinoIcons.checkmark_seal_fill : CupertinoIcons.paperplane_fill, _called ? 'في القناة' : 'القناة', m.state == MicState.starting
              ? null
              : () async {
                  if (await callToLive(context, title: m.title, waiting: m.state == MicState.wait) && mounted) setState(() {});
                }, c: _called ? const Color(0xFF34C759) : null),
        b(CupertinoIcons.stop_circle_fill, wait ? 'إلغاء' : 'إنهاء', _ending ? null : _end, c: _live),
      ]),
    );
  }

  void _show(BuildContext context) {
    final r = RoomLink.I;
    Future<void> shot(ImageSource from) async {
      Navigator.pop(context);
      try {
        final f = await ImagePicker().pickImage(source: from, maxWidth: 1500, maxHeight: 2000, imageQuality: 72);
        if (f == null) return;
        final id = await r.put('photo', await f.readAsBytes());
        if (mounted) toast(this.context, id == null ? 'تعذّر الإرسال' : 'تظهر الصفحة الآن للمستمعين', bad: id == null);
      } catch (_) {
        if (mounted) toast(this.context, 'اسمح للتطبيق بالكاميرا من إعدادات الهاتف', bad: true);
      }
    }

    riseSheet<void>(context, 'اعرض على المستمعين', (x, _) => [
          RowsCard(margin: EdgeInsets.zero, children: [
            if (!kIsWeb) sheetRow(x, CupertinoIcons.camera_fill, 'صوّر صفحة', 'صفحة من الكتاب الذي بين يديك', () => shot(ImageSource.camera), color: const Color(0xFF007AFF)),
            sheetRow(x, CupertinoIcons.photo_fill, 'صورة من الهاتف', 'صفحة أو جدول محفوظ عندك', () => shot(ImageSource.gallery), color: const Color(0xFF34C759)),
            sheetRow(x, CupertinoIcons.book_fill, 'كتاب من المكتبة', 'تختار الكتاب ورقم الصفحة، ويفتحه المستمع معك', () async {
              Navigator.pop(x);
              final b = await pushPage<Book>(this.context, const _PickBook());
              if (b == null || !mounted) return;
              final p = await askText(this.context, 'رقم الصفحة', initial: '1', type: TextInputType.number);
              if (p != null) r.say({'t': 'set', 'book': {'t': b.title, 'u': b.url, 'p': int.tryParse(p) ?? 1}});
            }),
          ]),
          if (r.st['book'] != null || r.st['photo'] != null) ...[
            const SizedBox(height: 12),
            RowsCard(margin: EdgeInsets.zero, children: [
              if (r.st['book'] != null)
                sheetRow(x, CupertinoIcons.arrow_left, 'الصفحة التالية', 'صفحة ${((r.st['book'] as Map)['p'] as num).toInt() + 1}', () {
                  final b = r.st['book'] as Map;
                  r.say({'t': 'set', 'book': {...b, 'p': (b['p'] as num).toInt() + 1}});
                  Navigator.pop(x);
                }),
              sheetRow(x, CupertinoIcons.eye_slash_fill, 'أخفِ المعروض', '', () {
                r.say({'t': 'set', 'book': null, 'photo': null});
                Navigator.pop(x);
              }, color: kRed),
            ]),
          ],
        ]);
  }

  void _settings(BuildContext context) => riseSheet<void>(context, 'إعدادات البث', (x, set) {
        final r = RoomLink.I;
        void put(Map<String, dynamic> m) {
          r.say({'t': 'set', ...m});
          Future.delayed(const Duration(milliseconds: 350), () => x.mounted ? set(() {}) : null);
        }

        return [
          RowsCard(margin: EdgeInsets.zero, children: [
            sheetRow(x, CupertinoIcons.pencil, 'العنوان', LiveMic.I.title.isEmpty ? 'بلا عنوان' : LiveMic.I.title, () async {
              final n = await askText(x, 'عنوان البث', initial: LiveMic.I.title);
              if (n != null) LiveMic.I.rename(n);
              if (x.mounted) set(() {});
            }),
            sheetRow(x, CupertinoIcons.folder_fill, 'السلسلة', '${r.st['series'] ?? ''}'.isEmpty ? 'بلا سلسلة' : '${r.st['series']}', () async {
              final n = await askText(x, 'السلسلة', initial: '${r.st['series'] ?? ''}', hint: 'مثل: شرح تائية الإلبيري');
              if (n != null) put({'series': n});
            }),
          ]),
          const SizedBox(height: 14),
          Text('التعليقات', style: _t(14.5, FontWeight.w700, inkOf(x))),
          const SizedBox(height: 8),
          Pills<String>(values: const ['all', 'host', 'off'], selected: r.talk, label: _talkName, onChanged: (v) => put({'talk': v})),
          const SizedBox(height: 10),
          RowsCard(margin: EdgeInsets.zero, indent: 16, children: [
            SwitchListTile(title: Text('رفع اليد', style: _t(15.5, FontWeight.w700, inkOf(x))), value: r.hands, onChanged: (v) => put({'hands': v})),
            SwitchListTile(
                title: Text('استمر والشاشة مقفلة', style: _t(15.5, FontWeight.w700, inkOf(x))),
                value: LiveMic.I.stay,
                onChanged: (v) => set(() {
                      LiveMic.I.stay = v;
                      SharedPreferences.getInstance().then((p) => p.setBool('liveStay', v));
                    })),
            if (!LiveMic.I.trial) openSwitch(x, r.st['open'] == true, (v) => put({'open': v})),
          ]),
          const SizedBox(height: 12),
          SoftButton(
              soft: true,
              label: 'وضع الخطبة: أغلق التعليقات ورفع اليد',
              icon: CupertinoIcons.speaker_2_fill,
              onTap: () {
                put({'mode': 'khutba', 'talk': 'off', 'hands': false});
                toast(context, 'أُغلقت التعليقات ورفع اليد');
              }),
          const SizedBox(height: 8),
          TextButton(
              onPressed: () {
                Navigator.pop(x);
                setState(() => _hint = 0);
              },
              child: Text('اشرح لي الأزرار', style: _t(13.8, FontWeight.w700, accentOf(x)))),
        ];
      });
}

/// An eye, how many are in now, and how many came in all.
class LiveCount extends StatelessWidget {
  const LiveCount({super.key});
  @override
  Widget build(BuildContext context) {
    final r = RoomLink.I;
    if (r.came < 1) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: inkOf(context).withValues(alpha: .07), borderRadius: BorderRadius.circular(14)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(CupertinoIcons.eye_fill, size: 15, color: inkOf(context)),
        const SizedBox(width: 5),
        Text('${r.n}', style: _t(13, FontWeight.w800, inkOf(context), 1.35)),
        if (r.came > r.n) Text(' · انضم ${r.came}', style: _t(12, FontWeight.w600, mutedOf(context), 1.35)),
      ]),
    );
  }
}

/// The questions put before the sheikh: those he has not answered first. Pressing «أجبت» keeps the minute.
class _Questions extends StatelessWidget {
  const _Questions();
  @override
  Widget build(BuildContext context) {
    final r = RoomLink.I, q = r.questions;
    if (q.isEmpty) {
      return Center(
          child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 40),
              child: Text('لا أسئلة بعد.\nاضغط على أي تعليق واختر «اعرضه على الشيخ سؤالًا».', textAlign: TextAlign.center, style: _t(14, FontWeight.w500, mutedOf(context), 1.8))));
    }
    return ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 12), children: [
      for (final m in q)
        SoftCard(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
          onTap: () => RoomTalk._manage(context, m),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(m.name, style: _t(12.6, FontWeight.w800, accentOf(context))),
                Text(m.text, style: _t(m.done == null ? 17 : 14.5, FontWeight.w700, m.done == null ? inkOf(context) : mutedOf(context), 1.6)),
                if (m.done != null) Text('أُجيب عند ${clockOf(m.done!)}', style: _t(12.4, FontWeight.w600, const Color(0xFF34C759))),
              ]),
            ),
            const SizedBox(width: 10),
            if (r.boss && m.done == null) SizedBox(width: 88, child: SoftButton(height: 42, label: 'أجبت', color: const Color(0xFF34C759), onTap: () => r.say({'t': 'done', 'id': m.id})))
            else if (r.boss) GlassButton(CupertinoIcons.arrow_uturn_right, size: 38, tip: 'لم يُجب بعد', onTap: () => r.say({'t': 'done', 'id': m.id, 'on': false})),
          ]),
        ),
    ]);
  }
}

/// Who is here, those with raised hands first. Only the sheikh and his helpers see the names.
class _People extends StatelessWidget {
  const _People();
  @override
  Widget build(BuildContext context) {
    final r = RoomLink.I;
    if (r.people.isEmpty) return Center(child: Text(r.guests == 0 ? 'لم يدخل أحد بعد' : 'يستمع ${r.guests} بلا تسجيل دخول', style: _t(14, FontWeight.w500, mutedOf(context))));
    return ListView(padding: const EdgeInsets.fromLTRB(0, 4, 0, 12), children: [
      RowsCard(children: [
        for (final p in r.people)
          InkWell(
            onTap: () => _manage(context, p),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 9, 12, 9),
              child: Row(children: [
                NameCircle(p.name, size: 40),
                const SizedBox(width: 13),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: _t(15.5, FontWeight.w700, inkOf(context), 1.4)),
                    if (p.mod || p.out || p.hand) Text(p.hand ? 'يطلب الكلام' : (p.mod ? 'مشرف على التعليقات' : 'أُوقفت كتابته'), style: _t(12.4, FontWeight.w600, p.hand ? const Color(0xFFFF9500) : mutedOf(context))),
                  ]),
                ),
                if (p.hand && r.boss) SizedBox(width: 96, child: SoftButton(height: 40, label: 'أعطه الكلمة', color: const Color(0xFF34C759), onTap: () => r.say({'t': 'floor', 'uid': p.uid})))
                else if (p.hand) const Icon(CupertinoIcons.hand_raised_fill, size: 22, color: Color(0xFFFF9500)),
              ]),
            ),
          ),
      ]),
      if (r.guests > 0) Padding(padding: const EdgeInsets.only(top: 10), child: Text('ومعهم ${r.guests} بلا تسجيل دخول', textAlign: TextAlign.center, style: _t(13, FontWeight.w600, mutedOf(context)))),
    ]);
  }

  void _manage(BuildContext context, RoomPerson p) {
    final r = RoomLink.I;
    riseSheet<void>(context, p.name, (x, _) {
      void go(Map<String, dynamic> o) {
        r.say(o);
        Navigator.pop(x);
      }

      return [
        RowsCard(margin: EdgeInsets.zero, children: [
          if (r.boss) sheetRow(x, CupertinoIcons.person_crop_circle_fill_badge_checkmark, 'أعطه الكلمة', 'يظهر له زر «تكلم» فيسمعه الناس', () => go({'t': 'floor', 'uid': p.uid}), color: const Color(0xFF34C759)),
          if (r.boss)
            sheetRow(x, CupertinoIcons.shield_fill, p.mod ? 'ألغِ إشرافه' : 'اجعله مشرفًا على التعليقات', p.mod ? '' : 'يحذف المسيء ويرفع إليك الأسئلة، في هذا البث وحده', () => go({'t': 'mod', 'uid': p.uid, 'on': !p.mod})),
          sheetRow(x, CupertinoIcons.nosign, p.out ? 'اسمح له بالكتابة' : 'أوقف كتابته في هذا البث', '', () => go({'t': 'out', 'uid': p.uid, 'on': !p.out}), color: kRed),
        ]),
      ];
    });
  }
}

/// A book of the library, to be shown to the listeners.
class _PickBook extends StatefulWidget {
  const _PickBook();
  @override
  State<_PickBook> createState() => _PickBookState();
}

class _PickBookState extends State<_PickBook> {
  final _ctl = TextEditingController();
  @override
  Widget build(BuildContext context) {
    final q = _ctl.text.trim(), books = [for (final b in SiteData.instance.books) if (q.isEmpty || b.title.contains(q)) b];
    return Scaffold(
      appBar: AppBar(title: const Text('اختر الكتاب')),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 6, 16, 40), children: [
        SearchPill(controller: _ctl, autofocus: false, hint: 'ابحث في الكتب', onChanged: (_) => setState(() {})),
        const SizedBox(height: 14),
        RowsCard(margin: EdgeInsets.zero, indent: 16, children: [
          for (final b in books)
            InkWell(
              onTap: () => Navigator.pop(context, b),
              child: Padding(padding: const EdgeInsets.fromLTRB(16, 13, 16, 13), child: Text(b.title, style: _t(15.5, FontWeight.w600, inkOf(context)))),
            ),
        ]),
      ]),
    );
  }
}

/// The announced time, as a line: used by the cards of the section.
String whenLine(DateTime d) => '${liveDay(d)} · ${liveHour(d)}${d.isAfter(DateTime.now()) && d.difference(DateTime.now()).inHours < 24 ? ' · بعد ${span(d.difference(DateTime.now()).inSeconds)}' : ''}';

/// «ذكّرني»: the phone itself reminds him five minutes before the broadcast.
class LiveReminder {
  static Future<void> set(DateTime? begin, String title) async {
    if (begin != null) await DailyNotifications.allowed();
    await OnceNotifications.replace(9400, 1, begin == null ? const [] : [(begin.subtract(const Duration(minutes: 5)), 'البث بعد خمس دقائق', title.isEmpty ? 'الشيخ سلمان العماد' : title)]);
    (await SharedPreferences.getInstance()).setInt('liveRemind', begin?.millisecondsSinceEpoch ?? 0);
  }

  static Future<bool> isSet(DateTime begin) async => ((await SharedPreferences.getInstance()).safeInt('liveRemind') ?? 0) == begin.millisecondsSinceEpoch;
}
