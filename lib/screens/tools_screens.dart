import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart' hide Icon;
import 'package:shared_preferences/shared_preferences.dart';
import '../services/safe_prefs.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';

import '../services/cloud.dart';
import '../services/reminders.dart';
import '../services/telegram_out.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../ui/sf.dart';

void _say(BuildContext context, String text, {bool ok = true}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
        backgroundColor: ok ? const Color(0xFF2E7D32) : const Color(0xFFB3261E), content: Text(text)));
}

// ======================================================================= zakat
/// «حاسبة الزكاة». Readers see it after the sheikh approves it.
class ZakatScreen extends StatefulWidget {
  const ZakatScreen({super.key});

  @override
  State<ZakatScreen> createState() => _ZakatScreenState();
}

class _ZakatScreenState extends State<ZakatScreen> {
  final _f = {
    'cash': TextEditingController(),
    'gold': TextEditingController(),
    'goldPrice': TextEditingController(),
    'silver': TextEditingController(),
    'silverPrice': TextEditingController(),
    'trade': TextEditingController(),
    'owed': TextEditingController(),
    'debt': TextEditingController(),
  };
  String _base = 'gold';

  double _n(String k) => double.tryParse(_f[k]!.text.replaceAll(',', '').trim()) ?? 0;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) {
      _f['goldPrice']!.text = p.safeString('zkGold') ?? '';
      _f['silverPrice']!.text = p.safeString('zkSilver') ?? '';
      if (mounted) setState(() {});
    });
  }

  String _fmt(double v) => v.toStringAsFixed(v >= 100 ? 0 : 2);

  @override
  Widget build(BuildContext context) {
    final cloud = Cloud.instance;
    final staff = cloud.isAdmin;
    if (!cloud.zakatOn && !staff) {
      return Scaffold(
        appBar: AppBar(title: const Text('حاسبة الزكاة')),
        body: const EmptyState(icon: Sf.calculate_outlined, text: 'تُتاح قريباً بإذن الله.'),
      );
    }
    final goldValue = _n('gold') * _n('goldPrice');
    final silverValue = _n('silver') * _n('silverPrice');
    final total = _n('cash') + goldValue + silverValue + _n('trade') + _n('owed') - _n('debt');
    final nisab = _base == 'gold' ? 85 * _n('goldPrice') : 595 * _n('silverPrice');
    final ready = nisab > 0;
    final due = ready && total >= nisab;
    InputDecoration dec(String l, [String? h]) =>
        InputDecoration(labelText: l, helperText: h, border: const OutlineInputBorder(), isDense: true);
    Widget field(String k, String l, [String? h]) => Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: TextField(
            controller: _f[k],
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (v) {
              setState(() {});
              if (k == 'goldPrice') SharedPreferences.getInstance().then((p) => p.setString('zkGold', v));
              if (k == 'silverPrice') SharedPreferences.getInstance().then((p) => p.setString('zkSilver', v));
            },
            decoration: dec(l, h),
          ),
        );
    return Scaffold(
      appBar: AppBar(title: const Text('حاسبة الزكاة')),
      body: ListView(padding: const EdgeInsets.all(14), children: [
        if (staff) _ZakatApproval(),
        const Text('اكتب ما عندك مما حال عليه الحول (سنة هجرية كاملة)، بعملة واحدة.',
            style: TextStyle(height: 1.7)),
        const SizedBox(height: 10),
        field('cash', 'المال النقدي والمدّخرات'),
        field('gold', 'الذهب بالجرام', 'عيار 24؛ وحوّل غيره إليه'),
        field('goldPrice', 'سعر جرام الذهب اليوم'),
        field('silver', 'الفضة بالجرام'),
        field('silverPrice', 'سعر جرام الفضة اليوم'),
        field('trade', 'عروض التجارة (قيمة البضاعة المعدّة للبيع)'),
        field('owed', 'ديون لك يُرجى سدادها'),
        field('debt', 'ديون عليك حالّة الآن'),
        const Text('النصاب على:', style: TextStyle(fontWeight: FontWeight.bold)),
        Wrap(spacing: 8, children: [
          ChoiceChip(label: const Text('الذهب (85 جراماً)'), selected: _base == 'gold', onSelected: (_) => setState(() => _base = 'gold')),
          ChoiceChip(label: const Text('الفضة (595 جراماً)'), selected: _base == 'silver', onSelected: (_) => setState(() => _base = 'silver')),
        ]),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: (due ? const Color(0xFF2E7D32) : kGold).withValues(alpha: .12),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: due ? const Color(0xFF2E7D32) : kGold),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('مجموع مالك: ${_fmt(total)}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            Text(ready ? 'النصاب: ${_fmt(nisab)}' : 'اكتب سعر جرام ${_base == 'gold' ? 'الذهب' : 'الفضة'} لمعرفة النصاب',
                style: const TextStyle(height: 1.8)),
            const Divider(),
            Text(
                !ready
                    ? '—'
                    : due
                        ? 'تجب عليك الزكاة: ${_fmt(total * 0.025)}  (ربع العشر 2.5٪)'
                        : 'لم يبلغ مالك النصاب، فلا زكاة عليك فيه.',
                style: TextStyle(
                    fontFamily: 'Tajawal',
                    fontWeight: FontWeight.bold,
                    fontSize: 18,
                    color: due ? const Color(0xFF2E7D32) : null)),
          ]),
        ),
        if (cloud.zakatNote.trim().isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(cloud.zakatNote, style: const TextStyle(height: 1.8)),
        ],
        const SizedBox(height: 12),
        const Text('هذه حاسبة تقريبية للعون، ومن أشكل عليه شيء فليسأل الشيخ من «اسأل الشيخ».',
            style: TextStyle(color: Colors.grey, height: 1.7)),
      ]),
    );
  }
}

