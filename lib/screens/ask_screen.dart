import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart' hide Icon;
import 'package:shared_preferences/shared_preferences.dart';
import '../services/safe_prefs.dart';

import '../data/models.dart';

import '../data/repository.dart';
import '../services/cloud.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'account_screens.dart';
import '../ui/kit.dart' hide kTones;
import '../ui/sf.dart';
import 'site_home.dart' show TextsScreen, newestAnswers;

/// «اسأل الشيخ»: the user sends a question and sees the sheikh's replies
/// here, like a private chat.
class AskScreen extends StatefulWidget {
  /// When set, the question is about this answer.
  final Fatwa? about;

  /// One of the places of the bar: it has the big title of the main pages.
  final bool tab;
  const AskScreen({super.key, this.about, this.tab = false});

  @override
  State<AskScreen> createState() => _AskScreenState();
}

class _AskScreenState extends State<AskScreen> {
  final _text = TextEditingController();
  bool _sending = false;
  String _chapter = '';
  int _today = 0;
  int get _dailyLimit => Cloud.instance.askLimitFor(Cloud.instance.user?.uid);

  @override
  void initState() {
    super.initState();
    final a = widget.about;
    if (a != null) {
      _text.text = 'بخصوص جواب «${a.title}»:\n';
      _chapter = a.chapter;
    }
    _text.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _toast(String t) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

  Future<void> _send() async {
    if (_sending) return;
    if (_today >= _dailyLimit) {
      _toast('بلغت حدّ الأسئلة اليوم ($_dailyLimit)، أرسل سؤالك غداً بإذن الله');
      return;
    }
    setState(() => _sending = true);
    final prefs = await SharedPreferences.getInstance();
    final err = await Cloud.instance.ask(_text.text,
        chapter: _chapter,
        name: prefs.safeString('askName') ?? '',
        about: _text.text.contains('بخصوص جواب «') ? widget.about?.id ?? '' : '');
    if (!mounted) return;
    setState(() => _sending = false);
    if (err == null) {
      _text.clear();
      FocusScope.of(context).unfocus();
      _toast('وصل سؤالك، ويظهر الجواب هنا عند رد الشيخ');
    } else {
      _toast(err);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cloud = Cloud.instance;
    final fatwas = Sheet(
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 6),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      onTap: () => pushPage<void>(context, const TextsScreen(title: 'الفتاوى', sections: [newestAnswers, 'فقه العبادات', 'فقه المعاملات'])),
      child: Row(children: [
        const IconSquare(CupertinoIcons.chat_bubble_2_fill, color: Color(0xFFFF9500), size: 36),
        const SizedBox(width: 13),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('الفتاوى', style: TextStyle(fontFamily: kUiFont, fontSize: 16.5, fontWeight: FontWeight.w700, height: 1.35, color: inkOf(context))),
            Text('أجوبة الشيخ في العبادات والمعاملات', style: TextStyle(fontFamily: kUiFont, fontSize: 12.6, height: 1.4, color: mutedOf(context))),
          ]),
        ),
        Icon(CupertinoIcons.chevron_left, size: 16, color: mutedOf(context).withValues(alpha: .6)),
      ]),
    );
    return Scaffold(
      appBar: widget.tab ? null : AppBar(title: const Text('اسأل الشيخ')),
      body: Column(children: [
        if (widget.tab) ...[SizedBox(height: MediaQuery.paddingOf(context).top), const PageHead(title: 'اسأل الشيخ')],
        fatwas,
        Expanded(
            child: MediaQuery.removePadding(
          context: context,
          removeTop: true,
          child: ListenableBuilder(
        listenable: cloud,
        builder: (context, _) {
          if (!cloud.ready) {
            return const _Info(
              icon: Sf.wifi_off,
              title: 'لا يوجد اتصال',
              text: 'تأكد من الاتصال بالإنترنت ثم افتح الصفحة مرة أخرى.',
            );
          }
          if (cloud.user == null) {
            return _Info(
              icon: Sf.forum_outlined,
              title: 'سجّل الدخول لترسل سؤالك',
              text: 'نحتاج حسابك ليصلك جواب الشيخ في محادثة خاصة بك.\n'
                  'وإذا نُشر الجواب في التطبيق فلا يظهر اسمك أبداً.',
              button: 'تسجيل الدخول أو إنشاء حساب',
              onTap: () => Navigator.of(context)
                  .push(MaterialPageRoute(builder: (_) => const AccountScreen())),
            );
          }
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Text('رقمك عند الشيخ: ${askerNo(cloud.user!.uid)} — محادثتك معه خاصة بك',
                    textAlign: TextAlign.center, style: const TextStyle(color: Colors.grey, fontSize: 12.5)),
              ),
              Expanded(
                child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                  stream: cloud.myQuestions(),
                  builder: (context, snap) {
                    if (snap.hasError) {
                      return const EmptyState(icon: Sf.error_outline, text: 'تعذّر تحميل الأسئلة');
                    }
                    if (!snap.hasData) return const Center(child: CircularProgressIndicator());
                    final docs = [...snap.data!.docs];
                    int ms(QueryDocumentSnapshot<Map<String, dynamic>> d) {
                      final t = d.data()['at'];
                      return t is Timestamp ? t.millisecondsSinceEpoch : 1 << 62;
                    }

                    docs.sort((a, b) => ms(a).compareTo(ms(b)));
                    final dayAgo = DateTime.now().millisecondsSinceEpoch - 86400000;
                    _today = docs.where((d) => ms(d) > dayAgo).length;
                    // seen only when this page is really before him, not while it waits behind another section
                    if (TickerMode.of(context)) WidgetsBinding.instance.addPostFrameCallback((_) => Cloud.instance.markRepliesSeen());
                    if (docs.isEmpty) {
                      return const EmptyState(
                        icon: Sf.forum_outlined,
                        text: 'اكتب سؤالك في الأسفل.\nيصلك جواب الشيخ هنا، ولا يراه غيرك إلا إذا نشره الشيخ دون اسمك.',
                      );
                    }
                    return ListView.builder(
                      padding: const EdgeInsets.all(12),
                      itemCount: docs.length,
                      itemBuilder: (context, i) => QuestionBubble(data: docs[i].data()),
                    );
                  },
                ),
              ),
              if (!cloud.askOpen)
                SafeArea(
                  top: false,
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    color: kGold.withValues(alpha: 0.15),
                    child: const Text(
                      'استقبال الأسئلة متوقف مؤقتاً، ويُفتح قريباً بإذن الله.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 15, height: 1.6),
                    ),
                  ),
                )
              else
                SafeArea(
                  top: false,
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(10, 6, 10, 8),
                    decoration: BoxDecoration(
                      color: Theme.of(context).cardTheme.color,
                      border: Border(top: BorderSide(color: kGold.withValues(alpha: 0.3))),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            const Text('الباب:', style: TextStyle(color: Colors.grey)),
                            const SizedBox(width: 8),
                            DropdownButton<String>(
                              value: _chapter,
                              isDense: true,
                              underline: const SizedBox(),
                              items: [
                                const DropdownMenuItem(value: '', child: Text('لا أدري')),
                                for (final c in Repository.instance.chapters)
                                  DropdownMenuItem(value: c.id, child: Text(c.name)),
                              ],
                              onChanged: (v) => setState(() => _chapter = v ?? ''),
                            ),
                          ],
                        ),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _text,
                                minLines: 1,
                                maxLines: 5,
                                maxLength: 1500,
                                decoration: InputDecoration(
                                  hintText: 'اكتب سؤالك هنا…',
                                  counterText: '',
                                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(22)),
                                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            FloatingActionButton.small(
                              heroTag: 'send-question',
                              onPressed: _sending ? null : _send,
                              child: _sending
                                  ? const SizedBox(
                                      width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                                  : const Icon(Sf.send),
                            ),
                          ],
                        ),
                        // Small, below the box: the sheikh's earlier answers that
                        // look like this question. Sending stays possible.
                        _Similar(text: _text.text),
                      ],
                    ),
                  ),
                ),
            ],
          );
        },
      ),
        )),
      ]),
    );
  }
}

