import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart' hide Icon;

import '../data/hijri.dart';
import '../data/models.dart';
import '../data/repository.dart';
import '../theme.dart';
import '../ui/kit.dart';
import '../ui/sf.dart';
import '../widgets/common.dart';
import 'ask_screen.dart' show QuestionBubble;
import 'fatwa_screen.dart';
import 'live_room.dart' show riseSheet, sheetRow;
import 'live_tab.dart' show liveRound;

TextStyle _t(double size, FontWeight w, Color c, [double h = 1.6]) => TextStyle(fontFamily: kUiFont, fontSize: size, fontWeight: w, color: c, height: h);
const _live = Color(0xFFFF3B30);

class _Say {
  final String name, text;
  final bool mine;
  int reports = 0;
  _Say(this.name, this.text, {this.mine = false});
}

/// «وضع التجربة»: what an account opens, for the asker and for the sheikh, tried
/// without signing in. All of it is made-up and lives in this page alone: nothing
/// is sent, kept or published, and it is gone when the page is closed.
class DemoScreen extends StatefulWidget {
  const DemoScreen({super.key});

  @override
  State<DemoScreen> createState() => _DemoScreenState();
}

class _DemoScreenState extends State<DemoScreen> {
  bool _sheikh = false;
  bool _account = true; // false after «حذف الحساب»
  final _q = TextEditingController(), _c = TextEditingController();

  final List<Map<String, dynamic>> _asked = [
    {
      'text': 'السلام عليكم، ما الكتاب الذي تنصحون به المبتدئ في طلب العلم؟',
      'reply': 'وعليكم السلام ورحمة الله وبركاته.\nهذا جواب للتجربة، يُري كيف يصل الرد إلى صاحب السؤال في محادثته الخاصة.',
    },
    {'text': 'سؤال للتجربة: متى يبدأ الدرس القادم؟', 'reply': ''},
  ];
  final List<Fatwa> _published = [];

  bool _on = true, _talk = true;
  final Set<String> _stopped = {};
  final List<_Say> _said = [
    _Say('مستمع 1', 'السلام عليكم ورحمة الله وبركاته'),
    _Say('مستمع 2', 'الصوت واضح، جزاكم الله خيرًا'),
    _Say('مستمع 3', 'تعليق للتجربة: اضغط عليه لتبلّغ عنه أو تحذفه'),
  ];

  @override
  void dispose() {
    _q.dispose();
    _c.dispose();
    super.dispose();
  }

  void _ask() {
    final t = _q.text.trim();
    if (t.length < 3) return toast(context, 'اكتب السؤال أولًا');
    setState(() => _asked.add({'text': t, 'reply': ''}));
    _q.clear();
    FocusScope.of(context).unfocus();
    toast(context, 'وصل سؤالك (تجربة). انتقل إلى «الشيخ ومشرفوه» لترى كيف يُجاب');
  }

  void _say() {
    final t = _c.text.trim();
    if (t.isEmpty) return;
    if (!_sheikh && _stopped.contains('أنت')) return toast(context, 'أوقف المشرف كتابتك في هذا البث');
    setState(() => _said.add(_Say(_sheikh ? 'الشيخ' : 'أنت', t, mine: true)));
    _c.clear();
    FocusScope.of(context).unfocus();
  }

  void _press(_Say m) {
    if (_sheikh) {
      riseSheet<void>(context, m.name, line: m.text, (x, _) => [
            RowsCard(margin: EdgeInsets.zero, children: [
              sheetRow(x, CupertinoIcons.trash_fill, 'احذف التعليق', 'يختفي عند الجميع', () {
                Navigator.pop(x);
                setState(() => _said.remove(m));
              }, color: kRed),
              if (m.name != 'الشيخ')
                sheetRow(x, CupertinoIcons.hand_raised_fill, _stopped.contains(m.name) ? 'اسمح له بالكتابة' : 'أوقف كتابته', 'لا يستطيع أن يعلّق في هذا البث', () {
                  Navigator.pop(x);
                  setState(() => _stopped.contains(m.name) ? _stopped.remove(m.name) : _stopped.add(m.name));
                }, color: const Color(0xFFFF9500)),
            ]),
          ]);
    } else if (!m.mine) {
      riseSheet<void>(context, m.name, line: m.text, (x, _) => [
            RowsCard(margin: EdgeInsets.zero, children: [
              sheetRow(x, CupertinoIcons.exclamationmark_bubble_fill, 'أبلغ عن هذا التعليق', 'يراه الشيخ ومشرفوه فيحذفونه إن كان فيه إساءة', () {
                Navigator.pop(x);
                setState(() => m.reports++);
                toast(context, 'وصل بلاغك (تجربة)');
              }, color: kRed),
            ]),
          ]);
    }
  }

