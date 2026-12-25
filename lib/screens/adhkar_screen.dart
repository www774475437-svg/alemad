import 'dart:convert';

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart' hide Icon;
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/day_stats.dart';
import '../services/safe_prefs.dart';

import '../data/repository.dart' show normalizeArabic;
import '../services/notifications.dart';
import '../theme.dart';
import '../ui/cards.dart';
import '../ui/kit.dart';
import '../ui/sf.dart';

class _Dhikr {
  final String text;
  final int count;
  _Dhikr(this.text, this.count);
}

class _Category {
  final String name;
  final List<_Dhikr> items;
  _Category(this.name, this.items);
}

Future<List<_Category>>? _adhkar;

Future<List<_Category>> _load() => _adhkar ??= () async {
      final list = jsonDecode(await rootBundle.loadString('assets/data/adhkar.json')) as List;
      return [
        for (final c in list)
          _Category('${(c as Map)['c']}', [
            for (final a in c['a'] as List) _Dhikr('${(a as Map)['t']}', ((a['n'] ?? 1) as num).toInt()),
          ]),
      ];
    }();

/// الأذكار: the chapters of «حصن المسلم» in the book's order, offline.
class AdhkarScreen extends StatefulWidget {
  const AdhkarScreen({super.key});

  @override
  State<AdhkarScreen> createState() => _AdhkarScreenState();
}

