import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart' hide Icon;
import 'package:shared_preferences/shared_preferences.dart';
import '../services/safe_prefs.dart';
import 'package:flutter/services.dart';

import '../config.dart';
import '../services/notifications.dart';

import '../data/repository.dart';
import '../services/books_store.dart';
import '../data/models.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'ask_screen.dart';
import 'audio_library.dart';
import 'my_benefits.dart' show MyBenefitsScreen;
import 'site_screens.dart' show StorageScreen;
import 'recommended_books.dart';
import 'channel_screen.dart';
import 'account_screens.dart';
import 'accounts_screen.dart';
import 'adhkar_screen.dart';
import 'lessons_search_screen.dart';
import 'package:share_plus/share_plus.dart';
import 'content_screens.dart';
import 'extra_screens.dart';
import 'review_screen.dart';
import 'quiz_screens.dart';
import 'prayer_screen.dart';
import 'tools_screens.dart';
import 'profile_screen.dart';
import 'widgets_screen.dart';
import 'hijri_screen.dart';
import '../widgets/sky_card.dart';
import '../services/cloud.dart';
import '../services/prayer.dart';
import '../services/push.dart';
import '../ui/cards.dart';
import '../ui/kit.dart' hide kTones;
import '../ui/sf.dart';

class MoreTab extends StatelessWidget {
  final ScrollController controller;
  const MoreTab({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    final repo = Repository.instance;
    void go(Widget w) => pushPage<void>(context, w);
    return Scaffold(
      body: ListenableBuilder(
        listenable: Listenable.merge([repo, Cloud.instance]),
        builder: (context, _) {
          final c = Cloud.instance;
          final staff = c.ready && c.isAdmin;
          return ListView(
            controller: controller,
            padding: EdgeInsets.only(top: MediaQuery.paddingOf(context).top, bottom: barRoom(context)),
            children: [
              const PageHead(title: 'المزيد'),
              const MyPageCard(),
              PrayerCard(onTap: () => openPrayer(context), margin: const EdgeInsets.fromLTRB(16, 4, 16, 10)),
              SoftCard(
                margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                padding: const EdgeInsets.fromLTRB(13, 14, 13, 13),
                onTap: () => go(const AdhkarScreen()),
                child: Column(children: [
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 3),
                    child: CardHead(icon: CupertinoIcons.leaf_arrow_circlepath, color: Color(0xFF34C759), title: 'الأذكار', line: 'حصن المسلم كاملًا، وعدّاد التسبيح'),
                  ),
                  const SizedBox(height: 12),
                  Row(children: [
                    TintTile(CupertinoIcons.number_circle_fill, 'التسبيح', const Color(0xFF007AFF), () => go(const TasbihScreen())),
                    TintTile(CupertinoIcons.calendar, 'الهجري', const Color(0xFFAF52DE), () => go(const HijriScreen())),
                    if (c.zakatOn || c.isAdmin)
                      TintTile(CupertinoIcons.plus_slash_minus, 'الزكاة', const Color(0xFFFF9500), () => go(const ZakatScreen()))
                    else
                      TintTile(CupertinoIcons.chart_bar_fill, 'الإحصائيات', const Color(0xFFFF9500), () => go(const StatsScreen())),
                  ]),
                ]),
              ),
              GroupCard(title: 'طلب العلم', children: [
                GroupTile(icon: CupertinoIcons.lightbulb_fill, title: 'اسأل الدروس', subtitle: 'يجد لك الدقيقة التي تكلّم فيها الشيخ عن مسألتك', onTap: () => go(const LessonsSearchScreen())),
                GroupTile(icon: CupertinoIcons.question_circle_fill, title: 'الأسئلة والأجوبة', subtitle: 'اختبر علمك بأسئلة الشيخ، والمتصدرون', onTap: () => openQuiz(context)),
                if (lessonsVisible() || c.isAdmin) GroupTile(icon: CupertinoIcons.calendar_today, title: 'جدول الدروس', onTap: () => go(const LessonsScreen())),
                GroupTile(icon: CupertinoIcons.book_fill, title: 'كتب ينصح بها الشيخ', subtitle: 'كتب مختارة لطلبة العلم', onTap: () => go(const RecommendedBooksScreen())),
                GroupTile(icon: CupertinoIcons.chart_bar_fill, title: 'الأكثر قراءة', onTap: () => go(const MostReadScreen())),
              ]),
              if (staff)
                GroupCard(title: 'أدوات المشرفين', children: [
                  if (c.isFullAdmin) ...[
                    GroupTile(
                      icon: CupertinoIcons.lightbulb_fill,
                      title: 'الذكاء الاصطناعي في بحث كتب الثقات',
                      subtitle: 'يقسّم السؤال إلى مسائله',
                      trailing: Switch(value: c.aiEnabled, onChanged: (v) => c.setConfig('ai', {'enabled': v, 'summary': c.aiSummary}, 'تشغيل/إيقاف الذكاء')),
                    ),
                    GroupTile(
                      icon: CupertinoIcons.text_alignright,
                      title: 'الحكم المختصر الآلي',
                      subtitle: 'تلخيص من نصوص الشيخ؛ أطفئه لتُعرض النصوص وحدها',
                      trailing: Switch(
                          value: c.aiSummary,
                          onChanged: c.aiEnabled ? (v) => c.setConfig('ai', {'enabled': true, 'summary': v}, 'تشغيل/إيقاف الحكم المختصر') : null),
                    ),
                  ],
                  GroupTile(
                      icon: CupertinoIcons.checkmark_seal_fill,
                      title: 'المتحقق منه وغير المتحقق منه',
                      subtitle: 'غير المتحقق منه: صحّح وانقل ثم تحقّق، والمتحقق منه في تبويب مستقل',
                      onTap: () => go(const ReviewScreen())),
                  GroupTile(icon: CupertinoIcons.eye_slash_fill, title: 'المنشورات المخفية', onTap: () => go(const HiddenScreen())),
                ]),
              GroupCard(title: 'الشيخ وحساباته', children: [
                GroupTile(icon: CupertinoIcons.globe, title: 'موقع الشيخ الرسمي', onTap: () => openUrl(context, 'https://sh-salman.com')),
                GroupTile(icon: CupertinoIcons.person_crop_circle_fill, title: 'عن الشيخ', onTap: () => go(const AboutSheikhScreen())),
                GroupTile(icon: CupertinoIcons.paperplane_fill, title: 'من قناة الشيخ', onTap: () => go(const ChannelScreen())),
                if (c.schedule.trim().isNotEmpty)
                  GroupTile(
                    icon: CupertinoIcons.calendar_today,
                    title: 'جدول دروس الشيخ',
                    onTap: () => showDialog(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        title: const Text('جدول دروس الشيخ'),
                        content: SingleChildScrollView(child: SelectableText(c.schedule, style: const TextStyle(height: 1.9))),
                        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إغلاق'))],
                      ),
                    ),
                  ),
                GroupTile(icon: CupertinoIcons.link, title: 'حسابات الشيخ الرسمية', onTap: () => _links(context)),
                GroupTile(icon: CupertinoIcons.play_rectangle_fill, title: 'المرئيات', onTap: () => go(const VideosScreen())),
                GroupTile(icon: CupertinoIcons.mic_fill, title: 'التسجيلات الصوتية من القناة', onTap: () => go(const AudioLibraryScreen())),
                GroupTile(icon: CupertinoIcons.person_2_fill, title: 'المشايخ الثقات المعتمدون', onTap: () => go(const ScholarsScreen())),
                GroupTile(icon: CupertinoIcons.speaker_2_fill, title: 'قنوات وحسابات أنصح بها', onTap: () => go(const AccountsScreen())),
              ]),
              GroupCard(title: 'التواصل', children: [
                GroupTile(
                    icon: CupertinoIcons.chat_bubble_2_fill,
                    title: 'اسأل الشيخ',
                    trailing: c.unseenReplies > 0 ? Badge(label: Text('${c.unseenReplies}')) : null,
                    onTap: () => go(const AskScreen())),
                GroupTile(icon: CupertinoIcons.chevron_left_slash_chevron_right, title: 'تواصل مع المطوّر', subtitle: repo.developerName, onTap: () => openUrl(context, repo.developerUrl)),
                GroupTile(
                    icon: CupertinoIcons.share_up,
                    title: 'أرسل التطبيق لصديق',
                    onTap: () {
                      c.countAppShare();
                      Share.share(shareAppText());
                    }),
              ]),
              GroupCard(title: 'التطبيق', children: [
                GroupTile(icon: CupertinoIcons.bell_fill, title: 'الإشعارات', subtitle: 'البث، وجواب الشيخ، والصلاة، والأذكار', onTap: () => go(const NotificationsScreen())),
                GroupTile(icon: CupertinoIcons.chart_bar_fill, title: 'الإحصائيات', subtitle: 'ما قرأته وما سمعته كل يوم', onTap: () => go(const StatsScreen())),
                GroupTile(icon: CupertinoIcons.gear_alt_fill, title: 'الإعدادات', subtitle: 'المظهر والخط، والتنزيلات، والنسخ الاحتياطي', onTap: () => go(const AppSettingsScreen())),
                GroupTile(icon: CupertinoIcons.cloud_download_fill, title: 'ما نزّلته', subtitle: 'الصوتيات والكتب على هاتفك، واحذف منها ما تشاء', onTap: () => go(const StorageScreen())),
                GroupTile(icon: CupertinoIcons.info_circle_fill, title: 'عن التطبيق', subtitle: 'ما الجديد، اقتراح للمطوّر، سياسة الخصوصية', onTap: () => go(const AboutAppScreen())),
              ]),
            ],
          );
        },
      ),
    );
  }

  static String? _nextPrayer() {
    final n = Prayer.instance.next();
    return n == null ? 'بحسب مدينتك، على هاتفك وحده' : '${Prayer.names[n.$1]} ${prayerClock(n.$2)}، بعد ${prayerLeft(n.$2.difference(DateTime.now()))}';
  }

  void _links(BuildContext context) => showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        builder: (ctx) => SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: 14),
            child: GroupCard(title: 'حسابات الشيخ الرسمية', children: [
              for (final l in Repository.instance.sheikhLinks)
                GroupTile(
                    icon: platformIcon(l.platform),
                    title: l.name,
                    subtitle: l.url.isEmpty ? 'يُضاف قريباً' : null,
                    onTap: l.url.isEmpty ? null : () => openUrl(context, l.url)),
            ]),
          ),
        ),
      );
}