class _ZakatApproval extends StatefulWidget {
  @override
  State<_ZakatApproval> createState() => _ZakatApprovalState();
}

class _ZakatApprovalState extends State<_ZakatApproval> {
  late final _note = TextEditingController(text: Cloud.instance.zakatNote);

  @override
  Widget build(BuildContext context) => Card(
        color: kGold.withValues(alpha: .1),
        margin: const EdgeInsets.only(bottom: 14),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('للمشرفين فقط', style: TextStyle(fontWeight: FontWeight.bold, color: kGoldChip)),
            TextField(
              controller: _note,
              maxLines: 4,
              decoration: const InputDecoration(labelText: 'تنبيه أو شرح يظهر تحت النتيجة (اختياري)'),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('اعتمدتُ الحاسبة، أظهرها للناس'),
              value: Cloud.instance.zakatOn,
              onChanged: (v) async {
                final err = await Cloud.instance
                    .setConfig('zakat', {'on': v, 'note': _note.text.trim()}, v ? 'اعتماد حاسبة الزكاة' : 'إخفاء حاسبة الزكاة');
                if (context.mounted) _say(context, err ?? 'تم الحفظ', ok: err == null);
                if (mounted) setState(() {});
              },
            ),
          ]),
        ),
      );
}

// =================================================================== lessons
const _days = ['', 'الاثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة', 'السبت', 'الأحد'];

/// Sample lessons the staff see until they enter the real ones.
const _sample = [
  {'day': 6, 'time': '17:00', 'title': 'شرح كتاب التوحيد', 'place': 'المسجد', 'kind': 'mosque'},
  {'day': 1, 'time': '20:00', 'title': 'درس في الفقه', 'place': 'المسجد', 'kind': 'book'},
  {'day': 4, 'time': '19:30', 'title': 'درس مباشر على يوتيوب', 'place': 'يوتيوب', 'kind': 'live'},
];

bool _isSample(Map m) => _sample.any((x) => x['title'] == m['title'] && x['day'] == m['day'] && x['time'] == m['time']);

