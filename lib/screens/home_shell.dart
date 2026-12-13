import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/safe_prefs.dart';

import '../config.dart';
import '../theme.dart';
import '../widgets/common.dart';

import '../services/cloud.dart';
import '../services/net.dart';
import 'account_screens.dart';
import 'site_screens.dart';
import 'sections.dart';
import 'extra_screens.dart';
import 'home_tab.dart';
import 'more_tab.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> with TickerProviderStateMixin {
  String _tab = 'home';
  String _from = 'home';
  final Set<String> _opened = {'home'};
  bool _collapsed = false;

  /// While a finger slides along the bar: the place under it (the lens follows the finger).
  int? _drag;
  double _dx = 0;
  int _lastScroll = 0;
  late final AnimationController _slide =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 520), value: 1);

  void _goTo(String id) {
    HapticFeedback.selectionClick();
    if (_collapsed) setState(() => _collapsed = false);
    if (id == _tab) return;
    setState(() {
      _from = _tab;
      _tab = id;
    });
    _slide.forward(from: 0);
  }

  @override
  void dispose() {
    _slide.dispose();
    super.dispose();
  }

  /// Reading down a page shrinks the bar to one circle; a quick flick up
  /// brings it back (as in «منتقيات الشعر»).
  bool _onScroll(ScrollNotification n) {
    if (n.metrics.axis != Axis.vertical || n.depth != 0 || n is! ScrollUpdateNotification) return false;
    final d = n.scrollDelta ?? 0;
    final now = DateTime.now().microsecondsSinceEpoch;
    final dt = (now - _lastScroll) / 1000.0;
    _lastScroll = now;
    if (d > 1.5 && !_collapsed && n.metrics.pixels > 60) {
      setState(() => _collapsed = true);
    } else if (_collapsed && (n.metrics.pixels < 10 || (d < 0 && dt > 0 && dt < 80 && d / dt < -1.6))) {
      setState(() => _collapsed = false);
    }
    return false;
  }

  @override
  void initState() {
    super.initState();
    _showWhatsNewOnce();
  }

  /// After an update, show «ما الجديد» once.
  Future<void> _showWhatsNewOnce() async {
    final prefs = await SharedPreferences.getInstance();
    final seen = prefs.safeString('seenVersion');
    await prefs.setString('seenVersion', AppConfig.version);
    if (seen == null || seen == AppConfig.version || !mounted) return;
    final items = whatsNew.first.$2;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('ما الجديد في هذه النسخة'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final t in items)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text('• $t', style: const TextStyle(height: 1.7)),
                ),
            ],
          ),
        ),
        actions: [FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('حسناً'))],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cloud = Cloud.instance;
    return ListenableBuilder(
      listenable: cloud,
      builder: (context, _) {
        // The admin tab exists only for the developer, admins and editors.
        // Forced update (Android app only; the developer is never locked out).
        if (!kIsWeb &&
            AppConfig.buildNumber > 0 &&
            AppConfig.buildNumber < cloud.minBuild &&
            !cloud.isDeveloper) {
          return const MustUpdateScreen();
        }
        final staff = cloud.ready && cloud.isAdmin;
        // «الإدارة» exists only for the developer, the sheikh, admins and editors.
        final ids = ['home', 'lessons', 'mutun', 'audio', 'library', if (staff) 'admin', 'more'];
        var index = ids.indexOf(_tab);
        if (index < 0) index = 0;
        _opened.add(ids[index]);
        Widget page(String id) {
          // Each page is built the first time it is opened, to start fast.
          if (!_opened.contains(id)) return const SizedBox.shrink();
          switch (id) {
            case 'home':
              return HomeTab(
                // Search opens as a full page over home, with a back arrow.
                onOpenSearch: () =>
                    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const EverythingSearchScreen())),
                onOpenMore: () => _goTo('more'),
              );
            case 'lessons':
              return const LessonsTab();
            case 'mutun':
              return const MutunTab();
            case 'audio':
              return const SiteAudioTab();
            case 'library':
              return const LibraryTab();
            case 'admin':
              return const AdminScreen();
            default:
              return const MoreTab();
          }
        }

        (IconData, IconData, String, int) dest(String id) {
          switch (id) {
            case 'home':
              return (Icons.home_outlined, Icons.home_rounded, 'الرئيسية', 0);
            case 'lessons':
              return (Icons.school_outlined, Icons.school_rounded, 'الدروس', 0);
            case 'mutun':
              return (Icons.auto_stories_outlined, Icons.auto_stories_rounded, 'المتون', 0);
            case 'audio':
              return (Icons.headphones_outlined, Icons.headphones_rounded, 'الصوتيات', 0);
            case 'library':
              return (Icons.local_library_outlined, Icons.local_library_rounded, 'المكتبة', 0);
            case 'admin':
              return (Icons.admin_panel_settings_outlined, Icons.admin_panel_settings, 'الإدارة', cloud.newQuestions);
            default:
              return (Icons.grid_view_outlined, Icons.grid_view_rounded, 'المزيد', cloud.unseenReplies);
          }
        }

        final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
        final bottom = MediaQuery.paddingOf(context).bottom;
        const barH = 66.0;
        final from = ids.indexOf(_from) < 0 ? index : ids.indexOf(_from);
        // Laptop and wide screens: the sections stand in a side column.
        if (MediaQuery.sizeOf(context).width >= 900) {
          return Scaffold(
            body: Row(children: [
              _SideNav(
                items: [for (final id in ids) dest(id)],
                index: index,
                onTap: (i) => _goTo(ids[i]),
                onSearch: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const EverythingSearchScreen())),
              ),
              Expanded(
                child: Column(children: [
                  Expanded(
                    child: IndexedStack(
                      index: index,
                      children: [for (final id in ids) KeyedSubtree(key: ValueKey(id), child: page(id))],
                    ),
                  ),
                  const _OfflineBar(),
                ]),
              ),
            ]),
          );
        }
        return Scaffold(
          body: Stack(children: [
            Positioned.fill(
              child: NotificationListener<ScrollNotification>(
                onNotification: _onScroll,
                child: AnimatedPadding(
                  duration: const Duration(milliseconds: 260),
                  curve: Curves.easeOut,
                  // pages end above the bar, so it never covers their last lines
                  // The home page runs under the crystal bar (it ends with room for it).
                  padding: EdgeInsets.only(bottom: keyboard || ids[index] == 'home' ? 0 : barH + 14 + bottom),
                  child: Column(children: [
                    Expanded(
                      child: IndexedStack(
                        index: index,
                        children: [for (final id in ids) KeyedSubtree(key: ValueKey(id), child: page(id))],
                      ),
                    ),
                    const _OfflineBar(),
                  ]),
                ),
              ),
            ),
            Positioned(
              left: 12,
              right: 12,
              bottom: 10 + bottom,
              height: barH,
              child: AnimatedSlide(
                duration: const Duration(milliseconds: 280),
                curve: Curves.easeOutCubic,
                offset: keyboard ? const Offset(0, 2) : Offset.zero,
                child: IgnorePointer(
                  ignoring: keyboard,
                  child: LayoutBuilder(builder: (context, box) {
                    final full = box.maxWidth - barH - 10;
                    return Stack(children: [
                      // The round search button keeps its place.
                      PositionedDirectional(
                        end: 0,
                        child: PressPulse(
                          depth: .88,
                          child: _Glass(
                          width: barH,
                          height: barH,
                          child: InkWell(
                            customBorder: const CircleBorder(),
                            onTap: () {
                              HapticFeedback.selectionClick();
                              Navigator.of(context).push(MaterialPageRoute(builder: (_) => const EverythingSearchScreen()));
                            },
                            child: Center(child: Icon(Icons.search_rounded, size: 30, color: Pal.ink(context))),
                          ),
                        ),
                        ),
                      ),
                      // The bar: full, or shrunk to one circle while reading down a page.
                      PositionedDirectional(
                        start: 0,
                        child: TweenAnimationBuilder<double>(
                          tween: Tween(end: _collapsed ? 0.0 : 1.0),
                          duration: const Duration(milliseconds: 460),
                          curve: Curves.easeOutBack,
                          builder: (context, t, _) {
                            final w = barH + (full - barH) * t;
                            final open = t.clamp(0.0, 1.0);
                            final cur = dest(ids[index]);
                            return _Glass(
                              width: w < barH ? barH : w,
                              height: barH,
                              child: Stack(children: [
                                if (open > 0.02)
                                  Opacity(
                                    opacity: Curves.easeIn.transform(open),
                                    child: OverflowBox(
                                      alignment: AlignmentDirectional.centerStart,
                                      minWidth: full,
                                      maxWidth: full,
                                      child: AnimatedBuilder(
                                        animation: _slide,
                                        builder: (context, _) => _items(context, full, barH, ids, index, from, dest),
                                      ),
                                    ),
                                  ),
                                if (open < 0.98)
                                  Opacity(
                                    opacity: 1 - open,
                                    child: GestureDetector(
                                      behavior: HitTestBehavior.opaque,
                                      onTap: () => _goTo(_tab),
                                      child: Center(
                                        child: Transform.scale(
                                          scale: 1.15 - 0.15 * open,
                                          child: Icon(cur.$2, color: Pal.accent(context), size: 28),
                                        ),
                                      ),
                                    ),
                                  ),
                              ]),
                            );
                          },
                        ),
                      ),
                    ]);
                  }),
                ),
              ),
            ),
          ]),
        );
      },
    );
  }

  /// The tabs with the lens: it slides to the chosen place, and while a finger slides along the
  /// bar it becomes a drop of glass that follows the finger (as in «تبيان القرآن»).
  Widget _items(BuildContext context, double full, double barH, List<String> ids, int index, int from,
      (IconData, IconData, String, int) Function(String) dest) {
    const pad = 5.0;
    final inner = full - pad * 2;
    final item = inner / ids.length;
    final t = _slide.value;
    final pos = from + (index - from) * Curves.easeOutBack.transform(t);
    final stretch = math.sin(math.pi * t) * item * 0.38 * (index - from).abs().clamp(0, 1);
    final squash = 1 - math.sin(math.pi * t) * 0.14;
    final pillH = barH - pad * 2;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final dark = Pal.dark(context);
    final live = _drag != null;
    double along(double x) => (rtl ? inner - (x - pad) : x - pad).clamp(0.0, inner);
    int at(double x) => (along(x) / item).floor().clamp(0, ids.length - 1);
    final lw = item + 14;
    final dropStart = (_dx - lw / 2).clamp(-4.0, inner - lw + 4.0) + pad;
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragStart: (d) => setState(() {
        _dx = along(d.localPosition.dx);
        _drag = at(d.localPosition.dx);
      }),
      onHorizontalDragUpdate: (d) {
        final i = at(d.localPosition.dx);
        if (i != _drag) HapticFeedback.selectionClick();
        setState(() {
          _dx = along(d.localPosition.dx);
          _drag = i;
        });
      },
      onHorizontalDragCancel: () => setState(() => _drag = null),
      onHorizontalDragEnd: (_) {
        final i = _drag;
        setState(() => _drag = null);
        if (i != null) _goTo(ids[i]);
      },
      child: Stack(children: [
        // At rest: a quiet grey pill under the open place.
        PositionedDirectional(
          start: pad + pos * item - stretch / 2,
          top: pad + (pillH * (1 - squash)) / 2,
          width: item + stretch,
          height: pillH * squash,
          child: AnimatedOpacity(
            duration: const Duration(milliseconds: 160),
            opacity: live ? 0 : 1,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: (dark ? Colors.white : Colors.black).withValues(alpha: dark ? 0.12 : 0.065),
                borderRadius: BorderRadius.circular(32),
              ),
            ),
          ),
        ),
        // Under a sliding finger: the drop of glass.
        AnimatedPositionedDirectional(
          duration: const Duration(milliseconds: 70),
          start: live ? dropStart : pad + index * item - 7,
          top: 2,
          bottom: 2,
          width: lw,
          child: IgnorePointer(
            child: TweenAnimationBuilder<double>(
              tween: Tween<double>(end: live ? 1 : 0),
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOut,
              builder: (_, v, __) => CustomPaint(painter: _DropPainter(v, dark)),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(pad),
          child: Row(children: [
            for (var i = 0; i < ids.length; i++)
              Expanded(
                child: AnimatedScale(
                  scale: live && _drag == i ? 1.14 : 1,
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOut,
                  child: _NavItem(
                    item: dest(ids[i]),
                    selected: live ? _drag == i : i == index,
                    small: ids.length > 6,
                    onTap: () => _goTo(ids[i]),
                  ),
                ),
              ),
          ]),
        ),
      ]),
    );
  }
}

