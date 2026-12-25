import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' hide Icon;
import 'package:flutter/services.dart';
import 'package:sensors_plus/sensors_plus.dart';

import '../services/prayer.dart';
import '../theme.dart';
import '../widgets/sky_card.dart';
import '../ui/kit.dart';
import '../ui/sf.dart';

Future<void> openPrayer(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const PrayerScreen()));

/// «مواقيت الصلاة والقبلة». The location is asked here only, when the reader
/// opens this page himself; it stays on the phone.
class PrayerScreen extends StatefulWidget {
  const PrayerScreen({super.key});

  @override
  State<PrayerScreen> createState() => _PrayerScreenState();
}

class _PrayerScreenState extends State<PrayerScreen> {
  String? _problem; // off | denied | blocked
  bool _busy = false;
  bool _tomorrow = false;

  bool get _android => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    final pr = Prayer.instance;
    await pr.load();
    await _locate(force: !pr.hasPlace);
  }

  Future<void> _locate({bool force = false}) async {
    setState(() => _busy = true);
    final r = await Prayer.instance.locate(force: force);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _problem = Prayer.instance.hasPlace && !force ? null : r;
    });
    await Prayer.instance.pushWidget();
  }

  Future<void> _pickCity() async {
    final c = await showModalBottomSheet<(String, double, double)>(
      context: context,
      isScrollControlled: true,
      builder: (c) => _CityPicker(),
    );
    if (c != null) {
      await Prayer.instance.setCity(c);
      if (mounted) setState(() => _problem = null);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Prayer.instance,
        builder: (context, _) {
          final pr = Prayer.instance;
          final day = DateTime.now().add(Duration(days: _tomorrow ? 1 : 0));
          final times = pr.timesOf(day);
          final next = pr.next();
          return Scaffold(
            appBar: AppBar(title: const Text('أوقات الصلاة والقبلة')),
            body: ListView(padding: EdgeInsets.fromLTRB(0, 4, 0, MediaQuery.paddingOf(context).bottom + 28), children: [
              Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: PrayerSkyCard(onTap: () {})),
              if (_busy) const Padding(padding: EdgeInsets.fromLTRB(24, 12, 24, 0), child: LinearProgressIndicator()),
              if (!pr.hasPlace || _problem != null) Padding(padding: const EdgeInsets.fromLTRB(16, 14, 16, 0), child: _askCard(pr)),
              if (times != null) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                  child: LensTabs(items: const ['اليوم', 'غدًا'], selected: _tomorrow ? 1 : 0, onChanged: (i) => setState(() => _tomorrow = i == 1)),
                ),
                RowsCard(indent: 60, children: [
                  for (var i = 0; i < 6; i++) _row(context, pr, i, times[i], !_tomorrow && next?.$1 == i),
                ]),
                if (!kIsWeb) Padding(
                  padding: const EdgeInsets.fromLTRB(26, 10, 26, 0),
                  child: Text('اضغط الجرس بجانب الصلاة ليصلك تنبيه عند دخول وقتها.',
                      style: TextStyle(fontFamily: kUiFont, fontSize: 12.8, height: 1.6, color: mutedOf(context))),
                ),
                const SizedBox(height: 14),
                _Qibla(deg: pr.qibla!, live: _android),
                const SizedBox(height: 14),
                _settings(pr),
                if (_android) ...[const SizedBox(height: 14), const _WidgetHelp()],
              ],
              Padding(
                padding: const EdgeInsets.fromLTRB(28, 16, 28, 0),
                child: Text('تُحسب الأوقات في جوالك نفسه، ولا يُرسل موقعك إلى أي مكان. وقد تختلف دقيقة أو دقيقتين عن تقويم بلدك.',
                    textAlign: TextAlign.center, style: TextStyle(fontFamily: kUiFont, color: mutedOf(context), fontSize: 12.5, height: 1.7)),
              ),
            ]),
          );
        },
      );

  /// One prayer: its sign, its name, its time, and the bell that calls to it.
  Widget _row(BuildContext context, Prayer pr, int i, DateTime t, bool next) {
    final on = pr.alerts.contains(i);
    final ink = next ? accentOf(context) : inkOf(context);
    return Container(
      color: next ? accentOf(context).withValues(alpha: isDark(context) ? .12 : .07) : null,
      padding: const EdgeInsetsDirectional.fromSTEB(18, 6, 8, 6),
      child: SizedBox(
        height: 46,
        child: Row(children: [
          Icon(
              const [
                CupertinoIcons.moon_fill,
                CupertinoIcons.sunrise_fill,
                CupertinoIcons.sun_max_fill,
                CupertinoIcons.sun_min_fill,
                CupertinoIcons.sunset_fill,
                CupertinoIcons.moon_fill
              ][i],
              size: 22,
              color: next ? ink : mutedOf(context)),
          const SizedBox(width: 18),
          Expanded(
            child: Text(i == 2 && t.weekday == DateTime.friday ? 'الجمعة' : Prayer.names[i],
                style: TextStyle(fontFamily: kUiFont, fontSize: 17, fontWeight: next ? FontWeight.w800 : FontWeight.w600, color: ink)),
          ),
          Text(prayerClock(t), style: TextStyle(fontFamily: kUiFont, fontSize: 17, fontWeight: FontWeight.w700, color: ink)),
          SizedBox(
            width: 50,
            child: kIsWeb || i == 1
                ? null
                : IconButton(
                    tooltip: on ? 'أطفئ التنبيه' : 'نبّهني',
                    style: IconButton.styleFrom(backgroundColor: Colors.transparent),
                    icon: Icon(on ? CupertinoIcons.bell_fill : CupertinoIcons.bell, size: 21, color: on ? accentOf(context) : mutedOf(context).withValues(alpha: .6)),
                    onPressed: () async {
                      HapticFeedback.selectionClick();
                      final ok = await pr.setAlert(i, !on);
                      if (!context.mounted) return;
                      toast(context, !ok ? 'اسمح بالإشعارات من إعدادات الجوال أولًا' : (on ? 'أُطفئ تنبيه ${Prayer.names[i]}' : 'سننبّهك عند دخول ${Prayer.names[i]}'), bad: !ok);
                    },
                  ),
          ),
        ]),
      ),
    );
  }

  Widget _askCard(Prayer pr) => Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(
                switch (_problem) {
                  'off' => 'خدمة الموقع مطفأة في جوالك. شغّلها، أو اختر مدينتك.',
                  'blocked' => 'منعتَ التطبيق من معرفة موقعك. اسمح له من إعدادات الجوال، أو اختر مدينتك.',
                  'denied' => 'لم تسمح بمعرفة موقعك. اسمح لحساب أوقات الصلاة في مدينتك، أو اختر مدينتك بيدك.',
                  _ => 'لحساب أوقات الصلاة في مدينتك نحتاج موقعك مرة واحدة، أو اختر مدينتك بيدك.',
                },
                style: const TextStyle(height: 1.7)),
            const SizedBox(height: 10),
            if (_problem == 'blocked' || _problem == 'off')
              FilledButton.icon(
                icon: const Icon(Sf.settings),
                label: const Text('افتح إعدادات الموقع'),
                onPressed: Prayer.instance.openSettings,
              )
            else
              FilledButton.icon(
                icon: const Icon(Sf.my_location),
                label: const Text('اسمح بمعرفة موقعي'),
                onPressed: _busy ? null : () => _locate(force: true),
              ),
            const SizedBox(height: 6),
            OutlinedButton.icon(icon: const Icon(Sf.location_city), label: const Text('اختر مدينتك'), onPressed: _pickCity),
          ]),
        ),
      );

  Widget _settings(Prayer pr) => GroupCard(title: 'الضبط', children: [
        Builder(
          builder: (c) => GroupTile(
            icon: CupertinoIcons.location_solid,
            title: pr.place.isEmpty ? 'موقعك' : pr.place,
            subtitle: 'يُحدَّث وحده إذا انتقلت إلى مدينة أخرى',
            onTap: () async {
              final v = await showGlassMenuFrom<String>(c, const [
                MenuItem('gps', 'حدّث موقعي الآن', CupertinoIcons.location),
                MenuItem('city', 'اختر مدينة', CupertinoIcons.building_2_fill),
              ]);
              if (v == 'gps') _locate(force: true);
              if (v == 'city') _pickCity();
            },
          ),
        ),
        Builder(
          builder: (c) => GroupTile(
            icon: CupertinoIcons.compass_fill,
            title: 'طريقة الحساب',
            subtitle: Prayer.methods[pr.method]?.$1,
            onTap: () async {
              final v = await showGlassMenuFrom<String>(c, [
                for (final e in Prayer.methods.entries) MenuItem(e.key, e.value.$1, e.key == pr.method ? CupertinoIcons.checkmark_alt : null),
              ]);
              if (v != null) pr.setMethod(v);
            },
          ),
        ),
        GroupTile(
          icon: CupertinoIcons.sun_min_fill,
          title: 'العصر على المذهب الحنفي',
          subtitle: 'الأصل: مثل ظل الشيء (الجمهور)',
          trailing: Switch(value: pr.hanafi, onChanged: (v) => pr.setMethod(pr.method, asrHanafi: v)),
        ),
      ]);
}