/// What the reader read this month, with his monthly goal (shown in «صفحتي»).
class ReaderStats extends StatefulWidget {
  final int count;
  const ReaderStats({super.key, required this.count});

  @override
  State<ReaderStats> createState() => _ReaderStatsState();
}

class _ReaderStatsState extends State<ReaderStats> {
  int _goal = 30;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) {
      if (mounted) setState(() => _goal = p.safeInt('monthGoal') ?? 30);
    });
  }

  Future<void> _setGoal() async {
    final v = await showModalBottomSheet<int>(
      context: context,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Padding(
            padding: EdgeInsets.all(14),
            child: Text('هدفك في الشهر', style: TextStyle(fontFamily: 'Tajawal', fontWeight: FontWeight.bold, fontSize: 18)),
          ),
          Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: [
            for (final n in const [10, 20, 30, 50, 100, 200])
              ChoiceChip(label: Text('$n جواباً'), selected: n == _goal, onSelected: (_) => Navigator.pop(c, n)),
          ]),
          const SizedBox(height: 18),
        ]),
      ),
    );
    if (v == null) return;
    (await SharedPreferences.getInstance()).setInt('monthGoal', v);
    if (mounted) setState(() => _goal = v);
  }

  @override
  Widget build(BuildContext context) {
    final count = widget.count;
    final done = count >= _goal;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: Material(
        borderRadius: BorderRadius.circular(22),
        clipBehavior: Clip.antiAlias,
        elevation: 3,
        child: Ink(
          decoration: const BoxDecoration(
            color: Color(0xFF8B5A27),
          ),
          child: Column(children: [
            InkWell(
              onTap: _setGoal,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                child: Row(children: [
                  SizedBox(
                    width: 74,
                    height: 74,
                    child: Stack(fit: StackFit.expand, children: [
                      CircularProgressIndicator(
                        value: (count / _goal).clamp(0.0, 1.0),
                        strokeWidth: 7,
                        strokeCap: StrokeCap.round,
                        backgroundColor: Colors.white24,
                        color: Colors.white,
                      ),
                      Center(
                        child: Column(mainAxisSize: MainAxisSize.min, children: [
                          Text('$count',
                              style: const TextStyle(
                                  fontFamily: 'Tajawal', color: Colors.white, fontSize: 24, fontWeight: FontWeight.bold, height: 1)),
                          Text('من $_goal', style: const TextStyle(color: Colors.white70, fontSize: 11.5)),
                        ]),
                      ),
                    ]),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const Text('قراءتي هذا الشهر',
                          style: TextStyle(fontFamily: 'Tajawal', color: Colors.white, fontSize: 16.5, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 4),
                      Text(
                        count == 0
                            ? 'لم تقرأ جواباً بعد، ابدأ اليوم'
                            : done
                                ? 'أتممت هدفك، بارك الله فيك 🌿'
                                : 'بقي ${_goal - count} لتتم هدفك، بارك الله فيك',
                        style: const TextStyle(color: Colors.white, height: 1.5),
                      ),
                      const Text('اضغط لتغيير الهدف', style: TextStyle(color: Colors.white60, fontSize: 11.5)),
                    ]),
                  ),
                ]),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

class _Group extends StatelessWidget {
  final String text;
  const _Group(this.text);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 18, 24, 8),
        child: Text(text, style: TextStyle(fontFamily: kUiFont, color: accentOf(context), fontWeight: FontWeight.w700, fontSize: 16)),
      );
}

class _Section extends StatelessWidget {
  final List<Widget> children;
  const _Section({required this.children});

  @override
  Widget build(BuildContext context) => RowsCard(indent: 64, children: children);
}

class _IconBox extends StatelessWidget {
  final IconData icon;
  const _IconBox(this.icon);

  @override
  Widget build(BuildContext context) => IconSquare(icon, size: 32, color: rowTint(context, icon));
}


/// Downloads every book the reader does not have yet, one after another.
class _DownloadAll extends StatefulWidget {
  const _DownloadAll();

  @override
  State<_DownloadAll> createState() => _DownloadAllState();
}

class _DownloadAllState extends State<_DownloadAll> {
  int _done = 0;
  int _total = 0;
  int _failed = 0;
  double _part = 0;
  bool _stop = false;
  bool _finished = false;

  @override
  void initState() {
    super.initState();
    _run();
  }

  Future<void> _run() async {
    final books = Repository.instance.books;
    final todo = <Book>[];
    for (final b in books) {
      if (await BooksStore.cachedFile(b) == null) todo.add(b);
    }
    if (!mounted) return;
    setState(() => _total = todo.length);
    for (final b in todo) {
      if (_stop || !mounted) break;
      try {
        await BooksStore.download(b, (p) {
          if (mounted) setState(() => _part = p < 0 ? 0 : p);
        });
      } catch (_) {
        _failed++;
      }
      if (mounted) setState(() => _done++);
    }
    if (mounted) setState(() => _finished = true);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('تحميل الكتب'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_total == 0 && !_finished)
            const Text('جارٍ التحقق…')
          else if (_finished)
            Text(_total == 0
                ? 'كل الكتب محمّلة على جهازك ✅'
                : 'انتهى التحميل: ${_done - _failed} من $_total${_failed > 0 ? '، وتعذّر $_failed' : ''}')
          else ...[
            Text('الكتاب ${_done + 1} من $_total'),
            const SizedBox(height: 10),
            LinearProgressIndicator(value: (_done + _part) / _total),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () {
            _stop = true;
            Navigator.pop(context);
          },
          child: Text(_finished ? 'تم' : 'إيقاف'),
        ),
      ],
    );
  }
}


/// «شعار التطبيق»: the reader picks one of the logos.
class _LogoPicker extends StatelessWidget {
  const _LogoPicker();

  static const _channel = MethodChannel('alemad/icon');

  Future<void> _pick(BuildContext context, int i) async {
    appLogo.value = i;
    final p = await SharedPreferences.getInstance();
    await p.setInt('appLogoV2', i);
    if (!kIsWeb) {
      try {
        await _channel.invokeMethod('set', i);
      } catch (_) {}
    }
    if (context.mounted) {
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(kIsWeb ? 'تم تغيير الشعار ✅' : 'تم تغيير الشعار ✅ قد يتأخر تغيّر أيقونة الجوال قليلاً')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('شعار التطبيق', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
            const SizedBox(height: 14),
            ValueListenableBuilder<int>(
              valueListenable: appLogo,
              builder: (context, cur, _) => Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  for (var i = 0; i < logoAssets.length; i++)
                    GestureDetector(
                      onTap: () => _pick(context, i),
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(22),
                          border: Border.all(color: i == cur ? kGold : Colors.transparent, width: 3),
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(18),
                          child: Image.asset(logoAssets[i], width: 88, height: 88, fit: BoxFit.cover, cacheWidth: 264),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}


/// A choice among three or four, each with its mark over its name, sliding like the phone's own.
class _Choice<T> extends StatelessWidget {
  final List<(T, IconData, String)> items;
  final T value;
  final ValueChanged<T> onChanged;
  const _Choice({required this.items, required this.value, required this.onChanged});
  @override
  Widget build(BuildContext context) {
    final dark = isDark(context);
    return Container(
      margin: const EdgeInsets.fromLTRB(14, 14, 14, 14),
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(color: dark ? Colors.white.withValues(alpha: .10) : const Color(0x1F767680), borderRadius: BorderRadius.circular(24)),
      child: Row(children: [
        for (final it in items)
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                HapticFeedback.selectionClick();
                onChanged(it.$1);
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOutCubic,
                padding: const EdgeInsets.symmetric(vertical: 9),
                decoration: BoxDecoration(
                  color: it.$1 == value ? (dark ? const Color(0xFF636366) : Colors.white) : Colors.transparent,
                  borderRadius: BorderRadius.circular(21),
                  boxShadow: it.$1 == value && !dark ? const [BoxShadow(color: Color(0x1F000000), blurRadius: 8, offset: Offset(0, 2))] : null,
                ),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Icon(it.$2, size: 22, color: it.$1 == value ? accentOf(context) : mutedOf(context)),
                  const SizedBox(height: 4),
                  FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(it.$3,
                          maxLines: 1,
                          style: TextStyle(
                              fontFamily: kUiFont, fontSize: 12.8, height: 1.3, fontWeight: FontWeight.w700, color: it.$1 == value ? accentOf(context) : mutedOf(context)))),
                ]),
              ),
            ),
          ),
      ]),
    );
  }
}

