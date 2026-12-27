import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/gestures.dart' show TapGestureRecognizer;
import 'package:flutter/material.dart' hide Icon;
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/audio_center.dart';
import '../services/cutting.dart';
import '../services/live.dart';
import '../services/safe_prefs.dart';
import '../services/wave_stub.dart' if (dart.library.io) '../services/wave_io.dart' if (dart.library.js_interop) '../services/wave_web.dart';
import '../theme.dart';
import '../ui/cards.dart';
import '../ui/kit.dart';
import '../ui/sf.dart';
import 'live_room.dart' show channelAfter, openSwitch, riseSheet, sheetRow;
import '../services/cloud.dart';
import 'live_tab.dart' show RecDots, clockOf, liveDay, liveHour, liveRound, span;

TextStyle _t(double size, FontWeight w, Color c, [double h = 1.5]) => TextStyle(fontFamily: kUiFont, fontSize: size, fontWeight: w, color: c, height: h);
const _aiNote = 'كُتب هذا بالذكاء الاصطناعي وقد يخطئ، والمرجع صوت الشيخ';

/// «12:07.35»: down to the hundredth.
String fineClock(double s) => '${clockOf(s)}.${((s - s.floor()) * 100).floor().toString().padLeft(2, '0')}';

/// After the broadcast: who came, what was asked and not answered, who may hear it now, and the message in the channel.
Future<String?> liveSummary(BuildContext context, String id) => riseSheet<String>(context, 'انتهى البث', (x, set) {
      final l = [for (final y in Live.I.recs) if (y.id == id) y];
      if (l.isEmpty) return [SoftButton(label: 'رجوع', onTap: () => Navigator.pop(x))];
      final r = l.first, s = r.sum ?? const {};
      Widget n(String what, Object? v) => Expanded(
            child: Column(children: [
              Text('${v ?? 0}', style: _t(27, FontWeight.w800, inkOf(x), 1.25)),
              Text(what, textAlign: TextAlign.center, style: _t(12.4, FontWeight.w600, mutedOf(x), 1.5)),
            ]),
          );
      if (r.trial) {
        return [
          Text('كانت تجربة لم يرها أحد. اسمع صوتك من الشريط، وجرّب القص، فإن أعجبك فابدأ بثك وأنت مطمئن.', textAlign: TextAlign.center, style: _t(15, FontWeight.w500, inkOf(x), 1.8)),
          const SizedBox(height: 16),
          SoftButton(label: 'اسمع التجربة', icon: CupertinoIcons.play_fill, onTap: () => Navigator.pop(x)),
          TextButton(onPressed: () => Navigator.pop(x, 'del'), child: Text('احذفها', style: _t(14.4, FontWeight.w700, kRed))),
        ];
      }
      return [
        SoftCard(
          padding: const EdgeInsets.fromLTRB(8, 14, 8, 14),
          child: Column(children: [
            Text('${r.title} · ${span(r.full)}', textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: _t(14, FontWeight.w700, accentOf(x))),
            const SizedBox(height: 8),
            Row(children: [n('حضروه', s['came']), n('أكثرهم معًا', s['most']), n('تعليق', s['said']), n('سؤال', s['asked'])]),
          ]),
        ),
        if (!r.pub) ...[
          const SizedBox(height: 12),
          RowsCard(margin: EdgeInsets.zero, indent: 16, children: [
            openSwitch(x, r.open, (v) async {
              final e = await Live.I.edit(id, {'open': v});
              if (!x.mounted) return;
              set(() {});
              toast(x, e ?? (v ? 'يسمعه الناس الآن من التطبيق' : 'لا يسمعه أحد حتى تنشره'), bad: e != null);
            }),
          ]),
        ],
        if (r.left > 0 || r.tg['sent'] == true) ...[
          const SizedBox(height: 12),
          RowsCard(margin: EdgeInsets.zero, children: [
            if (r.left > 0)
              sheetRow(x, CupertinoIcons.question_circle_fill, 'أسئلة لم تُجب: ${r.left}', 'اضغط لتنتقل إلى «اسأل الشيخ»، فتجيبها متى شئت ويصل الجواب إلى أصحابها', () async {
                final k = await Live.I.leftToAsk(id);
                if (!x.mounted) return;
                set(() {});
                toast(x, k == null ? 'تعذّر النقل، حاول بعد قليل' : 'صارت في «اسأل الشيخ»', bad: k == null);
              }),
            if (r.tg['sent'] == true)
              sheetRow(x, CupertinoIcons.paperplane_fill, 'رسالة القناة', r.tg['follow'] == false ? 'تبقى كما أرسلتها' : 'صارت تقول إن البث انتهى. اضغط لتعدّل كلامها', () async {
                await channelAfter(x, r);
                if (x.mounted) set(() {});
              }),
          ]),
        ],
        const SizedBox(height: 16),
        SoftButton(label: r.pub ? 'رجوع' : 'أكمل إلى القص والنشر', icon: r.pub ? null : CupertinoIcons.scissors, onTap: () => Navigator.pop(x)),
      ];
    });

/// A kept broadcast: its sound as a strip that is drawn near and far, cut, moved and joined as films are, or cut by
/// its words. What is heard here is what will be published. Nothing is lost by cutting.
class RecScreen extends StatefulWidget {
  final LiveRec rec;

  /// Straight from the end of the broadcast: how it went is said first.
  final bool fresh;
  const RecScreen(this.rec, {super.key, this.fresh = false});
  @override
  State<RecScreen> createState() => _RecScreenState();
}

class _RecScreenState extends State<RecScreen> with SingleTickerProviderStateMixin {
  late LiveRec r = widget.rec;
  late final _whole = [Piece(r.id, 0, r.full)];
  late Cutting cut = Cutting([
    if (r.keep == null) ..._whole else for (final k in r.keep!) Piece(k.$3.isEmpty ? r.id : k.$3, k.$1, k.$2),
  ], _whole);

  final _files = <String, String>{}; // each recording on the phone
  final _waves = <String, List<int>>{};
  final _words = <String, List<Word>>{};
  final _lines = <String, List>{};
  double _load = 0, _pos = 0, _zoom = 0; // points in each second
  bool _failed = false, _busy = false, _changed = false, _textBusy = false;
  int _tab = 0, _hint = -1;
  int? _sel; // the chosen piece
  (int, int)? _pick; // the chosen words, first and last
  String _job = '';
  StreamSubscription? _s1;
  Timer? _poll, _tick;

  AudioItem get _item => AudioItem(r.title, 'cut:${r.id}', by: 'تحرير التسجيل');
  AudioCenter get _a => AudioCenter.instance;
  bool get _mine => _a.current?.url == 'cut:${r.id}';
  bool get _playing => _mine && _a.playing;
  LiveRec _recOf(String id) => id == r.id ? r : Live.I.recs.firstWhere((x) => x.id == id, orElse: () => r);