/// «هل سؤالك مُجاب؟» — answers that look like the question being typed.
class _Similar extends StatelessWidget {
  final String text;
  const _Similar({required this.text});

  @override
  Widget build(BuildContext context) {
    if (text.trim().length < 10) return const SizedBox.shrink();
    final items = Repository.instance.similarToText(text, limit: 2);
    if (items.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.only(top: 6),
          child: Text('ربما تجد جوابك هنا:', style: TextStyle(color: kGoldChip, fontSize: 12.5, fontWeight: FontWeight.bold)),
        ),
        for (final f in items)
          InkWell(
            onTap: () => openFatwa(context, f),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(
                children: [
                  const Icon(Sf.article_outlined, size: 18, color: kGold),
                  const SizedBox(width: 6),
                  Expanded(child: Text(f.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13))),
                  const Icon(Sf.chevron_left, size: 18),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// A question and the sheikh's reply under it.
class QuestionBubble extends StatelessWidget {
  final Map<String, dynamic> data;
  const QuestionBubble({super.key, required this.data});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final reply = '${data['reply'] ?? ''}';
    final published = data['published'] == true;
    final ref = Repository.instance.findById('${data['refId'] ?? ''}');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // The user's question (none when the sheikh wrote first)
        if (data['fromSheikh'] != true)
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: Container(
            margin: const EdgeInsetsDirectional.only(top: 10, end: 40),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: scheme.primary.withValues(alpha: 0.12),
              borderRadius: const BorderRadiusDirectional.only(
                topStart: Radius.circular(16),
                topEnd: Radius.circular(16),
                bottomEnd: Radius.circular(16),
              ),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SelectableText('${data['text'] ?? ''}', style: const TextStyle(fontSize: 16, height: 1.7)),
              AboutAnswerButton(msg: data),
            ]),
          ),
        ),
        // The sheikh's reply
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: Container(
            margin: const EdgeInsetsDirectional.only(top: 6, start: 40),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: kGold.withValues(alpha: 0.14),
              borderRadius: const BorderRadiusDirectional.only(
                topStart: Radius.circular(16),
                topEnd: Radius.circular(16),
                bottomStart: Radius.circular(16),
              ),
            ),
            child: reply.isEmpty
                ? const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Sf.schedule, size: 16, color: Colors.grey),
                      SizedBox(width: 6),
                      Text('بانتظار رد الشيخ', style: TextStyle(color: Colors.grey)),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(data['fromSheikh'] == true ? 'رسالة من الشيخ' : 'جواب الشيخ',
                          style: const TextStyle(color: kGoldChip, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 4),
                      SelectableText(reply, style: const TextStyle(fontSize: 16, height: 1.8)),
                      if (ref != null)
                        TextButton.icon(
                          icon: const Icon(Sf.open_in_new, size: 18),
                          label: const Text('فتح الجواب'),
                          onPressed: () => openFatwa(context, ref),
                        ),
                      if (published)
                        const Padding(
                          padding: EdgeInsets.only(top: 6),
                          child: Text('نُشر هذا الجواب في التطبيق دون ذكر اسمك',
                              style: TextStyle(fontSize: 12, color: Colors.grey)),
                        ),
                    ],
                  ),
          ),
        ),
      ],
    );
  }
}

class _Info extends StatelessWidget {
  final IconData icon;
  final String title;
  final String text;
  final String? button;
  final VoidCallback? onTap;
  const _Info({required this.icon, required this.title, required this.text, this.button, this.onTap});

  @override
  Widget build(BuildContext context) => ListView(
        padding: const EdgeInsets.all(28),
        children: [
          Icon(icon, size: 72, color: kGold),
          const SizedBox(height: 16),
          Text(title,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 21, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          Text(text, textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, height: 1.8)),
          if (button != null) ...[
            const SizedBox(height: 22),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
              onPressed: onTap,
              child: Text(button!, style: const TextStyle(fontSize: 16)),
            ),
          ],
        ],
      );
}
