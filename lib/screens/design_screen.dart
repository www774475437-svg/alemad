import 'dart:async';
import 'dart:convert';

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart' hide Icon;
import 'package:flutter/services.dart';

import '../services/design.dart';
import '../theme.dart';
import '../ui/board.dart';
import '../ui/kit.dart';
import '../ui/sf.dart';
import 'live_room.dart' show riseSheet;

TextStyle _t(double size, FontWeight w, Color c, [double h = 1.5]) => TextStyle(fontFamily: kUiFont, fontSize: size, fontWeight: w, color: c, height: h);

/// The colours at hand; any other is mixed by him.
const _colors = [
  0xFF007AFF, 0xFF32ADE6, 0xFF30B0C7, 0xFF34C759, 0xFF2E8B63, 0xFFFFB300, 0xFFFF9500, 0xFFFF6B4A, //
  0xFFFF3B30, 0xFFFF2D55, 0xFFAF52DE, 0xFF5856D6, 0xFFA2845E, 0xFF8B5A27, 0xFF8E8E93, 0xFF1E3A5F,
];

/// «تحرير التصميم»: the sheikh arranges the app as he likes. Nothing reaches the people until he saves,
/// and every step can be taken back, and taken again.
class DesignScreen extends StatefulWidget {
  final String page;
  const DesignScreen({super.key, this.page = 'home'});
  @override
  State<DesignScreen> createState() => _DesignScreenState();
}

class _DesignScreenState extends State<DesignScreen> {
  late Plan _p = Design.I.plan.clone();
  late String _page = widget.page, _saved = _now;
  final _back = <String>[], _on = <String>[];
  int _part = 0;
  String? _sel, _held;
  Offset _finger = Offset.zero, _start = Offset.zero, _origin = Offset.zero;
  List<Rect> _rects = const [];
  String? _over;
  bool _busy = false, _toOwn = false;

  String get _now => jsonEncode(_p.toMap());
  bool get _changed => _now != _saved || _toOwn;
  List<Btn> get _items => _p.boards[_page]!;
  int get _at => _items.indexWhere((b) => b.id == _sel);

  /// Keeps how it stood, then changes it.
  void _do(VoidCallback change) {
    final was = _now;
    setState(() {
      change();
      if (_now != was) {
        _back.add(was);
        _on.clear();
        _toOwn = false;
      }
    });
  }

  void _step(List<String> from, List<String> to) {
    if (from.isEmpty) return;
    HapticFeedback.selectionClick();
    setState(() {
      to.add(_now);
      _p = Plan.of(jsonDecode(from.removeLast()) as Map);
      _toOwn = false;
      if (_at < 0) _sel = null;
    });
  }

  void _set(Btn Function(Btn b) f) => _do(() {
        final i = _at;
        if (i >= 0) _items[i] = f(_items[i]);
      });