  @override
  void initState() {
    super.initState();
    AudioCenter.ownPage(true);
    _job = r.job;
    _open();
    if (widget.fresh) WidgetsBinding.instance.addPostFrameCallback((_) => _sum());
    _s1 = _a.player.positionStream.listen((_) => _follow());
    // the strip runs evenly while playing
    _tick = Timer.periodic(const Duration(milliseconds: 50), (_) => _playing ? _follow() : null);
    SharedPreferences.getInstance().then((p) => mounted && p.safeBool('cutHints') != true ? setState(() => _hint = 0) : null);
  }

  void _follow() {
    if (!mounted || !_playing) return;
    final i = _a.player.currentIndex ?? 0;
    if (i >= cut.pieces.length) return;
    final t = cut.startOf(i) + _a.player.position.inMilliseconds / 1000;
    if ((t - _pos).abs() > .005) setState(() => _pos = t.clamp(0, cut.length));
  }

  @override
  void dispose() {
    _s1?.cancel();
    _poll?.cancel();
    _tick?.cancel();
    if (_mine) _a.close();
    AudioCenter.ownPage(false);
    super.dispose();
  }

  Future<void> _open() async {
    setState(() {
      _failed = false;
      _load = 0;
    });
    unawaited(_a.close());
    unawaited(_readWords(r));
    for (final id in {for (final p in cut.pieces) p.rec, r.id}) {
      if (!await _bring(_recOf(id))) return;
    }
  }

  Future<bool> _bring(LiveRec x) async {
    if (_files.containsKey(x.id)) return true;
    final f = await fetchFile(x.fullUrl, x.id, (v) => mounted ? setState(() => _load = v * .9) : null);
    if (!mounted) return false;
    if (f == null) {
      setState(() => _failed = true);
      return false;
    }
    setState(() {
      _files[x.id] = f;
      _load = .92;
    });
    final w = await readWave(f, x.id);
    if (!mounted) return false;
    setState(() {
      if (w != null && w.length > 10) {
        // a far or quiet voice is drawn as tall as a near one
        final top = ([...w]..sort())[(w.length * .985).floor()].clamp(30, 1000);
        _waves[x.id] = [for (final v in w) (v * 1000 ~/ top).clamp(0, 1000)];
      }
      _load = 1;
    });
    return true;
  }

  // ---- hearing

  bool _dirty = true;
  Future<void> _play() async {
    if (_playing) return _a.toggle();
    if (_files.isEmpty) return;
    if (_pos > cut.length - .08) _pos = 0;
    final (i, x) = cut.at(_pos);
    if (_mine && !_dirty) {
      await _a.player.seek(Duration(milliseconds: (x * 1000).round()), index: i);
      return _a.toggle();
    }
    _dirty = false;
    Duration d(double s) => Duration(milliseconds: (s * 1000).round());
    try {
      await _a.playCut(_item, [for (final p in cut.pieces) (_files[p.rec]!, d(p.a), d(p.b))], piece: i, at: d(x));
    } catch (_) {
      if (mounted) toast(context, 'تعذّر التشغيل', bad: true);
    }
  }

  Future<void> _seek(double t, {bool feel = false}) async {
    if (_playing) await _a.player.pause();
    setState(() => _pos = t.clamp(0, cut.length));
    if (feel) unawaited(HapticFeedback.selectionClick());
  }

  // ---- cutting

  void _did(bool ok, [String? why]) {
    if (!ok) {
      if (why != null) toast(context, why, bad: true);
      return;
    }
    HapticFeedback.mediumImpact();
    if (_playing) _a.player.pause();
    setState(() {
      _dirty = true;
      _changed = true;
      _sel = null;
      _pick = null;
      _pos = _pos.clamp(0, cut.length);
      _flow = null;
    });
  }

  Future<void> _quiet() async {
    final g = cut.silences(_waves);
    if (g.isEmpty) return toast(context, 'لا سكتات طويلة في التسجيل');
    final total = g.fold<double>(0, (a, x) => a + x.$2 - x.$1);
    if (await confirm(context, 'قص السكتات', '${g.length} سكتة طويلة، مجموعها ${span(total)}. يبقى موضع كل واحدة منها نَفَس قصير، ويمكنك التراجع.', yes: 'قصّها')) _did(cut.removeAll(g));
  }

  Future<void> _join() async {
    final l = [for (final x in Live.I.recs) if (x.id != r.id) x];
    if (l.isEmpty) return toast(context, 'لا تسجيل آخر لتضيفه');
    final x = await riseSheet<LiveRec>(context, 'أضف تسجيلًا آخر', line: 'يوضع في آخر هذا التسجيل، ثم تنقله حيث شئت', (c, _) => [
          RowsCard(margin: EdgeInsets.zero, children: [for (final y in l.take(40)) sheetRow(c, CupertinoIcons.waveform, y.title, '${liveDay(y.at)} · ${span(y.full)}', () => Navigator.pop(c, y))]),
        ]);
    if (x == null || !await _bring(x)) return;
    unawaited(_readWords(x));
    if (mounted) _did(cut.add(Piece(x.id, 0, x.full)));
  }

  // ---- the words

  Future<void> _readWords(LiveRec x) async {
    if (x.key.isEmpty) return;
    if (mounted && x.id == r.id) setState(() => _textBusy = true);
    try {
      final j = await x.text(whole: true), l = j['l'] as List? ?? const [];
      final w = <Word>[];
      for (final (n, row) in l.indexed) {
        final parts = '${row[2]}'.split(' '), at = [for (final t in row[3] as List) (t as num).toDouble()];
        for (var i = 0; i < parts.length && i < at.length; i++) {
          w.add(Word(parts[i], at[i], i + 1 < at.length ? at[i + 1] : (row[1] as num).toDouble(), n, i));
        }
      }
      if (!mounted) return;
      setState(() {
        _words[x.id] = w;
        _lines[x.id] = l;
        _flow = null;
        if (x.id == r.id) _job = '${j['job'] ?? ''}';
      });
    } catch (_) {}
    if (mounted && x.id == r.id) setState(() => _textBusy = false);
    if (_job == 'write' && x.id == r.id && mounted) {
      _poll?.cancel();
      _poll = Timer(const Duration(seconds: 12), () => mounted ? _readWords(r) : null);
    }
  }

  List<(Word, double, double)>? _flow; // the words that are heard now, with their times after the cutting
  List<(Word, double, double)> get flow {
    if (_flow != null) return _flow!;
    final out = <(Word, double, double)>[];
    var s = 0.0;
    for (final p in cut.pieces) {
      for (final w in _words[p.rec] ?? const <Word>[]) {
        final mid = (w.at + w.end) / 2;
        if (mid < p.a || mid >= p.b) continue;
        out.add((w, s + math.max(0, w.at - p.a), s + math.min(p.len, w.end - p.a)));
      }
      s += p.len;
    }
    return _flow = out;
  }

