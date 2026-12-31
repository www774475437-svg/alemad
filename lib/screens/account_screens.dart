import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;
import 'package:flutter/material.dart' hide Icon;
import 'tools_screens.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/safe_prefs.dart';

import '../config.dart';
import '../data/repository.dart';
import '../services/telegram_out.dart';
import '../widgets/to_channel.dart';
import '../services/cloud.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'admin_extra.dart';
import 'demo_screen.dart';
import 'members_screen.dart';
import 'fatwa_screen.dart';
import '../ui/kit.dart' hide kTones;
import '../ui/sf.dart';

void _toast(BuildContext context, String t) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

/// Sign in with Google, see your account, open the admin panel.
class AccountScreen extends StatelessWidget {
  const AccountScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final cloud = Cloud.instance;
    return ListenableBuilder(
      listenable: cloud,
      builder: (context, _) {
        // before signing in the page is plain white, as on the iPhone, whatever colour the app wears
        final face = cloud.user != null || isDark(context) ? null : Colors.white;
        return Scaffold(
      backgroundColor: face,
      appBar: AppBar(title: const Text('الحساب'), backgroundColor: face),
      body: Builder(
        builder: (context) {
          final u = cloud.user;
          return ListView(
            padding: const EdgeInsets.all(24),
            children: [
              if (u == null) ...[
                const _EmailAuthForm(),
              ] else ...[
                CircleAvatar(
                  radius: 44,
                  backgroundColor: kGold.withValues(alpha: 0.2),
                  backgroundImage: u.photoURL != null ? NetworkImage(u.photoURL!) : null,
                  child: u.photoURL == null ? const Icon(Sf.person, size: 44, color: kGold) : null,
                ),
                const SizedBox(height: 12),
                Text(u.displayName ?? '',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                Text(u.email ?? '', textAlign: TextAlign.center, style: const TextStyle(color: Colors.grey)),
                const SizedBox(height: 10),
                const Text('✅ محفوظاتك تُحفظ على حسابك', textAlign: TextAlign.center),
                if (cloud.isAdmin) ...[
                  const SizedBox(height: 24),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(52),
                      backgroundColor: kGold,
                      foregroundColor: Colors.black,
                    ),
                    icon: Badge(
                      isLabelVisible: cloud.newQuestions > 0,
                      label: Text('${cloud.newQuestions}'),
                      child: const Icon(Sf.admin_panel_settings),
                    ),
                    label: Text(cloud.isFullAdmin ? 'لوحة الإدارة' : 'لوحة المحرّر',
                        style: const TextStyle(fontSize: 17)),
                    onPressed: () => Navigator.of(context)
                        .push(MaterialPageRoute(builder: (_) => const AdminScreen())),
                  ),
                ],
                if (cloud.pendingDeleteAt != null) ...[
                  const SizedBox(height: 16),
                  Card(
                    color: Colors.red.withValues(alpha: 0.10),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'طلبت حذف حسابك. سيُحذف نهائياً بعد '
                            '${cloud.pendingDeleteAt!.difference(DateTime.now()).inDays + 1} يوماً، '
                            'ويمكنك استعادته قبل ذلك.',
                            style: const TextStyle(height: 1.8),
                          ),
                          const SizedBox(height: 8),
                          FilledButton.icon(
                            style: FilledButton.styleFrom(backgroundColor: Colors.green),
                            icon: const Icon(Sf.restore),
                            label: const Text('استعادة حسابي'),
                            onPressed: () async {
                              final err = await cloud.cancelDeletion();
                              if (context.mounted) _toast(context, err ?? 'استُعيد حسابك ✅');
                            },
                          ),
                          TextButton(
                            onPressed: () async {
                              final err = await cloud.deleteNow();
                              if (context.mounted) _toast(context, err ?? 'حُذف حسابك');
                            },
                            child: const Text('احذفه الآن نهائياً', style: TextStyle(color: Colors.red)),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 20),
                const _AskName(),
                const SizedBox(height: 24),
                OutlinedButton.icon(
                  icon: const Icon(Sf.logout),
                  label: const Text('تسجيل الخروج'),
                  onPressed: cloud.signOut,
                ),
                const SizedBox(height: 28),
                TextButton.icon(
                  icon: const Icon(Sf.delete_forever_outlined, color: Colors.red),
                  label: const Text('حذف الحساب', style: TextStyle(color: Colors.red)),
                  onPressed: () => _askDelete(context),
                ),
              ],
            ],
          );
        },
      ),
    );
      },
    );
  }
}

/// Google and Apple; and for whoever registered with an e-mail before, a small line that opens it.
class _EmailAuthForm extends StatefulWidget {
  const _EmailAuthForm();

  @override
  State<_EmailAuthForm> createState() => _EmailAuthFormState();
}