  Future<void> _reply(Map<String, dynamic> q) async {
    final r = await pushPage<(String, bool)>(context, _DemoReply(question: '${q['text']}', old: '${q['reply']}'));
    if (r == null || !mounted) return;
    setState(() {
      q['reply'] = r.$1;
      q['published'] = r.$2;
      _published.removeWhere((f) => f.question == q['text']);
      if (r.$2) {
        _published.insert(
            0,
            Fatwa(
                id: 'demo-${DateTime.now().millisecondsSinceEpoch}',
                chapter: Repository.instance.chapters.isEmpty ? '' : Repository.instance.chapters.first.id,
                type: 'fatwa',
                title: '${q['text']}'.split('\n').first,
                question: '${q['text']}',
                answer: r.$1,
                tags: const [],
                date: DateTime.now().toIso8601String().substring(0, 10),
                source: ''));
      }
    });
    toast(context, r.$2 ? 'أُرسل الرد ونُشر (تجربة)' : 'أُرسل الرد إلى السائل (تجربة)');
  }

  Widget _box(TextEditingController c, String hint, VoidCallback send) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(
            child: TextField(
              controller: c,
              minLines: 1,
              maxLines: 4,
              maxLength: 400,
              decoration: InputDecoration(
                hintText: hint,
                counterText: '',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(22)),
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              ),
            ),
          ),
          const SizedBox(width: 8),
          FloatingActionButton.small(heroTag: null, onPressed: send, child: const Icon(Sf.send)),
        ]),
      );

  List<Widget> _broadcast(BuildContext context) => [
        const GroupHead('البث المباشر'),
        Sheet(
          child: Row(children: [
            _sheikh
                ? GestureDetector(
                    onTap: () => setState(() => _on = !_on),
                    child: liveRound(context, _on ? CupertinoIcons.stop_fill : CupertinoIcons.mic_fill, size: 58, color: _on ? _live : null, filled: true))
                : liveRound(context, CupertinoIcons.dot_radiowaves_left_right, size: 58, color: _on ? _live : null),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(_on ? 'درس للتجربة · مباشر الآن' : 'لا يوجد بث الآن', style: _t(16.5, FontWeight.w800, inkOf(context))),
                Text(
                    _sheikh
                        ? (_on ? 'اضغط لإنهاء البث' : 'اضغط لبدء البث')
                        : (_on ? 'بث تمثيلي بلا صوت، يُري شكل المجلس والتعليقات' : 'انتهى البث'),
                    style: _t(13, FontWeight.w500, mutedOf(context))),
              ]),
            ),
          ]),
        ),
        if (_on) ...[
          if (_sheikh)
            SwitchListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 24),
              title: const Text('التعليقات مفتوحة'),
              value: _talk,
              onChanged: (v) => setState(() => _talk = v),
            ),
          for (final m in _said)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: GestureDetector(
                onTap: () => _press(m),
                child: Container(
                  margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  padding: const EdgeInsets.fromLTRB(14, 9, 14, 10),
                  decoration: BoxDecoration(
                    color: Pal.card(context),
                    borderRadius: BorderRadius.circular(20),
                    border: _sheikh && m.reports > 0 ? Border.all(color: kRed, width: 1.4) : null,
                  ),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${m.name}${_sheikh && m.reports > 0 ? '  بلاغ ${m.reports}' : ''}${_sheikh && _stopped.contains(m.name) ? '  موقوف' : ''}',
                        style: _t(12.6, FontWeight.w800, accentOf(context), 1.4)),
                    Text(m.text, style: _t(15.2, FontWeight.w500, inkOf(context), 1.55)),
                  ]),
                ),
              ),
            ),
          if (_talk || _sheikh)
            _box(_c, 'اكتب تعليقًا…', _say)
          else
            Padding(padding: const EdgeInsets.all(16), child: Text('التعليقات مغلقة في هذا البث', textAlign: TextAlign.center, style: _t(14, FontWeight.w500, mutedOf(context)))),
        ],
      ];

  List<Widget> _user(BuildContext context) => [
        const GroupHead('اسأل الشيخ'),
        for (final q in _asked) Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: QuestionBubble(data: q)),
        _box(_q, 'اكتب سؤالك هنا…', _ask),
        ..._broadcast(context),
        const GroupHead('الحساب'),
        RowsCard(children: [
          sheetRow(context, CupertinoIcons.bookmark_fill, 'المحفوظات على الحساب', 'ما تحفظه يبقى معك على كل أجهزتك', () => toast(context, 'تُحفظ مع الحساب الحقيقي')),
          sheetRow(context, CupertinoIcons.trash_fill, 'حذف الحساب', 'يُحذف الحساب والأسئلة والمحفوظات', () async {
            if (await confirm(context, 'حذف الحساب', 'هذا حساب للتجربة. في الحساب الحقيقي يُحذف كل ما فيه بعد 30 يومًا، ولك أن تستعيده قبلها.', yes: 'احذف حسابي', danger: true)) {
              setState(() => _account = false);
            }
          }, color: kRed),
        ]),
      ];

  List<Widget> _staff(BuildContext context) => [
        const GroupHead('لوحة الإدارة'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(children: [
            for (final (n, l) in [(_asked.length, 'الأسئلة'), (_asked.where((q) => '${q['reply']}'.isEmpty).length, 'تنتظر الرد'), (_published.length, 'نُشرت')])
              Expanded(
                child: Sheet(
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Column(children: [
                    Text('$n', style: _t(24, FontWeight.w800, accentOf(context), 1.3)),
                    Text(l, style: _t(12.6, FontWeight.w600, mutedOf(context))),
                  ]),
                ),
              ),
          ]),
        ),
        const GroupHead('أسئلة الناس'),
        RowsCard(children: [
          for (final q in _asked)
            sheetRow(context, '${q['reply']}'.isEmpty ? CupertinoIcons.question_circle_fill : CupertinoIcons.checkmark_circle_fill, '${q['text']}',
                '${q['reply']}'.isEmpty ? 'اضغط للرد' : 'أُجيب${q['published'] == true ? ' ونُشر' : ''}، اضغط لتعديل الرد', () => _reply(q),
                color: '${q['reply']}'.isEmpty ? const Color(0xFFFF9500) : const Color(0xFF34C759)),
        ]),
        if (_published.isNotEmpty) ...[
          const GroupHead('ما نُشر في التجربة'),
          RowsCard(children: [
            for (final f in _published)
              sheetRow(context, CupertinoIcons.doc_text_fill, f.title, '${Hijri.parse(f.date) ?? ''}', () => pushPage<void>(context, FatwaScreen(fatwa: f))),
          ]),
        ],
        ..._broadcast(context),
      ];

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('وضع التجربة')),
        body: ListView(padding: EdgeInsets.only(bottom: 40 + MediaQuery.paddingOf(context).bottom), children: [
          Sheet(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('كل ما هنا مثال للتجربة: لا يُرسل ولا يُنشر ولا يُحفظ.', textAlign: TextAlign.center, style: _t(14, FontWeight.w600, inkOf(context))),
              Text('Demo mode. Sample data only, nothing is sent or published.',
                  textAlign: TextAlign.center, textDirection: TextDirection.ltr, style: _t(12.4, FontWeight.w500, mutedOf(context))),
            ]),
          ),
          const SizedBox(height: 12),
          Center(
            child: Pills<bool>(
                values: const [false, true], selected: _sheikh, label: (v) => v ? 'الشيخ ومشرفوه · Staff' : 'المستخدم · User', onChanged: (v) => setState(() => _sheikh = v)),
          ),
          if (_sheikh)
            ..._staff(context)
          else if (_account)
            ..._user(context)
          else ...[
            const EmptyState(icon: Sf.person, text: 'حُذف حساب التجربة'),
            Center(child: FilledButton(onPressed: () => setState(() => _account = true), child: const Text('ابدأ التجربة من جديد'))),
          ],
        ]),
      );
}