  Future<void> _fixLine(Word w) async {
    final l = _lines[r.id];
    if (l == null || w.line >= l.length) return;
    final n = await askText(context, 'صحّح السطر', initial: '${l[w.line][2]}', lines: 6);
    if (n == null || n.trim().isEmpty || n.trim() == '${l[w.line][2]}') return;
    final e = await Live.I.edit(r.id, {'lines': [[w.line, n.trim()]]});
    if (!mounted) return;
    toast(context, e ?? 'صُحّح', bad: e != null);
    if (e == null) await _readWords(r);
  }

  // ---- keeping and publishing

  Future<bool> _save({bool? pub, String? title, String? series, String? who, bool? tele}) async {
    setState(() => _busy = true);
    final e = await Live.I.edit(r.id, {
      if (_changed) 'keep': cut.toKeep(r.id),
      if (pub != null) 'pub': pub,
      if (title != null) 'title': title,
      if (series != null) 'series': series,
      if (who != null) 'who': who,
      if (tele != null) 'tele': tele,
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

  Future<void> _publish() async {
    var series = r.series, tele = true;
    final name = TextEditingController(text: r.title), who = TextEditingController(text: r.who);
    final ok = await riseSheet<bool>(context, r.pub ? 'بيانات التسجيل' : 'انشره للناس', line: 'المدة بعد القص ${clockOf(cut.length)}', (x, set) => [
          TextField(controller: name, decoration: const InputDecoration(labelText: 'العنوان')),
          const SizedBox(height: 10),
          TextField(controller: who, decoration: const InputDecoration(labelText: 'المتكلم', hintText: 'اتركه فارغًا إن كان الشيخ')),
          const SizedBox(height: 14),
          Text('السلسلة', style: _t(14.5, FontWeight.w700, inkOf(x))),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final s in {'', ...Live.I.series.take(10), if (series.isNotEmpty) series}) Pills<String>(values: [s], selected: series, label: (s) => s.isEmpty ? 'بلا سلسلة' : s, onChanged: (v) => set(() => series = v)),
            Pills<String>(
                values: const ['+'],
                selected: '',
                label: (_) => 'سلسلة جديدة',
                onChanged: (_) async {
                  final n = await askText(x, 'سلسلة جديدة', hint: 'مثل: خطب الجمعة');
                  if (n != null && n.trim().isNotEmpty) set(() => series = n.trim());
                }),
          ]),
          if (!r.tele) ...[
            const SizedBox(height: 12),
            RowsCard(margin: EdgeInsets.zero, indent: 16, children: [
              SwitchListTile(
                  title: Text('أرسله إلى تيليجرام', style: _t(15.5, FontWeight.w700, inkOf(x))),
                  subtitle: Text('إلى قناة الشيخ، ثم إلى قناة التسجيلات ومعه تفريغه', style: _t(12.6, FontWeight.w500, mutedOf(x), 1.6)),
                  value: tele,
                  onChanged: (v) => set(() => tele = v)),
            ]),
          ],
          const SizedBox(height: 18),
          SoftButton(label: r.pub ? 'احفظ' : 'انشر', icon: r.pub ? CupertinoIcons.checkmark_alt : CupertinoIcons.paperplane_fill, onTap: () => Navigator.pop(x, true)),
        ]);
    if (ok == true) await _save(pub: r.pub ? null : true, title: name.text.trim(), series: series, who: who.text.trim(), tele: !r.tele && tele ? true : null);
  }

  Future<void> _leave() async {
    if (!_changed) return Navigator.pop(context);
    final what = await riseSheet<String>(context, 'لم تحفظ القص', (x, _) => [
          SoftButton(label: 'احفظ ثم اخرج', onTap: () => Navigator.pop(x, 'save')),
          const SizedBox(height: 10),
          SoftButton(soft: true, label: 'اخرج بلا حفظ', onTap: () => Navigator.pop(x, 'go')),
        ]);
    if (what == 'save' && !await _save()) return;
    if (what != null && mounted) {
      _changed = false;
      Navigator.pop(context);
    }
  }

