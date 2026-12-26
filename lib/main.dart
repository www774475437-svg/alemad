import 'dart:async';
import 'dart:ui' show PointerDeviceKind;
import 'widgets/common.dart';
import 'package:flutter/foundation.dart' show kIsWeb, defaultTargetPlatform, TargetPlatform;
import 'package:flutter/material.dart' hide Icon;
import 'package:flutter/services.dart' show SystemChrome, SystemUiMode, SystemUiOverlayStyle;
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'services/safe_prefs.dart';

import 'config.dart';
import 'data/repository.dart';
import 'screens/fatwa_screen.dart';
import 'screens/home_shell.dart';
import 'screens/onboarding_screen.dart';
import 'screens/splash_screen.dart';
import 'services/cloud.dart';
import 'services/day_log.dart';
import 'services/fresh_posts.dart';
import 'services/live_feed.dart';
import 'services/challenge.dart';
import 'screens/content_screens.dart';
import 'services/notifications.dart';
import 'services/prayer.dart';
import 'services/reminders.dart';
import 'services/profiles.dart';
import 'services/progress.dart';
import 'theme.dart';
import 'services/site_data.dart';
import 'screens/site_screens.dart' show ClipOpener;
import 'services/home_widgets.dart';
import 'services/audio_center.dart';
import 'screens/audio_library.dart' show NowPlayingBar, playerNavKey;
import 'services/quiz.dart';
import 'screens/adhkar_screen.dart';
import 'screens/quiz_screens.dart' show QuizHomeScreen;
import 'screens/profile_screen.dart' show DashboardScreen;
import 'widgets/common.dart' show openFatwa, openUrl;
import 'screens/account_screens.dart' show AdminScreen;
import 'screens/ask_screen.dart' show AskScreen;
import 'screens/quran_screen.dart' show QuranScreen;
import 'screens/live_room.dart' show LiveDoor, LiveOver, LiveRoomScreen;
import 'screens/live_tab.dart' show LiveStrip;
import 'services/live.dart';
import 'services/push.dart';
import 'ui/sf.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (!kIsWeb) SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  await SymAtlas.load();
  await AudioCenter.init();
  playerNavKey = appNavKey;
  final prefs = await SharedPreferences.getInstance();
  appLogo.value = prefs.safeInt('appLogoV2') ?? 0;
  // The site opens at once with the newest answers, then brings the rest
  // of the library in the background (unless a link to one answer was opened).
  final quick = kIsWeb && AppConfig.idFromRoute(Uri.base.fragment) == null;
  await Repository.instance.load(prefs, quick: quick);
  // The sheikh's site index is read after the first screen is up.
  Future.delayed(const Duration(milliseconds: 1200), SiteData.instance.load);
  Repository.onSavedListsChanged = () => Cloud.instance.pushUserData();
  // «تابِع باباً»: a notification for each new answer in a followed chapter.
  Repository.onFreshAnswers = (fresh) {
    final repo = Repository.instance;
    final followed = repo.followedChapters;
    if (followed.isEmpty) return;
    for (final f in fresh.where((f) => followed.contains(f.chapter)).take(3)) {
      OnceNotifications.showNow('جواب جديد في باب ${repo.chapterName(f.chapter)}', f.title);
    }
  };
  runApp(const AlemadApp());
  Cloud.instance.init().then((_) {
    Push.I.onOpen = _openFromPush;
    Live.I.start();
    // a little after the first page, so the phone's question does not cover it
    Future.delayed(const Duration(seconds: 5), Push.I.start);
  });
  // Daily site data first, then the channel itself (new posts within minutes).
  loadFreshPosts().whenComplete(() => LiveFeed.refresh());
  Timer.periodic(const Duration(minutes: 10), (_) => LiveFeed.refresh());
  Future<void>.delayed(const Duration(seconds: 8), () {
    if (Cloud.instance.user != null) Challenges.instance.load();
    // Invites to a challenge by one's number: looked for every 30 seconds
    // while the app is open, and at once when it comes back to the front.
    AppLifecycleListener(onResume: () {
      _openFromWidget();
      HomeWidgets.push();
    });
  });
  // A kind request to rate the app on Google Play: after a week of use,
  // then after a month, then after two months (three times at most).
  Future<void>.delayed(const Duration(seconds: 40), _askRating);
  // A tapped home-screen widget opens its page.
  Future<void>.delayed(const Duration(milliseconds: 1500), _openFromWidget);
  DayLog.instance.start();
  // Reminders and the prayer widget, once the settings have loaded.
  Future<void>.delayed(const Duration(seconds: 12), () async {
    await Reminders.schedule();
    await Reminders.scheduleLessons();
    await Progress.load();
    await Profiles.instance.load(); // pages of the people one follows; «new follower» notice
    await Prayer.instance.load();
    await Prayer.instance.pushWidget();
    await Prayer.instance.scheduleAlerts();
    await Quiz.instance.load();
    await HomeWidgets.push();
  });
  if (quick) Future.delayed(const Duration(milliseconds: 400), Repository.instance.loadRest);
  // Set up the daily notification after the first frame; never blocks startup.
  DailyNotifications.init().then(
    (_) => DailyNotifications.setEnabled(
      Repository.instance.dailyNotification,
      hour: Repository.instance.notifyHour,
      minute: Repository.instance.notifyMinute,
      quiet: true,
    ),
  );
  // A notification to every reader when a new version comes out.
  Future.delayed(const Duration(seconds: 3), UpdateWatch.start);
}

