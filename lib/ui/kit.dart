// The pieces every page is built of: crystal buttons, white cards, rows like the phone's settings,
// sliding tabs and menus. One look on iPhone and Samsung alike.
import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart' hide Icon;
import 'package:flutter/services.dart';

import '../theme.dart';
import 'sf.dart';

const kOk = Color(0xFF2E8B63);
const kRed = Color(0xFFD64545);

const bool uiRtl = true;
const TextDirection uiDir = TextDirection.rtl;

bool isDark(BuildContext c) => Theme.of(c).brightness == Brightness.dark;

/// The one colour that marks what is chosen, and the colour it shades into.
Color accentOf(BuildContext c) => Theme.of(c).colorScheme.primary;
Color accent2Of(BuildContext c) => Theme.of(c).extension<BrandColors>()?.shade ?? kGold;
Color inkOf(BuildContext c) => Theme.of(c).colorScheme.onSurface;
Color mutedOf(BuildContext c) => Pal.muted(c);

LinearGradient toneGrad(BuildContext c, {AlignmentGeometry begin = Alignment.topRight, AlignmentGeometry end = Alignment.bottomLeft, double alpha = 1}) =>
    LinearGradient(begin: begin, end: end, colors: [accentOf(c).withValues(alpha: alpha), accent2Of(c).withValues(alpha: alpha)]);

/// Words or a sign painted with the graded tone.
class ToneShade extends StatelessWidget {
  final Widget child;
  const ToneShade({super.key, required this.child});
  @override
  Widget build(BuildContext context) =>
      ShaderMask(blendMode: BlendMode.srcIn, shaderCallback: (r) => toneGrad(context).createShader(r), child: child);
}

// ───────────────────────── short words after an action ─────────────────────────

OverlayEntry? _toastEntry;
Timer? _toastTimer;

/// A light capsule at the top of the screen: a green tick, or a quiet gold mark when something failed.
void toast(BuildContext c, String m, {bool bad = false}) {
  final overlay = Overlay.maybeOf(c, rootOverlay: true);
  if (overlay == null) return;
  _toastTimer?.cancel();
  _toastEntry?.remove();
  final dark = isDark(c);
  final entry = OverlayEntry(
    builder: (ctx) => Positioned(
      top: MediaQuery.of(ctx).padding.top + 8,
      left: 16,
      right: 16,
      child: IgnorePointer(
        child: Center(
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            builder: (_, v, child) => Opacity(opacity: v, child: Transform.translate(offset: Offset(0, -14 * (1 - v)), child: child)),
            child: Material(
              color: dark ? const Color(0xFF202022) : const Color(0xFFFFFFFF),
              elevation: 6,
              shadowColor: Colors.black38,
              shape: const StadiumBorder(),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                child: Directionality(
                  textDirection: uiDir,
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(bad ? CupertinoIcons.info_circle_fill : CupertinoIcons.checkmark_circle_fill, color: bad ? const Color(0xFFFF9500) : kGreen, size: 22),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(m,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              fontFamily: kUiFont,
                              fontSize: 14.5,
                              fontWeight: FontWeight.w600,
                              height: 1.4,
                              decoration: TextDecoration.none,
                              color: dark ? const Color(0xFFF2F2F7) : const Color(0xFF1C1C1E))),
                    ),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  _toastEntry = entry;
  overlay.insert(entry);
  _toastTimer = Timer(const Duration(milliseconds: 2400), () {
    if (_toastEntry == entry) {
      entry.remove();
      _toastEntry = null;
    }
  });
}

// ───────────────────────── crystal ─────────────────────────

/// Crystal: what is behind shows through, blurred, under a bright edge.
class Glass extends StatelessWidget {
  final Widget child;
  final double radius;
  final double tint;
  final bool lifted;
  const Glass({super.key, required this.child, this.radius = 28, this.tint = 1, this.lifted = true});
  @override
  Widget build(BuildContext context) {
    final dark = isDark(context);
    final r = BorderRadius.circular(radius);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: r,
        boxShadow: lifted
            ? [
                BoxShadow(color: Colors.black.withValues(alpha: dark ? 0.35 : 0.10), blurRadius: 22, offset: const Offset(0, 8)),
                BoxShadow(color: Colors.black.withValues(alpha: dark ? 0.2 : 0.04), blurRadius: 3, offset: const Offset(0, 1)),
              ]
            : null,
      ),
      child: ClipRRect(
        borderRadius: r,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 26, sigmaY: 26),
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: r,
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: dark
                    ? [Colors.white.withValues(alpha: 0.20 * tint), Colors.white.withValues(alpha: 0.12 * tint)]
                    : [Colors.white.withValues(alpha: (0.90 * tint).clamp(0.0, 1.0)), Colors.white.withValues(alpha: (0.76 * tint).clamp(0.0, 1.0))],
              ),
              border: Border.all(color: Colors.white.withValues(alpha: dark ? 0.18 : 0.9), width: 1.2),
            ),
            child: Material(type: MaterialType.transparency, child: child),
          ),
        ),
      ),
    );
  }
}

/// The beat of a button under the finger: it sinks a little, then springs back.
class Pulse extends StatefulWidget {
  final Widget child;
  final double low;
  const Pulse({super.key, required this.child, this.low = 0.95});
  @override
  State<Pulse> createState() => _PulseState();
}

