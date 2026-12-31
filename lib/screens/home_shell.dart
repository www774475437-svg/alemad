import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart' hide Icon;
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:shared_preferences/shared_preferences.dart';
import '../services/safe_prefs.dart';

import '../config.dart';
import '../theme.dart';
import '../widgets/common.dart';

import '../services/cloud.dart';
import '../services/design.dart';
import '../services/net.dart';
import '../services/live.dart';
import '../services/store_care.dart';
import 'account_screens.dart';
import 'site_screens.dart';
import 'sections.dart';
import 'extra_screens.dart';
import 'ask_screen.dart';
import 'home_tab.dart';
import 'more_tab.dart';
import '../ui/kit.dart' show HeadPane;
import '../ui/nav.dart';
import '../ui/sf.dart';
import 'live_tab.dart';
import 'quran_tab.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  String _tab = 'home';
  final Set<String> _opened = {'home'};
  bool _collapsed = false;

  void _goTo(String id) {
    if (_collapsed) setState(() => _collapsed = false);
    if (id == _tab) {
      // a second press on the open place takes it back to its top
      final c = _tops[id];
      if (c != null && c.hasClients) {
        c.animateTo(0, duration: const Duration(milliseconds: 480), curve: Curves.easeOutCubic);
      }
      return;
    }
    setState(() => _tab = id);
    LiveStrip.here.value = id == 'live';
  }

  final Map<String, ScrollController> _tops = {for (final id in ['home', 'lessons', 'live', 'quran', 'library']) id: ScrollController()};

  void _search() => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const EverythingSearchScreen()));

  void _settings() => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SettingsScreen()));

  @override
  void dispose() {
    for (final c in _tops.values) {
      c.dispose();
    }
    super.dispose();
  }

  /// Going down a page folds the bar into one circle; going up opens it again.
  bool _onScroll(UserScrollNotification n) {
    if (n.metrics.axis != Axis.vertical) return false;
    if (n.direction == ScrollDirection.reverse && !_collapsed && n.metrics.pixels > 40) {
      setState(() => _collapsed = true);
    } else if (n.direction == ScrollDirection.forward && _collapsed) {
      setState(() => _collapsed = false);
    }
    return false;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      LiveStrip.home.value = true;
      if (mounted) LiveStrip.enterAtFirst(context);
      if (mounted) StoreCare.onOpen(context);
      Cloud.instance.watchDesign();
    });
    _showWhatsNewOnce();
  }

  /// After an update, show «ما الجديد» once.
  Future<void> _showWhatsNewOnce() async {
    final prefs = await SharedPreferences.getInstance();
    final seen = prefs.safeString('seenVersion');
    await prefs.setString('seenVersion', AppConfig.version);
    if (seen == null || seen == AppConfig.version || !mounted) return;
    // told before: an update with nothing new for the readers says nothing
    int n(String v) => v.split('.').fold(0, (a, x) => a * 1000 + (int.tryParse(x) ?? 0));
    if (n(seen) >= n(whatsNew.first.$1)) return;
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
      listenable: Listenable.merge([cloud, Design.I]),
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
        final ids = [...Design.I.plan.barShown, if (staff) 'admin'];
        var index = ids.indexOf(_tab);
        if (index < 0) index = 0;
        _opened.add(ids[index]);
        Widget page(String id) {
          // Each page is built the first time it is opened, to start fast.
          if (!_opened.contains(id)) return const SizedBox.shrink();
          return switch (id) {
            'home' => HomeTab(controller: _tops[id]!, onOpenSearch: _search, onOpen: _goTo),
            'lessons' => LessonsTab(controller: _tops[id]!),
            'live' => LiveTab(controller: _tops[id]!),
            'quran' => QuranTab(controller: _tops[id]!),
            'library' => LibraryTab(controller: _tops[id]!),
            'ask' => const AskScreen(tab: true),
            _ => const AdminScreen(),
          };
        }

        (IconData, String, int) dest(String id) => switch (id) {
              'home' => (CupertinoIcons.house_fill, 'الرئيسية', 0),
              'lessons' => (CupertinoIcons.mic_fill, 'الدروس', 0),
              'live' => (CupertinoIcons.dot_radiowaves_left_right, 'البث', cloud.liveOn ? -1 : 0),
              'ask' => (CupertinoIcons.question_circle_fill, 'اسأل الشيخ', cloud.unseenReplies),
              'quran' => (CupertinoIcons.square_grid_2x2_fill, 'تصفح', 0),
              'library' => (CupertinoIcons.bookmark_fill, 'المكتبة', 0),
              _ => (CupertinoIcons.slider_horizontal_3, 'الإدارة', cloud.newQuestions),
            };

        final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
        final body = Column(children: [
          Expanded(
            child: IndexedStack(
              index: index,
              children: [
                for (final id in ids)
                  KeyedSubtree(key: ValueKey(id), child: TickerMode(enabled: id == ids[index], child: page(id))),
              ],
            ),
          ),
          const _OfflineBar(),
        ]);
        // Laptop and wide screens: the sections stand in a side column.
        if (MediaQuery.sizeOf(context).width >= 900) {
          return Scaffold(
            body: Row(children: [
              _SideNav(items: [for (final id in ids) dest(id)], index: index, onTap: (i) => _goTo(ids[i]), onSearch: _search, onSettings: _settings),
              Expanded(child: body),
            ]),
          );
        }
        return Scaffold(
          resizeToAvoidBottomInset: ids[index] == 'admin' || ids[index] == 'ask',
          body: Stack(children: [
            Positioned.fill(
              child: NotificationListener<UserScrollNotification>(
                onNotification: _onScroll,
                child: (ids[index] == 'admin' || ids[index] == 'ask')
                    ? Padding(padding: EdgeInsets.only(bottom: keyboard ? 0 : 76 + MediaQuery.paddingOf(context).bottom), child: body)
                    : body,
              ),
            ),
            // what scrolls under the clock and the battery fades there, so they stay clear to read
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: MediaQuery.paddingOf(context).top,
              child: IgnorePointer(child: ColoredBox(color: Pal.bg(context).withValues(alpha: .90))),
            ),
            // the search and the settings: the same place on every page, over what scrolls
            PositionedDirectional(
              top: MediaQuery.paddingOf(context).top + 8,
              end: 16,
              child: HeadPane(
                onSearch: _search,
                onSettings: _settings,
                // over «البث» the sheikh has the settings of the broadcast itself
                onLive: ids[index] == 'live' && (staff || Live.I.speaker) ? () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const LiveSettingsScreen())) : null,
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: AnimatedSlide(
                duration: const Duration(milliseconds: 280),
                curve: Curves.easeOutCubic,
                offset: keyboard ? const Offset(0, 2) : Offset.zero,
                child: SafeArea(
                  top: false,
                  minimum: const EdgeInsets.only(bottom: 6),
                  child: NavBar(
                    items: [for (final id in ids) dest(id)],
                    selected: index,
                    collapsed: _collapsed,
                    onTap: (i) => _goTo(ids[i]),
                    onExpand: () => setState(() => _collapsed = false),
                  ),
                ),
              ),
            ),
          ]),
        );
      },
    );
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
                        Icon(Sf.wifi_off_rounded, color: Colors.white, size: 18),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text('أنت بلا إنترنت، تقرأ المحفوظ في جهازك',
                              style: TextStyle(color: Colors.white, fontSize: 13)),
                        ),
                        Icon(Sf.refresh, color: Colors.white70, size: 18),
                      ]),
                    ),
                  ),
                ),
        ),
      );
}