/// A row that opens a small menu of choices, with the chosen one at its end.
class _Pick<T> extends StatelessWidget {
  final IconData icon;
  final String title;
  final T value;
  final List<(T, String)> items;
  final ValueChanged<T> onChanged;
  const _Pick({required this.icon, required this.title, required this.value, required this.items, required this.onChanged});
  @override
  Widget build(BuildContext context) => Builder(
        builder: (b) => GroupTile(
          icon: icon,
          title: title,
          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
            Text([for (final i in items) if (i.$1 == value) i.$2].firstOrNull ?? items.first.$2,
                style: TextStyle(fontFamily: kUiFont, fontSize: 14.5, color: mutedOf(context))),
            const SizedBox(width: 5),
            Icon(CupertinoIcons.chevron_up_chevron_down, size: 14, color: mutedOf(context)),
          ]),
          onTap: () async {
            final v = await showGlassMenuFrom<int>(b, [
              for (var i = 0; i < items.length; i++) MenuItem(i, items[i].$2, items[i].$1 == value ? CupertinoIcons.checkmark_alt : null),
            ]);
            if (v != null) onChanged(items[v].$1);
          },
        ),
      );
}

const _fontNames = {'Amiri': 'أميري', 'Tajawal': 'تجوّل', 'ReemKufi': 'ريم كوفي', '': 'خط الجهاز'};
const _paletteNames = {'teal': 'بنّي', 'green': 'كحلي', 'black': 'أسود', 'paper': 'ورقي'};