class _EmailAuthFormState extends State<_EmailAuthForm> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  bool _hide = true;

  /// The old way in, for those who had registered with an e-mail before.
  bool _old = false;

  @override
  void initState() {
    super.initState();
    Cloud.askAppleWay();
  }

  Future<void> _run(Future<String?> Function() action, {String? ok}) async {
    if (_busy) return;
    setState(() => _busy = true);
    final err = await action();
    if (!mounted) return;
    setState(() => _busy = false);
    if (err != null) {
      _toast(context, err);
    } else if (ok != null) {
      _toast(context, ok);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cloud = Cloud.instance;
    InputDecoration deco(String label, IconData icon) => InputDecoration(
          labelText: label,
          prefixIcon: Icon(icon),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
        );
    final small = TextButton.styleFrom(foregroundColor: mutedOf(context), textStyle: const TextStyle(fontFamily: kUiFont, fontSize: 13.5, fontWeight: FontWeight.w500));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 26),
        Center(child: const BareLogo(size: 150)),
        const SizedBox(height: 20),
        Text('تسجيل الدخول',
            textAlign: TextAlign.center, style: TextStyle(fontFamily: kUiFont, fontSize: 26, fontWeight: FontWeight.w800, color: inkOf(context))),
        const SizedBox(height: 8),
        Text('لتُحفظ محفوظاتك، وتسأل الشيخ ويصلك جوابه.',
            textAlign: TextAlign.center, style: TextStyle(fontFamily: kUiFont, fontSize: 15, height: 1.6, color: mutedOf(context))),
        const SizedBox(height: 34),
        ValueListenableBuilder<bool>(
          valueListenable: Cloud.appleWay,
          builder: (context, apple, _) => !apple
              ? const SizedBox.shrink()
              : Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _WayIn(
                      icon: Icon(Sf.apple, size: 23, color: isDark(context) ? Colors.black : Colors.white),
                      label: 'المتابعة بحساب أبل',
                      fill: isDark(context) ? Colors.white : Colors.black,
                      ink: isDark(context) ? Colors.black : Colors.white,
                      onTap: _busy ? null : () => _run(cloud.signInWithApple)),
                ),
        ),
        _WayIn(
            icon: isDark(context)
                ? Container(padding: const EdgeInsets.all(4), decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle), child: Image.asset('assets/images/google_g.png', width: 17, height: 17, filterQuality: FilterQuality.medium))
                : Image.asset('assets/images/google_g.png', width: 21, height: 21, filterQuality: FilterQuality.medium),
            label: 'المتابعة بحساب جوجل',
            fill: isDark(context) ? const Color(0xFF1C1C1E) : Colors.white,
            ink: isDark(context) ? Colors.white : const Color(0xFF1F1B14),
            edge: true,
            onTap: _busy ? null : () => _run(cloud.signIn)),
        const SizedBox(height: 14),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(Sf.lock_outline, size: 14, color: mutedOf(context)),
          const SizedBox(width: 6),
          Flexible(child: Text('لا نأخذ من حسابك غير الاسم والبريد', style: TextStyle(fontFamily: kUiFont, fontSize: 12.6, fontWeight: FontWeight.w600, color: mutedOf(context)))),
        ]),
        const SizedBox(height: 20),
        if (_busy && !_old) const Center(child: SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.4))),
        if (!_old)
          TextButton(style: small, onPressed: () => setState(() => _old = true), child: const Text('سجّلتُ من قبل بالبريد وكلمة السر'))
        else ...[
          TextField(
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            textDirection: TextDirection.ltr,
            autofillHints: const [AutofillHints.email],
            decoration: deco('البريد الإلكتروني', Sf.email_outlined),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _password,
            obscureText: _hide,
            textDirection: TextDirection.ltr,
            autofillHints: const [AutofillHints.password],
            decoration: deco('كلمة السر', Sf.lock_outline).copyWith(
              suffixIcon: IconButton(
                style: IconButton.styleFrom(backgroundColor: Colors.transparent),
                icon: Icon(_hide ? Sf.visibility_outlined : Sf.visibility_off_outlined, size: 21),
                onPressed: () => setState(() => _hide = !_hide),
              ),
            ),
          ),
          const SizedBox(height: 14),
          FilledButton(
            onPressed: _busy ? null : () => _run(() => cloud.signInEmail(_email.text, _password.text)),
            child: _busy ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('دخول'),
          ),
          TextButton(
            style: small,
            onPressed: () => _run(() => cloud.resetPassword(_email.text), ok: 'أرسلنا إلى بريدك رسالة لتغيير كلمة السر'),
            child: const Text('نسيت كلمة السر'),
          ),
        ],
        TextButton(style: small, onPressed: _busy ? null : () => pushPage<void>(context, const DemoScreen()), child: const Text('وضع التجربة بلا حساب · Demo mode')),
      ],
    );
  }
}

/// One way to sign in: a wide quiet button with its maker's sign.
class _WayIn extends StatelessWidget {
  final Widget icon;
  final String label;
  final Color fill, ink;
  final bool edge;
  final VoidCallback? onTap;
  const _WayIn({required this.icon, required this.label, required this.fill, required this.ink, this.edge = false, this.onTap});
  @override
  Widget build(BuildContext context) => Pulse(
        low: .98,
        child: Material(
          color: fill,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(27),
              side: edge ? BorderSide(color: (isDark(context) ? Colors.white : Colors.black).withValues(alpha: .14)) : BorderSide.none),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: SizedBox(
              height: 54,
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                icon,
                const SizedBox(width: 10),
                Text(label, style: TextStyle(fontFamily: kUiFont, fontSize: 17, fontWeight: FontWeight.w700, color: ink)),
              ]),
            ),
          ),
        ),
      );
}