final appNavKey = GlobalKey<NavigatorState>();

/// Pages glide under the finger as on the iPhone, on every phone; a mouse may drag them too.
class _Glide extends MaterialScrollBehavior {
  const _Glide();
  @override
  Set<PointerDeviceKind> get dragDevices => PointerDeviceKind.values.toSet();
  @override
  ScrollPhysics getScrollPhysics(BuildContext context) => const BouncingScrollPhysics(parent: RangeMaintainingScrollPhysics());
  @override
  Widget buildOverscrollIndicator(BuildContext context, Widget child, ScrollableDetails details) => child;
}

/// «الوضع السهل»: roomier buttons everywhere (the letters grow with the text size).
class _Easy extends StatelessWidget {
  final bool on;
  final Widget child;
  const _Easy({required this.on, required this.child});

  @override
  Widget build(BuildContext context) => !on
      ? child
      : Theme(
          data: Theme.of(context).copyWith(
            visualDensity: const VisualDensity(horizontal: 2, vertical: 2),
            materialTapTargetSize: MaterialTapTargetSize.padded,
          ),
          child: child,
        );
}

Future<void> _askRating() async {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
  final p = await SharedPreferences.getInstance();
  final now = DateTime.now().millisecondsSinceEpoch;
  final first = p.safeInt('firstUseAt') ?? now;
  if (!p.containsKey('firstUseAt')) await p.setInt('firstUseAt', now);
  final stage = p.safeInt('rateStage') ?? 0;
  const days = [7, 30, 60];
  if (stage >= days.length || now - first < days[stage] * 86400000) return;
  final ctx = appNavKey.currentContext;
  if (ctx == null) return;
  await p.setInt('rateStage', stage + 1);
  if (!ctx.mounted) return;
  final go = await showDialog<bool>(
    context: ctx,
    builder: (d) => AlertDialog(
      icon: const Icon(Sf.star_rounded, size: 44, color: Color(0xFFC9A227)),
      title: const Text('هل أعجبك التطبيق؟'),
      content: const Text('تقييمك في جوجل بلاي يساعد غيرك على الوصول إلى أجوبة الشيخ، ولا يأخذ منك إلا دقيقة. جزاك الله خيراً.',
          textAlign: TextAlign.center, style: TextStyle(height: 1.8)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('لاحقاً')),
        FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('قيّم التطبيق')),
      ],
    ),
  );
  if (go == true && ctx.mounted) {
    openUrl(ctx, 'https://play.google.com/store/apps/details?id=com.alemad.alemad');
  }
}

/// A touched notification opens what it speaks of.
void _openFromPush(String kind) {
  final Widget? page = switch (kind) {
    'questions' => const AdminScreen(),
    'answer' => const AskScreen(),
    'live' => const LiveRoomScreen(),
    _ => null,
  };
  if (page != null) appNavKey.currentState?.push(MaterialPageRoute(builder: (_) => page));
}