/// «الإعدادات»: what is used most stands on this page, the rest one press behind it.
class AppSettingsScreen extends StatelessWidget {
  const AppSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final repo = Repository.instance;
    return Scaffold(
      appBar: AppBar(title: const Text('الإعدادات')),
      body: ListenableBuilder(
        listenable: Listenable.merge([repo, Cloud.instance]),
        builder: (context, _) {
          final u = Cloud.instance.user;
          void go(Widget w) => pushPage<void>(context, w);
          return ListView(padding: const EdgeInsets.only(top: 4, bottom: 40), children: [
            GroupCard(children: [
              GroupTile(
                  icon: CupertinoIcons.person_crop_circle_fill,
                  title: 'الحساب',
                  subtitle: u == null ? 'سجّل بأبل أو جوجل، فتبقى محفوظاتك معك' : (u.displayName ?? u.email ?? 'مسجّل الدخول'),
                  onTap: () => go(const AccountScreen())),
            ]),
            GroupCard(title: 'المظهر', children: [
              // 3 = dark after sunset, light by day.
              _Choice<int>(
                items: [
                  (ThemeMode.system.index, CupertinoIcons.circle_lefthalf_fill, 'حسب الجهاز'),
                  (ThemeMode.light.index, CupertinoIcons.sun_max_fill, 'فاتح'),
                  (ThemeMode.dark.index, CupertinoIcons.moon_fill, 'ليلي'),
                  (3, CupertinoIcons.sunset_fill, 'بعد المغرب'),
                ],
                value: repo.autoNight ? 3 : repo.themeMode.index,
                onChanged: (v) {
                  repo.setAutoNight(v == 3);
                  if (v != 3) repo.setThemeMode(ThemeMode.values[v]);
                },
              ),
              GroupTile(
                  icon: CupertinoIcons.paintbrush_fill,
                  title: 'الألوان والخط',
                  subtitle: '${_paletteNames[repo.palette] ?? 'بنّي'} · ${_fontNames[repo.fontFamily] ?? 'أميري'}',
                  onTap: () => go(const LookScreen())),
            ]),
            GroupCard(title: 'التذكيرات', children: [
              GroupTile(
                  icon: CupertinoIcons.bell_fill, title: 'الإشعارات', subtitle: 'البث، وجواب الشيخ، والصلاة، والأذكار', onTap: () => go(const NotificationsScreen())),
              GroupTile(icon: Sf.mosque, title: 'أوقات الصلاة والقبلة', subtitle: Prayer.instance.place.isEmpty ? 'اختر مدينتك وطريقة الحساب' : Prayer.instance.place, onTap: () => openPrayer(context)),
              _Pick<int>(
                icon: CupertinoIcons.flame_fill,
                title: 'الوِرد اليومي من الأجوبة',
                value: repo.wirdTarget,
                items: const [(0, 'بدون'), (1, 'جواب'), (3, '3 أجوبة'), (5, '5 أجوبة'), (10, '10 أجوبة')],
                onChanged: repo.setWirdTarget,
              ),
              GroupTile(
                  icon: Sf.widgets_outlined, title: 'ويدجت الشاشة الرئيسية', subtitle: 'جواب اليوم، وذِكر، والمواقيت', onTap: () => go(const WidgetsScreen())),
            ]),
            GroupCard(title: 'التخزين', children: [
              GroupTile(icon: CupertinoIcons.cloud_download_fill, title: 'ما نزّلته', subtitle: 'الصوتيات والكتب على هاتفك', onTap: () => go(const StorageScreen())),
              if (!kIsWeb)
                GroupTile(
                    icon: Sf.download_for_offline_outlined,
                    title: 'نزّل كل الكتب',
                    subtitle: 'لتقرأها بلا إنترنت',
                    onTap: () => showDialog(context: context, barrierDismissible: false, builder: (_) => const _DownloadAll())),
              GroupTile(icon: Sf.backup_outlined, title: 'النسخة الاحتياطية', onTap: () => go(const BackupScreen())),
            ]),
            GroupCard(title: 'نشر التطبيق', children: [
              GroupTile(icon: Sf.qr_code_2, title: 'رمز التطبيق', subtitle: 'يصوّره صاحبك فيفتح التطبيق', onTap: () => go(const QrScreen())),
              if (AppConfig.playStoreUrl.isNotEmpty) GroupTile(icon: Sf.shop, title: 'جوجل بلاي', onTap: () => openUrl(context, AppConfig.playStoreUrl)),
              if (AppConfig.appStoreUrl.isNotEmpty) GroupTile(icon: Sf.apple, title: 'آبل ستور', onTap: () => openUrl(context, AppConfig.appStoreUrl)),
            ]),
          ]);
        },
      ),
    );
  }
}