/// «الأكثر قراءة»
class MostReadScreen extends StatelessWidget {
  const MostReadScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final repo = Repository.instance;
    return Scaffold(
      appBar: AppBar(title: const Text('الأكثر قراءة')),
      body: FutureBuilder(
        future: Cloud.instance.mostRead(),
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          final items = [
            for (final (id, count) in snap.data ?? <(String, int)>[])
              if (repo.findById(id) case final f?) (f, count),
          ];
          if (items.isEmpty) {
            return const EmptyState(icon: Sf.trending_up, text: 'لا توجد مشاهدات بعد');
          }
          return ListView.builder(
            itemCount: items.length,
            itemBuilder: (context, i) {
              final (f, count) = items[i];
              return Card(
                margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: i < 3 ? kGold : kGold.withValues(alpha: 0.2),
                    child: Text('${i + 1}',
                        style: TextStyle(
                            color: i < 3 ? Colors.black : kGoldChip, fontWeight: FontWeight.bold)),
                  ),
                  title: Text(f.title, maxLines: 2, overflow: TextOverflow.ellipsis),
                  subtitle: Text('👁 $count مشاهدة · باب ${repo.chapterName(f.chapter)}'),
                  onTap: () => openFatwa(context, f),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

/// Admin panel: stats, admins, reports, publish an answer.
class AdminScreen extends StatelessWidget {
  const AdminScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final cloud = Cloud.instance;
    return ListenableBuilder(
      listenable: cloud,
      builder: (context, _) {
        final full = cloud.isFullAdmin;
        final tabs = <(Widget, Widget)>[
          (const Tab(icon: Icon(Sf.bar_chart), text: 'الإحصائيات'), const _StatsTab()),
          (
            Tab(
              icon: Badge(
                isLabelVisible: cloud.newQuestions > 0,
                label: Text('${cloud.newQuestions}'),
                child: const Icon(Sf.forum),
              ),
              text: 'الأسئلة',
            ),
            const QuestionsTab()
          ),
          (const Tab(icon: Icon(Sf.edit_note), text: 'نشر ومسودات'), const _PublishTab()),
          if (full) (const Tab(icon: Icon(Sf.campaign), text: 'الإعلان'), const AnnouncementTab()),
          if (full) (const Tab(icon: Icon(Sf.category), text: 'الأبواب'), const ChaptersTab()),
          if (full) (const Tab(icon: Icon(Sf.dashboard_customize), text: 'أدوات الشيخ'), const _ToolsTab()),
          if (full) (const Tab(icon: Icon(Sf.person_pin), text: 'عن الشيخ'), const AboutTab()),
          (const Tab(icon: Icon(Sf.flag), text: 'البلاغات'), const _ReportsTab()),
          (const Tab(icon: Icon(Sf.search_off), text: 'بحث بلا نتيجة'), const MissesTab()),
          if (cloud.canManageStaff) (const Tab(icon: Icon(Sf.group), text: 'المشرفون'), const _AdminsTab()),
          if (full) (const Tab(icon: Icon(Sf.groups), text: 'المسجّلون'), const MembersTab()),
          if (cloud.isDeveloper) (const Tab(icon: Icon(Sf.insights), text: 'الاستخدام'), const UsageTab()),
          if (cloud.isDeveloper) (const Tab(icon: Icon(Sf.history), text: 'السجل'), const LogTab()),
        ];
        return DefaultTabController(
          key: ValueKey(tabs.length),
          length: tabs.length,
          child: Scaffold(
            appBar: AppBar(
              title: Text(full ? 'لوحة الإدارة' : 'لوحة المحرّر'),
              bottom: TabBar(
                isScrollable: true,
                tabs: [for (final t in tabs) t.$1],
              ),
            ),
            body: TabBarView(children: [for (final t in tabs) t.$2]),
          ),
        );
      },
    );
  }
}

class _StatsTab extends StatelessWidget {
  const _StatsTab();

  @override
  Widget build(BuildContext context) {
    final repo = Repository.instance;
    return FutureBuilder(
      future: Cloud.instance.overview(),
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        final s = snap.data ?? {};
        Widget tile(IconData icon, String label, Object value) => Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(icon, color: kGold, size: 28),
                    const SizedBox(height: 6),
                    Text('$value', style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
                    Text(label, textAlign: TextAlign.center, style: const TextStyle(color: Colors.grey)),
                  ],
                ),
              ),
            );
        return ListView(
          children: [
            GridView.count(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.all(12),
          crossAxisCount: 2,
          childAspectRatio: 1.25,
          children: [
            tile(Sf.person_outline, 'قرّاء اليوم', s['readersToday'] ?? 0),
            tile(Sf.groups_outlined, 'قرّاء آخر 7 أيام', s['readersWeek'] ?? 0),
            tile(Sf.visibility, 'مجموع المشاهدات', s['views'] ?? 0),
            tile(Sf.article, 'عدد الأجوبة في التطبيق', repo.fatwas.length),
            tile(Sf.auto_stories, 'أجوبة قُرئت', s['answersViewed'] ?? 0),
            tile(Sf.publish, 'أجوبة نُشرت من التطبيق', s['published'] ?? 0),
            tile(Sf.thumb_up, 'أفادهم الجواب', s['helpful'] ?? 0),
            tile(Sf.thumb_down, 'لم يُفدهم', s['notHelpful'] ?? 0),
            tile(Sf.flag, 'البلاغات', s['reports'] ?? 0),
            tile(Sf.share, 'مرات نشر التطبيق', s['shares'] ?? 0),
          ],
            ),
            const _VotesLists(),
          ],
        );
      },
    );
  }
}

/// Which answers helped people most, and which need improving.
/// Optional name or kunya the asker wants the sheikh to see with their
/// questions. Only the sheikh and the staff ever see it.
class _AskName extends StatefulWidget {
  const _AskName();

  @override
  State<_AskName> createState() => _AskNameState();
}