/// The drop of glass under the finger: clear in the middle, bright at the top, a thin sheen of
/// colour round its edge, and a soft shadow under it. [t] is 0 when asleep (nothing drawn).
class _DropPainter extends CustomPainter {
  final double t;
  final bool dark;
  const _DropPainter(this.t, this.dark);

  @override
  void paint(Canvas canvas, Size s) {
    if (t <= 0) return;
    final rr = RRect.fromRectAndRadius(Offset.zero & s, Radius.circular(s.height / 2));
    canvas.drawRRect(
        rr.shift(const Offset(0, 4)),
        Paint()
          ..color = Colors.black.withValues(alpha: (dark ? 0.40 : 0.16) * t)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9));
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
    final hi = RRect.fromRectAndRadius(
        Rect.fromLTWH(s.width * 0.2, 3, s.width * 0.6, s.height * 0.22), Radius.circular(s.height * 0.11));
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

/// Frosted-glass capsule (the bar and the search circle).
class _Glass extends StatelessWidget {
  final double width, height;
  final Widget child;
  const _Glass({required this.width, required this.height, required this.child});

  @override
  Widget build(BuildContext context) {
    final dark = Pal.dark(context);
    final r = BorderRadius.circular(height / 2 + 4);
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        borderRadius: r,
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: dark ? 0.35 : 0.10), blurRadius: 22, offset: const Offset(0, 8)),
          BoxShadow(color: Colors.black.withValues(alpha: dark ? 0.2 : 0.04), blurRadius: 3, offset: const Offset(0, 1)),
        ],
      ),
      child: ClipRRect(
        borderRadius: r,
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 26, sigmaY: 26),
          child: Container(
            decoration: BoxDecoration(
              borderRadius: r,
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: dark
                    ? [Colors.white.withValues(alpha: 0.16 * 0.8), Colors.white.withValues(alpha: 0.07 * 0.8)]
                    : [Colors.white.withValues(alpha: 0.82 * 0.8), Colors.white.withValues(alpha: 0.62 * 0.8)],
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

class _NavItem extends StatelessWidget {
  final (IconData, IconData, String, int) item;
  final bool selected, small;
  final VoidCallback onTap;
  const _NavItem({required this.item, required this.selected, required this.small, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final color = selected ? Pal.accent(context) : Pal.ink(context).withValues(alpha: .86);
    Widget icon = AnimatedScale(
      scale: selected ? 1.16 : 1,
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeOutBack,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 220),
        child: Icon(selected ? item.$2 : item.$1, key: ValueKey(selected), color: color, size: small ? 23 : 25),
      ),
    );
    if (item.$4 > 0) icon = Badge(label: Text('${item.$4}'), child: icon);
    return PressPulse(
      depth: .86,
      child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        icon,
        const SizedBox(height: 2),
        // The whole name, made smaller when it is long («المشايخ الثقات»).
        FittedBox(
          fit: BoxFit.scaleDown,
          child: AnimatedDefaultTextStyle(
            duration: const Duration(milliseconds: 220),
            style: TextStyle(
                fontFamily: kUiFont,
                fontSize: small ? 10 : 11.5,
                height: 1.1,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w700,
                color: color),
            child: Text(item.$3, maxLines: 1, softWrap: false, textScaler: TextScaler.noScaling),
          ),
        ),
      ]),
    ));
  }
}