class _PulseState extends State<Pulse> {
  bool _down = false;
  void _set(bool v) {
    if (mounted && _down != v) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) => Listener(
        onPointerDown: (_) => _set(true),
        onPointerUp: (_) => _set(false),
        onPointerCancel: (_) => _set(false),
        child: AnimatedScale(
          scale: _down ? widget.low : 1,
          duration: Duration(milliseconds: _down ? 90 : 460),
          curve: _down ? Curves.easeOut : Curves.elasticOut,
          child: widget.child,
        ),
      );
}

/// A round crystal button, one size everywhere.
class GlassButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onTap;
  final double size;
  final Color? color;
  final String? tip;
  const GlassButton(this.icon, {super.key, this.onTap, this.size = 46, this.color, this.tip});
  @override
  Widget build(BuildContext context) {
    final w = Pulse(
      low: 0.9,
      child: Glass(
        radius: size / 2,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap == null
              ? null
              : () {
                  HapticFeedback.selectionClick();
                  onTap!();
                },
          child: SizedBox(width: size, height: size, child: Icon(icon, size: size * 0.48, color: color ?? inkOf(context))),
        ),
      ),
    );
    return tip == null ? w : Tooltip(message: tip!, child: w);
  }
}

/// A strip of places with one lens that slides to the chosen one and follows the finger.
class LensTabs extends StatefulWidget {
  final List<String> items;
  final int selected;
  final ValueChanged<int> onChanged;
  final List<Color?>? tones;
  final double height;
  const LensTabs({super.key, required this.items, required this.selected, required this.onChanged, this.tones, this.height = 44});
  @override
  State<LensTabs> createState() => _LensTabsState();
}

class _LensTabsState extends State<LensTabs> {
  int? _drag;
  @override
  Widget build(BuildContext context) {
    final dark = isDark(context);
    final idle = dark ? const Color(0xFFAEAEB2) : const Color(0xFF6C6C70);
    final n = widget.items.length;
    final at = _drag ?? widget.selected;
    Color toneAt(int i) => widget.tones?[i] ?? accentOf(context);
    return Container(
      height: widget.height,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: dark ? Colors.white.withValues(alpha: 0.08) : const Color(0x12000000),
        borderRadius: BorderRadius.circular(widget.height / 2),
      ),
      child: LayoutBuilder(builder: (context, c) {
        final w = c.maxWidth / n;
        // right to left: the first place is at the right
        int idx(double dx) => ((uiRtl ? c.maxWidth - dx : dx) / w).floor().clamp(0, n - 1);
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: (d) {
            final i = idx(d.localPosition.dx);
            if (i != widget.selected) {
              HapticFeedback.selectionClick();
              widget.onChanged(i);
            }
          },
          onHorizontalDragStart: (d) => setState(() => _drag = idx(d.localPosition.dx)),
          onHorizontalDragUpdate: (d) {
            final i = idx(d.localPosition.dx);
            if (i != _drag) {
              HapticFeedback.selectionClick();
              setState(() => _drag = i);
            }
          },
          onHorizontalDragCancel: () => setState(() => _drag = null),
          onHorizontalDragEnd: (_) {
            final i = _drag;
            setState(() => _drag = null);
            if (i != null && i != widget.selected) widget.onChanged(i);
          },
          child: Stack(clipBehavior: Clip.none, children: [
            if (at >= 0)
            AnimatedPositionedDirectional(
              duration: Duration(milliseconds: _drag == null ? 340 : 150),
              curve: _drag == null ? Curves.easeOutBack : Curves.easeOut,
              start: at * w - (_drag == null ? 0 : 3),
              top: _drag == null ? 0 : -3,
              bottom: _drag == null ? 0 : -3,
              width: w + (_drag == null ? 0 : 6),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: dark ? Colors.white.withValues(alpha: _drag == null ? 0.16 : 0.24) : Colors.white,
                  borderRadius: BorderRadius.circular(widget.height / 2 - 3),
                  border: Border.all(color: Colors.white.withValues(alpha: dark ? 0.14 : 1)),
                  boxShadow: [
                    BoxShadow(color: Colors.black.withValues(alpha: _drag == null ? 0.08 : 0.18), blurRadius: _drag == null ? 8 : 16, offset: const Offset(0, 3))
                  ],
                ),
              ),
            ),
            Row(children: [
              for (var i = 0; i < n; i++)
                Expanded(
                  child: Center(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        child: Text(widget.items[i],
                            maxLines: 1,
                            style: TextStyle(fontFamily: kUiFont, 
                                fontSize: 14, fontWeight: i == at ? FontWeight.w700 : FontWeight.w500, color: i == at ? toneAt(i) : idle)),
                      ),
                    ),
                  ),
                ),
            ]),
          ]),
        );
      }),
    );
  }
}

// ───────────────────────── crystal menus ─────────────────────────

class MenuItem<T> {
  final T value;
  final String label;
  final IconData? icon;
  final Color? color;
  const MenuItem(this.value, this.label, [this.icon, this.color]);
}

/// A crystal menu that opens out of its button; a finger held down slides over the rows and the
/// row under it lights, and lifting the finger chooses it.
Future<T?> showGlassMenu<T>(BuildContext context, Offset at, List<MenuItem<T>> items) {
  HapticFeedback.selectionClick();
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: true,
    barrierLabel: '',
    barrierColor: Colors.black.withValues(alpha: 0.08),
    transitionDuration: const Duration(milliseconds: 260),
    pageBuilder: (ctx, a, _) => _GlassMenu<T>(at: at, items: items, anim: a),
  );
}