/// «الألوان والخط»: colour, typeface, sizes, and the logo.
class LookScreen extends StatelessWidget {
  const LookScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final repo = Repository.instance;
    return Scaffold(
      appBar: AppBar(title: const Text('الألوان والخط')),
      body: ListenableBuilder(
        listenable: Listenable.merge([repo, appLogo]),
        builder: (context, _) => ListView(padding: const EdgeInsets.only(top: 4, bottom: 40), children: [
          GroupCard(title: 'اللون', children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
              child: Row(children: [
                for (final (id, c) in const [('teal', Color(0xFF8B5A27)), ('green', Color(0xFF1E3A5F)), ('black', Color(0xFF1C1C1E)), ('paper', Color(0xFFC9A66B))])
                  Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        repo.setPalette(id);
                      },
                      child: Column(children: [
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: repo.palette == id ? accentOf(context) : Colors.transparent, width: 2.4)),
                          child: Orb(repo.palette == id ? CupertinoIcons.checkmark_alt : null, c, size: 48, child: repo.palette == id ? null : const SizedBox()),
                        ),
                        const SizedBox(height: 5),
                        Text(_paletteNames[id]!, style: TextStyle(fontFamily: kUiFont, fontSize: 13, fontWeight: FontWeight.w700, color: inkOf(context))),
                      ]),
                    ),
                  ),
              ]),
            ),
          ]),
          GroupCard(title: 'الخط', children: [
            _Pick<String>(
              icon: CupertinoIcons.textformat,
              title: 'خط القراءة',
              value: repo.fontFamily,
              items: [for (final e in _fontNames.entries) (e.key, e.value)],
              onChanged: repo.setFontFamily,
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Row(children: [
                IconSquare(CupertinoIcons.textformat_size, size: 32, color: rowTint(context, CupertinoIcons.textformat_size)),
                const SizedBox(width: 14),
                Text('الحجم', style: TextStyle(fontFamily: kUiFont, fontWeight: FontWeight.w500, fontSize: 16.5, color: inkOf(context))),
                Expanded(child: Slider(value: repo.fontScale.clamp(.85, 1.5), min: .85, max: 1.5, divisions: 13, onChanged: repo.setFontScale)),
              ]),
            ),
            GroupTile(
              icon: Sf.text_increase,
              title: 'الخط الكبير',
              subtitle: 'لمن يحتاج خطًّا أوضح',
              trailing: Switch(
                  value: repo.fontScale >= 1.3,
                  onChanged: (v) {
                    repo.setFontScale(v ? 1.35 : 1.0);
                    repo.saveReadingScale(v ? 1.3 : 1.0);
                  }),
            ),
            GroupTile(
              icon: CupertinoIcons.eyeglasses,
              title: 'الوضع السهل',
              subtitle: 'خط أكبر وأزرار أوسع، أريح لكبار السن',
              trailing: Switch(value: repo.easyMode, onChanged: repo.setEasyMode),
            ),
          ]),
          GroupCard(title: 'الشعار', children: [
            GroupTile(
              icon: Sf.palette_outlined,
              title: 'شعار التطبيق',
              subtitle: 'في التطبيق وعلى شاشة الهاتف',
              trailing: ClipRRect(borderRadius: BorderRadius.circular(9), child: const AppLogo(size: 38)),
              onTap: () => showModalBottomSheet(context: context, showDragHandle: true, builder: (_) => const _LogoPicker()),
            ),
          ]),
        ]),
      ),
    );
  }
}