class _AdhkarScreenState extends State<AdhkarScreen> {
  String _q = '';
  SharedPreferences? _prefs;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) {
      if (mounted) setState(() => _prefs = p);
    });
  }

  /// How many adhkar of a square were finished today.
  int _doneToday(String key) => _prefs?.safeInt('adhkar_${_today()}_$key') ?? 0;

  final _ctl = TextEditingController();

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('الأذكار'), actions: [
          if (!kIsWeb)
            TopAction(CupertinoIcons.bell, tip: 'تذكير الأذكار', onTap: () => showModalBottomSheet(context: context, builder: (_) => const _ReminderSheet())),
          TopAction(CupertinoIcons.number_circle, tip: 'عدّاد التسبيح', onTap: () => pushPage<void>(context, const TasbihScreen())),
        ]),
        body: FutureBuilder<List<_Category>>(
          future: _load(),
          builder: (context, snap) {
            if (!snap.hasData) return const Center(child: CircularProgressIndicator());
            final all = snap.data!;
            final n = normalizeArabic(_q);
            final items = n.isEmpty ? all : all.where((c) => normalizeArabic(c.name).contains(n)).toList();
            // Adhkar whose own words hold the searched word.
            final hits = n.length < 2
                ? const <(_Category, _Dhikr)>[]
                : [
                    for (final c in all)
                      for (final d in c.items)
                        if (normalizeArabic(d.text).contains(n)) (c, d),
                  ].take(40).toList();
            void open(_Category c, [String? key, String? name]) => pushPage<void>(context, _CategoryScreen(category: c, progressKey: key, name: name)).then((_) {
                  if (mounted) setState(() {});
                });
            _Category? at(int i) => i < all.length ? all[i] : null;
            final h = DateTime.now().hour;
            // The everyday chapters; the one that suits the hour comes first, wide.
            final four = <(String, IconData, Color, _Category?, String)>[
              ('أذكار الصباح', CupertinoIcons.sun_max_fill, toneAdhkar, at(0), 'morning'),
              ('أذكار المساء', CupertinoIcons.sunset_fill, const Color(0xFFB5603A), at(0), 'evening'),
              ('أذكار النوم', CupertinoIcons.moon_fill, toneNight, at(1), 'sleep'),
              ('بعد الصلاة', Sf.mosque, toneAsk, at(26), 'salah'),
            ];
            final now = h >= 3 && h < 12 ? 0 : (h >= 14 && h < 21 ? 1 : (h >= 21 || h < 3 ? 2 : 3));
            Widget card(int i, {bool wide = false}) {
              final (name, icon, color, c, key) = four[i];
              final total = c?.items.length ?? 0, done = _doneToday(key).clamp(0, total);
              return SoftCard(
                tint: color,
                radius: 26,
                padding: EdgeInsets.all(wide ? 20 : 15),
                onTap: c == null ? null : () => open(c, key, name == 'بعد الصلاة' ? null : name),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  if (!wide) ...[Orb(icon, color, size: 44), const SizedBox(height: 10)],
                  Row(children: [
                    Expanded(
                      child: Text(wide ? name : name.replaceFirst('أذكار ', ''),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontFamily: kUiFont, color: inkOf(context), fontSize: wide ? 23 : 15, fontWeight: FontWeight.w800, height: 1.4)),
                    ),
                    if (wide) Orb(icon, color, size: 60),
                  ]),
                  SizedBox(height: wide ? 14 : 10),
                  ProgressLine(total == 0 ? 0 : done / total, height: 4),
                  const SizedBox(height: 7),
                  Text(done >= total && total > 0 ? 'أتممتها اليوم' : (done > 0 ? '$done من $total' : '$total ذكرًا'),
                      maxLines: 1, style: TextStyle(fontFamily: kUiFont, color: mutedOf(context), fontSize: 12.5)),
                ]),
              );
            }

            return CustomScrollView(slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 14),
                  child: SearchPill(controller: _ctl, autofocus: false, hint: 'ابحث: النوم، السفر، الكرب', onChanged: (v) => setState(() => _q = v)),
                ),
              ),
              if (n.isEmpty) ...[
                SliverToBoxAdapter(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: card(now, wide: true))),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                    child: Row(children: [
                      for (final i in [0, 1, 2, 3].where((x) => x != now)) ...[
                        Expanded(child: card(i)),
                        if (i != [0, 1, 2, 3].where((x) => x != now).last) const SizedBox(width: 10),
                      ],
                    ]),
                  ),
                ),
                const SliverToBoxAdapter(child: GroupHead('أبواب حصن المسلم')),
              ],
              SliverList.builder(
                itemCount: items.length,
                itemBuilder: (context, i) {
                  final c = items[i];
                  return ListCell(
                    first: i == 0,
                    last: i == items.length - 1,
                    indent: 66,
                    child: InkWell(
                      onTap: () => open(c),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        child: Row(children: [
                          Container(
                            width: 38,
                            height: 38,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(gradient: toneGrad(context, alpha: isDark(context) ? .20 : .11), borderRadius: BorderRadius.circular(12)),
                            child: Text('${all.indexOf(c) + 1}',
                                textScaler: TextScaler.noScaling,
                                style: TextStyle(fontFamily: kUiFont, fontSize: 13.5, fontWeight: FontWeight.w700, color: accentOf(context))),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                              child: Text(c.name,
                                  style: TextStyle(fontFamily: kUiFont, fontSize: 15.8, height: 1.5, fontWeight: FontWeight.w600, color: inkOf(context)))),
                          Text('${c.items.length}', style: TextStyle(fontFamily: kUiFont, fontSize: 13, color: mutedOf(context))),
                          const SizedBox(width: 6),
                          Icon(CupertinoIcons.chevron_left, size: 14, color: mutedOf(context).withValues(alpha: .5)),
                        ]),
                      ),
                    ),
                  );
                },
              ),
              if (hits.isNotEmpty) ...[
                SliverToBoxAdapter(child: GroupHead('في نصوص الأذكار · ${hits.length}')),
                SliverList.builder(
                  itemCount: hits.length,
                  itemBuilder: (context, i) {
                    final (c, d) = hits[i];
                    return Sheet(
                      margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                      onTap: () => open(c),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(d.text,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontFamily: 'Amiri', fontSize: 18, height: 1.8, color: inkOf(context))),
                        const SizedBox(height: 4),
                        Text(c.name, style: TextStyle(fontFamily: kUiFont, fontSize: 12.8, fontWeight: FontWeight.w700, color: accentOf(context))),
                      ]),
                    );
                  },
                ),
              ],
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(16, 16, 16, MediaQuery.paddingOf(context).bottom + 24),
                  child: Text('من كتاب «حصن المسلم» بترتيبه',
                      textAlign: TextAlign.center, style: TextStyle(fontFamily: kUiFont, color: mutedOf(context), fontSize: 12.5)),
                ),
              ),
            ]);
          },
        ),
      );
}

String _today() {
  final d = DateTime.now();
  return '${d.year}-${d.month}-${d.day}';
}

class _CategoryScreen extends StatefulWidget {
  final _Category category;

  /// When set, how many adhkar were finished today is saved under this name.
  final String? progressKey;
  final String? name;
  const _CategoryScreen({required this.category, this.progressKey, this.name});

  @override
  State<_CategoryScreen> createState() => _CategoryScreenState();
}