/// The sheikh's real lessons (the examples are never shown to readers).
List<Map<String, dynamic>> realLessons() => [for (final m in Cloud.instance.timetable) if (!_isSample(m)) m];

/// True when readers should see the timetable.
bool lessonsVisible() => Cloud.instance.timetableOn && realLessons().isNotEmpty;

class LessonsScreen extends StatefulWidget {
  const LessonsScreen({super.key});

  @override
  State<LessonsScreen> createState() => _LessonsScreenState();
}

class _LessonsScreenState extends State<LessonsScreen> {
  Set<String> _asked = {};

  @override
  void initState() {
    super.initState();
    Reminders.lessonsAsked().then((s) => mounted ? setState(() => _asked = s) : null);
  }

  Future<void> _edit([int? index]) async {
    final cloud = Cloud.instance;
    final list = [for (final m in (cloud.timetable.isEmpty ? _sample : cloud.timetable)) Map<String, dynamic>.from(m)];
    final m = index == null ? <String, dynamic>{'day': 6, 'time': '17:00', 'title': '', 'place': '', 'kind': 'mosque'} : list[index];
    final title = TextEditingController(text: '${m['title']}');
    final place = TextEditingController(text: '${m['place']}');
    var day = (m['day'] as num?)?.toInt() ?? 6;
    var time = '${m['time']}';
    var kind = '${m['kind']}';
    final res = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => Padding(
          padding: EdgeInsets.fromLTRB(16, 16, 16, MediaQuery.of(c).viewInsets.bottom + 16),
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              TextField(controller: title, decoration: const InputDecoration(labelText: 'عنوان الدرس')),
              TextField(controller: place, decoration: const InputDecoration(labelText: 'المكان أو الرابط')),
              const SizedBox(height: 10),
              Wrap(spacing: 6, runSpacing: 4, children: [
                for (var d = 1; d <= 7; d++)
                  ChoiceChip(label: Text(_days[d]), selected: day == d, onSelected: (_) => set(() => day = d)),
              ]),
              const SizedBox(height: 6),
              OutlinedButton.icon(
                icon: const Icon(Sf.schedule),
                label: Text('الوقت: $time'),
                onPressed: () async {
                  final p = time.split(':');
                  final t = await showTimePicker(
                      context: c, initialTime: TimeOfDay(hour: int.tryParse(p[0]) ?? 17, minute: int.tryParse(p[1]) ?? 0));
                  if (t != null) set(() => time = '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}');
                },
              ),
              Wrap(spacing: 6, children: [
                for (final k in const [('mosque', 'في المسجد'), ('book', 'شرح كتاب'), ('live', 'مباشر')])
                  ChoiceChip(label: Text(k.$2), selected: kind == k.$1, onSelected: (_) => set(() => kind = k.$1)),
              ]),
              const SizedBox(height: 12),
              Row(children: [
                if (index != null)
                  TextButton(onPressed: () => Navigator.pop(c, 'del'), child: const Text('حذف', style: TextStyle(color: Colors.red))),
                const Spacer(),
                FilledButton(onPressed: () => Navigator.pop(c, 'save'), child: const Text('حفظ')),
              ]),
            ]),
          ),
        ),
      ),
    );
    if (res == null) return;
    if (res == 'del' && index != null) {
      list.removeAt(index);
    } else {
      final n = {'day': day, 'time': time, 'title': title.text.trim(), 'place': place.text.trim(), 'kind': kind};
      index == null ? list.add(n) : list[index] = n;
    }
    final err = await cloud.setConfig('timetable', {'on': cloud.timetableOn, 'items': list}, 'تعديل جدول الدروس');
    if (mounted) _say(context, err ?? 'تم الحفظ', ok: err == null);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Cloud.instance,
        builder: (context, _) {
          final cloud = Cloud.instance;
          final staff = cloud.isAdmin;
          final sample = realLessons().isEmpty;
          final items = staff ? (cloud.timetable.isEmpty ? _sample : cloud.timetable) : realLessons();
          final sorted = [...items]..sort((a, b) {
              final d = ((a['day'] as num?) ?? 0).compareTo((b['day'] as num?) ?? 0);
              return d != 0 ? d : '${a['time']}'.compareTo('${b['time']}');
            });
          return Scaffold(
            appBar: AppBar(title: const Text('جدول دروس الشيخ')),
            floatingActionButton: staff
                ? FloatingActionButton.extended(onPressed: () => _edit(), icon: const Icon(Sf.add), label: const Text('درس'))
                : null,
            body: !lessonsVisible() && !staff
                ? const EmptyState(icon: Sf.event_note_outlined, text: 'يُضاف جدول الدروس قريباً بإذن الله.')
                : ListView(padding: const EdgeInsets.all(12), children: [
                    if (staff)
                      Card(
                        color: kGold.withValues(alpha: .1),
                        child: SwitchListTile(
                          title: const Text('أظهر الجدول للناس'),
                          subtitle: Text(sample ? 'هذه أمثلة فقط؛ عدّلها بدروسك ثم أظهر الجدول' : 'يراه الناس في الرئيسية والمزيد'),
                          value: cloud.timetableOn,
                          onChanged: (v) async {
                            if (v && sample) {
                              _say(context, 'أضف دروسك الحقيقية أولاً (الأمثلة لا تظهر للناس)', ok: false);
                              return;
                            }
                            final err = await cloud.setConfig(
                                'timetable', {'on': v, 'items': sample ? _sample : cloud.timetable}, v ? 'إظهار جدول الدروس' : 'إخفاء جدول الدروس');
                            if (context.mounted) _say(context, err ?? 'تم', ok: err == null);
                          },
                        ),
                      ),
                    for (var i = 0; i < sorted.length; i++)
                      _LessonTile(
                        m: sorted[i],
                        asked: _asked.contains(Reminders.lessonKey(sorted[i])),
                        onRemind: () async {
                          await Reminders.toggleLesson(Reminders.lessonKey(sorted[i]));
                          final s = await Reminders.lessonsAsked();
                          if (mounted) setState(() => _asked = s);
                        },
                        onEdit: staff ? () => _edit(items.indexOf(sorted[i])) : null,
                      ),
                  ]),
          );
        },
      );
}