class _AskNameState extends State<_AskName> {
  final _c = TextEditingController();
  String _saved = '';
  bool get _dirty => _c.text.trim() != _saved;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) {
      if (!mounted) return;
      _saved = p.safeString('askName') ?? '';
      _c.text = _saved;
    });
    _c.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final p = await SharedPreferences.getInstance();
    await p.setString('askName', _c.text.trim());
    if (!mounted) return;
    setState(() => _saved = _c.text.trim());
    FocusScope.of(context).unfocus();
    _toast(context, 'حُفظ الاسم ✅');
  }

  @override
  Widget build(BuildContext context) {
    // Once the reader starts typing, the page is left only after saving.
    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _toast(context, 'اضغط «حفظ» أولاً ليُحفظ الاسم');
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _c,
            maxLength: 40,
            decoration: const InputDecoration(
              labelText: 'اسمك أو كنيتك (اختياري)',
              hintText: 'مثل: أبو عبد الرحمن',
              helperText: 'يراه الشيخ والمشرفون فقط مع أسئلتك، ولا يظهر لأحد غيرهم ولا في الأجوبة المنشورة.',
              helperMaxLines: 3,
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 6),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: _dirty ? Colors.red : Colors.green,
              foregroundColor: Colors.white,
              disabledBackgroundColor: Colors.green,
              disabledForegroundColor: Colors.white,
            ),
            icon: Icon(_dirty ? Sf.save : Sf.check_circle),
            label: Text(_dirty ? 'حفظ' : 'محفوظ'),
            onPressed: _dirty ? _save : null,
          ),
        ],
      ),
    );
  }
}

class _VotesLists extends StatelessWidget {
  const _VotesLists();

  @override
  Widget build(BuildContext context) {
    final repo = Repository.instance;
    return FutureBuilder(
      future: Cloud.instance.votes(),
      builder: (context, snap) {
        final all = snap.data ?? [];
        final best = all.where((e) => e.$2 > 0).toList()..sort((a, b) => b.$2.compareTo(a.$2));
        final worst = all.where((e) => e.$3 > 0).toList()..sort((a, b) => b.$3.compareTo(a.$3));
        Widget section(String title, IconData icon, List<(String, int, int)> items, bool good) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                  child: Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                ),
                if (items.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                    child: Text('لا تقييمات بعد', style: TextStyle(color: Colors.grey)),
                  ),
                for (final e in items.take(10))
                  ListTile(
                    dense: true,
                    leading: Icon(icon, color: good ? kGold : Colors.grey),
                    title: Text(repo.findById(e.$1)?.title ?? '(جواب محذوف)',
                        maxLines: 2, overflow: TextOverflow.ellipsis),
                    trailing: Text('${good ? e.$2 : e.$3}',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                    onTap: () {
                      final f = repo.findById(e.$1);
                      if (f != null) {
                        Navigator.of(context).push(MaterialPageRoute(builder: (_) => FatwaScreen(fatwa: f)));
                      }
                    },
                  ),
              ],
            );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            section('أكثر الأجوبة نفعاً', Sf.thumb_up, best, true),
            section('أجوبة قيل فيها «لم يفدني»', Sf.thumb_down, worst, false),
            const SizedBox(height: 20),
          ],
        );
      },
    );
  }
}

class _PublishTab extends StatefulWidget {
  const _PublishTab();

  @override
  State<_PublishTab> createState() => _PublishTabState();
}

class _PublishTabState extends State<_PublishTab> {
  final _title = TextEditingController();
  final _question = TextEditingController();
  final _answer = TextEditingController();
  final _tags = TextEditingController();
  final _audio = TextEditingController();
  String _sub = '';
  DateTime? _publishAt;
  String _chapter = Repository.instance.chapters.first.id;
  String? _draftId;
  bool _busy = false;
  bool _channel = true;
  Object _date = true;

  void _clear() {
    _title.clear();
    _question.clear();
    _answer.clear();
    _tags.clear();
    _audio.clear();
    _sub = '';
    _publishAt = null;
    _draftId = null;
    _channel = true;
    _date = true;
  }