/// The side column of sections on wide screens.
class _SideNav extends StatelessWidget {
  final List<(IconData, String, int)> items;
  final int index;
  final ValueChanged<int> onTap;
  final VoidCallback onSearch, onSettings;
  const _SideNav({required this.items, required this.index, required this.onTap, required this.onSearch, required this.onSettings});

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
                    Icon(Sf.search_rounded, color: Pal.muted(context)),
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
                        Icon(items[i].$1,
                            color: i == index ? accent : Pal.ink(context).withValues(alpha: .78), size: 25),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(items[i].$2,
                              style: TextStyle(
                                  fontFamily: kUiFont,
                                  fontSize: 16,
                                  fontWeight: i == index ? FontWeight.bold : FontWeight.w600,
                                  color: i == index ? accent : Pal.ink(context))),
                        ),
                        if (items[i].$3 != 0) Badge(smallSize: 9, label: items[i].$3 < 0 ? null : Text('${items[i].$3}')),
                      ]),
                    ),
                  ),
                ),
              ),
            const Spacer(),
            ListTile(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              leading: Icon(CupertinoIcons.gear_alt_fill, color: Pal.ink(context).withValues(alpha: .78), size: 25),
              title: Text('الإعدادات', style: TextStyle(fontFamily: kUiFont, fontSize: 16, fontWeight: FontWeight.w600, color: Pal.ink(context))),
              onTap: onSettings,
            ),
            const SizedBox(height: 14),
            Text('دروس وفوائد وأجوبة الشيخ\nسلمان بن صالح العماد',
                textAlign: TextAlign.center, style: TextStyle(color: Pal.muted(context), fontSize: 12.5, height: 1.7)),
          ]),
        ),
      ),
    );
  }
}