class _LessonTile extends StatelessWidget {
  final Map<String, dynamic> m;
  final bool asked;
  final VoidCallback onRemind;
  final VoidCallback? onEdit;
  const _LessonTile({required this.m, required this.asked, required this.onRemind, this.onEdit});

  @override
  Widget build(BuildContext context) {
    final kind = '${m['kind']}';
    final place = '${m['place'] ?? ''}';
    return Card(
      child: ListTile(
        onTap: place.startsWith('http') ? () => launchUrl(Uri.parse(place), mode: LaunchMode.externalApplication) : onEdit,
        onLongPress: onEdit,
        leading: CircleAvatar(
          backgroundColor: kGold.withValues(alpha: .18),
          child: Icon(kind == 'live' ? Sf.live_tv : kind == 'book' ? Sf.menu_book : Sf.mosque, color: kGoldChip),
        ),
        title: Text('${m['title']}', style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Text('${_days[((m['day'] as num?)?.toInt() ?? 0).clamp(0, 7)]} · ${m['time']}${place.isEmpty ? '' : ' · $place'}'),
        trailing: IconButton(
          tooltip: 'ذكّرني قبل الدرس',
          icon: Icon(asked ? Sf.notifications_active : Sf.notifications_none, color: asked ? kGold : null),
          onPressed: onRemind,
        ),
      ),
    );
  }
}

/// The timetable on the home page (only when the sheikh turned it on).
class LessonsHomeCard extends StatelessWidget {
  const LessonsHomeCard({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Cloud.instance,
        builder: (context, _) {
          final cloud = Cloud.instance;
          if (!lessonsVisible()) return const SizedBox.shrink();
          final now = DateTime.now();
          // The next lesson from now.
          Map<String, dynamic>? next;
          var best = 99999;
          for (final m in realLessons()) {
            final wd = (m['day'] as num?)?.toInt() ?? 0;
            final p = '${m['time']}'.split(':');
            final mins = ((wd - now.weekday + 7) % 7) * 1440 +
                (int.tryParse(p[0]) ?? 0) * 60 +
                (int.tryParse(p.length > 1 ? p[1] : '0') ?? 0) -
                (now.hour * 60 + now.minute);
            final v = mins < 0 ? mins + 7 * 1440 : mins;
            if (v < best) (best, next) = (v, m);
          }
          return Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
            child: Material(
              borderRadius: BorderRadius.circular(18),
              color: const Color(0xFF5C3D22),
              child: InkWell(
                borderRadius: BorderRadius.circular(18),
                onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const LessonsScreen())),
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(18), border: Border.all(color: kGold)),
                  child: Row(children: [
                    const Icon(Sf.mosque, color: kGold, size: 34),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        const Text('الدرس القادم', style: TextStyle(color: Colors.white70, fontSize: 12.5)),
                        Text('${next?['title'] ?? ''}',
                            style: const TextStyle(fontFamily: 'Tajawal', color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
                        Text('${_days[((next?['day'] as num?)?.toInt() ?? 0).clamp(0, 7)]} · ${next?['time'] ?? ''} · ${next?['place'] ?? ''}',
                            style: const TextStyle(color: kGold)),
                      ]),
                    ),
                    const Icon(Sf.chevron_left, color: kGold),
                  ]),
                ),
              ),
            ),
          );
        },
      );
}