  static const _hints = [
    ('الشريط', 'اسحبه يمينًا ويسارًا لتنتقل، وباعد بين إصبعيك لتقترب حتى ترى الكلمة وجزء الثانية. الخط الذي في الوسط هو موضع القص.'),
    ('القص', '«قسّم» يقطع عند الخط. ثم اضغط على المقطع الذي لا تريده واختر «احذف»، أو انقله قبل أو بعد. و«تراجع» يعيد كل شيء.'),
    ('القص بالكلام', 'في «الكلام» اضغط أول كلمة ثم آخر كلمة، ثم «احذف»، فتُقصّ من الصوت كما قيلت.'),
  ];

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: !_changed,
        onPopInvokedWithResult: (did, _) {
          if (!did) _leave();
        },
        child: ListenableBuilder(
          listenable: _a,
          builder: (context, _) {
            final tone = accentOf(context), soft = mutedOf(context);
            return Scaffold(
              appBar: AppBar(title: Text(r.title, maxLines: 1, overflow: TextOverflow.ellipsis), actions: [TopAction(CupertinoIcons.ellipsis, tip: 'المزيد', onTap: _more)]),
              body: SafeArea(
                child: Column(children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 2, 16, 8),
                    child: LensTabs(items: const ['الصوت', 'الكلام'], selected: _tab, onChanged: (i) => setState(() => _tab = i), height: 40),
                  ),
                  if (_hint >= 0 && _hint < _hints.length) _teach(context),
                  _strip(context),
                  Expanded(child: _tab == 0 ? _tools(context) : _text(context)),
                  _foot(context, tone, soft),
                ]),
              ),
            );
          },
        ),
      );

  Widget _teach(BuildContext context) => SoftCard(
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        tint: accentOf(context),
        padding: const EdgeInsets.fromLTRB(16, 11, 10, 4),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(_hints[_hint].$1, style: _t(15, FontWeight.w800, inkOf(context))),
          Text(_hints[_hint].$2, style: _t(13.4, FontWeight.w500, inkOf(context), 1.7)),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: TextButton(
                onPressed: () {
                  setState(() => _hint++);
                  if (_hint >= _hints.length) SharedPreferences.getInstance().then((p) => p.setBool('cutHints', true));
                },
                child: Text(_hint < _hints.length - 1 ? 'التالي' : 'فهمت', style: _t(13.8, FontWeight.w800, accentOf(context)))),
          ),
        ]),
      );

  /// The strip of the sound: it moves under a line that stands in the middle.
  Widget _strip(BuildContext context) {
    final tone = accentOf(context), soft = mutedOf(context);
    return SoftCard(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      padding: const EdgeInsets.fromLTRB(0, 10, 0, 10),
      child: Column(children: [
        Text(fineClock(_pos), textDirection: TextDirection.ltr, style: _t(27, FontWeight.w800, inkOf(context), 1.25).copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
        Text(cut.isWhole ? 'المدة ${clockOf(cut.length)}' : 'المدة بعد القص ${clockOf(cut.length)} من ${clockOf(r.full)}', style: _t(12.6, FontWeight.w600, soft)),
        const SizedBox(height: 8),
        if (_failed)
          Padding(
              padding: const EdgeInsets.symmetric(horizontal: 50, vertical: 18),
              child: SoftButton(soft: true, height: 46, label: 'تعذّر تنزيل التسجيل، أعد المحاولة', onTap: _open))
        else
          LayoutBuilder(builder: (context, box) {
            final w = box.maxWidth, least = w * .86 / math.max(cut.length, .5);
            if (_zoom == 0) _zoom = math.max(least, w / 40);
            final z = _zoom.clamp(least, 420.0);
            return Directionality(
              textDirection: TextDirection.ltr,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onScaleStart: (_) => _from = z,
                onScaleUpdate: (d) {
                  if (d.pointerCount > 1) {
                    setState(() => _zoom = (_from * d.scale).clamp(least, 420.0));
                  } else {
                    _seek(_pos - d.focalPointDelta.dx / z);
                  }
                },
                onTapUp: (d) {
                  final t = _pos + (d.localPosition.dx - w / 2) / z;
                  if (t < 0 || t > cut.length) return setState(() => _sel = null);
                  final i = cut.at(t).$1;
                  HapticFeedback.selectionClick();
                  setState(() => _sel = _sel == i ? null : i);
                },
                child: ClipRect(
                  child: CustomPaint(
                    size: Size(w, 118),
                    painter: _StripPainter(cut.pieces, _waves, _pos, z, _sel, [for (final p in cut.pieces) p.rec == r.id ? r.marks : _recOf(p.rec).marks], tone, soft, inkOf(context), Pal.card(context),
                        _pick == null ? null : (flow[_pick!.$1].$2, flow[_pick!.$2].$3)),
                  ),
                ),
              ),
            );
          }),
        if (_load < 1 && !_failed)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
            child: Column(children: [ProgressLine(_load, height: 4), const SizedBox(height: 5), Text(_load < .9 && !kIsWeb ? 'يُنزَّل التسجيل إلى هاتفك ليكون القص سريعًا…' : 'تُقرأ موجة الصوت…', style: _t(12.2, FontWeight.w600, soft))]),
          ),
        const SizedBox(height: 10),
        Directionality(
          textDirection: TextDirection.ltr,
          child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
            _nudge(context, '−1', -1),
            _nudge(context, '−0.05', -.05),
            GestureDetector(
              onTap: _play,
              child: liveRound(context, _playing ? CupertinoIcons.pause_fill : CupertinoIcons.play_fill, size: 60, filled: true),
            ),
            _nudge(context, '+0.05', .05),
            _nudge(context, '+1', 1),
          ]),
        ),
      ]),
    );
  }

  double _from = 0;
  Widget _nudge(BuildContext context, String t, double by) => Pulse(
        child: GestureDetector(
          onTap: () => _seek(_pos + by, feel: true),
          child: Container(
            width: 58,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: accentOf(context).withValues(alpha: .10), borderRadius: BorderRadius.circular(16)),
            child: Text(t, style: _t(14, FontWeight.w800, accentOf(context), 1.3)),
          ),
        ),
      );

  Widget _tool(BuildContext context, IconData i, String t, VoidCallback? f, [Color? c]) => Opacity(
        opacity: f == null ? .35 : 1,
        child: Pulse(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: f,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Container(
                width: 50,
                height: 50,
                decoration: BoxDecoration(color: (c ?? accentOf(context)).withValues(alpha: .12), borderRadius: BorderRadius.circular(17)),
                child: Icon(i, size: 23, color: c ?? accentOf(context)),
              ),
              const SizedBox(height: 5),
              Text(t, textAlign: TextAlign.center, maxLines: 2, style: _t(12, FontWeight.w700, inkOf(context), 1.35)),
            ]),
          ),
        ),
      );

  Widget _tools(BuildContext context) {
    final i = _sel, n = cut.pieces.length, marks = _marksNow;
    final rows = [
      [
        _tool(context, CupertinoIcons.scissors, 'قسّم', () => _did(cut.split(_pos), 'قف بالخط داخل المقطع')),
        _tool(context, CupertinoIcons.trash, 'احذف المقطع', i == null || n < 2 ? null : () => _did(cut.drop(i)), kRed),
        _tool(context, CupertinoIcons.arrow_right_to_line, 'البداية هنا', _pos < .05 ? null : () => _did(cut.remove(0, _pos)), const Color(0xFF34C759)),
        _tool(context, CupertinoIcons.arrow_left_to_line, 'النهاية هنا', _pos < .05 || _pos > cut.length - .05 ? null : () => _did(cut.remove(_pos, cut.length)), const Color(0xFF007AFF)),
      ],
      [
        _tool(context, CupertinoIcons.arrow_uturn_right, 'تراجع', cut.canUndo ? () { cut.undo(); _did(true); } : null),
        _tool(context, CupertinoIcons.arrow_uturn_left, 'أعد', cut.canRedo ? () { cut.redo(); _did(true); } : null),
        _tool(context, CupertinoIcons.arrow_right, 'قدّمه', i == null || i == 0 ? null : () { final ok = cut.move(i, -1); _did(ok); setState(() => _sel = i - 1); }, const Color(0xFF5E5CE6)),
        _tool(context, CupertinoIcons.arrow_left, 'أخّره', i == null || i >= n - 1 ? null : () { final ok = cut.move(i, 1); _did(ok); setState(() => _sel = i + 1); }, const Color(0xFF5E5CE6)),
      ],
      [
        _tool(context, CupertinoIcons.waveform, 'قص السكتات', _waves.isEmpty ? null : _quiet, const Color(0xFFFF9500)),
        _tool(context, CupertinoIcons.plus, 'أضف تسجيلًا', _join, const Color(0xFF34C759)),
        _tool(context, CupertinoIcons.flag_fill, marks.isEmpty ? 'لا علامات' : 'العلامة التالية', marks.isEmpty ? null : () => _seek(marks.firstWhere((m) => m > _pos + .05, orElse: () => marks.first), feel: true)),
        _tool(context, CupertinoIcons.arrow_counterclockwise, 'أرجعه كاملًا', cut.isWhole ? null : () => _did(cut.reset())),
      ],
    ];
    return ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 8), children: [
      Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Text(i == null ? (n > 1 ? 'اضغط على مقطع لتختاره' : 'قف بالخط على الموضع ثم «قسّم»') : 'المقطع ${i + 1} من $n · ${clockOf(cut.pieces[i].len)}', textAlign: TextAlign.center, style: _t(13, FontWeight.w600, mutedOf(context))),
      ),
      for (final row in rows) Padding(padding: const EdgeInsets.only(bottom: 12), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [for (final x in row) Expanded(child: x)])),
    ]);
  }

  /// The moments he marked while speaking, where they stand now.
  List<double> get _marksNow {
    final out = <double>[];
    var s = 0.0;
    for (final p in cut.pieces) {
      for (final m in _recOf(p.rec).marks) {
        if (m >= p.a && m < p.b) out.add(s + m - p.a);
      }
      s += p.len;
    }
    return out;
  }

  Widget _text(BuildContext context) {
    final tone = accentOf(context), soft = mutedOf(context), f = flow;
    if (f.isEmpty) {
      final wait = _job == 'write' || _textBusy;
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 34),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (wait) const Center(child: CircularProgressIndicator()),
            const SizedBox(height: 14),
            Text(wait ? 'يُكتب الكلام الآن، ويظهر هنا وحده.\nالدرس الذي مدته ساعة يحتاج نحو عشر دقائق.' : 'لم يُكتب كلام هذا التسجيل بعد', textAlign: TextAlign.center, style: _t(14, FontWeight.w600, soft, 1.8)),
            if (!wait) ...[
              const SizedBox(height: 14),
              SoftButton(
                  label: 'اكتب الكلام',
                  icon: CupertinoIcons.text_alignright,
                  onTap: () async {
                    final e = await Live.I.edit(r.id, {'write': true});
                    if (!context.mounted) return;
                    if (e != null) return toast(context, e, bad: true);
                    setState(() => _job = 'write');
                    unawaited(_readWords(r));
                  }),
            ],
          ]),
        ),
      );
    }
    final groups = <List<int>>[];
    for (var i = 0; i < f.length; i++) {
      if (groups.isEmpty || f[i].$1.line != f[groups.last.last].$1.line || f[i].$2 - f[groups.last.last].$3 > 3) {
        groups.add([i]);
      } else {
        groups.last.add(i);
      }
    }
    // lines are gathered into paragraphs of a comfortable size
    final paras = <List<int>>[];
    var size = 0;
    for (final g in groups) {
      if (paras.isEmpty || size > 34) {
        paras.add([...g]);
        size = g.length;
      } else {
        paras.last.addAll(g);
        size += g.length;
      }
    }
    final p = _pick;
    return Column(children: [
      Expanded(
        child: ListView.builder(
          padding: const EdgeInsets.fromLTRB(18, 2, 18, 10),
          itemCount: paras.length + 1,
          itemBuilder: (context, n) => n == paras.length
              ? Padding(padding: const EdgeInsets.symmetric(vertical: 10), child: Text(_aiNote, textAlign: TextAlign.center, style: _t(12.2, FontWeight.w600, soft)))
              : _Para(
                  words: [for (final i in paras[n]) (i, f[i].$1.text)],
                  now: _nowIn(f, paras[n]),
                  pick: p,
                  time: clockOf(f[paras[n].first].$2),
                  onWord: (i) {
                    HapticFeedback.selectionClick();
                    setState(() {
                      if (_pick == null) {
                        _pick = (i, i);
                      } else if (_pick!.$1 == _pick!.$2 && i != _pick!.$1) {
                        _pick = i < _pick!.$1 ? (i, _pick!.$1) : (_pick!.$1, i);
                      } else {
                        _pick = (i, i);
                      }
                    });
                    _seek(f[_pick!.$1].$2);
                  },
                ),
        ),
      ),
      if (p != null && p.$2 < f.length)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
          child: Row(children: [
            Expanded(
              child: SoftButton(
                  height: 46,
                  color: kRed,
                  icon: CupertinoIcons.scissors,
                  label: p.$1 == p.$2 ? 'احذف «${f[p.$1].$1.text}»' : 'احذف ${p.$2 - p.$1 + 1} كلمة',
                  onTap: () {
                    // up to the next word, so that no broken breath is left behind
                    final end = p.$2 + 1 < f.length && f[p.$2 + 1].$2 - f[p.$2].$3 < .6 ? f[p.$2 + 1].$2 : f[p.$2].$3;
                    _pos = f[p.$1].$2;
                    _did(cut.remove(f[p.$1].$2, end), 'لا يمكن حذف التسجيل كله');
                  }),
            ),
            const SizedBox(width: 8),
            if (p.$1 == p.$2) ...[GlassButton(CupertinoIcons.pencil, size: 44, tip: 'صحّح السطر', color: tone, onTap: () => _fixLine(f[p.$1].$1)), const SizedBox(width: 8)],
            GlassButton(CupertinoIcons.xmark, size: 44, tip: 'ألغِ التحديد', onTap: () => setState(() => _pick = null)),
          ]),
        ),
    ]);
  }

  int _nowIn(List<(Word, double, double)> f, List<int> ids) {
    if (_pos < f[ids.first].$2 || _pos >= f[ids.last].$3) return -1;
    var at = ids.first;
    for (final i in ids) {
      if (f[i].$2 <= _pos) at = i;
    }
    return at;
  }

  Widget _foot(BuildContext context, Color tone, Color soft) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
        child: _busy
            ? const SizedBox(height: 52, child: Center(child: CircularProgressIndicator()))
            : Row(children: [
                if (_changed) ...[Expanded(child: SoftButton(soft: !r.pub, height: 52, label: 'احفظ القص', onTap: _save)), const SizedBox(width: 10)],
                if (!r.pub) Expanded(child: SoftButton(height: 52, label: 'انشره للناس', icon: CupertinoIcons.paperplane_fill, onTap: _publish))
                else if (!_changed) Expanded(child: SoftButton(height: 52, soft: true, label: 'منشور للناس', icon: CupertinoIcons.checkmark_alt, onTap: _more)),
              ]),
      );

  /// How the broadcast went, and what is left to do after it.
  Future<void> _sum() async {
    final what = await liveSummary(context, r.id);
    if (!mounted) return;
    setState(() => r = Live.I.recs.firstWhere((x) => x.id == r.id, orElse: () => r));
    if (what == 'del') {
      final e = await Live.I.edit(r.id, {'forever': true});
      if (!mounted) return;
      toast(context, e ?? 'حُذفت التجربة', bad: e != null);
      if (e == null) {
        _changed = false;
        Navigator.pop(context);
      }
    }
  }

  void _more() => riseSheet<void>(context, r.title, line: '${liveDay(r.at)} ${liveHour(r.at)} · ${span(r.full)}', (x, _) {
        void go(VoidCallback f) {
          Navigator.pop(x);
          f();
        }

        return [
          RowsCard(margin: EdgeInsets.zero, children: [
            sheetRow(x, CupertinoIcons.pencil, 'العنوان والسلسلة والمتكلم', r.series.isEmpty ? 'بلا سلسلة' : r.series, () => go(r.pub ? _publish : _rename)),
            if (r.sum != null) sheetRow(x, CupertinoIcons.chart_bar_fill, 'كيف كان البث', r.trial ? 'تجربة لم يرها أحد' : 'الحضور والأسئلة، ومن يسمعه قبل النشر، ورسالة القناة', () => go(_sum)),
            sheetRow(x, CupertinoIcons.play_circle_fill, 'اعرضه كما يراه الناس', 'الصوت مع الكلام والفقرات والتعليقات', () => go(() => pushPage<void>(context, RecPlayScreen(r)))),
            sheetRow(x, CupertinoIcons.text_alignright, 'أعد كتابة الكلام', 'إن كان في التفريغ خطأ كثير', () => go(() async {
                  final e = await Live.I.edit(r.id, {'write': true});
                  if (!mounted) return;
                  if (e == null) setState(() => _job = 'write');
                  toast(context, e ?? 'يُكتب الآن من جديد', bad: e != null);
                  unawaited(_readWords(r));
                })),
            sheetRow(x, CupertinoIcons.question_circle_fill, 'اشرح لي الأزرار', '', () => go(() => setState(() => _hint = 0))),
          ]),
          const SizedBox(height: 12),
          RowsCard(margin: EdgeInsets.zero, children: [
            if (r.pub) sheetRow(x, CupertinoIcons.eye_slash_fill, 'أخفه عن الناس', 'يبقى عندك ولا يراه غيرك', () => go(() => _save(pub: false)), color: const Color(0xFFFF9500)),
            sheetRow(x, CupertinoIcons.trash_fill, 'احذفه', 'يبقى في «المحذوفات» 30 يومًا ثم يزول', () => go(() async {
                  if (!await confirm(context, 'حذف التسجيل', 'ينتقل «${r.title}» إلى المحذوفات، وترجعه متى شئت خلال 30 يومًا.', yes: 'احذف', danger: true)) return;
                  final e = await Live.I.edit(r.id, {'del': true});
                  if (!mounted) return;
                  toast(context, e ?? 'انتقل إلى المحذوفات', bad: e != null);
                  if (e == null) {
                    _changed = false;
                    Navigator.pop(context);
                  }
                }), color: kRed),
          ]),
        ];
      });

  Future<void> _rename() async {
    final n = await askText(context, 'عنوان التسجيل', initial: r.title);
    if (n != null && n.trim().isNotEmpty) await _save(title: n.trim());
  }
}