  Future<void> _publish() async {
    if (_title.text.trim().isEmpty || _answer.text.trim().isEmpty) {
      _toast(context, 'اكتب العنوان والجواب');
      return;
    }
    final later = _publishAt != null && _publishAt!.isAfter(DateTime.now());
    var updateId = '';
    final twin = later ? null : publishedTwin(_question.text);
    if (twin != null) {
      final choice = await askTwin(context, twin);
      if (choice == null || !mounted) return;
      if (choice == TwinChoice.update) updateId = twin.id;
    }
    setState(() => _busy = true);
    final err = updateId.isNotEmpty
        ? await Cloud.instance.updateAnswer(updateId,
            chapter: _chapter,
            title: _title.text,
            question: _question.text,
            answer: _answer.text,
            tags: _tags.text.trim().isEmpty ? null : parseTags(_tags.text),
            sub: _sub.isEmpty ? null : _sub,
            audio: _audio.text.trim().isEmpty ? null : _audio.text)
        : await Cloud.instance.publishAnswer(
            chapter: _chapter,
            title: _title.text,
            question: _question.text,
            answer: _answer.text,
            tags: parseTags(_tags.text),
            sub: _sub,
            audio: _audio.text,
            publishAt: later ? _publishAt : null);
    var toChannel = false;
    if (err == null && TelegramOut.allowed) {
      final id = updateId.isEmpty ? Cloud.instance.lastPublishedId : updateId;
      final text = TelegramOut.format(
          form: _question.text.trim().isEmpty ? 'article' : 'qa', title: _title.text, question: _question.text, text: _answer.text);
      Future<String?> send() => TelegramOut.queueText(text, answerId: id, date: _date, at: later ? _publishAt : null);
      if (updateId.isNotEmpty && await TelegramOut.inChannel(id)) {
        toChannel = true; // the edit went with the update
      } else if (_channel) {
        toChannel = await send() == null || (mounted && await offerChannel(context, send: send, failed: true));
      } else {
        toChannel = mounted && await offerChannel(context, send: send);
      }
    }
    if (err == null && _draftId != null) await Cloud.instance.deleteDraft(_draftId!);
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (err == null) _clear();
    });
    _toast(
        context,
        err ??
            (later
                ? 'جُدول الجواب ✅ ويظهر للناس في وقته${toChannel ? '، في التطبيق والقناة' : ''}'
                : 'تم النشر في التطبيق ✅${toChannel ? ' ويصل إلى القناة خلال دقائق' : ''}'));
  }

  Future<void> _pickTime() async {
    final now = DateTime.now();
    final day = await showDatePicker(
        context: context, initialDate: now, firstDate: now, lastDate: now.add(const Duration(days: 365)));
    if (day == null || !mounted) return;
    final time = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(now));
    if (time == null || !mounted) return;
    setState(() => _publishAt = DateTime(day.year, day.month, day.day, time.hour, time.minute));
  }

  String _fmt(DateTime t) {
    final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
    return '${t.day}/${t.month}/${t.year} الساعة $h:${t.minute.toString().padLeft(2, '0')} ${t.hour < 12 ? 'ص' : 'م'}';
  }

  Future<void> _saveDraft() async {
    if (_title.text.trim().isEmpty && _answer.text.trim().isEmpty) {
      _toast(context, 'اكتب شيئاً أولاً');
      return;
    }
    final err = await Cloud.instance.saveDraft(_draftId,
        chapter: _chapter, title: _title.text, question: _question.text, answer: _answer.text);
    if (!mounted) return;
    if (err == null) setState(_clear);
    _toast(context, err ?? 'حُفظت المسودة، وتجدها في الأسفل');
  }

  @override
  Widget build(BuildContext context) {
    final repo = Repository.instance;
    if (!repo.chapters.any((c) => c.id == _chapter)) _chapter = repo.chapters.first.id;
    InputDecoration deco(String label) =>
        InputDecoration(labelText: label, border: const OutlineInputBorder(), alignLabelWithHint: true);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (_draftId != null)
          const Padding(
            padding: EdgeInsets.only(bottom: 10),
            child: Text('تعدّل الآن مسودة محفوظة', style: TextStyle(color: kGoldChip)),
          ),
        DropdownButtonFormField<String>(
          key: ValueKey(_chapter),
          value: _chapter,
          decoration: deco('الباب'),
          items: [for (final c in repo.chapters) DropdownMenuItem(value: c.id, child: Text(c.name))],
          onChanged: (v) => setState(() {
            _chapter = v ?? _chapter;
            _sub = '';
          }),
        ),
        SubPicker(chapterId: _chapter, value: _sub, onChanged: (v) => setState(() => _sub = v)),
        const SizedBox(height: 12),
        TextField(controller: _title, decoration: deco('العنوان')),
        const SizedBox(height: 12),
        TextField(controller: _question, maxLines: 3, decoration: deco('السؤال (اختياري)')),
        const SizedBox(height: 12),
        TextField(controller: _answer, maxLines: 10, decoration: deco('الجواب')),
        if (_channel && TelegramOut.allowed)
          DateSwitch(value: _date, at: _publishAt, onChanged: (v) => setState(() => _date = v))
        else
          const SizedBox(height: 12),
        TextField(controller: _tags, decoration: deco('الوسوم (اختياري، افصل بينها بفاصلة)')),
        const SizedBox(height: 12),
        TextField(
          controller: _audio,
          textDirection: TextDirection.ltr,
          decoration: deco('رابط تسجيل صوتي للجواب (اختياري)'),
        ),
        const SizedBox(height: 6),
        ChannelSwitch(value: _channel, onChanged: (v) => setState(() => _channel = v)),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Sf.schedule, color: kGold),
          title: Text(_publishAt == null ? 'وقت النشر: الآن' : 'يُنشر في ${_fmt(_publishAt!)}'),
          trailing: _publishAt == null
              ? TextButton(onPressed: _pickTime, child: const Text('جدولة'))
              : IconButton(
                  tooltip: 'إلغاء الجدولة',
                  icon: const Icon(Sf.close),
                  onPressed: () => setState(() => _publishAt = null)),
          onTap: _pickTime,
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(50)),
                icon: const Icon(Sf.save_outlined),
                label: const Text('حفظ مسودة'),
                onPressed: _busy ? null : _saveDraft,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton.icon(
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
                icon: _busy
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Sf.publish),
                label: Text(_publishAt == null ? 'نشر' : 'جدولة'),
                onPressed: _busy ? null : _publish,
              ),
            ),
          ],
        ),
        const Divider(height: 36),
        const Text('المسودات', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        const SizedBox(height: 6),
        StreamBuilder(
          stream: Cloud.instance.draftsStream(),
          builder: (context, snap) {
            final all = snap.data?.docs ?? [];
            final docs = all.where((d) => d.data()['trash'] != true).toList();
            final trash = all.where((d) => d.data()['trash'] == true).toList();
            // Empty the trash of anything older than 30 days.
            for (final d in trash) {
              final at = d.data()['deletedAt'];
              if (at is Timestamp && DateTime.now().difference(at.toDate()).inDays >= 30) {
                Cloud.instance.deleteDraft(d.id);
              }
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (docs.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(12),
                    child: Text('لا توجد مسودات', style: TextStyle(color: Colors.grey)),
                  ),
                for (final d in docs)
                  Card(
                    margin: const EdgeInsets.symmetric(vertical: 4),
                    child: ListTile(
                      leading: const Icon(Sf.drafts_outlined, color: kGold),
                      title: Text('${d.data()['title'] ?? ''}'.isEmpty ? '(بلا عنوان)' : '${d.data()['title']}',
                          maxLines: 2, overflow: TextOverflow.ellipsis),
                      subtitle: Text('${d.data()['by'] ?? ''}', textDirection: TextDirection.ltr),
                      trailing: IconButton(
                        icon: const Icon(Sf.delete_outline),
                        onPressed: () => Cloud.instance.deleteDraft(d.id),
                      ),
                      onTap: () => setState(() {
                        final m = d.data();
                        _draftId = d.id;
                        _title.text = '${m['title'] ?? ''}';
                        _question.text = '${m['question'] ?? ''}';
                        _answer.text = '${m['answer'] ?? ''}';
                        final ch = '${m['chapter'] ?? ''}';
                        if (repo.chapters.any((c) => c.id == ch)) _chapter = ch;
                      }),
                    ),
                  ),
                if (Cloud.instance.scheduled.isNotEmpty) ...[
                  const Divider(height: 30),
                  const Text('أجوبة مجدولة', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  for (final (id, title, at) in Cloud.instance.scheduled)
                    Card(
                      margin: const EdgeInsets.symmetric(vertical: 4),
                      child: ListTile(
                        leading: const Icon(Sf.schedule, color: kGold),
                        title: Text(title, maxLines: 2, overflow: TextOverflow.ellipsis),
                        subtitle: Text('يُنشر في ${_fmt(at)}'),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: 'انشره الآن',
                              icon: const Icon(Sf.publish),
                              onPressed: () async {
                                final err = await Cloud.instance.publishNow(id);
                                if (!context.mounted) return;
                                _toast(context, err ?? 'نُشر الآن ✅');
                                setState(() {});
                              },
                            ),
                            IconButton(
                              tooltip: 'إلغاء وحذف',
                              icon: const Icon(Sf.delete_outline),
                              onPressed: () async {
                                await Cloud.instance.cancelScheduled(id);
                                if (mounted) setState(() {});
                              },
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
                if (trash.isNotEmpty) ...[
                  const Divider(height: 30),
                  const Text('سلة المحذوفات', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  const Text('تُحذف نهائياً بعد 30 يوماً', style: TextStyle(color: Colors.grey, fontSize: 13)),
                  for (final d in trash)
                    Card(
                      margin: const EdgeInsets.symmetric(vertical: 4),
                      child: ListTile(
                        leading: const Icon(Sf.delete_sweep_outlined, color: Colors.grey),
                        title: Text('${d.data()['title'] ?? ''}', maxLines: 2, overflow: TextOverflow.ellipsis),
                        subtitle: Text('حذفه: ${d.data()['deletedBy'] ?? ''}'),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: 'استرجاع',
                              icon: const Icon(Sf.restore),
                              onPressed: () async {
                                final err = await Cloud.instance.restoreAnswer(d.id);
                                if (!context.mounted) return;
                                _toast(context, err ?? 'استُرجع الجواب ✅');
                              },
                            ),
                            IconButton(
                              tooltip: 'حذف نهائي',
                              icon: const Icon(Sf.delete_forever_outlined),
                              onPressed: () => Cloud.instance.deleteDraft(d.id),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ],
            );
          },
        ),
      ],
    );
  }
}

class _ReportsTab extends StatelessWidget {
  const _ReportsTab();

  @override
  Widget build(BuildContext context) {
    final repo = Repository.instance;
    return StreamBuilder(
      stream: Cloud.instance.reportsStream(),
      builder: (context, snap) {
        if (!snap.hasData) return const Center(child: CircularProgressIndicator());
        final docs = snap.data!.docs;
        if (docs.isEmpty) return const EmptyState(icon: Sf.flag_outlined, text: 'لا توجد بلاغات');
        return ListView.builder(
          itemCount: docs.length,
          itemBuilder: (context, i) {
            final d = docs[i].data();
            final f = repo.findById('${d['answerId']}');
            return Card(
              margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              child: ListTile(
                title: Text('${d['title']}', maxLines: 2, overflow: TextOverflow.ellipsis),
                subtitle: Text('${d['note'] ?? ''}\n${d['by'] ?? ''}'),
                isThreeLine: true,
                onTap: f == null ? null : () => openFatwa(context, f),
                trailing: IconButton(
                  tooltip: 'حذف البلاغ',
                  icon: const Icon(Sf.delete_outline),
                  onPressed: () => Cloud.instance.deleteReport(docs[i].id),
                ),
              ),
            );
          },
        );
      },
    );
  }
}

/// «المشرفون» as a page of its own, reached from the broadcast too.
class StaffScreen extends StatelessWidget {
  const StaffScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(appBar: AppBar(title: const Text('المشرفون والمحرّرون')), body: const _AdminsTab());
}

class _AdminsTab extends StatefulWidget {
  const _AdminsTab();

  @override
  State<_AdminsTab> createState() => _AdminsTabState();
}

class _AdminsTabState extends State<_AdminsTab> {
  final _email = TextEditingController();
  String _role = 'editor';

  @override
  Widget build(BuildContext context) {
    final cloud = Cloud.instance;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          '«المحرّر» ينشر الأجوبة ويعدّلها ويرد على الأسئلة.\n'
          '«المشرف الكامل» يفعل ذلك كله، ويدير الأبواب والإعلان والإعدادات.\n'
          'إضافة المشرفين والمحرّرين وحذفهم للمطوّر ولحساب الشيخ فقط.\n'
          'يدخل المشرف بحساب جوجل أو Apple بنفس البريد المضاف هنا.',
          style: TextStyle(height: 1.8),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _email,
          keyboardType: TextInputType.emailAddress,
          textDirection: TextDirection.ltr,
          decoration: const InputDecoration(hintText: 'example@gmail.com', border: OutlineInputBorder()),
        ),
        const SizedBox(height: 10),
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: 'editor', label: Text('محرّر'), icon: Icon(Sf.edit)),
            ButtonSegment(value: 'admin', label: Text('مشرف كامل'), icon: Icon(Sf.admin_panel_settings)),
          ],
          selected: {_role},
          onSelectionChanged: (s) => setState(() => _role = s.first),
        ),
        const SizedBox(height: 10),
        FilledButton.icon(
          icon: const Icon(Sf.person_add),
          label: const Text('إضافة'),
          onPressed: () async {
            final err = await cloud.addAdmin(_email.text, role: _role);
            if (!context.mounted) return;
            if (err == null) _email.clear();
            _toast(context, err ?? 'تمت الإضافة ✅');
          },
        ),
        const SizedBox(height: 16),
        const ListTile(
          leading: Icon(Sf.verified, color: kGold),
          title: Text(Cloud.developerEmail, textDirection: TextDirection.ltr),
          subtitle: Text('المطوّر (دائماً)'),
        ),
        StreamBuilder(
          stream: cloud.adminsStream(),
          builder: (context, snap) {
            final docs = snap.data?.docs ?? [];
            return Column(
              children: [
                for (final d in docs)
                  ListTile(
                    leading: Icon((d.data()['role'] ?? 'admin') == 'admin'
                        ? Sf.admin_panel_settings
                        : Sf.edit),
                    title: Text(d.id, textDirection: TextDirection.ltr),
                    subtitle: Text(((d.data()['role'] ?? 'admin') == 'admin' ? 'مشرف كامل' : 'محرّر') +
                        (d.data()['owner'] == true ? ' · يدير المشرفين' : '') +
                        (cloud.isDeveloper ? ' · اضغط لترى نشاطه' : '')),
                    onTap: cloud.isDeveloper
                        ? () => Navigator.of(context)
                            .push(MaterialPageRoute(builder: (_) => StaffActivityScreen(email: d.id)))
                        : null,
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (cloud.isDeveloper && (d.data()['role'] ?? 'admin') == 'admin')
                          IconButton(
                            tooltip: d.data()['owner'] == true
                                ? 'يدير المشرفين (اضغط للسحب)'
                                : 'اسمح له بإضافة المشرفين والمحرّرين',
                            icon: Icon(Sf.manage_accounts,
                                color: d.data()['owner'] == true ? kGold : Colors.grey),
                            onPressed: () async {
                              final err = await cloud.setOwner(d.id, d.data()['owner'] != true);
                              if (context.mounted && err != null) _toast(context, err);
                            },
                          ),
                        if (d.data()['owner'] != true || cloud.isDeveloper)
                          IconButton(
                            icon: const Icon(Sf.remove_circle_outline, color: Colors.red),
                            onPressed: () => cloud.removeAdmin(d.id),
                          ),
                      ],
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

/// Shown on the website for features that live in the Android app.
class AppOnlyScreen extends StatelessWidget {
  final String title;
  const AppOnlyScreen({super.key, required this.title});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(title)),
        body: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            const Icon(Sf.android, size: 72, color: kGold),
            const SizedBox(height: 14),
            const Text('هذه الميزة متوفرة في تطبيق أندرويد',
                textAlign: TextAlign.center, style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            const SizedBox(height: 20),
            FilledButton.icon(
              icon: const Icon(Sf.download),
              label: const Text('تحميل التطبيق'),
              onPressed: () => openUrl(context, AppConfig.apkUrl),
            ),
          ],
        ),
      );
}


/// «حذف الحساب»: the owner deletes his own account; 30 days to take it back.
Future<void> _askDelete(BuildContext context) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('حذف الحساب'),
      content: const Text(
        'سيُحذف حسابك وأسئلتك ومحفوظاتك بعد 30 يوماً.\n'
        'إن غيّرت رأيك قبلها فسجّل الدخول واضغط «استعادة حسابي».',
        style: TextStyle(height: 1.8),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
        TextButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('احذف حسابي', style: TextStyle(color: Colors.red)),
        ),
      ],
    ),
  );
  if (ok != true) return;
  final err = await Cloud.instance.requestDeletion();
  if (context.mounted) _toast(context, err ?? 'سُجّل طلب الحذف، وخرجت من حسابك');
}


