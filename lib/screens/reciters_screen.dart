import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart' hide Icon;
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import '../services/audio_center.dart';
import '../services/reciters.dart';
import '../theme.dart';
import '../ui/kit.dart';
import '../ui/sf.dart';
import 'quran_screen.dart' show QuranData;

TextStyle _t(double size, FontWeight w, Color c, [double h = 1.4]) => TextStyle(fontFamily: kUiFont, fontSize: size, fontWeight: w, color: c, height: h);

/// The reader picks the voice he likes; it is kept for the next time. True when he picked one.
Future<bool> pickReciter(BuildContext context) async {
  await Reciters.I.load();
  if (!context.mounted) return false;
  final r = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (c) => FractionallySizedBox(
      heightFactor: .94,
      child: RecitersView(onChosen: () => Navigator.pop(c, true), sheet: true),
    ),
  );
  return r == true;
}

/// «القرّاء»: every reciter, one page.
class RecitersScreen extends StatelessWidget {
  const RecitersScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('القرّاء'), actions: [
          if (Reciters.canEdit) TopAction(CupertinoIcons.plus, tip: 'أضف قارئًا', onTap: () => _addReciter(context)),
        ]),
        body: RecitersView(onChosen: () => toast(context, 'القارئ الآن: ${Reciters.I.current.name}')),
      );
}

class RecitersView extends StatefulWidget {
  final VoidCallback onChosen;

  /// Over the open mushaf: with its own title, and no sample to hear.
  final bool sheet;
  const RecitersView({super.key, required this.onChosen, this.sheet = false});
  @override
  State<RecitersView> createState() => _RecitersViewState();
}

class _RecitersViewState extends State<RecitersView> {
  static const _kinds = ['الكل', 'المرتل', 'المجود والمعلّم', 'روايات أخرى'];
  final _ctl = TextEditingController();
  String _q = '';
  int _kind = 0;

  @override
  void initState() {
    super.initState();
    Reciters.I.load();
  }

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  static String _plain(String s) => QuranData.plain(s).replaceAll(' ', '');