/// Opens the crystal menu out of the widget [c] belongs to.
Future<T?> showGlassMenuFrom<T>(BuildContext c, List<MenuItem<T>> items) {
  final box = c.findRenderObject() as RenderBox;
  final at = box.localToGlobal(box.size.center(Offset.zero));
  return showGlassMenu<T>(c, at, items);
}

class _GlassMenu<T> extends StatefulWidget {
  final Offset at;
  final List<MenuItem<T>> items;
  final Animation<double> anim;
  const _GlassMenu({required this.at, required this.items, required this.anim});
  @override
  State<_GlassMenu<T>> createState() => _GlassMenuState<T>();
}

class _GlassMenuState<T> extends State<_GlassMenu<T>> {
  static const _rowH = 50.0;
  int? _hot;

  // a finger resting on a row brings its explanation, and lifting it then chooses nothing
  Timer? _holdT;
  bool _held = false;
  String? _tip;
  void _watch(int? i) {
    _holdT?.cancel();
    _held = false;
    if (_tip != null) _tip = null;
    if (i == null) return;
    final a = null as String?;
    if (a == null) return;
    _holdT = Timer(const Duration(milliseconds: 650), () {
      if (!mounted || _hot != i) return;
      HapticFeedback.mediumImpact();
      setState(() {
        _held = true;
        _tip = a;
      });
    });
  }

  @override
  void dispose() {
    _holdT?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final dark = isDark(context);
    const w = 260.0;
    final maxH = mq.size.height - mq.padding.top - mq.padding.bottom - 40;
    final h = math.min(widget.items.length * _rowH + 12, maxH);
    final left = (widget.at.dx - w / 2).clamp(12.0, mq.size.width - w - 12);
    final roomBelow = mq.size.height - mq.padding.bottom - 12 - (widget.at.dy + 18);
    final down = roomBelow >= h || widget.at.dy < mq.size.height / 2;
    var top = down ? widget.at.dy + 18 : widget.at.dy - 18 - h;
    top = top.clamp(mq.padding.top + 8, mq.size.height - mq.padding.bottom - h - 8);
    final ax = ((widget.at.dx - left) / w) * 2 - 1;
    final scroll = widget.items.length * _rowH + 12 > maxH;
    int? rowAt(Offset p) {
      final i = ((p.dy - 6) / _rowH).floor();
      return (i < 0 || i >= widget.items.length || p.dx < 0 || p.dx > w) ? null : i;
    }

    void pick(int? i) {
      _holdT?.cancel();
      if (_held) {
        _held = false;
        return;
      }
      if (i == null) return;
      HapticFeedback.selectionClick();
      Navigator.of(context).pop(widget.items[i].value);
    }

    Widget row(int i) {
      final it = widget.items[i];
      final c = it.color ?? inkOf(context);
      return AnimatedContainer(
        duration: const Duration(milliseconds: 110),
        height: _rowH,
        margin: const EdgeInsets.symmetric(horizontal: 6),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: _hot == i ? (dark ? Colors.white.withValues(alpha: 0.14) : Colors.black.withValues(alpha: 0.07)) : Colors.transparent,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(children: [
          if (it.icon != null) ...[Icon(it.icon, size: 21, color: c), const SizedBox(width: 12)],
          Expanded(
            child: Text(it.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontFamily: kUiFont, fontSize: 15.5, fontWeight: FontWeight.w500, decoration: TextDecoration.none, color: c)),
          ),
        ]),
      );
    }

    final body = Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(mainAxisSize: MainAxisSize.min, children: [for (var i = 0; i < widget.items.length; i++) row(i)]),
    );

    return Directionality(
      textDirection: uiDir,
      child: Stack(children: [
        Positioned(
          left: left,
          top: top,
          width: w,
          height: h,
          child: AnimatedBuilder(
            animation: widget.anim,
            builder: (_, child) {
              final v = Curves.easeOutBack.transform(widget.anim.value.clamp(0.0, 1.0));
              return Opacity(
                opacity: widget.anim.value.clamp(0.0, 1.0),
                child: Transform.scale(scale: 0.3 + 0.7 * v, alignment: Alignment(ax.clamp(-1.0, 1.0), down ? -1 : 1), child: child),
              );
            },
            child: Glass(
              radius: 26,
              tint: 1.1,
              child: scroll
                  ? ListView(padding: EdgeInsets.zero, children: [
                      for (var i = 0; i < widget.items.length; i++) InkWell(onTap: () => pick(i), child: row(i)),
                    ])
                  : GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onPanDown: (d) {
                        final i = rowAt(d.localPosition);
                        _watch(i);
                        setState(() => _hot = i);
                      },
                      onPanUpdate: (d) {
                        final i = rowAt(d.localPosition);
                        if (i != _hot) {
                          if (i != null) HapticFeedback.selectionClick();
                          _watch(i);
                          setState(() => _hot = i);
                        }
                      },
                      onPanCancel: () => setState(() => _hot = null),
                      onPanEnd: (_) => pick(_hot),
                      onTapUp: (d) => pick(rowAt(d.localPosition)),
                      child: body,
                    ),
            ),
          ),
        ),
        if (_tip != null)
          Positioned(
            left: left,
            width: w,
            top: down ? null : math.max(mq.padding.top + 4, top - 64),
            bottom: down ? math.max(mq.padding.bottom + 4, mq.size.height - top - h - 64) : null,
            child: IgnorePointer(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(color: const Color(0xF21C1C1E), borderRadius: BorderRadius.circular(18)),
                child: Text(_tip!,
                    style: TextStyle(fontFamily: kUiFont, color: Colors.white, fontSize: 13, height: 1.5, fontWeight: FontWeight.w600, decoration: TextDecoration.none)),
              ),
            ),
          ),
      ]),
    );
  }
}