/// The adhkar one under the other: a touch counts, and when one is finished the page goes on to the next.
class _CategoryScreenState extends State<_CategoryScreen> {
  late final List<int> _left = [for (final d in widget.category.items) d.count];
  late final List<GlobalKey> _keys = [for (final _ in widget.category.items) GlobalKey()];
  double _size = 21;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) {
      if (mounted) setState(() => _size = (p.safeDouble('adhkarSize') ?? 21).clamp(16, 32));
    });
  }

  void _font(double by) {
    setState(() => _size = (_size + by).clamp(16, 32));
    SharedPreferences.getInstance().then((p) => p.setDouble('adhkarSize', _size));
  }

  void _count(int i) {
    if (_left[i] <= 0) return;
    setState(() => _left[i]--);
    if (_left[i] > 0) {
      HapticFeedback.selectionClick();
      return;
    }
    HapticFeedback.mediumImpact();
    DayStats.I.dhikr();
    final key = widget.progressKey;
    if (key != null) {
      final done = _left.where((n) => n <= 0).length;
      SharedPreferences.getInstance().then((p) {
        final k = 'adhkar_${_today()}_$key';
        if (done > (p.safeInt(k) ?? 0)) p.setInt(k, done);
      });
    }
    final next = _left.indexWhere((n) => n > 0, i + 1);
    if (next < 0) {
      if (_left.every((n) => n <= 0)) toast(context, 'أتممتها، تقبّل الله منك');
      return;
    }
    final c = _keys[next].currentContext;
    if (c != null) Scrollable.ensureVisible(c, duration: const Duration(milliseconds: 420), curve: Curves.easeOutCubic, alignment: .12);
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.category.items;
    final done = _left.where((n) => n <= 0).length;
    return Scaffold(
      appBar: AppBar(title: Text(widget.name ?? widget.category.name), actions: [
        TopAction(CupertinoIcons.minus, tip: 'تصغير الخط', onTap: () => _font(-2)),
        TopAction(CupertinoIcons.plus, tip: 'تكبير الخط', onTap: () => _font(2)),
      ]),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(22, 4, 22, 12),
          child: Row(children: [
            Expanded(child: ProgressLine(items.isEmpty ? 0 : done / items.length)),
            const SizedBox(width: 12),
            Text('$done من ${items.length}', style: TextStyle(fontFamily: kUiFont, fontSize: 13, fontWeight: FontWeight.w600, color: mutedOf(context))),
          ]),
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom + 40),
            child: Column(children: [for (var i = 0; i < items.length; i++) _card(context, i, items[i])]),
          ),
        ),
      ]),
    );
  }

  Widget _card(BuildContext context, int i, _Dhikr d) {
    final done = _left[i] <= 0;
    return AnimatedOpacity(
      key: _keys[i],
      duration: const Duration(milliseconds: 260),
      opacity: done ? .55 : 1,
      child: Sheet(
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 14),
        onTap: done ? null : () => _count(i),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(d.text, style: TextStyle(fontFamily: 'Amiri', fontSize: _size, height: 1.95, color: inkOf(context))),
          const SizedBox(height: 14),
          Row(children: [
            GlassButton(CupertinoIcons.doc_on_doc, size: 40, tip: 'نسخ', onTap: () {
              Clipboard.setData(ClipboardData(text: d.text));
              toast(context, 'نُسخ الذكر');
            }),
            const Spacer(),
            Text(done ? 'تمّ' : (d.count == 1 ? 'مرة واحدة' : '${d.count} مرات'),
                style: TextStyle(fontFamily: kUiFont, fontSize: 13.5, fontWeight: FontWeight.w600, color: mutedOf(context))),
            const Spacer(),
            GestureDetector(
              onTap: () {
                if (done) {
                  setState(() => _left[i] = d.count);
                } else {
                  _count(i);
                }
              },
              child: SizedBox(
                width: 52,
                height: 52,
                child: Stack(alignment: Alignment.center, children: [
                  SizedBox.expand(
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(end: d.count == 0 ? 0 : 1 - _left[i] / d.count),
                      duration: const Duration(milliseconds: 220),
                      builder: (_, v, __) => CircularProgressIndicator(
                          value: v, strokeWidth: 3.5, strokeCap: StrokeCap.round, color: accentOf(context), backgroundColor: accentOf(context).withValues(alpha: .14)),
                    ),
                  ),
                  done
                      ? Icon(CupertinoIcons.checkmark_alt, size: 24, color: accentOf(context))
                      : Text('${_left[i]}',
                          textScaler: TextScaler.noScaling,
                          style: TextStyle(fontFamily: kUiFont, fontSize: 18, fontWeight: FontWeight.w800, color: accentOf(context))),
                ]),
              ),
            ),
          ]),
        ]),
      ),
    );
  }
}