  bool _fits(Reciter r) =>
      switch (_kind) { 1 => r.hafs && r.style.isEmpty, 2 => r.hafs && r.style.isNotEmpty, 3 => !r.hafs, _ => true } &&
      (_q.isEmpty || _plain(r.name).contains(_plain(_q)) || _plain(r.riwaya).contains(_plain(_q)));

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([Reciters.I, AudioCenter.instance]),
        builder: (context, _) {
          final all = Reciters.I, edit = Reciters.canEdit;
          final list = [for (final r in edit ? all.everything : all.visible) if (_fits(r)) r];
          final now = list.isEmpty && all.everything.isEmpty ? null : all.current;
          return CustomScrollView(slivers: [
            if (widget.sheet)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(22, 0, 14, 8),
                  child: Row(children: [
                    Expanded(child: Text('اختر القارئ', style: _t(21, FontWeight.w800, inkOf(context)))),
                    if (edit) TopAction(CupertinoIcons.plus, tip: 'أضف قارئًا', onTap: () => _addReciter(context)),
                  ]),
                ),
              ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
                child: SearchPill(controller: _ctl, autofocus: false, hint: 'ابحث باسم القارئ', onChanged: (v) => setState(() => _q = v.trim())),
              ),
            ),
            SliverToBoxAdapter(
              child: Pills<int>(scroll: true, values: const [0, 1, 2, 3], selected: _kind, label: (i) => _kinds[i], onChanged: (i) => setState(() => _kind = i)),
            ),
            if (_kind == 0 && _q.isEmpty && now != null) ...[
              const SliverToBoxAdapter(child: GroupHead('القارئ الآن')),
              SliverToBoxAdapter(child: ListCell(first: true, last: true, child: _row(context, now, now, edit))),
            ],
            SliverToBoxAdapter(child: GroupHead(list.isEmpty ? 'لا قارئ بهذا الاسم' : 'القرّاء · ${list.length}')),
            SliverList.builder(
              itemCount: list.length,
              itemBuilder: (context, i) => ListCell(first: i == 0, last: i == list.length - 1, child: _row(context, list[i], now, edit)),
            ),
            SliverToBoxAdapter(child: SizedBox(height: MediaQuery.paddingOf(context).bottom + 28)),
          ]);
        },
      );

  Widget _row(BuildContext context, Reciter r, Reciter? now, bool edit) {
    final on = r.id == now?.id, off = Reciters.I.hiddenNow(r), tone = accentOf(context);
    final a = AudioCenter.instance, sample = !widget.sheet && r.hasSurah(1), heard = sample && a.playing && (a.current?.url.startsWith(r.base) ?? false);
    return InkWell(
      onTap: off
          ? null
          : () async {
              HapticFeedback.selectionClick();
              await Reciters.I.choose(r);
              if (mounted) widget.onChosen();
            },
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(14, 9, 8, 9),
        child: Row(children: [
          Opacity(opacity: off ? .4 : 1, child: NameCircle(r.name, size: 44)),
          const SizedBox(width: 14),
          Expanded(
            child: Opacity(
              opacity: off ? .45 : 1,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(r.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: _t(16, on ? FontWeight.w800 : FontWeight.w600, on ? tone : inkOf(context))),
                Text(off ? 'مخفي عن الناس' : r.sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: _t(12.8, FontWeight.w500, mutedOf(context))),
              ]),
            ),
          ),
          if (on) Padding(padding: const EdgeInsets.symmetric(horizontal: 6), child: Icon(CupertinoIcons.checkmark_alt, size: 21, color: tone)),
          if (sample)
            IconButton(
              tooltip: heard ? 'إيقاف' : 'اسمع الفاتحة بصوته',
              style: IconButton.styleFrom(backgroundColor: Colors.transparent),
              icon: Icon(heard ? CupertinoIcons.pause_circle_fill : CupertinoIcons.play_circle, size: 27, color: tone),
              onPressed: () => heard
                  ? a.toggle()
                  : a.playQueue([
                      if (r.kind == 'a')
                        for (var v = 1; v <= 7; v++) AudioItem('الفاتحة · الآية $v', r.verseUrl(1, v), by: r.name, surah: 1, verse: v)
                      else
                        AudioItem('سورة الفاتحة', r.surahUrl(1), by: r.name, surah: 1),
                    ], 0),
            ),
          if (edit)
            Builder(
              builder: (b) => IconButton(
                tooltip: 'تعديل',
                style: IconButton.styleFrom(backgroundColor: Colors.transparent),
                icon: Icon(CupertinoIcons.ellipsis_circle, size: 23, color: mutedOf(context)),
                onPressed: () => _edit(b, r, off),
              ),
            ),
        ]),
      ),
    );
  }

  /// What the sheikh, and whoever he allows, can do with a reciter.
  Future<void> _edit(BuildContext at, Reciter r, bool off) async {
    final what = await showGlassMenuFrom<String>(at, [
      off ? const MenuItem('show', 'إظهار', CupertinoIcons.eye_fill) : const MenuItem('hide', 'إخفاء', CupertinoIcons.eye_slash_fill),
      const MenuItem('name', 'تعديل الاسم', CupertinoIcons.pencil_outline),
      const MenuItem('top', 'اجعله الأول', CupertinoIcons.arrow_up_to_line),
      const MenuItem('up', 'ارفعه', CupertinoIcons.chevron_up),
      const MenuItem('down', 'أنزله', CupertinoIcons.chevron_down),
      if (r.added) const MenuItem('del', 'حذف', CupertinoIcons.trash, kRed),
    ]);
    if (what == null || !mounted) return;
    final all = Reciters.I;
    String? err;
    switch (what) {
      case 'show' || 'hide':
        err = await all.setHidden(r, what == 'hide');
      case 'name':
        final n = await askText(context, 'اسم القارئ', initial: r.name);
        if (n == null || n.isEmpty || n == r.name) return;
        err = await all.rename(r, n);
      case 'del':
        if (!await confirm(context, 'حذف «${r.name}»؟', 'يذهب من القائمة عند الجميع، ويمكنك إضافته مرة أخرى.', yes: 'حذف', danger: true)) return;
        err = await all.remove(r);
      default:
        err = await all.move(r, what == 'top' ? 0 : (what == 'up' ? -1 : 1));
    }
    if (mounted) toast(context, err ?? switch (what) { 'hide' => 'أُخفي عن الناس', 'show' => 'ظهر للناس', 'del' => 'حُذف', _ => 'حُفظ' }, bad: err != null);
  }
}