/// «أنت بلا إنترنت»: a small strip above the buttons while the internet is off.
class _OfflineBar extends StatefulWidget {
  const _OfflineBar();

  @override
  State<_OfflineBar> createState() => _OfflineBarState();
}

class _OfflineBarState extends State<_OfflineBar> {
  @override
  void initState() {
    super.initState();
    Net.instance.start();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Net.instance,
        builder: (context, _) => AnimatedSize(
          duration: const Duration(milliseconds: 250),
          child: !Net.instance.offline
              ? const SizedBox(width: double.infinity)
              : Material(
                  color: const Color(0xFF3A3A3A),
                  child: InkWell(
                    onTap: Net.instance.check,
                    child: const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                      child: Row(children: [
                        Icon(Icons.wifi_off_rounded, color: Colors.white, size: 18),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text('أنت بلا إنترنت — تقرأ المحفوظ في جهازك',
                              style: TextStyle(color: Colors.white, fontSize: 13)),
                        ),
                        Icon(Icons.refresh, color: Colors.white70, size: 18),
                      ]),
                    ),
                  ),
                ),
        ),
      );
}


/// The side column of sections on wide screens.
class _SideNav extends StatelessWidget {
  final List<(IconData, IconData, String, int)> items;
  final int index;
  final ValueChanged<int> onTap;
  final VoidCallback onSearch;
  const _SideNav({required this.items, required this.index, required this.onTap, required this.onSearch});