// ===================================================================== sunan
/// The sheikh: turn the Sunnah reminders on/off and edit their texts.
/// Readers: turn them off for themselves.
class SunanScreen extends StatefulWidget {
  const SunanScreen({super.key});

  @override
  State<SunanScreen> createState() => _SunanScreenState();
}

class _SunanScreenState extends State<SunanScreen> {
  late final _t = {for (final k in Reminders.kinds.keys) k: TextEditingController(text: Reminders.textOf(k))};
  bool _mine = true;

  @override
  void initState() {
    super.initState();
    Reminders.userOn().then((v) => mounted ? setState(() => _mine = v) : null);
  }

  Future<void> _save(bool on) async {
    final err = await Cloud.instance.setConfig(
        'sunan', {'on': on, 'texts': {for (final e in _t.entries) e.key: e.value.text.trim()}}, 'تعديل تذكيرات السنن');
    await Reminders.schedule();
    if (mounted) _say(context, err ?? 'تم الحفظ', ok: err == null);
  }

  @override
  Widget build(BuildContext context) {
    final cloud = Cloud.instance;
    final staff = cloud.isAdmin;
    return Scaffold(
      appBar: AppBar(title: const Text('تذكيرات السنن')),
      body: ListView(padding: const EdgeInsets.all(14), children: [
        const Text('تذكير بسورة الكهف يوم الجمعة، وبصيام الاثنين والخميس، والأيام البيض، ويوم عرفة، وعاشوراء.',
            style: TextStyle(height: 1.8)),
        const SizedBox(height: 8),
        if (!cloud.sunanOn && !staff)
          const Text('لم تُفعَّل بعد.', style: TextStyle(color: Colors.grey))
        else
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('أريد هذه التذكيرات'),
            value: _mine,
            onChanged: (v) async {
              await Reminders.setUserOn(v);
              setState(() => _mine = v);
            },
          ),
        if (staff) ...[
          const Divider(height: 30),
          const Text('للمشرفين', style: TextStyle(fontWeight: FontWeight.bold, color: kGoldChip)),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('شغّل التذكيرات للجميع'),
            subtitle: const Text('مطفأة في الأصل'),
            value: cloud.sunanOn,
            onChanged: (v) async {
              await _save(v);
              setState(() {});
            },
          ),
          for (final e in Reminders.kinds.entries)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: TextField(
                controller: _t[e.key],
                maxLines: 2,
                decoration: InputDecoration(labelText: e.value.$1, border: const OutlineInputBorder()),
              ),
            ),
          const SizedBox(height: 10),
          FilledButton(onPressed: () => _save(cloud.sunanOn), child: const Text('حفظ النصوص')),
        ],
      ]),
    );
  }
}