// ───────────────────────── grouped cards (like the phone's settings) ─────────────────────────

/// Rounded square with an icon, like grouped iOS settings.
class IconSquare extends StatelessWidget {
  final IconData icon;
  final Color? color;
  final double size;
  const IconSquare(this.icon, {super.key, this.color, this.size = 42});
  @override
  Widget build(BuildContext context) {
    final c = color ?? const Color(0xFF8E8E93);
    // a filled rounded tile with a white sign, like the rows of the iPhone's settings
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: LinearGradient(
            begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color.lerp(c, Colors.white, 0.22)!.withValues(alpha: 0.90), c.withValues(alpha: 0.80)]),
        borderRadius: BorderRadius.circular(size * 0.27),
        border: Border.all(color: Colors.white.withValues(alpha: 0.28), width: 0.8),
      ),
      child: Icon(icon, color: Colors.white, size: size * 0.58),
    );
  }
}

/// Each kind of thing has one colour of the phone's own settings, the same wherever it shows: worship is
/// indigo and green, reading teal, listening pink, time and alerts red-orange, people and accounts grey.
/// Pages of rows are then calm, and a thing is known by its colour. Red stays for what deletes.
const _blue = 0xFF007AFF, _green = 0xFF34C759, _indigo = 0xFF5856D6, _orange = 0xFFFF9500, _pink = 0xFFFF2D55, _purple = 0xFFAF52DE;
const _teal = 0xFF30B0C7, _grey = 0xFF8E8E93, _brown = 0xFFA2845E, _cyan = 0xFF32ADE6;
final Map<int, int> _tints = {
  // worship
  for (final i in [Sf.mosque, Sf.mosque_outlined, Sf.mosque_rounded, CupertinoIcons.moon_fill, Sf.nightlight_outlined, Sf.dark_mode_outlined]) i.codePoint: _indigo,
  for (final i in [CupertinoIcons.arrow_2_circlepath, CupertinoIcons.leaf_arrow_circlepath, CupertinoIcons.checkmark_seal_fill, Sf.verified_outlined, CupertinoIcons.chat_bubble_2_fill, CupertinoIcons.phone_fill]) i.codePoint: _green,
  for (final i in [CupertinoIcons.sun_max_fill, CupertinoIcons.sunrise_fill, CupertinoIcons.sunset_fill, CupertinoIcons.lightbulb_fill, Sf.lightbulb_outline, Sf.local_fire_department_outlined, CupertinoIcons.flame_fill, Sf.palette_outlined, CupertinoIcons.paintbrush_fill, CupertinoIcons.question_circle_fill, CupertinoIcons.star_fill]) i.codePoint: _orange,
  // reading
  for (final i in [CupertinoIcons.book_fill, Sf.auto_stories, Sf.menu_book, CupertinoIcons.bookmark_fill, Sf.font_download_outlined, Sf.format_size, Sf.text_increase, CupertinoIcons.textformat_size, CupertinoIcons.textformat, CupertinoIcons.eyeglasses, CupertinoIcons.text_alignright, CupertinoIcons.doc_text_fill]) i.codePoint: _teal,
  for (final i in [CupertinoIcons.pencil_outline, CupertinoIcons.square_pencil_fill, CupertinoIcons.shield_fill, CupertinoIcons.person_2_fill, CupertinoIcons.folder_fill]) i.codePoint: _brown,
  // listening and seeing
  for (final i in [CupertinoIcons.mic_fill, CupertinoIcons.waveform, CupertinoIcons.headphones, CupertinoIcons.speaker_2_fill, CupertinoIcons.play_rectangle_fill, CupertinoIcons.dot_radiowaves_left_right]) i.codePoint: _pink,
  // time and alerts
  for (final i in [Sf.notifications_active_outlined, CupertinoIcons.bell_fill, CupertinoIcons.calendar, CupertinoIcons.calendar_today]) i.codePoint: 0xFFFF6B4A,
  for (final i in [CupertinoIcons.antenna_radiowaves_left_right, CupertinoIcons.clock_fill, Sf.schedule, Sf.new_releases_outlined, CupertinoIcons.chart_bar_fill, Sf.widgets_outlined, CupertinoIcons.plus_slash_minus]) i.codePoint: _purple,
  // sending and getting
  for (final i in [CupertinoIcons.paperplane_fill, CupertinoIcons.link, CupertinoIcons.share_up, Sf.qr_code_2, CupertinoIcons.globe, Sf.privacy_tip_outlined, CupertinoIcons.hand_raised_fill]) i.codePoint: _blue,
  for (final i in [CupertinoIcons.cloud_download_fill, Sf.download_for_offline_outlined, Sf.backup_outlined, CupertinoIcons.arrow_down_circle_fill]) i.codePoint: _cyan,
};
Color rowTint(BuildContext context, IconData icon) => Color(_tints[icon.codePoint] ?? _grey);

/// A small rounded button with a word, for the tops of pages, all of one look.
class TopPill extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color? color;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  const TopPill({super.key, required this.icon, required this.label, required this.onTap, this.color, this.onLongPress});
  @override
  Widget build(BuildContext context) {
    final c = color ?? accentOf(context);
    return Material(
      color: c.withValues(alpha: isDark(context) ? 0.16 : 0.09),
      shape: StadiumBorder(side: BorderSide(color: c.withValues(alpha: 0.3))),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        onLongPress: onLongPress,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 16, color: c),
            const SizedBox(width: 5),
            Text(label, style: TextStyle(fontFamily: kUiFont, fontSize: 13, fontWeight: FontWeight.w700, color: c)),
          ]),
        ),
      ),
    );
  }
}