/// Developer: how many people used the app, in each hour, and for how long.
/// Read only when this tab is opened (one small document per day).
class UsageTab extends StatefulWidget {
  const UsageTab({super.key});

  @override
  State<UsageTab> createState() => _UsageTabState();
}

class _UsageTabState extends State<UsageTab> {
  late Future<List<UsageDay>> _f = Cloud.instance.usage();
  int _sel = 0;

  static String _dur(int m) => m < 60 ? '$m د' : '${m ~/ 60} س ${m % 60} د';

  @override
  Widget build(BuildContext context) => FutureBuilder<List<UsageDay>>(
        future: _f,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
          var l = snap.data ?? const <UsageDay>[];
          if (l.isEmpty) l = [UsageDay(DateTime.now().toUtc(), 0, 0, List.filled(24, 0), const {})];
          final d = l[_sel.clamp(0, l.length - 1)];
          final offset = DateTime.now().timeZoneOffset.inHours;
          // Hours in the phone's own time.
          final local = List<int>.filled(24, 0);
          for (var h = 0; h < 24; h++) {
            local[(h + offset) % 24] += d.hours[h];
          }
          final top = local.fold<int>(1, (a, b) => b > a ? b : a);
          final nowH = DateTime.now().hour;
          final ppl = d.minutes.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
          final total = ppl.fold<int>(0, (s, e) => s + e.value);
          const days = ['الاثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة', 'السبت', 'الأحد'];
          return RefreshIndicator(
            onRefresh: () async => setState(() => _f = Cloud.instance.usage()),
            child: ListView(padding: const EdgeInsets.all(14), children: [
              Row(children: [
                const Expanded(
                  child: Text('تتحدّث أربع مرات في اليوم بلا تكلفة. «الآن» يعدّ اليوم مباشرة (قراءة لكل شخص دخل اليوم).',
                      style: TextStyle(color: Colors.grey, fontSize: 12.5, height: 1.6)),
                ),
                TextButton.icon(
                  icon: const Icon(Sf.bolt),
                  label: const Text('الآن'),
                  onPressed: () => setState(() {
                    _sel = 0;
                    _f = Cloud.instance.usage(live: true);
                  }),
                ),
              ]),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Sf.data_usage, color: kGold),
                title: const Text('الاستهلاك في Firebase'),
                subtitle: const Text('كم استُهلك اليوم من القراءات والكتابات المجانية'),
                trailing: const Icon(Sf.open_in_new),
                onTap: () => launchUrl(
                    Uri.parse('https://console.firebase.google.com/project/alemad-3970a/firestore/databases/-default-/usage'),
                    mode: LaunchMode.externalApplication),
              ),
              SizedBox(
                height: 40,
                child: ListView(scrollDirection: Axis.horizontal, children: [
                  for (var i = 0; i < l.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(left: 6),
                      child: ChoiceChip(
                        label: Text(i == 0 ? 'اليوم' : i == 1 ? 'أمس' : days[l[i].day.weekday - 1]),
                        selected: _sel == i,
                        onSelected: (_) => setState(() => _sel = i),
                      ),
                    ),
                ]),
              ),
              const SizedBox(height: 10),
              Row(children: [
                for (final s in [
                  ('${d.people}', 'شخصاً'),
                  if (_sel == 0) ('${local[nowH]}', 'في هذه الساعة'),
                  ('${d.web}', 'من الموقع'),
                  (_dur(ppl.isEmpty ? 0 : total ~/ ppl.length), 'متوسط البقاء'),
                ])
                  Expanded(
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        child: Column(children: [
                          Text(s.$1,
                              style: const TextStyle(fontFamily: 'Tajawal', fontSize: 20, fontWeight: FontWeight.bold, color: kGold)),
                          Text(s.$2, style: const TextStyle(fontSize: 12)),
                        ]),
                      ),
                    ),
                  ),
              ]),
              const SizedBox(height: 10),
              const Text('في كل ساعة (بتوقيت جوالك):', style: TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 6),
              for (var h = 0; h < 24; h++)
                if (local[h] > 0 || (_sel == 0 && h == nowH))
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Row(children: [
                      SizedBox(width: 62, child: Text('${h == 0 ? 12 : h > 12 ? h - 12 : h} ${h < 12 ? 'ص' : 'م'}')),
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: LinearProgressIndicator(
                              value: local[h] / top, minHeight: 14, color: kGold, backgroundColor: kGold.withValues(alpha: .12)),
                        ),
                      ),
                      SizedBox(width: 44, child: Text('${local[h]}', textAlign: TextAlign.center)),
                    ]),
                  ),
              const Divider(height: 28),
              Text('كم بقي كل شخص (${ppl.length})', style: const TextStyle(fontWeight: FontWeight.bold)),
              const Text('الرقم هو رقمه في «اسأل الشيخ» إن كان مسجّلاً، و«زائر» إن لم يسجّل. والمدة تقريبية.',
                  style: TextStyle(color: Colors.grey, fontSize: 12.5, height: 1.6)),
              for (final e in ppl.take(300))
                ListTile(
                  dense: true,
                  leading: Icon(e.key.startsWith('g') ? Sf.person_outline : Sf.verified_user, color: kGold),
                  title: Text(e.key.startsWith('g') ? 'زائر ${e.key.substring(1)}' : 'رقم ${e.key}'),
                  trailing: Text(_dur(e.value), style: const TextStyle(fontWeight: FontWeight.bold)),
                ),
            ]),
          );
        },
      );
}


