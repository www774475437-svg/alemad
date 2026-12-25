import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart' hide Icon;
import 'package:flutter/services.dart';

import '../theme.dart';
import 'kit.dart';
import 'sf.dart';

/// The main bar of the app: a see-through floating pill like the one of the phone's own apps.
/// A drop of glass follows the finger along it; when the page is scrolled down it folds into
/// one circle with the open section's mark. The circle beside it opens the search.
class NavBar extends StatefulWidget {
  /// Mark, name, and the number waiting there (0 none).
  final List<(IconData, String, int)> items;
  final int selected;
  final ValueChanged<int> onTap;
  final VoidCallback onSearch;
  final bool collapsed;
  final VoidCallback onExpand;
  const NavBar(
      {super.key,
      required this.items,
      required this.selected,
      required this.onTap,
      required this.onSearch,
      required this.collapsed,
      required this.onExpand});

  @override
  State<NavBar> createState() => _NavBarState();
}

class _NavBarState extends State<NavBar> {
  int? _drag;
  double _dx = 0, _w = 60;
  bool _touch = false;
  int _gen = 0; // counts the times a section was opened, so its mark moves

  @override
  void didUpdateWidget(NavBar o) {
    super.didUpdateWidget(o);
    if (o.selected != widget.selected) _gen++;
  }

  @override
  Widget build(BuildContext context) {
    final dark = isDark(context);
    final idle = dark ? const Color(0xFFF2F2F7) : const Color(0xFF1C1C1E);
    final tone = accentOf(context);
    final items = widget.items;
    final cur = widget.selected;
    final live = _drag != null;

    Widget glass(Widget child, double r) => Glass(radius: r, tint: 1, child: child);

    Widget addCircle({double size = 62}) => Tooltip(
          message: 'بحث',
          child: Pulse(
            low: 0.9,
            child: glass(
              InkWell(
                customBorder: const CircleBorder(),
                onTap: () {
                  HapticFeedback.selectionClick();
                  widget.onSearch();
                },
                child: SizedBox(width: size, height: size, child: Icon(CupertinoIcons.search, size: 27, color: tone)),
              ),
              size / 2,
            ),
          ),
        );

    Widget item(int i) {
      final on = live ? _drag == i : i == cur;
      return Expanded(
        child: InkWell(
          borderRadius: BorderRadius.circular(28),
          splashColor: Colors.transparent,
          highlightColor: Colors.transparent,
          onTap: () {
            HapticFeedback.selectionClick();
            setState(() {
              if (i == cur) _gen++;
              _touch = false;
              _drag = i;
              _dx = (i + 0.5) * _w;
            });
            Future.delayed(const Duration(milliseconds: 380), () {
              if (mounted && !_touch) setState(() => _drag = null);
            });
            widget.onTap(i);
          },
          child: SizedBox.expand(
            child: AnimatedScale(
              scale: on && live ? 1.16 : 1,
              duration: const Duration(milliseconds: 180),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Badge(
                  // -1 is a dot alone: something is on now
                  isLabelVisible: items[i].$3 != 0,
                  smallSize: 9,
                  label: items[i].$3 < 0 ? null : Text('${items[i].$3}'),
                  child: _Mark(icon: items[i].$1, color: on ? tone : idle, bump: i == cur ? _gen + 1 : 0),
                ),
                const SizedBox(height: 2),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 1.5),
                  child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(items[i].$2,
                      maxLines: 1,
                      textScaler: TextScaler.noScaling,
                      style: TextStyle(fontFamily: kUiFont, fontSize: items.length > 7 ? 8.7 : (items.length > 6 ? 9.6 : (items.length > 5 ? 11 : 12)), fontWeight: on ? FontWeight.w700 : FontWeight.w600, color: on ? tone : idle)),
                )),
              ]),
            ),
          ),
        ),
      );
    }

    final full = Row(children: [
      Expanded(
        child: SizedBox(
          height: 68,
          child: Stack(clipBehavior: Clip.none, children: [
            Positioned.fill(child: glass(const SizedBox.expand(), 34)),
            Positioned.fill(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 5),
                child: LayoutBuilder(builder: (context, c) {
                  final n = items.length;
                  final w = c.maxWidth / n;
                  _w = w;
                  double pos(double dx) => uiRtl ? c.maxWidth - dx : dx;
                  int at(double dx) => (pos(dx) / w).floor().clamp(0, n - 1);
                  const grow = 18.0;
                  final lw = live ? w + grow : w;
                  final start = live ? (_dx - lw / 2).clamp(-8.0, c.maxWidth - lw + 8.0) : cur * w;
                  return GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    onHorizontalDragStart: (d) => setState(() {
                      _touch = true;
                      _dx = pos(d.localPosition.dx);
                      _drag = at(d.localPosition.dx);
                    }),
                    onHorizontalDragUpdate: (d) {
                      final i = at(d.localPosition.dx);
                      if (i != _drag) HapticFeedback.selectionClick();
                      setState(() {
                        _dx = pos(d.localPosition.dx);
                        _drag = i;
                      });
                    },
                    onHorizontalDragCancel: () => setState(() {
                      _touch = false;
                      _drag = null;
                    }),
                    onHorizontalDragEnd: (_) {
                      final i = _drag;
                      setState(() {
                        _touch = false;
                        _drag = null;
                      });
                      if (i != null && i != cur) widget.onTap(i);
                    },
                    child: Stack(clipBehavior: Clip.none, children: [
                      AnimatedPositionedDirectional(
                        duration: Duration(milliseconds: _touch ? 70 : (live ? 300 : 380)),
                        curve: _touch ? Curves.linear : (live ? Curves.easeOutCubic : Curves.easeOutBack),
                        start: start,
                        top: live ? -9 : 0,
                        bottom: live ? -9 : 0,
                        width: lw,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 2),
                          child: TweenAnimationBuilder<double>(
                            tween: Tween<double>(end: live ? 1 : 0),
                            duration: const Duration(milliseconds: 240),
                            curve: Curves.easeOut,
                            builder: (_, t, __) => CustomPaint(painter: _DropPainter(t, dark)),
                          ),
                        ),
                      ),
                      Material(type: MaterialType.transparency, child: Row(children: [for (var i = 0; i < n; i++) item(i)])),
                    ]),
                  );
                }),
              ),
            ),
          ]),
        ),
      ),
      const SizedBox(width: 10),
      addCircle(),
    ]);

    final small = SizedBox(
      height: 62,
      child: Row(children: [
        Pulse(
          low: 0.9,
          child: glass(
            InkWell(
              customBorder: const CircleBorder(),
              onTap: widget.onExpand,
              child: SizedBox(width: 56, height: 56, child: Icon(items[cur].$1, size: 26, color: tone)),
            ),
            28,
          ),
        ),
        const Spacer(),
        addCircle(size: 58),
      ]),
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 260),
        reverseDuration: const Duration(milliseconds: 160),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeIn,
        transitionBuilder: (child, a) => FadeTransition(
          opacity: a,
          child: ScaleTransition(scale: Tween<double>(begin: 0.86, end: 1).animate(a), alignment: uiRtl ? Alignment.centerRight : Alignment.centerLeft, child: child),
        ),
        child: KeyedSubtree(key: ValueKey<bool>(widget.collapsed), child: widget.collapsed ? small : full),
      ),
    );
  }
}