/// A paragraph of words that can be pressed one by one.
class _Para extends StatefulWidget {
  final List<(int, String)> words;
  final int now;
  final (int, int)? pick;
  final String time;
  final void Function(int) onWord;
  const _Para({required this.words, required this.now, required this.pick, required this.time, required this.onWord});
  @override
  State<_Para> createState() => _ParaState();
}

class _ParaState extends State<_Para> {
  final _taps = <TapGestureRecognizer>[];
  void _clear() {
    for (final t in _taps) {
      t.dispose();
    }
    _taps.clear();
  }

  @override
  void dispose() {
    _clear();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _clear();
    final tone = accentOf(context), ink = inkOf(context), p = widget.pick;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(widget.time, textDirection: TextDirection.ltr, style: _t(11.8, FontWeight.w700, mutedOf(context))),
        Text.rich(TextSpan(children: [
          for (final (i, w) in widget.words)
            TextSpan(
              text: '$w ',
              recognizer: (_taps..add(TapGestureRecognizer()..onTap = () => widget.onWord(i))).last,
              style: _t(17, FontWeight.w500, i == widget.now ? tone : ink, 1.95).copyWith(
                fontWeight: i == widget.now ? FontWeight.w800 : FontWeight.w500,
                backgroundColor: p != null && i >= p.$1 && i <= p.$2 ? kRed.withValues(alpha: .18) : null,
              ),
            ),
        ])),
      ]),
    );
  }
}