/// A titled group of rows. Each row is its own rounded card, set apart from the next one.
class GroupCard extends StatelessWidget {
  final String? title;
  final Widget? action;
  final List<Widget> children;
  final EdgeInsets padding;
  const GroupCard({super.key, this.title, this.action, required this.children, this.padding = const EdgeInsets.fromLTRB(16, 6, 16, 10)});
  @override
  Widget build(BuildContext context) {
    final dark = isDark(context);
    final shown = children.where((w) => w is! SizedBox || (w.width ?? 1) != 0 || (w.height ?? 1) != 0).toList();
    return Padding(
      padding: padding,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (title != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 10, 8, 8),
            child: Row(children: [
              Expanded(child: Text(title!, style: TextStyle(fontFamily: kUiFont, fontSize: 16, fontWeight: FontWeight.w700, color: accentOf(context)))),
              if (action != null) action!,
            ]),
          ),
        if (shown.isNotEmpty)
          Container(
            decoration: BoxDecoration(
              color: Pal.card(context),
              borderRadius: BorderRadius.circular(26),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (var i = 0; i < shown.length; i++) ...[
                if (i > 0)
                  Padding(
                    padding: EdgeInsetsDirectional.only(start: shown[i] is GroupTile ? 62 : 16, end: 16),
                    child: Container(height: 0.6, color: dark ? Colors.white12 : const Color(0x1F3C3C43)),
                  ),
                shown[i],
              ],
            ]),
          ),
      ]),
    );
  }
}

class GroupTile extends StatelessWidget {
  final IconData icon;
  final Color? color;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final Color? titleColor;
  const GroupTile({super.key, required this.icon, this.color, required this.title, this.subtitle, this.trailing, this.onTap, this.titleColor});
  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
          child: Row(children: [
            IconSquare(icon, size: 32, color: color == kRed ? const Color(0xFFFF3B30) : rowTint(context, icon)),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Text(title, style: TextStyle(fontFamily: kUiFont, fontWeight: FontWeight.w500, fontSize: 16.5, color: titleColor)),
                if (subtitle != null && subtitle!.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(subtitle!, style: TextStyle(fontFamily: kUiFont, fontSize: 13, height: 1.4, color: mutedOf(context))),
                ],
              ]),
            ),
            const SizedBox(width: 8),
            trailing ?? (onTap != null ? Icon(uiRtl ? CupertinoIcons.chevron_left : CupertinoIcons.chevron_right, size: 18, color: mutedOf(context)) : const SizedBox.shrink()),
          ]),
        ),
      );
}

/// A row of selectable pills.
class Pills<T> extends StatelessWidget {
  final List<T> values;
  final T selected;
  final String Function(T) label;
  final ValueChanged<T> onChanged;
  final bool scroll;
  const Pills({super.key, required this.values, required this.selected, required this.label, required this.onChanged, this.scroll = false});
  @override
  Widget build(BuildContext context) {
    final dark = isDark(context);
    final tone = accentOf(context);
    Widget pill(T v) {
      final on = v == selected;
      return Pulse(
        child: GestureDetector(
          onTap: () {
            HapticFeedback.selectionClick();
            onChanged(v);
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
            decoration: BoxDecoration(
              color: on
                  ? (dark ? Colors.white.withValues(alpha: 0.16) : Colors.white)
                  : (dark ? Colors.white.withValues(alpha: 0.05) : Colors.white.withValues(alpha: 0.5)),
              borderRadius: BorderRadius.circular(30),
              border: Border.all(color: on ? tone : (dark ? Colors.white12 : Colors.white), width: on ? 1.5 : 1.2),
              boxShadow: on ? [BoxShadow(color: Colors.black.withValues(alpha: 0.08), blurRadius: 10, offset: const Offset(0, 3))] : null,
            ),
            child: Text(label(v),
                style: TextStyle(fontFamily: kUiFont, color: on ? tone : inkOf(context), fontWeight: on ? FontWeight.w700 : FontWeight.w500, fontSize: 14)),
          ),
        ),
      );
    }

    if (scroll) {
      return SizedBox(
        height: 44,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
          itemCount: values.length,
          separatorBuilder: (_, __) => const SizedBox(width: 8),
          itemBuilder: (_, i) => Center(child: pill(values[i])),
        ),
      );
    }
    return Wrap(spacing: 8, runSpacing: 8, children: [for (final v in values) pill(v)]);
  }
}