/// The lens of the bar: at rest a quiet grey pill; under the finger a drop of glass with a thin sheen of colour.
class _DropPainter extends CustomPainter {
  final double t;
  final bool dark;
  const _DropPainter(this.t, this.dark);
  @override
  void paint(Canvas canvas, Size s) {
    final rr = RRect.fromRectAndRadius(Offset.zero & s, Radius.circular(s.height / 2));
    if (t < 1) {
      canvas.drawRRect(rr, Paint()..color = (dark ? Colors.white : Colors.black).withValues(alpha: (dark ? 0.12 : 0.065) * (1 - t)));
    }
    if (t <= 0) return;
    canvas.drawRRect(
        rr.shift(const Offset(0, 5)),
        Paint()
          ..color = Colors.black.withValues(alpha: (dark ? 0.40 : 0.16) * t)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10));
    canvas.drawRRect(
        rr,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: dark
                ? [Colors.white.withValues(alpha: 0.30 * t), Colors.white.withValues(alpha: 0.12 * t)]
                : [Colors.white.withValues(alpha: 0.98 * t), Colors.white.withValues(alpha: 0.72 * t)],
          ).createShader(Offset.zero & s));
    canvas.drawRRect(
        rr.deflate(0.9),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.8
          ..shader = SweepGradient(colors: [
            Colors.white.withValues(alpha: t),
            const Color(0xFF8FD0FF).withValues(alpha: 0.85 * t),
            Colors.white.withValues(alpha: t),
            const Color(0xFFFFB7DA).withValues(alpha: 0.75 * t),
            Colors.white.withValues(alpha: t),
            const Color(0xFFFFE19A).withValues(alpha: 0.85 * t),
            Colors.white.withValues(alpha: t),
          ]).createShader(Offset.zero & s));
    final hi = RRect.fromRectAndRadius(Rect.fromLTWH(s.width * 0.2, 3, s.width * 0.6, s.height * 0.22), Radius.circular(s.height * 0.11));
    canvas.drawRRect(
        hi,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Colors.white.withValues(alpha: (dark ? 0.30 : 0.9) * t), Colors.white.withValues(alpha: 0)],
          ).createShader(hi.outerRect));
  }

  @override
  bool shouldRepaint(_DropPainter o) => o.t != t || o.dark != dark;
}

/// A section's mark; it gives a small leap each time its section is opened.
class _Mark extends StatelessWidget {
  final IconData icon;
  final Color color;
  final int bump;
  const _Mark({required this.icon, required this.color, required this.bump});
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        key: ValueKey<int>(bump),
        tween: Tween(begin: bump == 0 ? 1 : 0, end: 1),
        duration: const Duration(milliseconds: 420),
        curve: Curves.elasticOut,
        builder: (_, v, child) => Transform.scale(scale: 0.78 + 0.22 * v, child: child),
        child: Icon(icon, size: 25, color: color),
      );
}
