import 'dart:async';
import 'dart:convert';

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart' hide Icon;
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:http/http.dart' as http;

import '../config.dart';
import '../data/repository.dart' show normalizeArabic;
import '../services/audio_center.dart';
import '../theme.dart';
import '../ui/kit.dart';
import '../ui/sf.dart';

String _clock(int sec) {
  final h = sec ~/ 3600, m = (sec % 3600) ~/ 60, s = sec % 60;
  final mm = m.toString().padLeft(2, '0'), ss = s.toString().padLeft(2, '0');
  return h > 0 ? '$h:$mm:$ss' : '$mm:$ss';
}

/// The words of a recording, written out by machine and kept in the `tr` branch: lines, each with its second.
class Words {
  static final _kept = <String, List<(int, String)>?>{};

  /// Null: it was not written out yet. Throws when it could not be reached.
  static Future<List<(int, String)>?> of(String ref) async {
    if (_kept.containsKey(ref)) return _kept[ref];
    final r = await http.get(Uri.parse(TranscriptScreen.urlOf(ref))).timeout(const Duration(seconds: 25));
    if (r.statusCode == 404) return _kept[ref] = null;
    if (r.statusCode != 200) throw Exception('status ${r.statusCode}');
    if (_kept.length > 6) _kept.remove(_kept.keys.first);
    return _kept[ref] = lines((jsonDecode(utf8.decode(r.bodyBytes)) as Map)['s'] as List? ?? const []);
  }

  /// Phrases of a word or two are joined, so that each line is about what is said in one breath.
  static List<(int, String)> lines(List said) {
    final rows = <(int, String)>[], buf = StringBuffer();
    var start = 0;
    for (final s in said) {
      if (s is! List || s.length < 2) continue;
      final t = '${s[1]}'.trim(), at = (s[0] as num).toInt();
      if (t.isEmpty) continue;
      if (buf.isNotEmpty && (buf.length + t.length > 110 || at - start > 12)) {
        rows.add((start, '$buf'));
        buf.clear();
      }
      if (buf.isEmpty) {
        start = at;
      } else {
        buf.write(' ');
      }
      buf.write(t);
      if (buf.length >= 60) {
        rows.add((start, '$buf'));
        buf.clear();
      }
    }
    if (buf.isNotEmpty) rows.add((start, '$buf'));
    return rows;
  }

  /// The line said at [sec]: the last that began by then, or -1 before the first.
  static int at(List<(int, String)> rows, int sec) {
    var lo = 0, hi = rows.length;
    while (lo < hi) {
      final m = (lo + hi) >> 1;
      rows[m].$1 <= sec ? lo = m + 1 : hi = m;
    }
    return lo - 1;
  }
}