/// A simple tasbih counter: tap anywhere to count.
class TasbihScreen extends StatefulWidget {
  const TasbihScreen({super.key});

  @override
  State<TasbihScreen> createState() => _TasbihScreenState();
}

class _TasbihScreenState extends State<TasbihScreen> {
  int _n = 0;

  void _tap() {
    setState(() => _n++);
    if (_n % 100 == 0) {
      HapticFeedback.vibrate();
    } else if (_n % 33 == 0) {
      HapticFeedback.heavyImpact();
    } else {
      HapticFeedback.selectionClick();
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('عدّاد التسبيح'), actions: [TopAction(CupertinoIcons.arrow_counterclockwise, tip: 'تصفير', onTap: () => setState(() => _n = 0))]),
        body: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _tap,
          child: SizedBox.expand(
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              SizedBox(
                width: 250,
                height: 250,
                child: Stack(alignment: Alignment.center, children: [
                  SizedBox.expand(
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(end: _n == 0 ? 0 : (_n % 33 == 0 ? 1 : (_n % 33) / 33)),
                      duration: const Duration(milliseconds: 200),
                      builder: (_, v, __) => CircularProgressIndicator(
                          value: v, strokeWidth: 9, strokeCap: StrokeCap.round, color: accentOf(context), backgroundColor: accentOf(context).withValues(alpha: .12)),
                    ),
                  ),
                  Column(mainAxisSize: MainAxisSize.min, children: [
                    Text('$_n', style: TextStyle(fontFamily: kUiFont, fontSize: 74, height: 1.15, fontWeight: FontWeight.w800, color: inkOf(context))),
                    if (_n >= 33) Text('${_n ~/ 33} × 33', style: TextStyle(fontFamily: kUiFont, fontSize: 15, color: mutedOf(context))),
                  ]),
                ]),
              ),
              const SizedBox(height: 30),
              Text('اضغط في أي مكان للعدّ', style: TextStyle(fontFamily: kUiFont, color: mutedOf(context), fontSize: 16)),
              const SizedBox(height: 4),
              Text('يهتزّ عند 33 وعند كل 100', style: TextStyle(fontFamily: kUiFont, color: mutedOf(context), fontSize: 13)),
              const SizedBox(height: 40),
            ]),
          ),
        ),
      );
}


/// Morning and evening reminders: off until the user turns them on.
/// The sheet of the reminders, opened also from «الإشعارات».
void adhkarReminder(BuildContext context) => showModalBottomSheet(context: context, builder: (_) => const _ReminderSheet());

class _ReminderSheet extends StatefulWidget {
  const _ReminderSheet();

  @override
  State<_ReminderSheet> createState() => _ReminderSheetState();
}

class _ReminderSheetState extends State<_ReminderSheet> {
  SharedPreferences? _p;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) {
      if (mounted) setState(() => _p = p);
    });
  }

  Widget _row(String key, int id, String title, IconData icon, int defHour) {
    final p = _p!;
    final on = p.safeBool('${key}On') ?? false;
    final h = p.safeInt('${key}H') ?? defHour;
    final m = p.safeInt('${key}M') ?? 0;
    final t = TimeOfDay(hour: h, minute: m);
    Future<void> apply(bool v, TimeOfDay time) async {
      await p.setBool('${key}On', v);
      await p.setInt('${key}H', time.hour);
      await p.setInt('${key}M', time.minute);
      await AdhkarNotifications.set(id, v, time.hour, time.minute, title);
      if (mounted) setState(() {});
    }

    return ListTile(
      leading: IconSquare(icon, size: 34, color: rowTint(context, icon)),
      title: Text(title),
      subtitle: Text(on ? 'كل يوم الساعة ${t.format(context)}' : 'متوقف'),
      onTap: () async {
        final picked = await showTimePicker(context: context, initialTime: t);
        if (picked != null) await apply(true, picked);
      },
      trailing: Switch(value: on, onChanged: (v) => apply(v, t)),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_p == null) return const SizedBox(height: 120, child: Center(child: CircularProgressIndicator()));
    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Padding(
            padding: EdgeInsets.only(bottom: 4),
            child: Text('تذكير الأذكار', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
          ),
          const Text('اضغط على السطر لاختيار الوقت', style: TextStyle(color: Colors.grey, fontSize: 12.5)),
          _row('adhkarMorning', 2, 'أذكار الصباح', Sf.wb_sunny_outlined, 6),
          _row('adhkarEvening', 3, 'أذكار المساء', Sf.nightlight_outlined, 17),
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}
