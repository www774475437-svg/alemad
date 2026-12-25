import 'dart:convert';

import 'package:flutter/material.dart' hide Icon;
import 'package:http/http.dart' as http;

import '../config.dart';
import '../data/repository.dart' show normalizeArabic;
import '../services/audio_center.dart';
import '../theme.dart';
import '../ui/sf.dart';

/// The text of a recording of the sheikh's site, written out by machine and
/// kept in the `tr` branch. Each passage carries its second: a tap on it
/// plays the recording from there, and the passage being heard is marked.
class TranscriptScreen extends StatefulWidget {
  final AudioItem item;
  const TranscriptScreen({super.key, required this.item});

  static String urlOf(String ref) =>
      'https://raw.githubusercontent.com/${AppConfig.owner}/${AppConfig.repo}/tr/$ref.json';

  @override
  State<TranscriptScreen> createState() => _TranscriptScreenState();
}

class _TranscriptScreenState extends State<TranscriptScreen> {
  List<(int, String)>? _rows;
  bool _missing = false, _failed = false;
  String _q = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _failed = false;
      _missing = false;
    });
    try {
      final r = await http.get(Uri.parse(TranscriptScreen.urlOf(widget.item.ref))).timeout(const Duration(seconds: 25));
      if (!mounted) return;
      if (r.statusCode == 404) {
        setState(() => _missing = true);
        return;
      }
      if (r.statusCode != 200) throw Exception('status ${r.statusCode}');
      final data = jsonDecode(utf8.decode(r.bodyBytes)) as Map;
      // The machine writes short phrases; they are joined into passages
      // that read like the lesson itself, each keeping its first second.
      final rows = <(int, String)>[];
      var start = 0;
      final buf = StringBuffer();
      for (final s in (data['s'] as List? ?? const [])) {
        if (s is! List || s.length < 2) continue;
        if (buf.isEmpty) start = (s[0] as num).toInt();
        if (buf.isNotEmpty) buf.write(' ');
        buf.write('${s[1]}'.trim());
        if (buf.length >= 220) {
          rows.add((start, buf.toString()));
          buf.clear();
        }
      }
      if (buf.isNotEmpty) rows.add((start, buf.toString()));
      setState(() => _rows = rows);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  static String _time(int sec) {
    final h = sec ~/ 3600, m = (sec % 3600) ~/ 60, s = sec % 60;
    final mm = m.toString().padLeft(2, '0'), ss = s.toString().padLeft(2, '0');
    return h > 0 ? '$h:$mm:$ss' : '$mm:$ss';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('تفريغ التسجيل')),
      body: _body(context),
    );
  }

  Widget _message(String text, {bool retry = false}) => Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(text, textAlign: TextAlign.center, style: const TextStyle(fontFamily: kUiFont, fontSize: 16, height: 1.8)),
            if (retry) ...[
              const SizedBox(height: 12),
              FilledButton(onPressed: _load, child: const Text('إعادة المحاولة')),
            ],
          ]),
        ),
      );

  Widget _body(BuildContext context) {
    if (_missing) return _message('لم يُفرَّغ هذا التسجيل بعد.\nالتفريغ يُضاف إلى التسجيلات تباعاً.');
    if (_failed) return _message('تعذّر جلب التفريغ، تأكد من الاتصال بالإنترنت.', retry: true);
    final rows = _rows;
    if (rows == null) return const Center(child: CircularProgressIndicator());
    if (rows.isEmpty) return _message('لا يوجد كلام مفرَّغ في هذا التسجيل.');

    final q = normalizeArabic(_q.trim());
    final shown = q.isEmpty ? rows : [for (final r in rows) if (normalizeArabic(r.$2).contains(q)) r];
    final a = AudioCenter.instance;

    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 4),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(widget.item.title,
              style: const TextStyle(fontFamily: kUiFont, fontSize: 17, fontWeight: FontWeight.bold, height: 1.6)),
          const SizedBox(height: 4),
          Text('تفريغ آلي قد يقع فيه خطأ، والمرجع هو التسجيل الصوتي. اضغط أي فقرة لتسمعها.',
              style: TextStyle(fontFamily: kUiFont, fontSize: 12.5, height: 1.6, color: Pal.muted(context))),
          const SizedBox(height: 8),
          TextField(
            decoration: const InputDecoration(
              hintText: 'ابحث داخل هذا التسجيل',
              prefixIcon: Icon(Sf.search),
              isDense: true,
              border: OutlineInputBorder(),
            ),
            onChanged: (v) => setState(() => _q = v),
          ),
        ]),
      ),
      Expanded(
        child: shown.isEmpty
            ? _message('لا توجد نتيجة في هذا التسجيل.')
            : StreamBuilder<Duration>(
                stream: a.current?.url == widget.item.url ? a.player.positionStream : null,
                builder: (context, snap) {
                  final now = a.current?.url == widget.item.url ? (snap.data?.inSeconds ?? -1) : -1;
                  // The passage being heard: the last one that began before now.
                  var live = -1;
                  if (now >= 0) {
                    for (final r in rows) {
                      if (r.$1 <= now) live = r.$1;
                    }
                  }
                  return ListView.builder(
                    padding: const EdgeInsets.fromLTRB(10, 4, 10, 120),
                    itemCount: shown.length,
                    itemBuilder: (context, i) {
                      final r = shown[i];
                      final on = r.$1 == live;
                      return InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => a.playAt(widget.item, r.$1),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                          decoration: BoxDecoration(
                            color: on ? kGold.withValues(alpha: 0.18) : null,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Padding(
                              padding: const EdgeInsets.only(top: 5),
                              child: Text(_time(r.$1),
                                  style: TextStyle(fontSize: 12, color: Pal.muted(context), fontFeatures: const [FontFeature.tabularFigures()])),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(r.$2, style: const TextStyle(fontFamily: 'Amiri', fontSize: 19, height: 1.85)),
                            ),
                          ]),
                        ),
                      );
                    },
                  );
                },
              ),
      ),
    ]);
  }
}