/// «التفريغ»: the words go up by themselves with the voice, the line being said lit among them.
/// A press on any line hears it from there.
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
  bool _missing = false, _failed = false, _follow = true;
  String _q = '';
  StreamSubscription? _pos;
  int _live = -1, _from = 0;
  final _ctl = ScrollController();
  final _mid = UniqueKey();

  bool get _mine => AudioCenter.instance.current?.url == widget.item.url;

  @override
  void initState() {
    super.initState();
    AudioCenter.ownPage(true); // it has its own buttons at the foot
    _load();
    _pos = AudioCenter.instance.player.positionStream.listen((p) => _at(p.inSeconds));
  }

  @override
  void dispose() {
    _pos?.cancel();
    AudioCenter.ownPage(false);
    _ctl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _failed = _missing = false);
    try {
      final rows = await Words.of(widget.item.ref);
      if (!mounted) return;
      setState(() {
        _rows = rows;
        _missing = rows == null;
      });
      if (_mine) _at(AudioCenter.instance.player.position.inSeconds);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  void _at(int sec) {
    final rows = _rows;
    if (rows == null || rows.isEmpty || !mounted) return;
    final i = _mine ? Words.at(rows, sec) : -1;
    if (i == _live) return;
    setState(() => _live = i);
    if (_follow && i >= 0) _go(i);
  }

  GlobalObjectKey _key(int i) => GlobalObjectKey('${widget.item.ref}/$i');

  /// Brings line [i] to its place: a glide when it is near, at once when it is far.
  void _go(int i) => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _q.isNotEmpty || !_ctl.hasClients) return;
        final c = _key(i).currentContext;
        if (c != null) {
          Scrollable.ensureVisible(c, alignment: .34, duration: const Duration(milliseconds: 420), curve: Curves.easeOutCubic);
        } else {
          setState(() => _from = i);
          _ctl.jumpTo(0);
        }
      });

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(widget.item.title, maxLines: 1, overflow: TextOverflow.ellipsis)),
        body: _body(context),
      );

  Widget _message(String text, {bool retry = false}) => Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(text, textAlign: TextAlign.center, style: const TextStyle(fontFamily: kUiFont, fontSize: 16, height: 1.8)),
            if (retry) ...[const SizedBox(height: 12), SoftButton(label: 'أعد المحاولة', soft: true, onTap: _load)],
          ]),
        ),
      );

  Widget _body(BuildContext context) {
    if (_missing) return _message('لم يُفرَّغ هذا التسجيل بعد.\nالتفريغ يُضاف إلى التسجيلات تباعًا.');
    if (_failed) return _message('تعذّر جلب التفريغ، تأكد من الاتصال بالإنترنت.', retry: true);
    final rows = _rows;
    if (rows == null) return const Center(child: CircularProgressIndicator());
    if (rows.isEmpty) return _message('لا يوجد كلام مفرَّغ في هذا التسجيل.');
    final q = normalizeArabic(_q.trim());
    final found = q.isEmpty ? const <int>[] : [for (var i = 0; i < rows.length; i++) if (normalizeArabic(rows[i].$2).contains(q)) i];
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
        child: TextField(
          decoration: const InputDecoration(hintText: 'ابحث داخل هذا التسجيل', prefixIcon: Icon(Sf.search), isDense: true),
          onChanged: (v) => setState(() => _q = v),
        ),
      ),
      Expanded(
        child: q.isNotEmpty
            ? (found.isEmpty
                ? _message('لا توجد نتيجة في هذا التسجيل.')
                : ListView.builder(padding: const EdgeInsets.fromLTRB(10, 4, 10, 24), itemCount: found.length, itemBuilder: (context, i) => _line(context, rows, found[i])))
            : Stack(children: [
                NotificationListener<UserScrollNotification>(
                  onNotification: (n) {
                    // his own finger moved it: it stays where he put it
                    if (n.direction != ScrollDirection.idle && _follow && _live >= 0) setState(() => _follow = false);
                    return false;
                  },
                  child: CustomScrollView(controller: _ctl, center: _mid, anchor: _from == 0 ? 0 : .3, slivers: [
                    SliverPadding(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      sliver: SliverList.builder(itemCount: _from, itemBuilder: (context, i) => KeyedSubtree(key: _key(_from - 1 - i), child: _line(context, rows, _from - 1 - i))),
                    ),
                    SliverPadding(
                      key: _mid,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      sliver: SliverList.builder(itemCount: rows.length - _from, itemBuilder: (context, i) => KeyedSubtree(key: _key(_from + i), child: _line(context, rows, _from + i))),
                    ),
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(24, 18, 24, 40),
                        child: Text('تفريغ آلي قد يقع فيه خطأ، والمرجع هو التسجيل الصوتي.',
                            textAlign: TextAlign.center, style: TextStyle(fontFamily: kUiFont, fontSize: 12.5, height: 1.6, color: mutedOf(context))),
                      ),
                    ),
                  ]),
                ),
                if (!_follow && _live >= 0)
                  Positioned(
                    bottom: 12,
                    left: 70,
                    right: 70,
                    child: SoftButton(
                        height: 44,
                        soft: true,
                        icon: CupertinoIcons.arrow_down_circle_fill,
                        label: 'إلى موضع الصوت',
                        onTap: () {
                          setState(() => _follow = true);
                          _go(_live);
                        }),
                  ),
              ]),
      ),
      _controls(context, rows),
    ]);
  }

  Widget _line(BuildContext context, List<(int, String)> rows, int i) {
    final r = rows[i], on = i == _live;
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () {
        _follow = true;
        AudioCenter.instance.playAt(widget.item, r.$1);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(color: on ? accentOf(context).withValues(alpha: .13) : Colors.transparent, borderRadius: BorderRadius.circular(14)),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(
            width: 46,
            child: Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(_clock(r.$1),
                  style: TextStyle(fontFamily: kUiFont, fontSize: 12, fontWeight: FontWeight.w600, color: on ? accentOf(context) : mutedOf(context), fontFeatures: const [FontFeature.tabularFigures()])),
            ),
          ),
          Expanded(
            child: Text(r.$2,
                style: TextStyle(fontFamily: 'Amiri', fontSize: 19, height: 1.8, fontWeight: on ? FontWeight.w700 : FontWeight.w400, color: on || _live < 0 ? inkOf(context) : inkOf(context).withValues(alpha: .72))),
          ),
        ]),
      ),
    );
  }

  /// To hear and stop without leaving the words.
  Widget _controls(BuildContext context, List<(int, String)> rows) {
    final a = AudioCenter.instance;
    return ListenableBuilder(
      listenable: a,
      builder: (context, _) {
        final on = _mine && a.playing, tone = accentOf(context);
        Widget b(IconData i, VoidCallback? f) => IconButton(
            style: IconButton.styleFrom(backgroundColor: Colors.transparent), onPressed: f, icon: Icon(i, size: 27, color: f == null ? mutedOf(context).withValues(alpha: .4) : inkOf(context)));
        return SafeArea(
          top: false,
          child: Container(
            margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            padding: const EdgeInsets.symmetric(vertical: 5),
            decoration: BoxDecoration(color: Pal.card(context), borderRadius: BorderRadius.circular(30)),
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
                b(CupertinoIcons.gobackward_15, _mine ? () => a.seekBy(-15) : null),
                Pulse(
                  child: GestureDetector(
                    onTap: () => _mine ? a.toggle() : a.play(widget.item),
                    child: Container(
                      width: 52,
                      height: 52,
                      decoration: BoxDecoration(shape: BoxShape.circle, color: tone),
                      child: Icon(on ? CupertinoIcons.pause_fill : CupertinoIcons.play_fill, size: 25, color: isDark(context) ? Colors.black : Colors.white),
                    ),
                  ),
                ),
                b(CupertinoIcons.goforward_15, _mine ? () => a.seekBy(15) : null),
              ]),
            ),
          ),
        );
      },
    );
  }
}