Future<void> _openFromWidget() async {
  final t = await HomeWidgets.takeLaunch();
  final nav = appNavKey.currentState;
  final ctx = appNavKey.currentContext;
  if (t == null || nav == null || ctx == null) return;
  if (t.startsWith('answer:')) {
    final f = Repository.instance.findById(t.substring(7));
    if (f != null) openFatwa(ctx, f);
    return;
  }
  final Widget page = switch (t) {
    'dhikr' => const AdhkarScreen(),
    'quiz' => const QuizHomeScreen(),
    'read' => const DashboardScreen(),
    _ => const SizedBox.shrink(),
  };
  if (page is SizedBox) return;
  nav.push(MaterialPageRoute(builder: (_) => page));
}

/// «/live/<id>»: one broadcast, on now or kept.
String _liveId(String route) => route.length > 6 ? route.substring(6) : '';

/// Routes: "/" home, "/fatwa/<id>" a single fatwa (shareable web link).
Route<dynamic>? onGenerateRoute(RouteSettings settings) {
  final name = settings.name ?? '/';
  if (name.startsWith('/i/')) {
    DayLog.instance.invitedBy(name.substring(3));
  }
  if (name == '/live' || name.startsWith('/live/')) {
    return MaterialPageRoute(settings: settings, builder: (_) => Repository.instance.onboarded ? LiveDoor(id: _liveId(name)) : const OnboardingScreen());
  }
  final clip = clipRoute(name);
  if (clip != null) return MaterialPageRoute(settings: settings, builder: (_) => clip);
  if (name.startsWith('/s/')) {
    return MaterialPageRoute(settings: settings, builder: (_) => SeriesScreen(seriesId: name.substring(3)));
  }
  final routeId = AppConfig.idFromRoute(name);
  if (routeId != null) {
    final f = Repository.instance.findById(routeId);
    if (f != null) {
      return MaterialPageRoute(settings: settings, builder: (_) => FatwaScreen(fatwa: f));
    }
  }
  return MaterialPageRoute(
    settings: const RouteSettings(name: '/'),
    builder: (_) => Repository.instance.onboarded ? const HomeShell() : const OnboardingScreen(),
  );
}

class AlemadApp extends StatelessWidget {
  const AlemadApp({super.key});

