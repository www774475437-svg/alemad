import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../data/mushaf.dart';

/// The paper and the ink of the mushaf: by day, on old paper, and at night.
class MushafLook {
  final Color bg, ink, gold, label;
  final bool night;
  const MushafLook(this.bg, this.ink, this.gold, this.label, this.night);
  static const day = MushafLook(Color(0xFFFFFBF7), Color(0xFF1C1810), Color(0xFFA5803A), Color(0xFF8A6A3C), false);
  static const paper = MushafLook(Color(0xFFF4EAD2), Color(0xFF2D2316), Color(0xFF94701F), Color(0xFF85653A), false);
  static const dark = MushafLook(Color(0xFF000000), Color(0xFFF4F1EA), Color(0xFFD6B55E), Color(0xFFBFA878), true);
  static const all = [day, paper, dark];
}

/// A page of the Madinah mushaf, line by line as it is printed: fifteen lines, each spread from side to side.
class MushafPage extends StatefulWidget {
  final int page;
  final MushafLook look;
  final String juz, surah;

  /// The background of a verse (its coloured mark, the verse being read, the verse chosen), or null.
  final Color? Function(int g) tint;
  final void Function(int g) onVerse;
  final String Function(int surah) nameOf;
  const MushafPage(
      {super.key,
      required this.page,
      required this.look,
      required this.juz,
      required this.surah,
      required this.tint,
      required this.onVerse,
      required this.nameOf});
  @override
  State<MushafPage> createState() => _MushafPageState();
}

class _MushafPageState extends State<MushafPage> {
  static final Map<String, List<double>> _widths = {};
  static double? _spaceW;

  @override
  void initState() {
    super.initState();
    _font();
  }

  @override
  void didUpdateWidget(MushafPage o) {
    super.didUpdateWidget(o);
    if (o.page != widget.page) _font();
  }

  void _font() {
    if (Mushaf.I.ready(widget.page) && Mushaf.I.ready(1)) return;
    Future.wait([Mushaf.I.ensure(widget.page), Mushaf.I.ensure(1)]).then((_) {
      if (mounted) setState(() {});
    });
  }

  static double _w(String t, String font) {
    final tp = TextPainter(
        text: TextSpan(text: t, style: TextStyle(fontFamily: font, fontSize: 100)), textDirection: TextDirection.rtl, maxLines: 1)
      ..layout();
    final w = tp.width;
    tp.dispose();
    return w;
  }

  /// The natural width of each line at size 100.
  List<double> _measure(List<MLine> lines, bool glyphs) => _widths.putIfAbsent('${widget.page}:$glyphs', () {
        final font = glyphs ? Mushaf.family(widget.page) : 'UthmanicHafs';
        final sp = glyphs ? 0.0 : (_spaceW ??= _w(' ', 'UthmanicHafs'));
        return [
          for (final l in lines)
            l.words.fold<double>(0, (a, w) => a + _w(glyphs ? w.c : w.t, font)) + sp * math.max(0, l.words.length - 1),
        ];
      });

