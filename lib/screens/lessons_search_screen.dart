import 'package:flutter/material.dart' hide Icon;
import 'package:url_launcher/url_launcher.dart';

import '../services/ai.dart';
import '../services/audio_center.dart';
import '../services/lesson_search.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'transcript_screen.dart';
import '../ui/sf.dart';

/// «اسأل الدروس»: one question, and the places in the sheikh's recordings
/// (with the minute) and articles where he spoke about it. The AI widens the
/// wording and can sum up what was found, from his words only.
class LessonsSearchScreen extends StatefulWidget {
  final String initial;
  const LessonsSearchScreen({super.key, this.initial = ''});

  @override
  State<LessonsSearchScreen> createState() => _LessonsSearchScreenState();
}

class _LessonsSearchScreenState extends State<LessonsSearchScreen> {
  late final TextEditingController _c = TextEditingController(text: widget.initial);
  List<LessonHit>? _hits;
  bool _busy = false, _offline = false, _ai = true;
  String? _answer;
  String _asked = '';

  @override
  void initState() {
    super.initState();
    if (widget.initial.trim().length > 1) _go();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  static String _time(int sec) {
    final h = sec ~/ 3600, m = (sec % 3600) ~/ 60, s = sec % 60;
    final mm = m.toString().padLeft(2, '0'), ss = s.toString().padLeft(2, '0');
    return h > 0 ? '$h:$mm:$ss' : '$mm:$ss';
  }

  Future<void> _go() async {
    final q = _c.text.trim();
    if (q.length < 2 || _busy) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _offline = false;
      _hits = null;
      _answer = null;
      _asked = q;
    });
    // The answer from the sheikh's own words, with the lessons it rests on:
    // first Gemini in the app (strongest model first, then the lighter ones),
    // then the server's AI, then plain results.
    if (Ai.supported) {
      final p = await LessonSearch.passages(q);
      if (!mounted || _asked != q) return;
      if (p != null && p.$2.isNotEmpty) {
        final a = await Ai.answerFromPassages(q, p.$1);
        if (!mounted || _asked != q) return;
        if (a != null) {
          final o = LessonSearch.order(const {}, answer: a, found: p.$2);
          setState(() {
            _busy = false;
            _hits = o.$2;
            _answer = o.$1;
          });
          return;
        }
      }
    }
    final r = await LessonSearch.answer(q);
    if (!mounted || _asked != q) return;
    if (r != null && r.$2.isNotEmpty) {
      setState(() {
        _busy = false;
        _hits = r.$2;
        _answer = r.$1;
      });
      return;
    }
    final alt = (_ai && Ai.supported) ? await Ai.searchPhrases(q) : const <String>[];
    final hits = await LessonSearch.search(q, alt);
    if (!mounted || _asked != q) return;
    setState(() {
      _busy = false;
      _hits = hits ?? const [];
      _offline = hits == null;
      _answer = '';
    });
  }

  AudioItem _item(LessonHit h) => AudioItem(h.title, h.url, by: 'الشيخ سلمان العماد', ref: h.audioRef);

  @override
  Widget build(BuildContext context) {
    final hits = _hits;
    return Scaffold(
      appBar: AppBar(title: const Text('اسأل الدروس')),
      body: ListView(padding: const EdgeInsets.fromLTRB(14, 6, 14, 140), children: [
        TextField(
          controller: _c,
          textInputAction: TextInputAction.search,
          onSubmitted: (_) => _go(),
          decoration: InputDecoration(
            hintText: 'مثل: رد الشيخ على محمد الإمام',
            prefixIcon: const Icon(Sf.search_rounded),
            suffixIcon: IconButton(onPressed: _go, icon: const Icon(Sf.arrow_back_rounded)),
          ),
        ),
        if (Ai.supported)
          SwitchListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 4),
            title: const Text('الذكاء الاصطناعي يوسّع البحث'),
            subtitle: const Text('يبحث بألفاظ أخرى قريبة من سؤالك'),
            value: _ai,
            onChanged: (v) => setState(() => _ai = v),
          ),
        const SizedBox(height: 6),
        if (_busy)
          Padding(
            padding: const EdgeInsets.all(24),
            child: Column(children: [
              const CircularProgressIndicator(),
              const SizedBox(height: 14),
              Text('يبحث في دروس الشيخ ويجمع كلامه…', style: TextStyle(color: Pal.muted(context))),
            ]),
          ),
        if (!_busy && hits == null)
          const EmptyState(
              icon: Sf.search_rounded,
              text: 'اكتب ما تبحث عنه\nيجد لك الدقيقة التي تكلّم فيها الشيخ، ولو لم يكن في عنوان الدرس'),
        if (_offline)
          const EmptyState(
              icon: Sf.cloud_off_rounded,
              text: 'خدمة البحث غير جاهزة الآن، أو لا يوجد اتصال.\nجرّب بعد قليل.'),
        if (!_busy && hits != null && hits.isEmpty && !_offline)
          const EmptyState(icon: Sf.search_off_rounded, text: 'لم أجد شيئاً.\nجرّب كلمات أقل أو لفظاً آخر.'),
        if (hits != null && hits.isNotEmpty) ...[
          if ((_answer ?? '').isNotEmpty)
            Card(
              margin: const EdgeInsets.only(bottom: 12),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Icon(Sf.lightbulb_outline_rounded, color: Pal.accent(context), size: 20),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text('من كلام الشيخ في «$_asked»',
                          style: const TextStyle(fontFamily: kUiFont, fontWeight: FontWeight.bold)),
                    ),
                  ]),
                  const SizedBox(height: 10),
                  SelectableText(_answer!, style: const TextStyle(height: 1.95, fontSize: 15.5)),
                  const SizedBox(height: 8),
                  Text('الأرقام [1] [2] تشير إلى الدروس أدناه. هذا جمع آلي من كلام الشيخ، والمرجع التسجيل نفسه.',
                      style: TextStyle(color: Pal.muted(context), fontSize: 12.5, height: 1.6)),
                ]),
              ),
            ),
          if (_answer != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 2, 4, 8),
              child: Text(
                  (_answer ?? '').isNotEmpty ? 'الدروس التي تكلّم فيها الشيخ عن هذا' : 'المواضع التي ورد فيها الكلام',
                  style: const TextStyle(fontFamily: kUiFont, fontWeight: FontWeight.bold, fontSize: 15.5)),
            ),
          for (var i = 0; i < hits.length; i++) _card(context, hits[i].no > 0 ? hits[i].no : i + 1, hits[i]),
        ],
      ]),
    );
  }

  Widget _card(BuildContext context, int n, LessonHit h) {
    final accent = Pal.accent(context);
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              width: 26,
              height: 26,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: accent.withValues(alpha: .13), shape: BoxShape.circle),
              child: Text('$n', style: TextStyle(color: accent, fontWeight: FontWeight.bold, fontSize: 13)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(h.title, style: const TextStyle(fontFamily: kUiFont, fontWeight: FontWeight.bold, height: 1.5)),
                if (h.section.isNotEmpty)
                  Text(h.section, style: TextStyle(color: Pal.muted(context), fontSize: 13)),
              ]),
            ),
          ]),
          if (h.text.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(h.text, maxLines: 6, overflow: TextOverflow.ellipsis, style: const TextStyle(height: 1.85, fontSize: 15)),
          ],
          const SizedBox(height: 6),
          Wrap(spacing: 6, children: [
            if (h.audio)
              TextButton.icon(
                onPressed: () async {
                  await AudioCenter.instance.playAt(_item(h), h.at < 0 ? 0 : h.at);
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('بدأ التشغيل')));
                  }
                },
                icon: const Icon(Sf.play_arrow_rounded),
                label: Text(h.at >= 0 ? 'استمع من ${_time(h.at)}' : 'استمع'),
              ),
            if (h.audio)
              TextButton.icon(
                onPressed: () =>
                    Navigator.of(context).push(MaterialPageRoute(builder: (_) => TranscriptScreen(item: _item(h)))),
                icon: const Icon(Sf.article_outlined),
                label: const Text('قراءة التفريغ'),
              ),
            if (!h.audio && h.url.startsWith('http'))
              TextButton.icon(
                onPressed: () => launchUrl(Uri.parse(h.url), mode: LaunchMode.externalApplication),
                icon: const Icon(Sf.open_in_new_rounded),
                label: const Text('المقالة كاملة'),
              ),
          ]),
        ]),
      ),
    );
  }
}