/// «الإشعارات»: everything the app may call the reader for, in one place.
class NotificationsScreen extends StatelessWidget {
  const NotificationsScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final repo = Repository.instance, c = Cloud.instance;
    void go(Widget w) => pushPage<void>(context, w);
    return Scaffold(
      appBar: AppBar(title: const Text('الإشعارات')),
      body: ListenableBuilder(
        listenable: Listenable.merge([repo, c, Push.I, Prayer.instance]),
        builder: (context, _) {
          final alerts = Prayer.instance.alerts.length;
          return ListView(padding: const EdgeInsets.only(top: 4, bottom: 40), children: [
            if (kIsWeb)
              const SoftCard(
                margin: EdgeInsets.fromLTRB(16, 6, 16, 6),
                child: Text('الإشعارات في تطبيق الهاتف.', textAlign: TextAlign.center, style: TextStyle(fontFamily: kUiFont, height: 1.6)),
              ),
            GroupCard(title: 'من الشيخ', children: [
              GroupTile(
                icon: CupertinoIcons.dot_radiowaves_left_right,
                title: 'البث المباشر',
                subtitle: 'حين يبدأ الشيخ درسًا أو خطبة',
                trailing: Switch(value: Push.I.live, onChanged: kIsWeb ? null : Push.I.setLive),
              ),
              GroupTile(
                icon: CupertinoIcons.chat_bubble_2_fill,
                title: 'جواب سؤالك',
                subtitle: c.user == null ? 'سجّل الدخول ليصلك جواب الشيخ' : 'يصلك حين يجيبك الشيخ',
                trailing: c.user == null ? null : Icon(CupertinoIcons.checkmark_circle_fill, size: 23, color: rowTint(context, CupertinoIcons.chat_bubble_2_fill)),
                onTap: () => go(c.user == null ? const AccountScreen() : const AskScreen()),
              ),
              if (c.ready && c.isAdmin)
                GroupTile(
                  icon: CupertinoIcons.question_circle_fill,
                  title: 'أسئلة الناس',
                  subtitle: 'يصلك إشعار مع كل سؤال جديد',
                  trailing: Icon(CupertinoIcons.checkmark_circle_fill, size: 23, color: rowTint(context, CupertinoIcons.chat_bubble_2_fill)),
                ),
            ]),
            GroupCard(title: 'العبادة', children: [
              GroupTile(
                  icon: Sf.mosque,
                  title: 'أوقات الصلاة',
                  subtitle: alerts == 0 ? 'اضغط الجرس بجانب كل صلاة' : 'تنبّهك $alerts من الصلوات',
                  onTap: () => openPrayer(context)),
              GroupTile(
                  icon: CupertinoIcons.leaf_arrow_circlepath, title: 'أذكار الصباح والمساء', subtitle: 'في الوقت الذي تختاره', onTap: kIsWeb ? null : () => adhkarReminder(context)),
              if (c.sunanOn || c.isAdmin)
                GroupTile(icon: CupertinoIcons.calendar, title: 'تذكيرات السنن', subtitle: 'الكهف، وصيام الاثنين والخميس والأيام البيض', onTap: kIsWeb ? null : () => go(const SunanScreen())),
            ]),
            GroupCard(title: 'كل يوم', children: [
              GroupTile(
                icon: CupertinoIcons.lightbulb_fill,
                title: 'جواب اليوم',
                subtitle: 'فائدة من أجوبة الشيخ',
                trailing: Switch(
                  value: repo.dailyNotification,
                  onChanged: kIsWeb
                      ? null
                      : (v) {
                          repo.setDailyNotification(v);
                          DailyNotifications.setEnabled(v, hour: repo.notifyHour, minute: repo.notifyMinute);
                        },
                ),
              ),
              if (repo.dailyNotification)
                GroupTile(
                  icon: CupertinoIcons.clock_fill,
                  title: 'وقته',
                  trailing: Text(TimeOfDay(hour: repo.notifyHour, minute: repo.notifyMinute).format(context),
                      style: TextStyle(fontFamily: kUiFont, fontSize: 15.5, fontWeight: FontWeight.w700, color: accentOf(context))),
                  onTap: () async {
                    final t = await showTimePicker(context: context, initialTime: TimeOfDay(hour: repo.notifyHour, minute: repo.notifyMinute));
                    if (t == null) return;
                    repo.setNotifyTime(t.hour, t.minute);
                    DailyNotifications.setEnabled(true, hour: t.hour, minute: t.minute);
                  },
                ),
            ]),
          ]);
        },
      ),
    );
  }
}