  @override
  Widget build(BuildContext context) {
    final accent = Pal.accent(context);
    return Container(
      width: 250,
      decoration: BoxDecoration(
        color: Pal.card(context),
        border: BorderDirectional(end: BorderSide(color: Pal.line(context))),
      ),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 22, 14, 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              const ClipOval(child: AppLogo(size: 46)),
              const SizedBox(width: 10),
              Expanded(
                child: Text('الشيخ سلمان العماد',
                    style: TextStyle(fontFamily: kUiFont, fontSize: 20, fontWeight: FontWeight.bold, color: accent)),
              ),
            ]),
            const SizedBox(height: 20),
            Material(
              color: Pal.soft(context),
              borderRadius: BorderRadius.circular(16),
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: onSearch,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  child: Row(children: [
                    Icon(Icons.search_rounded, color: Pal.muted(context)),
                    const SizedBox(width: 8),
                    Text('بحث', style: TextStyle(color: Pal.muted(context), fontSize: 15)),
                  ]),
                ),
              ),
            ),
            const SizedBox(height: 16),
            for (var i = 0; i < items.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Material(
                  color: i == index ? Pal.soft(context) : Colors.transparent,
                  borderRadius: BorderRadius.circular(16),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () => onTap(i),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                      child: Row(children: [
                        Icon(i == index ? items[i].$2 : items[i].$1,
                            color: i == index ? accent : Pal.ink(context).withValues(alpha: .78), size: 25),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(items[i].$3,
                              style: TextStyle(
                                  fontFamily: kUiFont,
                                  fontSize: 16,
                                  fontWeight: i == index ? FontWeight.bold : FontWeight.w600,
                                  color: i == index ? accent : Pal.ink(context))),
                        ),
                        if (items[i].$4 > 0) Badge(label: Text('${items[i].$4}')),
                      ]),
                    ),
                  ),
                ),
              ),
            const Spacer(),
            Text('دروس وفوائد وأجوبة الشيخ\nسلمان بن صالح العماد',
                textAlign: TextAlign.center, style: TextStyle(color: Pal.muted(context), fontSize: 12.5, height: 1.7)),
          ]),
        ),
      ),
    );
  }
}