/// The app's own button: a clean rounded face of glass. [soft] is the second button beside a chief one;
/// [color] gives it a tone of its own (green for what he is owed, red for what he owes).
class SoftButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onTap;
  final bool soft;
  final Color? color;
  final double height;
  const SoftButton({super.key, required this.label, this.icon, this.onTap, this.soft = false, this.color, this.height = 54});
  @override
  Widget build(BuildContext context) {
    final dark = isDark(context);
    final r = BorderRadius.circular(height / 2);
    final List<Color> faces;
    final Color ink;
    if (color != null) {
      // a clear glass button with the word in its colour, like the buttons of «تبيان القرآن»
      faces = dark
          ? [Colors.white.withValues(alpha: 0.16), Colors.white.withValues(alpha: 0.08)]
          : [Colors.white.withValues(alpha: 0.92), Colors.white.withValues(alpha: 0.72)];
      ink = color!;
    } else if (soft) {
      faces = dark
          ? [Colors.white.withValues(alpha: 0.16), Colors.white.withValues(alpha: 0.08)]
          : [Colors.white.withValues(alpha: 0.92), Colors.white.withValues(alpha: 0.72)];
      ink = inkOf(context);
    } else {
      faces = [accentOf(context), accent2Of(context)];
      ink = dark ? Colors.black : Colors.white;
    }
    final off = onTap == null;
    return Opacity(
      opacity: off ? 0.45 : 1,
      child: Pulse(
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: r,
            boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: dark ? 0.25 : 0.09), blurRadius: 16, offset: const Offset(0, 5))],
          ),
          child: ClipRRect(
            borderRadius: r,
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
              child: Material(
                color: Colors.transparent,
                child: Ink(
                  decoration: BoxDecoration(
                    borderRadius: r,
                    gradient: LinearGradient(begin: color == null && !soft ? Alignment.topRight : Alignment.topCenter, end: color == null && !soft ? Alignment.bottomLeft : Alignment.bottomCenter, colors: faces),
                    border: Border.all(color: Colors.white.withValues(alpha: (soft || color != null) && !dark ? 0.95 : 0.22), width: 1),
                  ),
                  child: InkWell(
                    borderRadius: r,
                    onTap: off
                        ? null
                        : () {
                            HapticFeedback.lightImpact();
                            onTap!();
                          },
                    child: SizedBox(
                      height: height,
                      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                        if (icon != null) ...[Icon(icon, color: ink, size: 21), const SizedBox(width: 8)],
                        Flexible(
                            child: Text(label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontFamily: kUiFont, fontSize: 15.5, fontWeight: FontWeight.w700, color: ink))),
                      ]),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The big title at the top of a main page, with its round buttons beside it in one white capsule.
class PageHead extends StatelessWidget {
  final String title;

  /// Room for a third mark in the pane.
  final bool more;
  const PageHead({super.key, required this.title, this.more = false});
  @override
  Widget build(BuildContext context) => SizedBox(
        height: 60,
        child: Padding(
          // the search and the settings float over the other end of this line, on every page
          padding: EdgeInsetsDirectional.only(start: 20, end: HeadPane.room + 24 + (more ? 43 : 0)),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: FittedBox(
                fit: BoxFit.scaleDown, child: Text(title, maxLines: 1, style: const TextStyle(fontFamily: kUiFont, fontSize: 32, fontWeight: FontWeight.w800, height: 1.3))),
          ),
        ),
      );
}

/// The search and the settings in one pane of glass: they stay at the top of every main page.
class HeadPane extends StatelessWidget {
  final VoidCallback onSearch, onSettings;
  final VoidCallback? onLive;
  const HeadPane({super.key, required this.onSearch, required this.onSettings, this.onLive});
  static const double room = 94;
  @override
  Widget build(BuildContext context) {
    Widget one(IconData i, String tip, VoidCallback f) => Tooltip(
          message: tip,
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: () {
              HapticFeedback.selectionClick();
              f();
            },
            child: SizedBox(width: 43, height: 44, child: Icon(i, size: 22.5, color: inkOf(context))),
          ),
        );
    return Pulse(
      low: .95,
      child: Glass(
        radius: 22,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 3),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (onLive != null) one(CupertinoIcons.slider_horizontal_3, 'إعدادات البث', onLive!),
            one(CupertinoIcons.search, 'بحث', onSearch),
            one(CupertinoIcons.gear_alt, 'الإعدادات', onSettings),
          ]),
        ),
      ),
    );
  }
}

/// A search bar that opens the search of its page.
class SearchDoor extends StatelessWidget {
  final String hint;
  final VoidCallback onTap;
  final EdgeInsets margin;
  const SearchDoor({super.key, required this.hint, required this.onTap, this.margin = const EdgeInsets.fromLTRB(16, 4, 16, 0)});
  @override
  Widget build(BuildContext context) => Padding(
        padding: margin,
        child: Pulse(
          low: .98,
          child: Material(
            color: Pal.card(context),
            borderRadius: BorderRadius.circular(25),
            child: InkWell(
              borderRadius: BorderRadius.circular(25),
              onTap: () {
                HapticFeedback.selectionClick();
                onTap();
              },
              child: SizedBox(
                height: 50,
                child: Row(children: [
                  const SizedBox(width: 18),
                  Icon(CupertinoIcons.search, size: 21, color: accentOf(context)),
                  const SizedBox(width: 12),
                  Expanded(
                      child: Text(hint,
                          maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: kUiFont, color: mutedOf(context), fontSize: 15.5))),
                ]),
              ),
            ),
          ),
        ),
      );
}

/// A coloured sign with its name under it, one of a row of four.
class QuickSign extends StatelessWidget {
  final IconData icon;
  final String name;
  final Color color;
  final VoidCallback onTap;
  const QuickSign(this.icon, this.name, this.color, this.onTap, {super.key});
  @override
  Widget build(BuildContext context) => Expanded(
        child: Pulse(
          low: .9,
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () {
              HapticFeedback.selectionClick();
              onTap();
            },
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              IconSquare(icon, color: color, size: 46),
              const SizedBox(height: 7),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(name,
                        maxLines: 1, style: TextStyle(fontFamily: kUiFont, fontSize: 12.8, fontWeight: FontWeight.w600, color: inkOf(context)))),
              ),
            ]),
          ),
        ),
      );
}