class _CityPicker extends StatefulWidget {
  @override
  State<_CityPicker> createState() => _CityPickerState();
}

class _CityPickerState extends State<_CityPicker> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final l = Prayer.cities.where((c) => c.$1.contains(_q.trim())).toList();
    return SizedBox(
      height: MediaQuery.of(context).size.height * .75,
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: TextField(
            autofocus: true,
            onChanged: (v) => setState(() => _q = v),
            decoration: const InputDecoration(hintText: 'ابحث عن مدينتك', prefixIcon: Icon(Sf.search), border: OutlineInputBorder()),
          ),
        ),
        Expanded(
          child: ListView(children: [
            for (final c in l) ListTile(title: Text(c.$1), onTap: () => Navigator.pop(context, c)),
          ]),
        ),
      ]),
    );
  }
}

/// The qibla: a needle turning with the phone (Android), or the degrees.
class _Qibla extends StatefulWidget {
  final double deg;
  final bool live;
  const _Qibla({required this.deg, required this.live});

  @override
  State<_Qibla> createState() => _QiblaState();
}

class _QiblaState extends State<_Qibla> {
  StreamSubscription<MagnetometerEvent>? _sub;
  double? _heading;

  @override
  void initState() {
    super.initState();
    if (widget.live) {
      try {
        _sub = magnetometerEventStream().listen((e) {
          // Phone held flat: the angle of its top edge from north.
          final h = (math.atan2(-e.x, e.y) * 180 / math.pi + 360) % 360;
          final old = _heading;
          if (old == null) {
            setState(() => _heading = h);
          } else {
            var d = h - old;
            if (d > 180) d -= 360;
            if (d < -180) d += 360;
            if (d.abs() > 1) setState(() => _heading = (old + d * .2 + 360) % 360);
          }
        }, onError: (_) {});
      } catch (_) {}
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final h = _heading;
    final turn = h == null ? widget.deg : widget.deg - h;
    final facing = h != null && ((turn % 360 + 360) % 360 < 5 || (turn % 360 + 360) % 360 > 355);
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(children: [
          const Text('اتجاه القبلة', style: TextStyle(fontFamily: 'Tajawal', fontWeight: FontWeight.bold, fontSize: 17)),
          const SizedBox(height: 10),
          SizedBox(
            width: 190,
            height: 190,
            child: Stack(alignment: Alignment.center, children: [
              Container(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: facing ? kOk : accentOf(context), width: 3),
                  color: accentOf(context).withValues(alpha: .05),
                ),
              ),
              Transform.rotate(
                angle: turn * math.pi / 180,
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Sf.mosque, color: facing ? kOk : accentOf(context), size: 34),
                  Container(width: 4, height: 60, color: facing ? kOk : accentOf(context)),
                  const SizedBox(height: 64),
                ]),
              ),
              CircleAvatar(radius: 6, backgroundColor: accentOf(context)),
            ]),
          ),
          const SizedBox(height: 8),
          Text(
              h == null
                  ? 'القبلة على ${widget.deg.round()}° من الشمال (باتجاه عقارب الساعة)'
                  : facing
                      ? 'أنت مستقبل القبلة'
                      : 'ضع الجوال مستوياً، ثم أدِره حتى يصير السهم إلى الأعلى',
              textAlign: TextAlign.center,
              style: const TextStyle(height: 1.6)),
        ]),
      ),
    );
  }
}