/// The strip: each piece a rounded block with the shape of its sound, the line in the middle.
class _StripPainter extends CustomPainter {
  final List<Piece> pieces;
  final Map<String, List<int>> waves;
  final double pos, z;
  final int? sel;
  final List<List<double>> marks;
  final Color tone, soft, ink, card;
  final (double, double)? pick;
  _StripPainter(this.pieces, this.waves, this.pos, this.z, this.sel, this.marks, this.tone, this.soft, this.ink, this.card, this.pick);

  static final _far = <List<int>, List<List<int>>>{}; // the loudest of each ten, and of each hundred, for drawing from afar
  static List<List<int>> _levels(List<int> w) => _far.putIfAbsent(w, () {
        if (_far.length > 6) _far.clear();
        List<int> tens(List<int> l) => [for (var i = 0; i < l.length; i += 10) l.sublist(i, math.min(l.length, i + 10)).reduce(math.max)];
        final a = tens(w);
        return [w, a, tens(a)];
      });

  @override
  void paint(Canvas c, Size s) {
    const top = 20.0, foot = 4.0;
    final mid = s.width / 2, h = s.height - top - foot;
    double x(double t) => mid + (t - pos) * z;
    // the seconds above
    final step = [.05, .1, .25, .5, 1.0, 2.0, 5.0, 10.0, 30.0, 60.0, 300.0, 600.0].firstWhere((v) => v * z > 58, orElse: () => 1800);
    final total = pieces.fold<double>(0, (a, p) => a + p.len);
    for (var t = (math.max(0, pos - mid / z) / step).floor() * step; t <= math.min(total, pos + mid / z); t += step) {
      final tp = TextPainter(text: TextSpan(text: step < 1 ? fineClock(t + .0001) : clockOf(t + .0001), style: _t(9.6, FontWeight.w600, soft, 1.2)), textDirection: TextDirection.ltr)..layout();
      tp.paint(c, Offset(x(t) - tp.width / 2, 2));
    }
    var at = 0.0;
    for (final (i, p) in pieces.indexed) {
      final x0 = x(at), x1 = x(at + p.len);
      at += p.len;
      if (x1 < 0 || x0 > s.width) continue;
      final box = RRect.fromRectAndRadius(Rect.fromLTRB(x0 + .8, top, math.max(x0 + 1.6, x1 - .8), top + h), Radius.circular(math.min(12, (x1 - x0) / 3)));
      c.drawRRect(box, Paint()..color = tone.withValues(alpha: i == sel ? .24 : .10));
      c.save();
      c.clipRRect(box);
      final w = waves[p.rec];
      const bar = 3.6;
      final from = math.max(x0, 0), to = math.min(x1, s.width);
      final paint = Paint()
        ..color = tone
        ..strokeWidth = 2.2
        ..strokeCap = StrokeCap.round;
      // the bars belong to the sound, not to the screen, so they do not flicker while the strip moves
      final per = bar / z;
      for (var k = ((from - x0) / bar).floor(); x0 + k * bar < to; k++) {
        final t0 = p.a + k * per;
        double v = .12;
        if (w != null) {
          final l = _levels(w), lv = per > 2 ? 2 : (per > .2 ? 1 : 0), q = lv == 2 ? 1 : (lv == 1 ? 10 : 100);
          final a = (t0 * q).floor(), b = math.max(a + 1, ((t0 + per) * q).ceil());
          var m = 0;
          for (var j = a; j < b && j < l[lv].length; j++) {
            if (j >= 0 && l[lv][j] > m) m = l[lv][j];
          }
          v = math.pow(m / 1000, .62).toDouble();
        }
        final y = math.max(1.2, v * h * .47), cx = x0 + (k + .5) * bar;
        c.drawLine(Offset(cx, top + h / 2 - y), Offset(cx, top + h / 2 + y), paint..color = tone.withValues(alpha: cx <= mid ? 1 : .55));
      }
      for (final m in marks[i]) {
        if (m < p.a || m >= p.b) continue;
        final mx = x0 + (m - p.a) * z;
        c.drawLine(Offset(mx, top), Offset(mx, top + h), Paint()..color = const Color(0xFFFF9500)..strokeWidth = 1.6);
        c.drawCircle(Offset(mx, top + 7), 4.5, Paint()..color = const Color(0xFFFF9500));
      }
      c.restore();
      if (i == sel) c.drawRRect(box, Paint()..color = tone..style = PaintingStyle.stroke..strokeWidth = 2.2);
    }
    if (pick != null) c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTRB(x(pick!.$1), top, x(pick!.$2), top + h), const Radius.circular(8)), Paint()..color = kRed.withValues(alpha: .26));
    c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(mid - 1.2, top - 5, 2.4, h + 9), const Radius.circular(2)), Paint()..color = ink);
    c.drawCircle(Offset(mid, top - 5), 4.6, Paint()..color = ink);
  }

  @override
  bool shouldRepaint(_StripPainter o) => true;
}