/// In the player itself: the line being said, with the one before it and the one after, moving with the voice.
class LiveLines extends StatefulWidget {
  final AudioItem item;
  const LiveLines(this.item, {super.key});
  @override
  State<LiveLines> createState() => _LiveLinesState();
}

class _LiveLinesState extends State<LiveLines> {
  List<(int, String)>? _rows;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(LiveLines old) {
    super.didUpdateWidget(old);
    if (old.item.ref != widget.item.ref) {
      _rows = null;
      _load();
    }
  }

  Future<void> _load() async {
    final ref = widget.item.ref;
    if (ref.isEmpty) return;
    try {
      final r = await Words.of(ref);
      if (mounted && ref == widget.item.ref) setState(() => _rows = r);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    if (rows == null || rows.isEmpty) return const SizedBox.shrink();
    final a = AudioCenter.instance;
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Material(
        color: Pal.card(context),
        borderRadius: BorderRadius.circular(24),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => pushPage<void>(context, TranscriptScreen(item: widget.item)),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 11, 12, 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Icon(CupertinoIcons.text_alignright, size: 17, color: accentOf(context)),
                const SizedBox(width: 7),
                Expanded(child: Text('التفريغ', style: TextStyle(fontFamily: kUiFont, fontSize: 13.8, fontWeight: FontWeight.w700, color: accentOf(context)))),
                Text('افتحه كاملًا', style: TextStyle(fontFamily: kUiFont, fontSize: 12.6, fontWeight: FontWeight.w600, color: mutedOf(context))),
                Icon(CupertinoIcons.chevron_left, size: 15, color: mutedOf(context)),
              ]),
              const SizedBox(height: 6),
              SizedBox(
                height: 132,
                child: StreamBuilder<Duration>(
                  stream: a.player.positionStream,
                  builder: (context, snap) {
                    final i = Words.at(rows, (snap.data ?? a.player.position).inSeconds).clamp(0, rows.length - 1);
                    return AnimatedSwitcher(
                      duration: const Duration(milliseconds: 320),
                      transitionBuilder: (w, v) => FadeTransition(opacity: v, child: SlideTransition(position: Tween(begin: const Offset(0, .12), end: Offset.zero).animate(v), child: w)),
                      layoutBuilder: (now, old) => Stack(fit: StackFit.expand, children: [if (now != null) now]),
                      child: Column(key: ValueKey(i), mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        Expanded(
                          flex: 3,
                          child: Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: Text(rows[i].$2, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: 'Amiri', fontSize: 19.5, height: 1.75, fontWeight: FontWeight.w700, color: inkOf(context))),
                          ),
                        ),
                        if (i + 1 < rows.length)
                          Expanded(
                            flex: 2,
                            child: Text(rows[i + 1].$2, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: 'Amiri', fontSize: 17, height: 1.7, color: mutedOf(context))),
                          ),
                      ]),
                    );
                  },
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