/// How to put the prayer widget on the phone's home screen.
class _WidgetHelp extends StatelessWidget {
  const _WidgetHelp();

  static const _ch = MethodChannel('alemad/icon');

  @override
  Widget build(BuildContext context) => Card(
        margin: const EdgeInsets.symmetric(horizontal: 16),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('أضف المواقيت إلى شاشة الجوال',
                style: TextStyle(fontFamily: 'Tajawal', fontWeight: FontWeight.bold, fontSize: 16)),
            const SizedBox(height: 8),
            FilledButton.icon(
              icon: const Icon(Sf.add_to_home_screen),
              label: const Text('أضف الآن'),
              onPressed: () async {
                bool ok = false;
                try {
                  ok = await _ch.invokeMethod<bool>('pinWidget') ?? false;
                } catch (_) {}
                if (!ok && context.mounted) {
                  ScaffoldMessenger.of(context)
                      .showSnackBar(const SnackBar(content: Text('جوالك لا يقبل الإضافة من هنا، اتبع الخطوات بالأسفل')));
                }
              },
            ),
            const SizedBox(height: 10),
            const Text(
                'أو بيدك:\n'
                '1. اضغط مطوّلاً على مكان فارغ في شاشة الجوال.\n'
                '2. اختر «الأدوات» (في سامسونج: «أدوات الشاشة» أو Widgets).\n'
                '3. ابحث عن «سلمان العماد»، واسحب «مواقيت الصلاة» إلى الشاشة.',
                style: TextStyle(height: 1.8)),
          ]),
        ),
      );
}