/// A gentle card that explains something once; it stays until he closes it.
class HintCard extends StatelessWidget {
  final String text;
  final IconData icon;
  final VoidCallback onClose;
  const HintCard({super.key, required this.text, required this.icon, required this.onClose});
  @override
  Widget build(BuildContext context) {
    final tone = accentOf(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Container(
        padding: const EdgeInsets.fromLTRB(8, 10, 14, 10),
        decoration: BoxDecoration(
          color: tone.withValues(alpha: isDark(context) ? 0.14 : 0.09),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: tone.withValues(alpha: 0.22)),
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(padding: const EdgeInsets.only(top: 2), child: Icon(icon, color: tone, size: 22)),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: const TextStyle(fontFamily: kUiFont, fontSize: 13.8, height: 1.6, fontWeight: FontWeight.w500))),
          InkWell(
            customBorder: const CircleBorder(),
            onTap: onClose,
            child: Padding(padding: const EdgeInsets.all(8), child: Icon(CupertinoIcons.xmark, size: 19, color: mutedOf(context))),
          ),
        ]),
      ),
    );
  }
}

/// A yes/no question in the app's own look.
Future<bool> confirm(BuildContext c, String title, String body, {String? yes, bool danger = false}) async {
  final r = await showDialog<bool>(
    context: c,
    builder: (ctx) => AlertDialog(
      title: Text(title, style: const TextStyle(fontFamily: kUiFont, fontWeight: FontWeight.w700, fontSize: 18)),
      content: Text(body, style: const TextStyle(fontFamily: kUiFont, height: 1.6)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('إلغاء')),
        TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(yes ?? 'نعم', style: TextStyle(fontFamily: kUiFont, color: danger ? kRed : null, fontWeight: FontWeight.w700))),
      ],
    ),
  );
  return r ?? false;
}

/// Asks for one line of text.
Future<String?> askText(BuildContext c, String title, {String initial = '', String hint = '', TextInputType? type, int lines = 1}) {
  final ctl = TextEditingController(text: initial);
  return showDialog<String>(
    context: c,
    builder: (ctx) => AlertDialog(
      title: Text(title, style: const TextStyle(fontFamily: kUiFont, fontWeight: FontWeight.w700, fontSize: 18)),
      content: TextField(
        controller: ctl,
        autofocus: true,
        keyboardType: lines > 1 ? TextInputType.multiline : type,
        minLines: 1,
        maxLines: lines,
        decoration: InputDecoration(hintText: hint),
        onSubmitted: lines > 1 ? null : (v) => Navigator.pop(ctx, v.trim()),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: Text('إلغاء')),
        TextButton(onPressed: () => Navigator.pop(ctx, ctl.text.trim()), child: Text('حفظ', style: const TextStyle(fontFamily: kUiFont, fontWeight: FontWeight.w700))),
      ],
    ),
  );
}

/// The circle with the first letter of a name, in a colour of its own that never changes for that name.
class NameCircle extends StatelessWidget {
  final String name;
  final double size;
  const NameCircle(this.name, {super.key, this.size = 44});
  static const _tones = [
    Color(0xFFB08A3E),
    Color(0xFF3E7C6B),
    Color(0xFF5B6FA8),
    Color(0xFFA8605B),
    Color(0xFF7A5BA8),
    Color(0xFF4F8AA0),
    Color(0xFF8A7A4F),
    Color(0xFF6B8A3E),
  ];
  @override
  Widget build(BuildContext context) {
    final t = name.trim();
    // the first letter of the name itself, not of a title before it («الشيخ», «العلامة»)
    final bare = t.replaceFirst(RegExp(r'^(الشيخ|العلامة|العلّامة|فضيلة|الإمام)\s+'), '').trim();
    final letter = bare.isEmpty ? '؟' : bare.characters.first.replaceFirst(RegExp('[أإآٱ]'), 'ا');
    var h = 0;
    for (final r in t.runes) {
      h = (h * 31 + r) & 0x7fffffff;
    }
    final c = _tones[h % _tones.length];
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color.lerp(c, Colors.white, 0.18)!, c]),
      ),
      child: Text(letter, style: TextStyle(fontFamily: kUiFont, color: Colors.white, fontWeight: FontWeight.w700, fontSize: size * 0.42, height: 1.2)),
    );
  }
}

/// Room to leave at the end of a page so the last line is not under the floating bar.
double barRoom(BuildContext c) => MediaQuery.of(c).padding.bottom + 104;


/// A search capsule like the iPhone's: a glass sign, the words, and a cross that clears them.
class SearchPill extends StatelessWidget {
  final TextEditingController controller;
  final String hint;
  final ValueChanged<String> onChanged;
  final bool autofocus;
  const SearchPill({super.key, required this.controller, required this.hint, required this.onChanged, this.autofocus = true});
  @override
  Widget build(BuildContext context) {
    final dark = isDark(context);
    return Container(
      height: 48,
      decoration: BoxDecoration(
        color: Pal.card(context),
        borderRadius: BorderRadius.circular(24),
        boxShadow: dark ? null : const [BoxShadow(color: Color(0x14000000), blurRadius: 14, offset: Offset(0, 4))],
      ),
      padding: const EdgeInsetsDirectional.only(start: 14, end: 6),
      child: Row(children: [
        Icon(CupertinoIcons.search, size: 20, color: mutedOf(context)),
        const SizedBox(width: 8),
        Expanded(
          child: TextField(
            controller: controller,
            autofocus: autofocus,
            onChanged: onChanged,
            textInputAction: TextInputAction.search,
            style: const TextStyle(fontFamily: kUiFont, fontSize: 16.5, fontWeight: FontWeight.w500),
            decoration: InputDecoration(
                hintText: hint,
                filled: false,
                isDense: true,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                contentPadding: EdgeInsets.zero),
          ),
        ),
        if (controller.text.isNotEmpty)
          IconButton(
            visualDensity: VisualDensity.compact,
            icon: Icon(CupertinoIcons.xmark_circle_fill, size: 19, color: mutedOf(context)),
            onPressed: () {
              controller.clear();
              onChanged('');
            },
          ),
      ]),
    );
  }
}