// ------------------------------------------------------------------ as the listeners have it

/// A published broadcast: its sound, its words lit as they are said, its paragraphs, and what was written while it was on.
class RecPlayScreen extends StatefulWidget {
  final LiveRec rec;
  const RecPlayScreen(this.rec, {super.key});
  @override
  State<RecPlayScreen> createState() => _RecPlayScreenState();
}

class _RecPlayScreenState extends State<RecPlayScreen> {
  List _l = const [], _ch = const [], _talk = const [];
  bool _loaded = false;
  int _tab = 0, _now = -1;
  double _pos = 0, _len = 0;
  StreamSubscription? _s;
  final _keys = <int, GlobalKey>{};
  final _scroll = ScrollController();
  DateTime _hand = DateTime(2000); // when he last moved the page himself

  AudioCenter get a => AudioCenter.instance;
  bool get _mine => a.current?.url == widget.rec.url;

  @override
  void initState() {
    super.initState();
    AudioCenter.ownPage(true);
    _len = widget.rec.secs.toDouble();
    _read();
    if (!_mine) WidgetsBinding.instance.addPostFrameCallback((_) => a.play(widget.rec.item));
    _s = a.player.positionStream.listen((p) {
      if (!_mine || !mounted) return;
      final t = p.inMilliseconds / 1000;
      var n = -1;
      for (var i = 0; i < _l.length && (_l[i][0] as num) <= t + .1; i++) {
        n = i;
      }
      final moved = n != _now;
      setState(() {
        _pos = t;
        _now = n;
        final d = a.player.duration;
        if (d != null && d.inSeconds > 1) _len = d.inMilliseconds / 1000;
      });
      if (moved && n >= 0 && _tab == 0 && DateTime.now().difference(_hand).inSeconds > 4) _show(n);
    });
  }

  void _show(int n) {
    final c = _keys[n]?.currentContext;
    if (c != null) Scrollable.ensureVisible(c, alignment: .35, duration: const Duration(milliseconds: 420), curve: Curves.easeOutCubic);
  }

  Future<void> _read() async {
    try {
      final t = await widget.rec.text(), k = await widget.rec.talk();
      if (!mounted) return;
      setState(() {
        _l = t['l'] as List? ?? const [];
        _ch = t['ch'] as List? ?? const [];
        _talk = k['list'] as List? ?? const [];
      });
    } catch (_) {}
    if (mounted) setState(() => _loaded = true);
  }

  @override
  void dispose() {
    _s?.cancel();
    _scroll.dispose();
    AudioCenter.ownPage(false);
    super.dispose();
  }