// ====================================================== live lesson «مجلس العلم»
String? youtubeId(String url) {
  final u = Uri.tryParse(url.trim());
  if (u == null) return null;
  if (u.host.contains('youtu.be')) return u.pathSegments.isEmpty ? null : u.pathSegments.first;
  if (u.queryParameters['v'] != null) return u.queryParameters['v'];
  final i = u.pathSegments.indexWhere((s) => s == 'live' || s == 'embed' || s == 'shorts');
  if (i >= 0 && i + 1 < u.pathSegments.length) return u.pathSegments[i + 1];
  return null;
}

/// Staff: start or stop a live lesson.
class LiveControlScreen extends StatefulWidget {
  const LiveControlScreen({super.key});

  @override
  State<LiveControlScreen> createState() => _LiveControlScreenState();
}

class _LiveControlScreenState extends State<LiveControlScreen> {
  late final _url = TextEditingController(text: Cloud.instance.liveUrl);
  late final _title = TextEditingController(text: Cloud.instance.liveTitle);
  bool _announce = false;

  Future<void> _set(bool on) async {
    if (on && youtubeId(_url.text) == null) {
      _say(context, 'ضع رابط بث يوتيوب صحيحاً', ok: false);
      return;
    }
    final room = on ? '${DateTime.now().millisecondsSinceEpoch}' : Cloud.instance.liveRoom;
    final err = await Cloud.instance.setConfig(
        'live', {'on': on, 'sound': false, 'url': _url.text.trim(), 'title': _title.text.trim(), 'room': room}, on ? 'بدء درس مباشر' : 'إنهاء الدرس المباشر');
    if (on && err == null && _announce) {
      await TelegramOut.queueLive('لدى الشيخ سلمان العماد بث مباشر الآن${_title.text.trim().isEmpty ? '' : ' بعنوان: «${_title.text.trim()}»'}.\nادخلوا البث المباشر الآن على التطبيق.');
    }
    if (mounted) _say(context, err ?? (on ? 'ظهر البث للناس' : 'انتهى الدرس'), ok: err == null);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final on = Cloud.instance.liveOn;
    return Scaffold(
      appBar: AppBar(title: const Text('بث مرئي من يوتيوب')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        TextField(controller: _url, decoration: const InputDecoration(labelText: 'رابط البث في يوتيوب', border: OutlineInputBorder())),
        const SizedBox(height: 10),
        TextField(controller: _title, decoration: const InputDecoration(labelText: 'عنوان الدرس (اختياري)', border: OutlineInputBorder())),
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('أعلِن في قناة تيليجرام أيضاً'),
          value: _announce,
          onChanged: (v) => setState(() => _announce = v ?? true),
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(52), backgroundColor: on ? Colors.grey.shade700 : const Color(0xFFC62828)),
          icon: Icon(on ? Sf.stop : Sf.sensors),
          label: Text(on ? 'أنهِ الدرس المباشر' : 'ابدأ: أظهر البث للناس'),
          onPressed: () => _set(!on),
        ),
        const SizedBox(height: 10),
        const Text('يظهر للناس في «البث» وفي الرئيسية، فيدخلون البث داخل التطبيق ويكتبون تعليقاتهم تحته.',
            style: TextStyle(color: Colors.grey, height: 1.7)),
      ]),
    );
  }
}