  Future<void> _save() async {
    setState(() => _busy = true);
    final e = await Design.I.put(_toOwn ? null : _p);
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (e == null) {
        _saved = _now;
        _toOwn = false;
      }
    });
    toast(context, e ?? 'حُفظ، ويراه الجميع الآن', bad: e != null);
  }

  Future<void> _leave() async {
    if (!_changed || await confirm(context, 'لم تحفظ ما غيّرته', 'إن خرجت الآن ذهب ما غيّرته، وبقي التطبيق كما كان.', yes: 'اخرج بلا حفظ', danger: true)) {
      _saved = _now;
      _toOwn = false;
      if (mounted) Navigator.of(context).pop();
    }
  }

  // ------------------------------------------------------------ moving with the finger

  void _hold(int i, Offset at) {
    HapticFeedback.mediumImpact();
    setState(() {
      _held = _sel = _items[i].id;
      _before = _now;
      _finger = at;
      _over = null;
    });
  }

  String _before = '';
  void _drag(Offset at) {
    setState(() => _finger = at);
    final over = _rects.indexWhere((r) => r.contains(at));
    if (over < 0 || over >= _items.length) {
      _over = null;
      return;
    }
    final id = _items[over].id;
    // one that was just passed is not passed again until the finger leaves it, or large ones would jump back and forth
    if (id == _held || id == _over) return;
    _over = id;
    HapticFeedback.selectionClick();
    setState(() {
      final b = _items.removeAt(_items.indexWhere((x) => x.id == _held));
      _items.insert(over, b);
    });
  }

  void _drop() => setState(() {
        if (_now != _before) {
          _back.add(_before);
          _on.clear();
          _toOwn = false;
        }
        _held = null;
      });

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: !_changed,
        onPopInvokedWithResult: (did, _) {
          if (!did) _leave();
        },
        child: Scaffold(
          appBar: AppBar(title: const Text('تحرير التصميم'), actions: [
            _arrow(CupertinoIcons.arrow_uturn_right, 'خطوة إلى الخلف', _back, _on),
            _arrow(CupertinoIcons.arrow_uturn_left, 'خطوة إلى الأمام', _on, _back),
            const SizedBox(width: 6),
          ]),
          body: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: LensTabs(items: const ['الأزرار', 'صفوف الرئيسية', 'الشريط السفلي'], selected: _part, onChanged: (i) => setState(() => _part = i)),
            ),
            Expanded(
              child: ListView(padding: const EdgeInsets.only(bottom: 24), children: switch (_part) {
                0 => _buttons(context),
                1 => _list(context, 'اسحب الصف من طرفه إلى مكانه، واضغط العين لتخفيه أو تظهره.', _p.rows, _p.rowsOff, Plan.rowNames, const {}),
                _ => _list(context, 'رتّب أزرار الشريط الذي في أسفل التطبيق. وما أخفيته تستطيع أن تجعله زرًّا في أي صفحة.', _p.bar, _p.barOff, Plan.barNames, Plan.barFixed, head: true),
              }),
            ),
            _foot(context),
          ]),
        ),
      );

  Widget _arrow(IconData i, String tip, List<String> from, List<String> to) => IconButton(
        tooltip: tip,
        style: IconButton.styleFrom(backgroundColor: Colors.transparent),
        onPressed: from.isEmpty ? null : () => _step(from, to),
        icon: Icon(i, size: 23, color: from.isEmpty ? mutedOf(context).withValues(alpha: .4) : accentOf(context)),
      );

  Widget _foot(BuildContext context) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
          child: Row(children: [
            Expanded(
              child: SoftButton(
                  soft: true,
                  label: 'التصميم الأصلي',
                  onTap: _busy
                      ? null
                      : () async {
                          if (!await confirm(context, 'ترجع إلى التصميم الأصلي؟', 'يرجع كل شيء كما جاء مع التطبيق، ولا يراه الناس حتى تحفظ.', yes: 'أرجعه')) return;
                          _do(() => _p = Plan.of(const {}));
                          setState(() {
                            _toOwn = true;
                            _sel = null;
                          });
                        }),
            ),
            const SizedBox(width: 10),
            Expanded(child: SoftButton(label: _busy ? 'يُحفظ…' : 'احفظ للجميع', icon: CupertinoIcons.checkmark_alt, onTap: _busy || !_changed ? null : _save)),
          ]),
        ),
      );

  // ------------------------------------------------------------ the buttons

  List<Widget> _buttons(BuildContext context) {
    final items = _items, home = _page == 'home', i = _at;
    final out = [for (final id in kinds.keys) if (!items.any((b) => b.id == id)) id];
    return [
      Pills<String>(
          scroll: true,
          values: Plan.pages.keys.toList(),
          selected: _page,
          label: (p) => Plan.pages[p]!,
          onChanged: (p) => setState(() {
                _page = p;
                _sel = null;
              })),
      Sheet(
        margin: const EdgeInsets.fromLTRB(16, 10, 16, 0),
        padding: EdgeInsets.fromLTRB(6, home ? 16 : 15, 6, home ? 8 : 4),
        child: items.isEmpty
            ? Padding(padding: const EdgeInsets.all(18), child: Text('لا أزرار هنا، فأضف ما تريد مما تحت.', textAlign: TextAlign.center, style: _t(14, FontWeight.w600, mutedOf(context))))
            : Stack(clipBehavior: Clip.none, children: [
                BoardGrid(
                  items: items,
                  home: home,
                  placed: (r) => _rects = r,
                  builder: (context, k, icon) => _cell(context, k, icon),
                ),
                if (_held != null && items.any((b) => b.id == _held)) _floating(context, home),
              ]),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(24, 9, 24, 0),
        child: Text(i < 0 ? 'اضغط زرًّا لتعدّله، أو اضغط عليه مطوّلًا واسحبه إلى مكانه.' : 'تعدّل الآن «${nameOf(items[i])}»', textAlign: TextAlign.center, style: _t(13.2, FontWeight.w600, i < 0 ? mutedOf(context) : accentOf(context), 1.6)),
      ),
      if (i >= 0) ..._tools(context, items[i], i),
      GroupHead('أضف زرًّا إلى «${Plan.pages[_page]}»'),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Wrap(spacing: 8, runSpacing: 9, children: [
          for (final id in out)
            Pulse(
              child: GestureDetector(
                onTap: () {
                  HapticFeedback.selectionClick();
                  _do(() {
                    _items.add(Btn(id));
                    _sel = id;
                  });
                },
                child: Container(
                  padding: const EdgeInsetsDirectional.fromSTEB(7, 6, 13, 6),
                  decoration: BoxDecoration(color: Pal.card(context), borderRadius: BorderRadius.circular(22)),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    IconSquare(kinds[id]!.icon, color: Color(kinds[id]!.color), size: 28),
                    const SizedBox(width: 8),
                    Text(kinds[id]!.name, style: _t(13.6, FontWeight.w600, inkOf(context))),
                  ]),
                ),
              ),
            ),
        ]),
      ),
    ];
  }

  Widget _cell(BuildContext context, int k, double icon) {
    final b = _items[k], on = b.id == _sel;
    return RawGestureDetector(
      behavior: HitTestBehavior.opaque,
      gestures: {
        TapGestureRecognizer: GestureRecognizerFactoryWithHandlers<TapGestureRecognizer>(TapGestureRecognizer.new, (g) {
          g.onTap = () {
            HapticFeedback.selectionClick();
            setState(() => _sel = on ? null : b.id);
          };
        }),
        // shorter than the usual long press: he is here to move things
        LongPressGestureRecognizer: GestureRecognizerFactoryWithHandlers<LongPressGestureRecognizer>(
            () => LongPressGestureRecognizer(duration: const Duration(milliseconds: 220)), (g) {
          Offset at(Offset local) => _rects[_items.indexWhere((x) => x.id == b.id)].topLeft + local;
          g.onLongPressStart = (d) {
            // kept outside: this is run again at every drawing of the page
            _start = at(d.localPosition);
            _origin = d.globalPosition;
            _hold(_items.indexWhere((x) => x.id == b.id), _start);
          };
          g.onLongPressMoveUpdate = (d) => _drag(_start + (d.globalPosition - _origin));
          g.onLongPressEnd = (_) => _drop();
          g.onLongPressCancel = () {
            if (_held != null) _drop();
          };
        }),
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        margin: const EdgeInsets.fromLTRB(1, 0, 1, 4),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          color: on ? accentOf(context).withValues(alpha: .10) : Colors.transparent,
          border: Border.all(color: on ? accentOf(context) : Colors.transparent, width: 1.6),
        ),
        child: Opacity(
          opacity: _held == b.id ? .25 : (shownNow(b.id) ? 1 : .5),
          child: IgnorePointer(child: OverflowBox(maxHeight: double.infinity, alignment: Alignment.topCenter, child: SizedBox(height: _rects.length > k ? _rects[k].height : null, child: Padding(padding: EdgeInsets.only(top: b.size == BtnSize.small ? 5 : 0), child: BtnFace(b, icon: icon - 6))))),
        ),
      ),
    );
  }

  /// What is under his finger, a little larger, above the others.
  Widget _floating(BuildContext context, bool home) {
    final k = _items.indexWhere((b) => b.id == _held), r = _rects.length > k ? _rects[k] : Rect.zero;
    return Positioned(
      left: _finger.dx - r.width / 2,
      top: _finger.dy - r.height / 2 - 14,
      width: r.width,
      height: r.height,
      child: IgnorePointer(child: Transform.scale(scale: 1.12, child: BtnFace(_items[k], icon: home ? 54 : 46))),
    );
  }

  List<Widget> _tools(BuildContext context, Btn b, int i) {
    Widget head(String s) => Padding(padding: const EdgeInsets.fromLTRB(4, 12, 4, 7), child: Text(s, style: _t(13.6, FontWeight.w700, inkOf(context))));
    Widget quick(IconData ic, String s, VoidCallback? f, [Color? c]) => Expanded(
          child: Opacity(
            opacity: f == null ? .35 : 1,
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: f == null
                  ? null
                  : () {
                      HapticFeedback.selectionClick();
                      f();
                    },
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 7),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Icon(ic, size: 22, color: c ?? accentOf(context)),
                  const SizedBox(height: 4),
                  Text(s, maxLines: 1, style: _t(12, FontWeight.w700, c ?? inkOf(context), 1.4)),
                ]),
              ),
            ),
          ),
        );
    return [
      Sheet(
        margin: const EdgeInsets.fromLTRB(16, 10, 16, 0),
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            quick(CupertinoIcons.arrow_right, 'قدّمه', i == 0 ? null : () => _do(() => _items.insert(i - 1, _items.removeAt(i)))),
            quick(CupertinoIcons.arrow_left, 'أخّره', i == _items.length - 1 ? null : () => _do(() => _items.insert(i + 1, _items.removeAt(i)))),
            quick(CupertinoIcons.pencil_outline, 'اسمه', () async {
              final n = await askText(context, 'اسم الزر', initial: nameOf(b));
              if (n != null) _set((b) => b.copy(name: n.trim() == kinds[b.id]!.name ? '' : n.trim()));
            }),
            quick(CupertinoIcons.square_grid_2x2_fill, 'رمزه', () => _pickMark(b)),
            quick(CupertinoIcons.arrow_right_arrow_left, 'انقله', () => _send(b)),
            quick(CupertinoIcons.eye_slash_fill, 'أخفه', () => _do(() {
                  _items.removeAt(i);
                  _sel = null;
                }), kRed),
          ]),
          head('حجمه'),
          LensTabs(items: const ['صغير', 'مستطيل', 'كبير', 'بعرض الصفحة'], selected: b.size.index, height: 40, onChanged: (v) => _set((b) => b.copy(size: BtnSize.values[v]))),
          head('لونه'),
          _swatches(context, b.color ?? kinds[b.id]!.color, (c) => _set((b) => b.copy(color: () => c))),
          Row(children: [
            Expanded(child: _switch('متدرّج إلى لون آخر', b.color2 != null, (v) => _set((b) => b.copy(color2: () => v ? _near(b.color ?? kinds[b.id]!.color) : null)))),
          ]),
          if (b.color2 != null) _swatches(context, b.color2!, (c) => _set((b) => b.copy(color2: () => c))),
          _switch('خط يحيط به', b.line, (v) => _set((b) => b.copy(line: v))),
          _switch('أطرافه مدوّرة', b.round, (v) => _set((b) => b.copy(round: v))),
          Align(
            alignment: Alignment.center,
            child: TextButton(onPressed: () => _set((b) => Btn(b.id)), child: Text('أرجع هذا الزر كما كان', style: _t(13.4, FontWeight.w700, accentOf(context)))),
          ),
        ]),
      ),
    ];
  }

  Widget _switch(String s, bool v, ValueChanged<bool> f) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 8, 0, 0),
        child: Row(children: [Expanded(child: Text(s, style: _t(14.4, FontWeight.w600, inkOf(context)))), Switch(value: v, onChanged: f)]),
      );

  /// A second colour that goes well with the first, to begin from.
  static int _near(int c) {
    final h = HSLColor.fromColor(Color(c));
    return h.withHue((h.hue + 38) % 360).withLightness((h.lightness * .86).clamp(0.0, 1.0)).toColor().toARGB32();
  }

  Widget _swatches(BuildContext context, int now, ValueChanged<int> pick) => Wrap(spacing: 9, runSpacing: 9, children: [
        for (final c in {if (!_colors.contains(now)) now, ..._colors})
          Semantics(
            button: true,
            label: 'لون',
            child: GestureDetector(
              onTap: () {
                HapticFeedback.selectionClick();
                pick(c);
              },
              child: Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                    shape: BoxShape.circle, color: Color(c), border: Border.all(color: c == now ? inkOf(context) : Colors.white.withValues(alpha: .5), width: c == now ? 2.6 : 1)),
                child: c == now ? Icon(CupertinoIcons.checkmark_alt, size: 18, color: Color(c).computeLuminance() > .62 ? Colors.black : Colors.white) : null,
              ),
            ),
          ),
        GestureDetector(
          onTap: () async {
            final c = await _mix(now);
            if (c != null) pick(c);
          },
          child: Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(shape: BoxShape.circle, gradient: SweepGradient(colors: [for (var h = 0; h <= 360; h += 60) HSVColor.fromAHSV(1, h % 360, .85, 1).toColor()])),
            child: const Icon(CupertinoIcons.plus, size: 17, color: Colors.white),
          ),
        ),
      ]);

  /// Any colour at all: its hue, how strong it is, how light it is.
  Future<int?> _mix(int from) {
    var c = HSLColor.fromColor(Color(from));
    return riseSheet<int>(context, 'اختر اللون', (x, set) {
      Widget bar(String s, double v, double max, List<Color> face, ValueChanged<double> f) => Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(s, style: _t(13.6, FontWeight.w700, inkOf(x))),
              const SizedBox(height: 6),
              LayoutBuilder(builder: (_, k) {
                void at(Offset p) => set(() => f((1 - p.dx / k.maxWidth).clamp(0.0, 1.0) * max));
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapDown: (d) => at(d.localPosition),
                  onHorizontalDragUpdate: (d) => at(d.localPosition),
                  child: SizedBox(
                    height: 34,
                    child: Stack(alignment: Alignment.center, children: [
                      Container(height: 22, decoration: BoxDecoration(borderRadius: BorderRadius.circular(11), gradient: LinearGradient(begin: Alignment.centerRight, end: Alignment.centerLeft, colors: face))),
                      Positioned(
                        right: (v / max) * (k.maxWidth - 32),
                        child: Container(
                            width: 32,
                            height: 32,
                            decoration: BoxDecoration(shape: BoxShape.circle, color: c.toColor(), border: Border.all(color: Colors.white, width: 3), boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 6)])),
                      ),
                    ]),
                  ),
                );
              }),
            ]),
          );
      return [
        Container(height: 62, decoration: BoxDecoration(borderRadius: BorderRadius.circular(20), color: c.toColor())),
        const SizedBox(height: 16),
        bar('اللون', c.hue, 359, [for (var h = 0; h <= 360; h += 40) HSLColor.fromAHSL(1, (h % 360).toDouble(), .8, .5).toColor()], (v) => c = c.withHue(v)),
        bar('قوّته', c.saturation, 1, [c.withSaturation(0).toColor(), c.withSaturation(1).toColor()], (v) => c = c.withSaturation(v)),
        bar('فاتح أو غامق', c.lightness, 1, [Colors.black, c.withLightness(.5).toColor(), Colors.white], (v) => c = c.withLightness(v.clamp(.08, .92))),
        SoftButton(label: 'اختره', onTap: () => Navigator.pop(x, c.toColor().toARGB32())),
      ];
    });
  }

  Future<void> _pickMark(Btn b) async {
    final k = await riseSheet<String>(context, 'رمز الزر', (x, _) => [
          Wrap(alignment: WrapAlignment.center, spacing: 12, runSpacing: 12, children: [
            for (final e in {'': kinds[b.id]!.icon, ...marks}.entries)
              GestureDetector(
                onTap: () => Navigator.pop(x, e.key),
                child: Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(17), border: Border.all(color: e.key == b.icon ? accentOf(x) : Colors.transparent, width: 2)),
                  child: IconSquare(e.value, color: colorOf(b), size: 48),
                ),
              ),
          ]),
        ]);
    if (k != null) _set((b) => b.copy(icon: k));
  }

  /// To another page; when it stands there already it is only made as this one is.
  Future<void> _send(Btn b) async {
    final to = await riseSheet<String>(context, 'انقل «${nameOf(b)}» إلى', (x, _) => [
          Pills<String>(values: [for (final p in Plan.pages.keys) if (p != _page) p], selected: '', label: (p) => Plan.pages[p]!, onChanged: (p) => Navigator.pop(x, p)),
          const SizedBox(height: 10),
        ]);
    if (to == null || !mounted) return;
    _do(() {
      _items.removeWhere((x) => x.id == b.id);
      final there = _p.boards[to]!, k = there.indexWhere((x) => x.id == b.id);
      k < 0 ? there.add(b) : there[k] = b;
      _page = to;
      _sel = b.id;
    });
    toast(context, 'صار في «${Plan.pages[to]}»');
  }

  // ------------------------------------------------------------ rows, and the bar

  List<Widget> _list(BuildContext context, String line, List<String> l, Set<String> off, Map<String, String> names, Set<String> fixed, {bool head = false}) => [
        Padding(padding: const EdgeInsets.fromLTRB(24, 4, 24, 10), child: Text(line, textAlign: TextAlign.center, style: _t(13.2, FontWeight.w600, mutedOf(context), 1.7))),
        Container(
          margin: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(color: Pal.card(context), borderRadius: BorderRadius.circular(26)),
          clipBehavior: Clip.antiAlias,
          child: ReorderableListView(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            buildDefaultDragHandles: false,
            proxyDecorator: (w, _, __) => Material(color: Pal.card(context), elevation: 6, borderRadius: BorderRadius.circular(18), child: w),
            onReorder: (a, b) => _do(() {
              if (b > a) b--;
              // «الرئيسية» stays the first of the bar
              if (head && (a == 0 || b == 0)) return;
              l.insert(b, l.removeAt(a));
            }),
            children: [
              for (final (i, id) in l.indexed)
                Material(
                  key: ValueKey(id),
                  color: Colors.transparent,
                  child: SizedBox(
                    height: 54,
                    child: Row(children: [
                      if (head && i == 0)
                        const SizedBox(width: 54)
                      else
                        ReorderableDragStartListener(
                          index: i,
                          child: Container(color: Colors.transparent, width: 54, height: 54, child: Icon(CupertinoIcons.line_horizontal_3, size: 22, color: mutedOf(context))),
                        ),
                      Expanded(child: Text(names[id]!, maxLines: 1, overflow: TextOverflow.ellipsis, style: _t(15.6, FontWeight.w600, off.contains(id) ? mutedOf(context).withValues(alpha: .6) : inkOf(context)))),
                      if (!fixed.contains(id))
                        IconButton(
                          tooltip: off.contains(id) ? 'أظهره' : 'أخفه',
                          style: IconButton.styleFrom(backgroundColor: Colors.transparent),
                          onPressed: () => _do(() => off.contains(id) ? off.remove(id) : off.add(id)),
                          icon: Icon(off.contains(id) ? CupertinoIcons.eye_slash_fill : CupertinoIcons.eye_fill, size: 22, color: off.contains(id) ? mutedOf(context) : accentOf(context)),
                        ),
                      const SizedBox(width: 8),
                    ]),
                  ),
                ),
            ],
          ),
        ),
      ];
}