/// The sheikh's tools in one tidy list: live lesson, timetable, Sunnah
/// reminders, the zakat calculator.
class _ToolsTab extends StatelessWidget {
  const _ToolsTab();

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Cloud.instance,
        builder: (context, _) {
          final c = Cloud.instance;
          Widget tile(IconData i, String t, String sub, bool on, Widget page) => Card(
                child: ListTile(
                  leading: Icon(i, color: kGold),
                  title: Text(t, style: const TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: Text(sub),
                  trailing: Text(on ? 'مفعّل' : 'مطفأ', style: TextStyle(color: on ? const Color(0xFF2E7D32) : Colors.grey)),
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => page)),
                ),
              );
          return ListView(padding: const EdgeInsets.all(12), children: [
            tile(Sf.sensors, 'درس مباشر (مجلس العلم)', 'شريط أحمر في الرئيسية ورابط البث والتعليقات', c.liveOn, const LiveControlScreen()),
            tile(Sf.event_note, 'جدول الدروس', 'الدروس القادمة وتذكير قبلها', c.timetableOn, const LessonsScreen()),
            tile(Sf.notifications_active_outlined, 'تذكيرات السنن', 'الكهف، الاثنين والخميس، البيض، عرفة، عاشوراء', c.sunanOn, const SunanScreen()),
            tile(Sf.calculate_outlined, 'حاسبة الزكاة', 'اعتمدها لتظهر للناس', c.zakatOn, const ZakatScreen()),
          ]);
        },
      );
}