/// The sheikh's reply page, as it is in his account.
class _DemoReply extends StatefulWidget {
  final String question, old;
  const _DemoReply({required this.question, required this.old});

  @override
  State<_DemoReply> createState() => _DemoReplyState();
}

class _DemoReplyState extends State<_DemoReply> {
  late final _r = TextEditingController(text: widget.old);
  bool _publish = false;

  @override
  void dispose() {
    _r.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('الرد على سؤال')),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          Sheet(margin: EdgeInsets.zero, child: Text(widget.question, style: _t(16, FontWeight.w600, inkOf(context), 1.7))),
          const SizedBox(height: 14),
          TextField(controller: _r, minLines: 5, maxLines: 12, decoration: const InputDecoration(labelText: 'الجواب', alignLabelWithHint: true, border: OutlineInputBorder())),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('نشر السؤال والجواب في التطبيق'),
            subtitle: const Text('دون ذكر اسم السائل'),
            value: _publish,
            onChanged: (v) => setState(() => _publish = v),
          ),
          const SizedBox(height: 10),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
            onPressed: () => _r.text.trim().isEmpty ? toast(context, 'اكتب الجواب') : Navigator.pop(context, (_r.text.trim(), _publish)),
            child: Text(_publish ? 'إرسال الرد ونشره' : 'إرسال الرد'),
          ),
        ]),
      );
}