/// The heading of a group on a page, with an optional «الكل» beside it.
class GroupHead extends StatelessWidget {
  final String title;
  final VoidCallback? onAll;
  final String all;
  const GroupHead(this.title, {super.key, this.onAll, this.all = 'الكل'});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(22, 22, 12, 8),
        child: Row(children: [
          Expanded(
              child: Text(title, style: TextStyle(fontFamily: kUiFont, fontSize: 20, fontWeight: FontWeight.w800, height: 1.3, color: inkOf(context)))),
          if (onAll != null)
            TextButton(
              onPressed: onAll,
              style: TextButton.styleFrom(visualDensity: VisualDensity.compact, padding: const EdgeInsets.symmetric(horizontal: 10)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Text(all),
                const SizedBox(width: 3),
                Icon(CupertinoIcons.chevron_left, size: 14, color: accentOf(context)),
              ]),
            ),
        ]),
      );
}

/// A white rounded card, the same on every page.
class Sheet extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  final EdgeInsets margin;
  final VoidCallback? onTap;
  final Gradient? gradient;
  const Sheet(
      {super.key,
      required this.child,
      this.padding = const EdgeInsets.all(16),
      this.margin = const EdgeInsets.symmetric(horizontal: 16),
      this.onTap,
      this.gradient});
  @override
  Widget build(BuildContext context) {
    final inner = Padding(padding: padding, child: child);
    final body = Material(
      color: Pal.card(context),
      borderRadius: BorderRadius.circular(26),
      clipBehavior: Clip.antiAlias,
      child: Ink(
        decoration: gradient == null ? null : BoxDecoration(gradient: gradient),
        child: onTap == null
            ? inner
            : InkWell(
                onTap: () {
                  HapticFeedback.selectionClick();
                  onTap!();
                },
                child: inner),
      ),
    );
    return Padding(padding: margin, child: onTap == null ? body : Pulse(low: 0.98, child: body));
  }
}

/// Rows inside one white card, with thin lines between them.
class RowsCard extends StatelessWidget {
  final List<Widget> children;
  final double indent;
  final EdgeInsets margin;
  const RowsCard({super.key, required this.children, this.indent = 72, this.margin = const EdgeInsets.symmetric(horizontal: 16)});
  @override
  Widget build(BuildContext context) => Padding(
        padding: margin,
        child: Material(
          color: Pal.card(context),
          borderRadius: BorderRadius.circular(26),
          clipBehavior: Clip.antiAlias,
          child: Column(children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0) RowLine(indent: indent),
              children[i],
            ],
          ]),
        ),
      );
}

/// The thin line between two rows of a card.
class RowLine extends StatelessWidget {
  final double indent;
  const RowLine({super.key, this.indent = 72});
  @override
  Widget build(BuildContext context) => Padding(
      padding: EdgeInsetsDirectional.only(start: indent, end: 16),
      child: Container(height: 0.6, color: isDark(context) ? Colors.white12 : const Color(0x1F3C3C43)));
}

/// One row of a long list: rounded only at the first and last, so a list of hundreds draws lazily and still
/// looks like one card.
class ListCell extends StatelessWidget {
  final bool first, last;
  final Widget child;
  final double indent;
  const ListCell({super.key, required this.first, required this.last, required this.child, this.indent = 72});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Material(
          color: Pal.card(context),
          borderRadius: BorderRadius.vertical(top: Radius.circular(first ? 26 : 0), bottom: Radius.circular(last ? 26 : 0)),
          clipBehavior: first || last ? Clip.antiAlias : Clip.none,
          child: Column(children: [if (!first) RowLine(indent: indent), child]),
        ),
      );
}

/// A thin line of how far one went.
class ProgressLine extends StatelessWidget {
  final double value;
  final double height;
  const ProgressLine(this.value, {super.key, this.height = 5});
  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(height),
        child: Container(
          height: height,
          color: isDark(context) ? Colors.white12 : const Color(0x14000000),
          alignment: AlignmentDirectional.centerStart,
          child: FractionallySizedBox(
            widthFactor: value.isNaN ? 0 : value.clamp(0.0, 1.0).toDouble(),
            child: DecoratedBox(
                decoration: BoxDecoration(
                    gradient: toneGrad(context, begin: AlignmentDirectional.centerStart, end: AlignmentDirectional.centerEnd)),
                child: const SizedBox.expand()),
          ),
        ),
      );
}

/// A round crystal button at the top of a page, as big as the way-back button.
class TopAction extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  final Color? color;
  final String? tip;
  const TopAction(this.icon, {super.key, required this.onTap, this.color, this.tip});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsetsDirectional.only(end: 8),
        child: Center(child: GlassButton(icon, size: 38, color: color, tip: tip, onTap: onTap)),
      );
}

Future<T?> pushPage<T>(BuildContext c, Widget page) => Navigator.of(c).push<T>(MaterialPageRoute(builder: (_) => page));