  @override
  Widget build(BuildContext context) {
    final repo = Repository.instance;
    return ListenableBuilder(
      listenable: repo,
      builder: (context, _) => MaterialApp(
        navigatorKey: appNavKey,
        title: 'الشيخ سلمان العماد',
        debugShowCheckedModeBanner: false,
        scrollBehavior: const _Glide(),
        locale: const Locale('ar'),
        supportedLocales: const [Locale('ar')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        theme: buildTheme(Brightness.light, kUiFont, repo.palette),
        darkTheme: buildTheme(Brightness.dark, kUiFont, repo.palette),
        themeMode: repo.palette == 'black'
            ? ThemeMode.dark
            : (repo.palette == 'paper' ? ThemeMode.light : repo.effectiveThemeMode),
        builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
          // the page goes under the clock and under the phone's own buttons, in light and in dark
          value: (Theme.of(context).brightness == Brightness.dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark).copyWith(
              statusBarColor: Colors.transparent, systemNavigationBarColor: Colors.transparent, systemNavigationBarContrastEnforced: false,
              systemNavigationBarIconBrightness: Theme.of(context).brightness == Brightness.dark ? Brightness.light : Brightness.dark),
          child: MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(repo.fontScale * (repo.easyMode ? 1.2 : 1.0)),
          ),
          // While a recording plays, a slim bar stays at the top of every page.
          child: _Desk(
            child: _Easy(
            on: repo.easyMode,
            child: ListenableBuilder(
            listenable: Listenable.merge([AudioCenter.instance, QuranScreen.open, LiveStrip.changes]),
            // the open mushaf shows its own reciter
            builder: (context, _) {
              final a = AudioCenter.instance;
              final sound = a.current != null && AudioCenter.own.value == 0 && !(QuranScreen.open.value > 0 && a.current!.url.contains('everyayah.com'));
              LiveStrip.remember();
              final live = LiveStrip.shown || LiveStrip.over;
              if (!sound && !live) return child!;
              Widget under(Widget w) => MediaQuery.removePadding(context: context, removeTop: true, child: w);
              return Column(children: [
                if (live) LiveStrip(onOpen: () => appNavKey.currentState?.push(MaterialPageRoute(builder: (_) => Cloud.instance.liveOn ? const LiveRoomScreen() : const LiveOver()))),
                if (sound) live ? under(const NowPlayingBar()) : const NowPlayingBar(),
                Expanded(child: under(child!)),
              ]);
            },
            ),
          ),
          ),
        )),
        onGenerateRoute: onGenerateRoute,
        // A shared link to one fatwa opens it directly, with home underneath.
        onGenerateInitialRoutes: (initial) {
          if (initial.startsWith('/i/')) DayLog.instance.invitedBy(initial.substring(3));
          if ((initial == '/live' || initial.startsWith('/live/')) && Repository.instance.onboarded) {
            return [
              MaterialPageRoute(settings: const RouteSettings(name: '/'), builder: (_) => const HomeShell()),
              MaterialPageRoute(settings: RouteSettings(name: initial), builder: (_) => LiveDoor(id: _liveId(initial))),
            ];
          }
          final clip = clipRoute(initial);
          if (clip != null) {
            return [
              MaterialPageRoute(settings: const RouteSettings(name: '/'), builder: (_) => const HomeShell()),
              MaterialPageRoute(settings: RouteSettings(name: initial), builder: (_) => clip),
            ];
          }
          if (initial.startsWith('/s/')) {
            return [
              MaterialPageRoute(settings: const RouteSettings(name: '/'), builder: (_) => const HomeShell()),
              MaterialPageRoute(settings: RouteSettings(name: initial), builder: (_) => SeriesScreen(seriesId: initial.substring(3))),
            ];
          }
          final initialId = AppConfig.idFromRoute(initial);
          if (initialId != null) {
            final f = Repository.instance.findById(initialId);
            if (f != null) {
              return [
                MaterialPageRoute(
                    settings: const RouteSettings(name: '/'), builder: (_) => const HomeShell()),
                MaterialPageRoute(
                    settings: RouteSettings(name: initial),
                    builder: (_) => FatwaScreen(fatwa: f)),
              ];
            }
          }
          return [
            MaterialPageRoute(
              settings: const RouteSettings(name: '/'),
              builder: (_) => SplashScreen(
                next: Repository.instance.onboarded ? const HomeShell() : const OnboardingScreen(),
              ),
            ),
          ];
        },
      ),
    );
  }
}


/// On a laptop or a wide screen the app sits in the middle as one tidy
/// sheet, over a calm background, instead of stretching edge to edge.
class _Desk extends StatelessWidget {
  final Widget child;
  const _Desk({required this.child});

  static const maxWidth = 1120.0;

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    if (mq.size.width <= maxWidth + 40) return child;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: dark
              ? const [Color(0xFF0C0C0E), Color(0xFF0C0C0E), Color(0xFF0C0C0E)]
              : const [Color(0xFFE9E9EE), Color(0xFFE9E9EE), Color(0xFFE9E9EE)],
        ),
      ),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 18),
          child: Container(
            width: maxWidth,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(26),
                            boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: dark ? .5 : .16), blurRadius: 40, offset: const Offset(0, 14))],
            ),
            child: MediaQuery(
              data: mq.copyWith(size: Size(maxWidth, mq.size.height - 36)),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}


/// «/p/<list>/<id>/<second>»: a shared moment of a recording.
Widget? clipRoute(String name) {
  if (!name.startsWith('/p/')) return null;
  final parts = name.substring(3).split('/');
  if (parts.length < 2) return null;
  final id = int.tryParse(parts[1]);
  if (id == null) return null;
  return ClipOpener(listKey: parts[0], id: id, second: parts.length > 2 ? int.tryParse(parts[2]) ?? 0 : 0);
}