  @override
  Widget build(BuildContext context) {
    final page = widget.page;
    final look = widget.look;
    final all = Mushaf.I.pages;
    if (all.length < page) return ColoredBox(color: look.bg);
    final lines = page <= 2 ? all[page - 1].where((l) => l.kind.isNotEmpty).toList() : all[page - 1];
    final glyphs = Mushaf.I.ready(page);
    final small = TextStyle(fontFamily: 'Tajawal', fontSize: 13.5, fontWeight: FontWeight.w600, color: look.label, height: 1.3);
    return ColoredBox(
      color: look.bg,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 4, 14, 0),
        child: Column(children: [
          SizedBox(height: 26, child: Row(children: [Text(widget.juz, style: small), const Spacer(), Text(widget.surah, style: small)])),
          const SizedBox(height: 6),
          Expanded(child: LayoutBuilder(builder: (context, c) => _lines(c, lines, glyphs))),
          SizedBox(
            height: 36,
            child: Row(children: [
              // as in print: the number stands on the outer side of the page
              if (page.isEven) const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 3),
                decoration: BoxDecoration(
                    color: look.gold.withValues(alpha: look.night ? .16 : .10),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: look.gold.withValues(alpha: .55))),
                child: Text('$page', style: small.copyWith(fontWeight: FontWeight.w700)),
              ),
              if (page.isOdd) const Spacer(),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _lines(BoxConstraints c, List<MLine> lines, bool glyphs) {
    final look = widget.look;
    final w = math.min(c.maxWidth, c.maxHeight * .72), h = c.maxHeight;
    final ws = _measure(lines, glyphs);
    final maxW = ws.fold<double>(1, math.max);
    final full = lines.length >= 15;
    final lineH = full ? h / 15 : math.min(w * .123, h / (lines.length + 2));
    var fs = w * 100 / maxW * .995;
    fs = full ? math.min(fs, lineH / (glyphs ? 1.45 : 1.72)) : math.min(w * 100 / maxW * .87, lineH / (glyphs ? 1.02 : 1.5));
    final font = glyphs ? Mushaf.family(widget.page) : 'UthmanicHafs';
    final sp = glyphs ? 0.0 : (_spaceW ?? 0);

    Widget line(int i) {
      final l = lines[i];
      if (l.kind == 's') {
        return SurahFrame(surah: l.surah, look: look, height: full ? lineH * .94 : w / SurahFrame.ratio);
      }
      if (l.kind == 'b') {
        final g = Mushaf.I.basmalaGlyphs;
        final bfs = full ? lineH * .6 : fs * .92;
        return FittedBox(
          fit: BoxFit.scaleDown,
          child: g.isNotEmpty && Mushaf.I.ready(1)
              ? Row(mainAxisSize: MainAxisSize.min, textDirection: TextDirection.rtl, children: [
                  for (var k = 0; k < g.length; k++) ...[
                    Text(g[k], style: TextStyle(fontFamily: Mushaf.family(1), fontSize: bfs, color: look.ink, height: 1.3)),
                    if (k < g.length - 1) SizedBox(width: bfs * (k == 0 ? .30 : .14)),
                  ],
                ])
              : Text(Mushaf.I.basmala,
                  textDirection: TextDirection.rtl,
                  style: TextStyle(fontFamily: 'UthmanicHafs', fontSize: lineH * .5, color: look.ink, height: 1.5)),
        );
      }
      if (l.kind != 'w') return const SizedBox.shrink();
      final n = l.words.length;
      final natural = ws[i] * fs / 100;
      final only = natural - sp * fs / 100 * math.max(0, n - 1);
      // a short line stands in the middle, as the last line of a surah does in print
      final centered = !full || natural < w * .72;
      final gap = centered ? fs * (glyphs ? .04 : .11) : math.max(0.0, (w - only) / (2 * n));
      final bg = [for (final x in l.words) widget.tint(x.g)];
      final rad = Radius.circular(lineH * .22);
      return FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(mainAxisSize: MainAxisSize.min, textDirection: TextDirection.rtl, children: [
          for (var k = 0; k < n; k++)
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onLongPress: () => widget.onVerse(l.words[k].g),
              child: Container(
                height: lineH * .9,
                alignment: Alignment.center,
                padding: EdgeInsets.symmetric(horizontal: gap),
                decoration: bg[k] == null
                    ? null
                    : BoxDecoration(
                        color: bg[k],
                        borderRadius: BorderRadius.horizontal(
                          right: k == 0 || bg[k - 1] != bg[k] ? rad : Radius.zero,
                          left: k == n - 1 || bg[k + 1] != bg[k] ? rad : Radius.zero,
                        )),
                child: Text(glyphs ? l.words[k].c : l.words[k].t,
                    textDirection: TextDirection.rtl,
                    softWrap: false,
                    overflow: TextOverflow.visible,
                    style: TextStyle(
                        fontFamily: font, fontSize: fs, color: l.words[k].end ? look.gold : look.ink, height: glyphs ? 1.3 : 1.6)),
              ),
            ),
        ]),
      );
    }

    return Center(
      child: SizedBox(
        width: w,
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          for (var i = 0; i < lines.length; i++)
            if (full)
              Expanded(child: Center(child: line(i)))
            else ...[
              SizedBox(height: lineH, child: OverflowBox(maxHeight: lineH * 1.6, child: Center(child: line(i)))),
              if (lines[i].kind == 's') SizedBox(height: lineH * .85),
            ],
        ]),
      ),
    );
  }
}

/// «سورة» and the name of the surah in the hand of the mushaf: one drawn sign for each.
class SurahWord extends StatelessWidget {
  final int surah;
  final double size;
  final Color color;
  const SurahWord(this.surah, {super.key, required this.size, required this.color});
  @override
  Widget build(BuildContext context) {
    final st = TextStyle(fontFamily: 'SurahNames', fontSize: size, color: color, height: 1.1);
    Widget one(int c) => Text(String.fromCharCode(c), textDirection: TextDirection.ltr, textScaler: TextScaler.noScaling, maxLines: 1, softWrap: false, style: st);
    return Row(mainAxisSize: MainAxisSize.min, textDirection: TextDirection.rtl, children: [one(0xE000), one(0xE000 + int.parse('$surah', radix: 16))]);
  }
}

/// The plate of a surah's name.
class SurahFrame extends StatelessWidget {
  final int surah;
  final MushafLook look;
  final double height;
  const SurahFrame({super.key, required this.surah, required this.look, required this.height});
  static const ratio = 2364 / 264;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        var w = c.maxWidth, h = w / ratio;
        if (h > height) {
          h = height;
          w = h * ratio;
        }
        return Center(
          child: SizedBox(
            width: w,
            height: h,
            child: Stack(fit: StackFit.expand, children: [
              Image.asset(look.night ? 'assets/images/surah_frame_night.png' : 'assets/images/surah_frame.png',
                  fit: BoxFit.fill, filterQuality: FilterQuality.medium, cacheWidth: 1200),
              Center(
                child: SizedBox(
                  width: w * .46,
                  height: h * .78,
                  child: FittedBox(child: SurahWord(surah, size: 40, color: look.night ? const Color(0xFFE8C46E) : look.ink)),
                ),
              ),
            ]),
          ),
        );
      });
}