/// «أضف قارئًا»: his name and the address of his files; the address is tried before it is kept.
Future<void> _addReciter(BuildContext context) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (c) => Padding(padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(c).bottom), child: const _AddForm()),
    );

class _AddForm extends StatefulWidget {
  const _AddForm();
  @override
  State<_AddForm> createState() => _AddFormState();
}

class _AddFormState extends State<_AddForm> {
  final _name = TextEditingController(), _link = TextEditingController();
  int _way = 0;
  bool _busy = false;
  String _err = '';

  @override
  void dispose() {
    _name.dispose();
    _link.dispose();
    super.dispose();
  }

  Future<void> _go() async {
    final n = _name.text.trim();
    var l = _link.text.trim();
    if (n.isEmpty || !l.startsWith('http')) {
      setState(() => _err = n.isEmpty ? 'اكتب اسم القارئ' : 'ضع رابط ملفاته، يبدأ بـ https');
      return;
    }
    setState(() {
      _busy = true;
      _err = '';
    });
    l = l.replaceFirst('http://', 'https://').replaceFirst(RegExp(r'\d{3}(\d{3})?\.mp3$'), '');
    if (!l.endsWith('/')) l = '$l/';
    var ok = false;
    try {
      final r = await http.get(Uri.parse('$l${_way == 0 ? '001' : '001001'}.mp3'), headers: {'Range': 'bytes=0-1023'}).timeout(const Duration(seconds: 15));
      ok = r.statusCode == 200 || r.statusCode == 206;
    } catch (_) {}
    if (!mounted) return;
    if (!ok) {
      setState(() {
        _busy = false;
        _err = 'لم أجد صوته في هذا الرابط، فتأكد منه ومن الاتصال';
      });
      return;
    }
    final e = await Reciters.I.add(n, l, _way == 1);
    if (!mounted) return;
    if (e != null) {
      setState(() {
        _busy = false;
        _err = e;
      });
      return;
    }
    Navigator.pop(context);
    toast(context, 'أُضيف $n، ويراه الناس الآن');
  }

  @override
  Widget build(BuildContext context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 18),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('أضف قارئًا', textAlign: TextAlign.center, style: _t(20, FontWeight.w800, inkOf(context))),
            const SizedBox(height: 16),
            TextField(controller: _name, decoration: const InputDecoration(hintText: 'اسم القارئ')),
            const SizedBox(height: 12),
            LensTabs(items: const ['سورة كاملة', 'آية آية'], selected: _way, onChanged: (i) => setState(() => _way = i)),
            const SizedBox(height: 12),
            TextField(
                controller: _link,
                textDirection: TextDirection.ltr,
                keyboardType: TextInputType.url,
                decoration: InputDecoration(hintText: _way == 0 ? 'https://…/001.mp3' : 'https://…/001001.mp3')),
            const SizedBox(height: 8),
            Text(
                _way == 0
                    ? 'ضع رابط سورة الفاتحة بصوته. وتكون سائر السور في المكان نفسه بأرقامها: \u2066001.mp3\u2069 ثم \u2066002.mp3\u2069 إلى \u2066114.mp3\u2069'
                    : 'ضع رابط الآية الأولى من الفاتحة. وتكون سائر الآيات في المكان نفسه: ثلاثة أرقام للسورة ثم ثلاثة للآية',
                style: _t(13, FontWeight.w500, mutedOf(context), 1.7)),
            if (_err.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 10), child: Text(_err, style: _t(13.5, FontWeight.w700, kRed, 1.6))),
            const SizedBox(height: 16),
            SoftButton(label: _busy ? 'أجرّب الرابط…' : 'أضفه', icon: CupertinoIcons.plus, onTap: _busy ? null : _go),
          ]),
        ),
      );
}