class AboutAppScreen extends StatelessWidget {
  const AboutAppScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final repo = Repository.instance;
    return Scaffold(
      appBar: AppBar(title: const Text('عن التطبيق')),
      body: ListenableBuilder(
        listenable: Listenable.merge([repo, Cloud.instance]),
        builder: (context, _) => ListView(
          padding: const EdgeInsets.symmetric(vertical: 8),
          children: [
            const _Group('عن التطبيق'),
            _Section(children: [
              ListTile(
                leading: const _IconBox(Sf.lightbulb_outline),
                title: const Text('اقتراح للمطوّر'),
                subtitle: const Text('فكرة أو ملاحظة تحسّن التطبيق'),
                trailing: const Icon(Sf.chevron_left, size: 16),
                onTap: () async {
                  final c = TextEditingController();
                  final text = await showDialog<String>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: const Text('اقتراح للمطوّر'),
                      content: TextField(
                        controller: c,
                        autofocus: true,
                        maxLines: 5,
                        maxLength: 1500,
                        decoration: const InputDecoration(
                            hintText: 'اكتب اقتراحك أو ملاحظتك', border: OutlineInputBorder()),
                      ),
                      actions: [
                        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
                        FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: const Text('إرسال')),
                      ],
                    ),
                  );
                  if (text == null || text.trim().length < 3) return;
                  final err = await Cloud.instance.suggest(text);
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context)
                      .showSnackBar(SnackBar(content: Text(err ?? 'وصل اقتراحك، جزاك الله خيراً')));
                },
              ),
              ListTile(
                leading: const _IconBox(Sf.new_releases_outlined),
                title: const Text('ما الجديد'),
                trailing: const Icon(Sf.chevron_left, size: 16),
                onTap: () => Navigator.of(context)
                    .push(MaterialPageRoute(builder: (_) => const WhatsNewScreen())),
              ),
              ListTile(
                leading: const _IconBox(Sf.privacy_tip_outlined),
                title: const Text('سياسة الخصوصية'),
                trailing: const Icon(Sf.chevron_left, size: 16),
                onTap: () => Navigator.of(context)
                    .push(MaterialPageRoute(builder: (_) => const PrivacyScreen())),
              ),
            ]),
            const SizedBox(height: 8),
            const _Section(children: [
              Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  'تطبيق «سلمان العماد» يجمع أجوبة ومقالات وكتب ورسائل الشيخ '
                  'سلمان بن صالح العماد حفظه الله، '
                  'مرتّبة على الأبواب مع البحث بالموضوع.\n\n'
                  'الإصدار ${AppConfig.version} (${AppConfig.buildNumber})',
                  style: TextStyle(height: 1.8),
                ),
              ),
            ]),
            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }
}