  Future<void> _go(num t) async {
    HapticFeedback.selectionClick();
    if (!_mine) await a.play(widget.rec.item);
    await a.player.seek(Duration(milliseconds: (t * 1000).round()));
    if (!a.playing) await a.toggle();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: a,
        builder: (context, _) {
          final r = widget.rec, soft = mutedOf(context), on = _mine && a.playing;
          final tabs = ['الكلام', if (_ch.length > 1) 'الفقرات', if (_talk.isNotEmpty) 'التعليقات'];
          final shut = Cloud.instance.isAdmin && !Live.I.recs.any((x) => x.id == r.id && x.chat);
          // the sheikh sees them whether or not he shows them to the people
          final tab = tabs[_tab.clamp(0, tabs.length - 1)];
          return Scaffold(
            appBar: AppBar(title: Text(r.series.isEmpty ? 'بث مسجّل' : r.series), actions: [
              // the recording as it is now, after what the sheikh changed of it
              ListenableBuilder(
                listenable: Live.I,
                builder: (context, _) => RecDots(Live.I.recs.firstWhere((x) => x.id == r.id, orElse: () => r), staff: Cloud.instance.ready && Cloud.instance.isAdmin, top: true),
              ),
            ]),
            body: SafeArea(
              child: Column(children: [
                SoftCard(
                  margin: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                  radius: 28,
                  padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
                  child: Column(children: [
                    Text(r.title, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: _t(18, FontWeight.w800, inkOf(context), 1.45)),
                    Text('${r.who.isEmpty ? 'الشيخ سلمان بن صالح العماد' : r.who} · ${liveDay(r.at)}', style: _t(13, FontWeight.w600, accentOf(context))),
                    Directionality(
                      textDirection: TextDirection.ltr,
                      child: SliderTheme(
                        data: SliderTheme.of(context).copyWith(trackHeight: 4, thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7), overlayShape: const RoundSliderOverlayShape(overlayRadius: 14)),
                        child: Slider(value: _pos.clamp(0, math.max(_len, .1)), max: math.max(_len, .1), onChanged: (v) => a.player.seek(Duration(milliseconds: (v * 1000).round()))),
                      ),
                    ),
                    Directionality(
                      textDirection: TextDirection.ltr,
                      child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                        SizedBox(width: 58, child: Text(clockOf(_pos), style: _t(12.6, FontWeight.w600, soft))),
                        GlassButton(CupertinoIcons.gobackward_15, size: 44, onTap: () => _go(math.max(0, _pos - 15))),
                        GestureDetector(
                            onTap: () => _mine ? a.toggle() : a.play(r.item),
                            child: _mine && a.loading
                                ? const SizedBox(width: 60, height: 60, child: Padding(padding: EdgeInsets.all(15), child: CircularProgressIndicator()))
                                : liveRound(context, on ? CupertinoIcons.pause_fill : CupertinoIcons.play_fill, size: 60, filled: true)),
                        GlassButton(CupertinoIcons.goforward_15, size: 44, onTap: () => _go(_pos + 15)),
                        SizedBox(width: 58, child: Text(clockOf(_len), textAlign: TextAlign.end, style: _t(12.6, FontWeight.w600, soft))),
                      ]),
                    ),
                  ]),
                ),
                if (tabs.length > 1)
                  Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 6), child: LensTabs(items: [for (final t in tabs) t == 'التعليقات' && shut ? 'التعليقات لك وحدك' : t], selected: _tab.clamp(0, tabs.length - 1), onChanged: (i) => setState(() => _tab = i), height: 40)),
                Expanded(
                  child: NotificationListener<ScrollStartNotification>(
                    onNotification: (n) {
                      if (n.dragDetails != null) _hand = DateTime.now();
                      return false;
                    },
                    child: switch (tab) { 'الفقرات' => _heads(context), 'التعليقات' => _said(context), _ => _words(context) },
                  ),
                ),
                if (tab == 'الكلام' && _l.isNotEmpty)
                  InkWell(
                    onTap: () => riseSheet<void>(context, 'عن هذا التفريغ', (x, _) => [
                          Text('استمع الذكاء الاصطناعي إلى الصوت وكتب ما سمع. قد يخطئ في كلمة أو اسم، أو في لفظ آية أو حديث. فلا تنقل منه حتى تسمع الموضع بصوت الشيخ: اضغط على أي سطر فتسمعه.',
                              style: _t(15, FontWeight.w500, inkOf(x), 1.9)),
                          const SizedBox(height: 16),
                          SoftButton(label: 'فهمت', onTap: () => Navigator.pop(x)),
                        ]),
                    child: Padding(padding: const EdgeInsets.fromLTRB(16, 6, 16, 8), child: Text(_aiNote, textAlign: TextAlign.center, style: _t(12, FontWeight.w600, soft))),
                  ),
              ]),
            ),
          );
        },
      );

  Widget _words(BuildContext context) {
    if (_l.isEmpty) return Center(child: _loaded ? Text('لم يُكتب كلام هذا التسجيل بعد', style: _t(14, FontWeight.w500, mutedOf(context))) : const CircularProgressIndicator());
    final tone = accentOf(context);
    return SingleChildScrollView(
      controller: _scroll,
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 30),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (var i = 0; i < _l.length; i++) ...[
          for (final h in _ch)
            if ((h[0] as num) <= (_l[i][0] as num) + .05 && (i == 0 || (h[0] as num) > (_l[i - 1][0] as num) + .05))
              Padding(padding: const EdgeInsets.fromLTRB(0, 16, 0, 6), child: Text('${h[1]}', style: _t(17, FontWeight.w800, tone))),
          InkWell(
            key: _keys.putIfAbsent(i, GlobalKey.new),
            borderRadius: BorderRadius.circular(12),
            onTap: () => _go(_l[i][0] as num),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(color: i == _now && _mine ? tone.withValues(alpha: .12) : null, borderRadius: BorderRadius.circular(12)),
              child: Text('${_l[i][2]}', style: _t(17, i == _now && _mine ? FontWeight.w700 : FontWeight.w500, inkOf(context), 1.85)),
            ),
          ),
        ],
      ]),
    );
  }

  Widget _heads(BuildContext context) => ListView(padding: const EdgeInsets.fromLTRB(0, 4, 0, 20), children: [
        RowsCard(indent: 74, children: [
          for (final (i, h) in _ch.indexed)
            InkWell(
              onTap: () => _go(h[0] as num),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                child: Row(children: [
                  SizedBox(width: 48, child: Text(clockOf(h[0] as num), textDirection: TextDirection.ltr, style: _t(13, FontWeight.w700, accentOf(context)))),
                  const SizedBox(width: 12),
                  Expanded(
                      child: Text('${h[1]}',
                          style: _t(15.5, _mine && _pos >= (h[0] as num) && (i + 1 == _ch.length || _pos < (_ch[i + 1][0] as num)) ? FontWeight.w800 : FontWeight.w600, inkOf(context)))),
                ]),
              ),
            ),
        ]),
      ]);

  /// What was written comes back at the moment it was written.
  Widget _said(BuildContext context) {
    final now = [for (final m in _talk) if (!_mine || (m['off'] as num) <= _pos + .3) m].reversed.toList();
    if (now.isEmpty) return Center(child: Text('تظهر التعليقات في مواضعها مع الصوت', style: _t(14, FontWeight.w500, mutedOf(context))));
    return ListView.builder(
      reverse: true,
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      itemCount: now.length,
      itemBuilder: (context, i) {
        final m = now[i] as Map, sheikh = m['sheikh'] == 1, tone = accentOf(context);
        return Align(
          alignment: AlignmentDirectional.centerStart,
          child: GestureDetector(
            onTap: () => _go((m['done'] ?? m['off']) as num),
            child: Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 9),
              decoration: BoxDecoration(color: sheikh ? Color.alphaBlend(tone.withValues(alpha: .11), Pal.card(context)) : Pal.card(context), borderRadius: BorderRadius.circular(20)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${sheikh ? 'الشيخ' : m['name']} · ${clockOf(m['off'] as num)}', style: _t(12.2, FontWeight.w700, tone, 1.4)),
                Text('${m['text']}', style: _t(15, FontWeight.w500, inkOf(context), 1.55)),
                if (m['done'] != null) Text('الجواب عند ${clockOf(m['done'] as num)}', style: _t(12.2, FontWeight.w700, const Color(0xFF34C759))),
              ]),
            ),
          ),
        );
      },
    );
  }
}
