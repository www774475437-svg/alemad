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
              GroupCard(title: 'العبادة', children: [
                GroupTile(icon: CupertinoIcons.leaf_arrow_circlepath, title: 'الأذكار', subtitle: 'حصن المسلم كاملًا، وعدّاد التسبيح', onTap: () => go(const AdhkarScreen())),
                GroupTile(icon: Sf.mosque, title: 'أوقات الصلاة والقبلة', subtitle: _nextPrayer(), onTap: () => openPrayer(context)),
                GroupTile(icon: CupertinoIcons.calendar, title: 'التقويم الهجري', onTap: () => go(const HijriScreen())),
                if (c.zakatOn || c.isAdmin) GroupTile(icon: CupertinoIcons.plus_slash_minus, title: 'حاسبة الزكاة', onTap: () => go(const ZakatScreen())),
              ]),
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
                GroupTile(icon: CupertinoIcons.gear_alt_fill, title: 'الإعدادات', subtitle: 'المظهر والخط، التنبيهات، والنسخ الاحتياطي', onTap: () => go(const AppSettingsScreen())),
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


class AppSettingsScreen extends StatelessWidget {
  const AppSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final repo = Repository.instance;
    return Scaffold(
      appBar: AppBar(title: const Text('الإعدادات')),
      body: ListenableBuilder(
        listenable: Listenable.merge([repo, Cloud.instance]),
        builder: (context, _) => ListView(
          padding: const EdgeInsets.symmetric(vertical: 8),
          children: [
            const _Group('المظهر والتنبيهات'),
            _Section(children: [
              if (!kIsWeb && (Cloud.instance.sunanOn || Cloud.instance.isAdmin))
                ListTile(
                  leading: const _IconBox(Sf.notifications_active_outlined),
                  title: const Text('تذكيرات السنن'),
                  subtitle: const Text('الكهف يوم الجمعة، وصيام الاثنين والخميس والأيام البيض'),
                  trailing: const Icon(Sf.chevron_left, size: 16),
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SunanScreen())),
                ),
              ListTile(
                leading: const _IconBox(Sf.mosque_outlined),
                title: const Text('مواقيت الصلاة والقبلة'),
                trailing: const Icon(Sf.chevron_left, size: 16),
                onTap: () => openPrayer(context),
              ),
              ListTile(
                leading: const _IconBox(Sf.palette_outlined),
                title: const Text('شعار التطبيق'),
                subtitle: const Text('اختر الشعار الذي يظهر في التطبيق وعلى شاشة الجوال'),
                trailing: ClipRRect(borderRadius: BorderRadius.circular(8), child: const AppLogo(size: 36)),
                onTap: () => showModalBottomSheet(context: context, showDragHandle: true, builder: (_) => const _LogoPicker()),
              ),
              if (!kIsWeb) ...[
                ListenableBuilder(
                  listenable: Push.I,
                  builder: (context, _) => SwitchListTile(
                    secondary: const _IconBox(CupertinoIcons.dot_radiowaves_left_right),
                    title: const Text('تنبيه البث المباشر'),
                    subtitle: const Text('يصلك إشعار حين يبدأ الشيخ بثًّا'),
                    value: Push.I.live,
                    onChanged: Push.I.setLive,
                  ),
                ),
                SwitchListTile(
                  secondary: const _IconBox(Sf.notifications_active_outlined),
                  title: const Text('تنبيه «جواب اليوم»'),
                  value: repo.dailyNotification,
                  onChanged: (v) {
                    repo.setDailyNotification(v);
                    DailyNotifications.setEnabled(v,
                        hour: repo.notifyHour, minute: repo.notifyMinute);
                  },
                ),
                ListTile(
                  leading: const _IconBox(Sf.schedule),
                  title: const Text('وقت التنبيه'),
                  enabled: repo.dailyNotification,
                  trailing: Text(
                    TimeOfDay(hour: repo.notifyHour, minute: repo.notifyMinute).format(context),
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  onTap: () async {
                    final t = await showTimePicker(
                      context: context,
                      initialTime: TimeOfDay(hour: repo.notifyHour, minute: repo.notifyMinute),
                    );
                    if (t == null) return;
                    repo.setNotifyTime(t.hour, t.minute);
                    DailyNotifications.setEnabled(true, hour: t.hour, minute: t.minute);
                  },
                ),
              ],
              ListTile(
                leading: const _IconBox(Sf.palette_outlined),
                title: const Text('ألوان التطبيق'),
                trailing: DropdownButton<String>(
                  value: repo.palette,
                  underline: const SizedBox(),
                  onChanged: (p) => repo.setPalette(p ?? 'teal'),
                  items: const [
                    DropdownMenuItem(value: 'teal', child: Text('بنّي (الأصلي)')),
                    DropdownMenuItem(value: 'green', child: Text('كحلي')),
                    DropdownMenuItem(value: 'black', child: Text('أسود')),
                    DropdownMenuItem(value: 'paper', child: Text('ورقي هادئ')),
                  ],
                ),
              ),
              ListTile(
                leading: const _IconBox(Sf.font_download_outlined),
                title: const Text('نوع الخط'),
                trailing: DropdownButton<String>(
                  value: repo.fontFamily,
                  underline: const SizedBox(),
                  onChanged: (f) => repo.setFontFamily(f ?? ''),
                  items: const [
                    DropdownMenuItem(value: 'Amiri', child: Text('أميري', style: TextStyle(fontFamily: 'Amiri'))),
                    DropdownMenuItem(value: 'Tajawal', child: Text('تجوّل (واضح)', style: TextStyle(fontFamily: 'Tajawal'))),
                    DropdownMenuItem(value: 'ReemKufi', child: Text('ريم كوفي', style: TextStyle(fontFamily: 'ReemKufi'))),
                    DropdownMenuItem(value: '', child: Text('خط الجهاز')),
                  ],
                ),
              ),
              ListTile(
                leading: const _IconBox(Sf.dark_mode_outlined),
                title: const Text('المظهر'),
                // One menu: 3 = dark after sunset, light by day.
                trailing: DropdownButton<int>(
                  value: repo.autoNight ? 3 : repo.themeMode.index,
                  underline: const SizedBox(),
                  onChanged: (v) {
                    if (v == 3) {
                      repo.setAutoNight(true);
                    } else {
                      repo.setAutoNight(false);
                      repo.setThemeMode(ThemeMode.values[v ?? 0]);
                    }
                  },
                  items: [
                    DropdownMenuItem(value: ThemeMode.system.index, child: const Text('حسب الجهاز')),
                    DropdownMenuItem(value: ThemeMode.light.index, child: const Text('فاتح')),
                    DropdownMenuItem(value: ThemeMode.dark.index, child: const Text('داكن')),
                    const DropdownMenuItem(value: 3, child: Text('داكن بعد المغرب')),
                  ],
                ),
              ),
              SwitchListTile(
                secondary: const _IconBox(Sf.elderly_outlined),
                title: const Text('الوضع السهل'),
                subtitle: const Text('خط أكبر وأزرار أوسع، أريح لكبار السن'),
                value: repo.easyMode,
                onChanged: repo.setEasyMode,
              ),
              ListTile(
                leading: const _IconBox(Sf.widgets_outlined),
                title: const Text('ويدجت الشاشة الرئيسية'),
                subtitle: const Text('جواب اليوم، ذِكر، قراءتي، سؤال اليوم، المواقيت'),
                trailing: const Icon(Sf.chevron_left, size: 16),
                onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const WidgetsScreen())),
              ),
              SwitchListTile(
                secondary: const _IconBox(Sf.text_increase),
                title: const Text('الخط الكبير'),
                subtitle: const Text('لمن يحتاج خطاً أوضح'),
                value: repo.fontScale >= 1.3,
                onChanged: (v) {
                  repo.setFontScale(v ? 1.35 : 1.0);
                  repo.saveReadingScale(v ? 1.3 : 1.0);
                },
              ),
              ListTile(
                leading: const _IconBox(Sf.local_fire_department_outlined),
                title: const Text('الوِرد اليومي من الأجوبة'),
                trailing: DropdownButton<int>(
                  value: const [0, 1, 3, 5, 10].contains(repo.wirdTarget) ? repo.wirdTarget : 0,
                  underline: const SizedBox(),
                  onChanged: (n) => repo.setWirdTarget(n ?? 0),
                  items: const [
                    DropdownMenuItem(value: 0, child: Text('بدون')),
                    DropdownMenuItem(value: 1, child: Text('جواب')),
                    DropdownMenuItem(value: 3, child: Text('3 أجوبة')),
                    DropdownMenuItem(value: 5, child: Text('5 أجوبة')),
                    DropdownMenuItem(value: 10, child: Text('10 أجوبة')),
                  ],
                ),
              ),
              ListTile(
                leading: const _IconBox(Sf.format_size),
                title: const Text('حجم الخط'),
                subtitle: Slider(
                  value: repo.fontScale,
                  min: 0.85,
                  max: 1.5,
                  divisions: 13,
                  onChanged: repo.setFontScale,
                ),
              ),
            ]),
            const _Group('التخزين والنشر'),
            _Section(children: [
              if (!kIsWeb)
                ListTile(
                  leading: const _IconBox(Sf.download_for_offline_outlined),
                  title: const Text('حمّل كل الكتب للقراءة بلا إنترنت'),
                  subtitle: const Text('الأجوبة محفوظة في التطبيق أصلاً'),
                  trailing: const Icon(Sf.chevron_left, size: 16),
                  onTap: () => showDialog(context: context, barrierDismissible: false, builder: (_) => const _DownloadAll()),
                ),
              ListTile(
                leading: const _IconBox(Sf.qr_code_2),
                title: const Text('انشر التطبيق (رمز QR)'),
                trailing: const Icon(Sf.chevron_left, size: 16),
                onTap: () => Navigator.of(context)
                    .push(MaterialPageRoute(builder: (_) => const QrScreen())),
              ),
              ListTile(
                leading: const _IconBox(Sf.backup_outlined),
                title: const Text('النسخة الاحتياطية'),
                trailing: const Icon(Sf.chevron_left, size: 16),
                onTap: () => Navigator.of(context)
                    .push(MaterialPageRoute(builder: (_) => const BackupScreen())),
              ),
              if (AppConfig.playStoreUrl.isNotEmpty)
                ListTile(
                  leading: const _IconBox(Sf.shop),
                  title: const Text('جوجل بلاي'),
                  onTap: () => openUrl(context, AppConfig.playStoreUrl),
                ),
              if (AppConfig.appStoreUrl.isNotEmpty)
                ListTile(
                  leading: const _IconBox(Sf.apple),
                  title: const Text('آبل ستور'),
                  onTap: () => openUrl(context, AppConfig.appStoreUrl),
                ),
            ]),
            const SizedBox(height: 32),
          ],
        ),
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
