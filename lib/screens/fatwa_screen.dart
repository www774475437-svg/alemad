import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart' hide Icon;
import 'package:shared_preferences/shared_preferences.dart';
import '../services/safe_prefs.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../config.dart';
import '../data/models.dart';
import '../data/repository.dart';
import '../services/ai.dart';
import '../services/cloud.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../data/hijri.dart';
import '../services/voice.dart';
import 'admin_extra.dart';
import 'audio_library.dart';
import '../services/telegram_out.dart';
import 'ask_screen.dart';
import 'favorites_tab.dart';
import 'profile_screen.dart' show addQuoteDialog;
import 'quran_screen.dart';
import 'share_card_screen.dart';
import '../ui/kit.dart' show accentOf, mutedOf;
import '../ui/sf.dart';
import '../widgets/source_book.dart' show openBook;

/// Shows one answer; swipe (or use the arrows) to move through the other
/// answers of the same chapter, like turning the pages of a book.
class FatwaScreen extends StatefulWidget {
  final Fatwa fatwa;
  const FatwaScreen({super.key, required this.fatwa});

  @override
  State<FatwaScreen> createState() => _FatwaScreenState();
}

class _FatwaScreenState extends State<FatwaScreen> {
  final repo = Repository.instance;
  late final List<Fatwa> _pages;
  late final PageController _pager;
  late int _index;

  // Pinch-to-zoom with raw pointers (a Listener), so scrolling is untouched.
  final Map<int, Offset> _pointers = {};
  double? _startDistance;
  double _startScale = 1.0;
  double _scale = Repository.instance.readingScale;

  /// The answer page's own colour: '' follows the app, or white/paper/night.
  static String pageMode = '';
  static bool _modeLoaded = false;

  // Search inside the answer.
  bool _finding = false;
  String _find = '';

  Fatwa get current => _pages[_index];

  @override
  void initState() {
    super.initState();
    final siblings = repo.byChapter(widget.fatwa.chapter);
    _pages = siblings.any((f) => f.id == widget.fatwa.id) ? siblings : [widget.fatwa];
    _index = _pages.indexWhere((f) => f.id == widget.fatwa.id);
    _pager = PageController(initialPage: _index);
    repo.markRead(current.id);
    Cloud.instance.addView(current.id);
    Cloud.instance.markEditSeen(current.id);
    if (!_modeLoaded) {
      _modeLoaded = true;
      SharedPreferences.getInstance().then((p) {
        if (mounted) setState(() => pageMode = p.safeString('answerPage') ?? '');
      });
    }
  }

  /// «الخط واللون»: font size and the page colour, for the answer page only.
  void _comfort() {
    showModalBottomSheet<void>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) {
          void scaleBy(double d) {
            final v = (_scale + d).clamp(0.8, 2.2);
            setState(() => _scale = v);
            set(() {});
            repo.saveReadingScale(v);
          }

          void mode(String m) {
            setState(() => pageMode = m);
            set(() {});
            SharedPreferences.getInstance().then((p) => p.setString('answerPage', m));
          }

          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const Text('الخط واللون', style: TextStyle(fontFamily: 'Tajawal', fontWeight: FontWeight.bold, fontSize: 17)),
              const SizedBox(height: 12),
              Row(children: [
                IconButton.filledTonal(onPressed: () => scaleBy(-0.1), icon: const Icon(Sf.text_decrease)),
                Expanded(
                  child: Text('${(_scale * 100).round()}٪',
                      textAlign: TextAlign.center, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                ),
                IconButton.filledTonal(onPressed: () => scaleBy(0.1), icon: const Icon(Sf.text_increase)),
              ]),
              const SizedBox(height: 14),
              Wrap(spacing: 8, alignment: WrapAlignment.center, children: [
                for (final m in const [('', 'مثل التطبيق'), ('white', 'أبيض'), ('paper', 'ورقي'), ('night', 'ليلي')])
                  ChoiceChip(label: Text(m.$2), selected: pageMode == m.$1, onSelected: (_) => mode(m.$1)),
              ]),
              const SizedBox(height: 8),
              const Text('يتغيّر في صفحة الجواب فقط.', textAlign: TextAlign.center, style: TextStyle(color: Colors.grey)),
            ]),
          );
        },
      ),
    );
  }

  Widget _paged(Widget child) {
    if (pageMode.isEmpty) return child;
    final t = buildTheme(
      pageMode == 'night' ? Brightness.dark : Brightness.light,
      repo.fontFamily,
      pageMode == 'paper' ? 'paper' : 'teal',
    );
    return Theme(data: t, child: ColoredBox(color: t.scaffoldBackgroundColor, child: child));
  }

  @override
  void dispose() {
    Reader.instance.stop();
    _pager.dispose();
    super.dispose();
  }

  double _distance() {
    final p = _pointers.values.toList();
    return (p[0] - p[1]).distance;
  }

  void _onDown(PointerDownEvent e) {
    _pointers[e.pointer] = e.position;
    if (_pointers.length == 2) {
      setState(() {
        _startDistance = _distance();
        _startScale = _scale;
      });
    }
  }

  void _onMove(PointerMoveEvent e) {
    if (!_pointers.containsKey(e.pointer)) return;
    _pointers[e.pointer] = e.position;
    if (_pointers.length == 2 && _startDistance != null && _startDistance! > 0) {
      final next = (_startScale * _distance() / _startDistance!).clamp(0.8, 2.2);
      if ((next - _scale).abs() > 0.01) setState(() => _scale = next);
    }
  }

  void _onUp(PointerEvent e) {
    _pointers.remove(e.pointer);
    if (_pointers.length < 2 && _startDistance != null) {
      setState(() => _startDistance = null);
      repo.saveReadingScale(_scale);
    }
  }

  void _go(int delta) {
    final target = _index + delta;
    if (target < 0 || target >= _pages.length) return;
    _pager.animateToPage(target,
        duration: const Duration(milliseconds: 420), curve: Curves.easeInOutCubic);
  }

  void _toast(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  void _copyOptions() {
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Sf.copy),
              title: const Text('نسخ الجواب كما هو (بالتشكيل)'),
              onTap: () {
                Navigator.pop(ctx);
                Clipboard.setData(ClipboardData(text: current.shareText));
                _toast('تم النسخ');
              },
            ),
            ListTile(
              leading: const Icon(Sf.text_fields),
              title: const Text('نسخ الجواب دون تشكيل'),
              onTap: () {
                Navigator.pop(ctx);
                Clipboard.setData(ClipboardData(text: stripTashkeel(current.shareText)));
                _toast('تم النسخ دون تشكيل');
              },
            ),
            if (Cloud.instance.isAdmin)
              ListTile(
                leading: const Icon(Sf.campaign_outlined),
                title: const Text('نسخ للنشر في القناة'),
                subtitle: const Text('السؤال ثم الجواب ثم الرابط القصير'),
                onTap: () {
                  Navigator.pop(ctx);
                  final f = current;
                  final text = [
                    if (f.question.isNotEmpty) f.question else f.title,
                    if (f.question.isNotEmpty) 'والجواب:',
                    f.answer,
                    AppConfig.fatwaLink(f.id),
                  ].join('\n\n');
                  Clipboard.setData(ClipboardData(text: text));
                  _toast('نُسخ، الصقه في القناة');
                },
              ),
            ListTile(
              leading: const Icon(Sf.link),
              title: const Text('نسخ رابط الجواب'),
              onTap: () {
                Navigator.pop(ctx);
                Clipboard.setData(ClipboardData(text: AppConfig.fatwaLink(current.id)));
                _toast('تم نسخ الرابط');
              },
            ),
          ],
        ),
      ),
    );
  }

  /// Copies a short report to the clipboard and opens the developer's
  /// Telegram to paste it (until reports go to the online database).
  void _reportError() {
    final controller = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('الإبلاغ عن خطأ'),
        content: TextField(
          controller: controller,
          maxLines: 4,
          decoration: const InputDecoration(
            hintText: 'اكتب الخطأ الذي وجدته (اختياري)…',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          FilledButton(
            onPressed: () {
              Navigator.pop(ctx);
              final note = controller.text.trim();
              if (Cloud.instance.ready) {
                Cloud.instance.report(current, note).then((ok) {
                  if (mounted) _toast(ok ? 'وصل البلاغ، جزاك الله خيراً' : 'تعذّر إرسال البلاغ');
                });
                return;
              }
              final report = '⚠️ بلاغ عن خطأ في تطبيق الشيخ سلمان العماد\n'
                  'الجواب: ${current.title}\n'
                  'الرابط: ${AppConfig.fatwaLink(current.id)}\n'
                  'الملاحظة: ${note.isEmpty ? '—' : note}';
              Clipboard.setData(ClipboardData(text: report));
              _toast('نُسخ البلاغ، الصقه في رسالة المطوّر');
              openUrl(context, repo.developerUrl);
            },
            child: const Text('إرسال'),
          ),
        ],
      ),
    );
  }

  /// Correct an answer that came with the app (title, chapter, text).
  void _editTitle() => showBundledEdit(context, current);

  Future<void> _menu(String v, bool later) async {
    final f = current;
    switch (v) {
      case 'find':
        setState(() {
          _finding = true;
          _find = '';
        });
      case 'later':
        repo.toggleReadLater(f.id);
        _toast(later ? 'أُزيل من «اقرأ لاحقاً»' : 'أُضيف إلى «اقرأ لاحقاً»');
      case 'edit':
        if (Cloud.instance.isRemote(f.id)) {
          await Navigator.of(context).push(MaterialPageRoute(builder: (_) => EditAnswerScreen(fatwa: f)));
        } else {
          _editTitle();
        }
      case 'series':
        showSeriesSheet(context, f);
      case 'verify':
        final was = repo.verifiedIds.contains(f.id);
        final err = await Cloud.instance.setVerified(f.id, !was, f.title);
        if (mounted) _toast(err ?? (was ? 'أُلغي التحقق' : 'عُلّم أنه تم التحقق منه ✅'));
      case 'pin':
        final was = Cloud.instance.pinned.contains(f.id);
        final err = await Cloud.instance.togglePin(f.id);
        if (mounted) _toast(err ?? (was ? 'أُزيل التثبيت' : 'ثُبّت في الرئيسية ✅'));
      case 'hide':
        final ok = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('إخفاء هذا المنشور؟'),
            content: const Text('يختفي من التطبيق والموقع عند الجميع، ولا يُحذف. تعيده من «الإعدادات ← المنشورات المخفية».'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
              FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('إخفاء')),
            ],
          ),
        );
        if (ok != true) return;
        final err = await Cloud.instance.setHidden(f.id, true, f.title);
        if (!mounted) return;
        _toast(err ?? 'أُخفي من التطبيق');
        if (err == null) Navigator.of(context).maybePop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: repo,
      builder: (context, _) {
        final fav = repo.isFavorite(current.id);
        final later = repo.isReadLater(current.id);
        return Scaffold(
          appBar: AppBar(
            title: _finding
                ? TextField(
                    autofocus: true,
                    decoration: InputDecoration(
                      hintText: 'ابحث داخل الجواب',
                      filled: false,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      suffixText: _find.trim().length < 2
                          ? null
                          : '${countMatches('${current.title}\n${current.question}\n${current.answer}', _find)} موضع',
                      suffixStyle: const TextStyle(fontSize: 13),
                    ),
                    onChanged: (v) => setState(() => _find = v),
                  )
                : Text(current.typeLabel),
            // Like WhatsApp: the back arrow alone on the right; on the left only
            // the quote and save buttons, and «⋮» holding the rest with names.
            actions: [
              if (_finding)
                IconButton(
                  tooltip: 'إغلاق البحث',
                  icon: const Icon(Sf.close),
                  onPressed: () => setState(() {
                    _finding = false;
                    _find = '';
                  }),
                )
              else ...[
                IconButton(
                  tooltip: 'أضف إلى اقتباساتي',
                  icon: const Icon(Sf.format_quote),
                  onPressed: () => addQuoteDialog(context,
                      text: current.answer.trim(), source: 'من جواب: ${current.title}'),
                ),
                IconButton(
                  tooltip: fav ? 'إزالة من المحفوظات' : 'حفظ',
                  icon: Icon(fav ? Sf.bookmark : Sf.bookmark_border),
                  onPressed: () {
                    HapticFeedback.lightImpact();
                    repo.toggleFavorite(current.id);
                  },
                ),
                ListenableBuilder(
                  listenable: Cloud.instance,
                  builder: (context, _) => PopupMenuButton<String>(
                    tooltip: 'المزيد',
                    icon: const Icon(Sf.more_vert),
                    onSelected: (v) => _menu(v, later),
                    itemBuilder: (_) {
                      PopupMenuItem<String> item(String v, IconData icon, String text, {Color? color}) => PopupMenuItem(
                            value: v,
                            child: Row(children: [
                              Icon(icon, size: 22, color: color),
                              const SizedBox(width: 12),
                              Expanded(child: Text(text)),
                            ]),
                          );
                      final c = Cloud.instance;
                      final verified = repo.verifiedIds.contains(current.id);
                      return [
                        item('find', Sf.manage_search, 'بحث داخل الجواب'),
                        item('later', later ? Sf.watch_later : Sf.watch_later_outlined,
                            later ? 'إزالة من «اقرأ لاحقاً»' : 'اقرأ لاحقاً'),
                        if (c.isAdmin) ...[
                          const PopupMenuDivider(),
                          item('edit', Sf.edit, 'تعديل'),
                          item('series', Sf.playlist_add, 'إضافة إلى سلسلة'),
                          item('verify', Sf.verified, verified ? 'إلغاء «تم التحقق»' : 'تحقّقت منه',
                              color: verified ? Colors.lightBlue : null),
                          if (c.isFullAdmin)
                            item('pin', c.pinned.contains(current.id) ? Sf.push_pin : Sf.push_pin_outlined,
                                c.pinned.contains(current.id) ? 'إزالة التثبيت من الرئيسية' : 'تثبيت في الرئيسية'),
                          item('hide', Sf.visibility_off_outlined, 'إخفاء من التطبيق', color: Colors.red),
                        ],
                      ];
                    },
                  ),
                ),
              ],
            ],
          ),
          body: Listener(
            onPointerDown: _onDown,
            onPointerMove: _onMove,
            onPointerUp: _onUp,
            onPointerCancel: _onUp,
            child: PageView.builder(
              controller: _pager,
              // While two fingers are zooming, don't turn the page.
              physics: _startDistance != null
                  ? const NeverScrollableScrollPhysics()
                  : const PageScrollPhysics(),
              itemCount: _pages.length,
              onPageChanged: (i) {
                Reader.instance.stop();
                setState(() => _index = i);
                repo.markRead(_pages[i].id);
                Cloud.instance.addView(_pages[i].id);
              },
              itemBuilder: (context, i) => _paged(_AnswerBody(
                key: ValueKey(_pages[i].id),
                fatwa: _pages[i],
                scale: _scale,
                find: _finding ? _find : '',
                onCopy: _copyOptions,
                onReport: _reportError,
                onComfort: _comfort,
                next: i + 1 < _pages.length ? _pages[i + 1] : null,
                onNext: () => _pager.nextPage(duration: const Duration(milliseconds: 350), curve: Curves.easeOut),
              )),
            ),
          ),
          bottomNavigationBar: _pages.length > 1
              ? _PagerBar(
                  index: _index,
                  count: _pages.length,
                  onPrev: () => _go(-1),
                  onNext: () => _go(1),
                )
              : null,
        );
      },
    );
  }
}

/// Elegant previous / next bar. In Arabic (right-to-left) "previous" sits
/// on the right and "next" on the left, like a book.
class _PagerBar extends StatelessWidget {
  final int index;
  final int count;
  final VoidCallback onPrev;
  final VoidCallback onNext;
  const _PagerBar({required this.index, required this.count, required this.onPrev, required this.onNext});

  Widget _arrow(BuildContext context,
      {required bool enabled,
      required IconData icon,
      required String label,
      required VoidCallback onTap,
      required bool iconFirst}) {
    final scheme = Theme.of(context).colorScheme;
    final color = enabled ? scheme.primary : scheme.onSurface.withValues(alpha: 0.25);
    final parts = <Widget>[
      Icon(icon, size: 20, color: color),
      const SizedBox(width: 6),
      Text(label, style: TextStyle(color: color, fontWeight: FontWeight.w600, fontSize: 15)),
    ];
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 250),
      opacity: enabled ? 1 : 0.5,
      child: Material(
        color: enabled ? kGold.withValues(alpha: 0.13) : Colors.transparent,
        borderRadius: BorderRadius.circular(30),
        child: InkWell(
          borderRadius: BorderRadius.circular(30),
          onTap: enabled ? onTap : null,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: iconFirst ? parts : parts.reversed.toList(),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SafeArea(
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
        decoration: BoxDecoration(
          color: Theme.of(context).cardTheme.color,
          border: Border(top: BorderSide(color: kGold.withValues(alpha: 0.25))),
        ),
        child: Row(
          children: [
            _arrow(context,
                enabled: index > 0,
                icon: Sf.arrow_forward_ios_rounded,
                label: 'السابق',
                onTap: onPrev,
                iconFirst: true),
            const Spacer(),
            Text('${index + 1} من $count',
                style: TextStyle(color: scheme.onSurface.withValues(alpha: 0.6), fontSize: 13)),
            const Spacer(),
            _arrow(context,
                enabled: index < count - 1,
                icon: Sf.arrow_back_ios_new_rounded,
                label: 'التالي',
                onTap: onNext,
                iconFirst: false),
          ],
        ),
      ),
    );
  }
}

class _AnswerBody extends StatefulWidget {
  final Fatwa fatwa;
  final double scale;
  final String find;
  final VoidCallback onCopy;
  final VoidCallback onReport;
  const _AnswerBody(
      {super.key,
      required this.fatwa,
      required this.scale,
      this.find = '',
      required this.onCopy,
      required this.onReport,
      required this.onComfort,
      this.next,
      this.onNext});
  final VoidCallback onComfort;

  /// The next answer in the same chapter, shown at the end.
  final Fatwa? next;
  final VoidCallback? onNext;

  @override
  State<_AnswerBody> createState() => _AnswerBodyState();
}

class _AnswerBodyState extends State<_AnswerBody> {
  // Each answer has its own scroll position and always opens at the top,
  // where its title and question are.
  final _scroll = ScrollController(keepScrollOffset: false);
  final _progress = ValueNotifier<double>(0);
  late double _saved = Repository.instance.readPosition(widget.fatwa.id);

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (!_scroll.hasClients) return;
      final max = _scroll.position.maxScrollExtent;
      _progress.value = max <= 0 ? 0 : (_scroll.offset / max).clamp(0.0, 1.0);
    });
  }

  @override
  void dispose() {
    // Remember where the reader stopped in a long text.
    if (_scroll.hasClients) {
      final max = _scroll.position.maxScrollExtent;
      final at = _scroll.offset;
      Repository.instance.saveReadPosition(widget.fatwa.id, max > 1500 && at < max - 300 ? at : 0);
    }
    _scroll.dispose();
    _progress.dispose();
    super.dispose();
  }

  /// Verses quoted in the text ﴿…﴾, to open them in the mushaf.
  List<String> get _quotedVerses {
    final found = <String>[];
    for (final m in RegExp('﴿([^﴾]{6,})﴾').allMatches('${widget.fatwa.question}\n${widget.fatwa.answer}')) {
      final t = m.group(1)!.trim();
      if (!found.contains(t)) found.add(t);
      if (found.length >= 6) break;
    }
    return found;
  }

  Future<void> _openVerse(String quoted) async {
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);
    final q = await QuranData.load();
    final index = q.find(quoted);
    if (index == null) {
      messenger.showSnackBar(const SnackBar(content: Text('لم أجد موضع الآية، ابحث عنها من صفحة المصحف')));
      return;
    }
    nav.push(MaterialPageRoute(builder: (_) => QuranScreen(openAt: index)));
  }

  Fatwa get fatwa => widget.fatwa;
  double get scale => widget.scale;
  String get find => widget.find;
  VoidCallback get onCopy => widget.onCopy;
  VoidCallback get onReport => widget.onReport;

  @override
  Widget build(BuildContext context) {
    final repo = Repository.instance;
    final words = '${fatwa.question} ${fatwa.answer}'.split(RegExp(r'\s+')).length;
    final minutes = (words / 180).ceil().clamp(1, 999);
    final isArticle = fatwa.type == 'article';
    Widget chip(IconData icon, String text) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: kGold.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 14, color: kGoldChip),
            const SizedBox(width: 4),
            Text(text, style: const TextStyle(fontSize: 12.5, color: kGoldChip, fontWeight: FontWeight.w600)),
          ]),
        );
    final quoted = _quotedVerses;
    return Column(
      children: [
        // Thin bar: how far the reader is through a long text.
        ValueListenableBuilder<double>(
          valueListenable: _progress,
          builder: (context, v, _) => v <= 0
              ? const SizedBox(height: 3)
              : LinearProgressIndicator(value: v, minHeight: 3, backgroundColor: Colors.transparent),
        ),
        Expanded(
          child: ListView(
      key: PageStorageKey('answer-${fatwa.id}'),
      controller: _scroll,
      padding: const EdgeInsets.fromLTRB(18, 13, 18, 18),
      children: [
        if (_saved > 0)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: ActionChip(
                avatar: const Icon(Sf.south, size: 16),
                label: const Text('أكمل من حيث توقفت'),
                onPressed: () {
                  final to = _saved.clamp(0.0, _scroll.position.maxScrollExtent);
                  setState(() => _saved = 0);
                  _scroll.animateTo(to, duration: const Duration(milliseconds: 400), curve: Curves.easeOut);
                },
              ),
            ),
          ),
        const SizedBox(height: 6),
        SelectableText(fatwa.title,
            textAlign: TextAlign.center,
            style: TextStyle(fontFamily: 'Amiri', fontSize: 25 * scale, fontWeight: FontWeight.bold, height: 1.7)),
        const SizedBox(height: 8),
        Center(
          child: Container(
              width: 64, height: 3, decoration: BoxDecoration(color: kGold, borderRadius: BorderRadius.circular(2))),
        ),
        const SizedBox(height: 14),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 6,
          runSpacing: 6,
          children: [
            chip(Sf.folder_outlined, repo.chapterName(fatwa.chapter)),
            if (fatwa.sub.isNotEmpty) chip(Sf.subdirectory_arrow_left, fatwa.sub),
            chip(isArticle ? Sf.article_outlined : Sf.question_answer_outlined, fatwa.typeLabel == 'رسالة دعوية' ? 'مقال' : fatwa.typeLabel),
            if (Cloud.instance.isAdmin && repo.verifiedIds.contains(fatwa.id)) chip(Sf.verified, 'تم التحقق'),
            chip(Sf.schedule, '$minutes د قراءة'),
            InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: widget.onComfort,
              child: chip(Sf.format_size, 'الخط واللون'),
            ),
            if (fatwa.date.isNotEmpty) chip(Sf.event_outlined, '${Hijri.parse(fatwa.date) ?? fatwa.date}'),
          ],
        ),
        const SizedBox(height: 12),
        _SummaryLine(fatwa: fatwa, scale: scale),
        if (fatwa.question.isNotEmpty) ...[
          _Block(label: 'السؤال', icon: Sf.help_outline, text: fatwa.question, highlight: true, scale: scale, find: find),
          const SizedBox(height: 18),
          const _Ornament(label: 'الجواب'),
          const SizedBox(height: 6),
        ],
        if (fatwa.answer.isNotEmpty) _Block(text: fatwa.answer, plain: true, scale: scale, find: find),
        for (final u in fatwa.images) PieceImage(u),
        if (fatwa.file.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: FilledButton.tonalIcon(
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
              icon: const Icon(CupertinoIcons.doc_text),
              label: const Text('افتح الملف كاملًا'),
              onPressed: () => openBook(context, Book(id: 'file-${fatwa.id}', title: fatwa.title, folder: '', url: fatwa.file)),
            ),
          ),
        if (fatwa.longDate.isNotEmpty) _DateLine(fatwa.longDate),
        if (fatwa.source.startsWith('http'))
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              icon: const Icon(Sf.campaign_outlined, size: 18),
              label: Text(fatwa.source.contains('t.me/') ? 'المصدر: قناة الشيخ على تيليجرام' : 'المصدر: موقع الشيخ'),
              onPressed: () => openUrl(context, fatwa.source),
            ),
          ),
        const Padding(
          padding: EdgeInsets.only(top: 4),
          child: Text('قرّب إصبعيك أو باعدهما لتكبير الخط · واسحب يميناً أو يساراً للجواب التالي',
              textAlign: TextAlign.center, style: TextStyle(fontSize: 11.5, color: Colors.grey)),
        ),
        if (fatwa.tags.isNotEmpty) ...[
          const SizedBox(height: 18),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final t in fatwa.tags)
                ActionChip(
                  label: Text('#$t'),
                  onPressed: () => Navigator.of(context)
                      .push(MaterialPageRoute(builder: (_) => TagScreen(tag: t))),
                ),
            ],
          ),
        ],
        if (quoted.isNotEmpty) ...[
          const SizedBox(height: 10),
          const Text('الآيات في المصحف', style: TextStyle(fontWeight: FontWeight.bold, color: kGoldChip)),
          const SizedBox(height: 4),
          Wrap(
            spacing: 6,
            runSpacing: 2,
            children: [
              for (final v in quoted)
                ActionChip(
                  avatar: const Icon(Sf.auto_stories_outlined, size: 16, color: kGold),
                  label: Text(v.length > 34 ? '${v.substring(0, 34)}…' : v, style: const TextStyle(fontFamily: 'Amiri')),
                  onPressed: () => _openVerse(v),
                ),
            ],
          ),
        ],
        _NoteCard(fatwa: fatwa),
        _CloudPanel(fatwa: fatwa),
        const SizedBox(height: 22),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                icon: const Icon(Sf.copy),
                label: const Text('نسخ'),
                onPressed: onCopy,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton.icon(
                icon: const Icon(Sf.share),
                label: const Text('مشاركة'),
                onPressed: () => Share.share(fatwa.shareText),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Wrap(
          alignment: WrapAlignment.center,
          children: [
            // The sheikh's voice answer, posted to his recordings channel.
            FutureBuilder<Map<String, int>>(
              future: TelegramOut.voices(),
              builder: (context, snap) {
                final mid = snap.data?[fatwa.id];
                if (mid == null) return const SizedBox.shrink();
                return FilledButton.tonalIcon(
                  icon: const Icon(Sf.mic, size: 20),
                  label: const Text('جواب الشيخ بصوته'),
                  onPressed: () => openRecording(context, Recording(mid, 'v', fatwa.title, '', fatwa.date, '')),
                );
              },
            ),
            if (fatwa.audio.startsWith('http'))
              FilledButton.tonalIcon(
                icon: const Icon(Sf.headphones, size: 20),
                label: const Text('استمع للجواب'),
                onPressed: () => openUrl(context, fatwa.audio),
              ),
            ListenableBuilder(
              listenable: Reader.instance,
              builder: (context, _) {
                final on = Reader.instance.playing == fatwa.id;
                return FilledButton.tonalIcon(
                  icon: Icon(on ? Sf.stop : Sf.volume_up, size: 20),
                  label: Text(on ? 'إيقاف القراءة' : 'اقرأ لي'),
                  onPressed: () => Reader.instance.toggle(
                      fatwa.id,
                      stripTashkeel(fatwa.question.isEmpty
                          ? '${fatwa.title}.\n${fatwa.answer}'
                          : 'السؤال.\n${fatwa.question}\nالجواب.\n${fatwa.answer}')),
                );
              },
            ),
            TextButton.icon(
              icon: const Icon(Sf.contact_support_outlined, size: 20),
              label: const Text('اسأل عن هذا الجواب'),
              onPressed: () => Navigator.of(context)
                  .push(MaterialPageRoute(builder: (_) => AskScreen(about: fatwa))),
            ),
            TextButton.icon(
              icon: const Icon(Sf.image_outlined, size: 20),
              label: const Text('بطاقة مصوّرة'),
              onPressed: () => Navigator.of(context)
                  .push(MaterialPageRoute(builder: (_) => ShareCardScreen(fatwa: fatwa))),
            ),
            TextButton.icon(
              icon: const Icon(Sf.create_new_folder_outlined, size: 20),
              label: const Text('أضف إلى مجلد'),
              onPressed: () => showFolderSheet(context, fatwa),
            ),
            TextButton.icon(
              icon: const Icon(Sf.flag_outlined, size: 20),
              label: const Text('الإبلاغ عن خطأ'),
              onPressed: onReport,
            ),
            if (fatwa.source.isNotEmpty)
              TextButton.icon(
                icon: const Icon(Sf.open_in_new, size: 20),
                label: const Text('المصدر'),
                onPressed: () => openUrl(context, fatwa.source),
              ),
          ],
        ),
        if (widget.next != null && widget.onNext != null)
          Padding(
            padding: const EdgeInsets.only(top: 14),
            child: Material(
              color: kGold.withValues(alpha: .12),
              borderRadius: BorderRadius.circular(16),
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: widget.onNext,
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16), border: Border.all(color: kGold.withValues(alpha: .6))),
                  child: Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        const Text('الجواب التالي في نفس الباب',
                            style: TextStyle(color: kGoldChip, fontSize: 12.5, fontWeight: FontWeight.bold)),
                        const SizedBox(height: 4),
                        Text(widget.next!.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.bold, height: 1.5)),
                      ]),
                    ),
                    const SizedBox(width: 8),
                    const Icon(Sf.arrow_back_rounded, color: kGoldChip),
                  ]),
                ),
              ),
            ),
          ),
        ..._related(context, repo),
        const SizedBox(height: 12),
      ],
          ),
        ),
      ],
    );
  }

  List<Widget> _related(BuildContext context, Repository repo) {
    final items = repo.related(fatwa);
    if (items.isEmpty) return const [];
    return [
      const SizedBox(height: 14),
      const Divider(),
      const Padding(
        padding: EdgeInsets.symmetric(vertical: 10),
        child: Text('أجوبة ذات صلة', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
      ),
      for (final f in items)
        Card(
          margin: const EdgeInsets.symmetric(vertical: 4),
          child: ListTile(
            leading: const Icon(Sf.article_outlined, color: kGold),
            title: Text(f.title, maxLines: 2, overflow: TextOverflow.ellipsis),
            subtitle: Text('باب ${repo.chapterName(f.chapter)}'),
            trailing: const Icon(Sf.chevron_left),
            onTap: () => openFatwa(context, f),
          ),
        ),
    ];
  }
}

/// Views count and «هل أفادك الجواب؟» (Android app, online).
class _CloudPanel extends StatefulWidget {
  final Fatwa fatwa;
  const _CloudPanel({required this.fatwa});

  @override
  State<_CloudPanel> createState() => _CloudPanelState();
}

class _CloudPanelState extends State<_CloudPanel> {
  Map<String, int> _stats = {};
  bool _voted = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    // One vote per answer on this device, remembered for good.
    final prefs = await SharedPreferences.getInstance();
    if ((prefs.safeStringList('votedAnswers') ?? const []).contains(widget.fatwa.id)) {
      if (mounted) setState(() => _voted = true);
    }
    await Future.delayed(const Duration(milliseconds: 600));
    final s = await Cloud.instance.stats(widget.fatwa.id);
    if (mounted) setState(() => _stats = s);
  }

  Future<void> _vote(bool yes) async {
    if (_voted) return;
    setState(() => _voted = true);
    final prefs = await SharedPreferences.getInstance();
    final list = prefs.safeStringList('votedAnswers') ?? <String>[];
    if (list.contains(widget.fatwa.id)) return;
    await prefs.setStringList('votedAnswers', [...list, widget.fatwa.id]);
    await Cloud.instance.vote(widget.fatwa.id, yes);
    if (!yes && mounted) _askWhy();
  }

  /// «لم يفدني»: ask why, so the staff know what to improve.
  void _askWhy() {
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text('ما الذي نقص في الجواب؟ (اختياري)',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            ),
            for (final r in const [
              'الجواب غير واضح',
              'الجواب مختصر وأحتاج تفصيلاً',
              'ليس هذا ما أبحث عنه',
              'فيه خطأ في الكتابة',
            ])
              ListTile(
                leading: const Icon(Sf.chevron_left),
                title: Text(r),
                onTap: () {
                  Navigator.pop(ctx);
                  Cloud.instance.report(widget.fatwa, 'لم يفدني: $r');
                  ScaffoldMessenger.of(context)
                      .showSnackBar(const SnackBar(content: Text('شكراً، وصلت ملاحظتك')));
                },
              ),
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('تخطٍّ')),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!Cloud.instance.ready) return const SizedBox.shrink();
    final views = _stats['count'];
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: kGold.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          children: [
            if (views != null)
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Sf.visibility_outlined, size: 18, color: Colors.grey),
                  const SizedBox(width: 6),
                  Text('$views مشاهدة', style: const TextStyle(color: Colors.grey)),
                ],
              ),
            const SizedBox(height: 6),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 300),
              child: _voted
                  ? const Text('جزاك الله خيراً على رأيك 🌿', key: ValueKey('t'))
                  : Row(
                      key: const ValueKey('q'),
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Text('هل أفادك الجواب؟', style: TextStyle(fontWeight: FontWeight.w600)),
                        const SizedBox(width: 8),
                        TextButton.icon(
                          onPressed: () => _vote(true),
                          icon: const Icon(Sf.thumb_up_alt_outlined, size: 18),
                          label: const Text('نعم'),
                        ),
                        TextButton.icon(
                          onPressed: () => _vote(false),
                          icon: const Icon(Sf.thumb_down_alt_outlined, size: 18),
                          label: const Text('لا'),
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

/// Removes Arabic diacritics (tashkeel) and tatweel.
String stripTashkeel(String s) =>
    s.replaceAll(RegExp(r'[ؐ-ًؚ-ٰٟۖ-ۭـ]'), '');

/// Quran verses ﴿…﴾ in green in the mushaf's Uthmani script, hadith «…» in gold.
List<TextSpan> highlightSpans(String text, TextStyle base, [String find = '']) {
  final plain = _styledSpans(text);
  final re = findPattern(find);
  if (re == null) return plain;
  // Mark the searched word inside every span.
  final out = <TextSpan>[];
  for (final s in plain) {
    final t = s.text ?? '';
    var last = 0;
    for (final m in re.allMatches(t)) {
      if (m.end == m.start) continue;
      if (m.start > last) out.add(TextSpan(text: t.substring(last, m.start), style: s.style));
      out.add(TextSpan(
        text: t.substring(m.start, m.end),
        style: (s.style ?? const TextStyle())
            .copyWith(backgroundColor: const Color(0xFFFFE082), color: Colors.black),
      ));
      last = m.end;
    }
    if (last < t.length) out.add(TextSpan(text: t.substring(last), style: s.style));
  }
  return out;
}

/// A pattern that finds [query] ignoring tashkeel and hamza forms.
RegExp? findPattern(String query) {
  final q = stripTashkeel(query.trim());
  if (q.length < 2) return null;
  const marks = '[\\u064B-\\u065F\\u0670\\u0640]*';
  final parts = <String>[];
  for (final ch in q.split('')) {
    if ('اأإآ'.contains(ch)) {
      parts.add('[اأإآ]');
    } else if ('ةه'.contains(ch)) {
      parts.add('[ةه]');
    } else if ('ىي'.contains(ch)) {
      parts.add('[ىي]');
    } else {
      parts.add(RegExp.escape(ch));
    }
  }
  return RegExp(parts.join(marks));
}

int countMatches(String text, String query) => findPattern(query)?.allMatches(text).length ?? 0;

List<TextSpan> _styledSpans(String text) {
  final spans = <TextSpan>[];
  final re = RegExp(r'﴿[^﴾]*﴾|«[^»]*»');
  var last = 0;
  for (final m in re.allMatches(text)) {
    if (m.start > last) spans.add(TextSpan(text: text.substring(last, m.start)));
    final part = m.group(0)!;
    final isVerse = part.startsWith('﴿');
    spans.add(TextSpan(
      text: part,
      style: isVerse
          // Verses in the mushaf's own (Uthmani) script.
          ? const TextStyle(color: Color(0xFF2E7D4F), fontFamily: 'UthmanicHafs', height: 2.0)
          : const TextStyle(color: kGoldChip, fontWeight: FontWeight.w600),
    ));
    last = m.end;
  }
  if (last < text.length) spans.add(TextSpan(text: text.substring(last)));
  return spans;
}

/// The reader's own private note on an answer (kept on this device).
class _NoteCard extends StatelessWidget {
  final Fatwa fatwa;
  const _NoteCard({required this.fatwa});

  Future<void> _edit(BuildContext context) async {
    final repo = Repository.instance;
    final c = TextEditingController(text: repo.notes[fatwa.id] ?? '');
    final text = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('ملاحظتي'),
        content: TextField(
          controller: c,
          autofocus: true,
          maxLines: 6,
          decoration: const InputDecoration(
              hintText: 'اكتب ملاحظتك هنا. لا يراها أحد غيرك.', border: OutlineInputBorder()),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: const Text('حفظ')),
        ],
      ),
    );
    if (text != null) repo.setNote(fatwa.id, text);
  }

  @override
  Widget build(BuildContext context) {
    final repo = Repository.instance;
    return ListenableBuilder(
      listenable: repo,
      builder: (context, _) {
        final note = repo.notes[fatwa.id];
        if (note == null) {
          return Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              icon: const Icon(Sf.edit_note, size: 20),
              label: const Text('أضف ملاحظة خاصة بي'),
              onPressed: () => _edit(context),
            ),
          );
        }
        return Card(
          margin: const EdgeInsets.only(top: 10),
          color: kGold.withValues(alpha: 0.10),
          child: ListTile(
            leading: const Icon(Sf.sticky_note_2_outlined, color: kGoldChip),
            title: const Text('ملاحظتي', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
            subtitle: Text(note, style: const TextStyle(height: 1.7)),
            trailing: const Icon(Sf.edit, size: 18),
            onTap: () => _edit(context),
          ),
        );
      },
    );
  }
}

/// The day it was published, written by itself under every answer.
class _DateLine extends StatelessWidget {
  final String text;
  const _DateLine(this.text);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 14, bottom: 4),
        child: Row(children: [
          Icon(CupertinoIcons.calendar, size: 17, color: accentOf(context)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(text, style: TextStyle(fontFamily: kUiFont, fontSize: 13.5, fontWeight: FontWeight.w600, height: 1.6, color: mutedOf(context))),
          ),
        ]),
      );
}

/// A poem or an article the sheikh kept as a picture: across the page, and larger when tapped.
class PieceImage extends StatelessWidget {
  final String url;
  const PieceImage(this.url, {super.key});

  Widget _image(BoxFit fit) => Image.network(url,
      fit: fit,
      loadingBuilder: (_, child, p) => p == null ? child : const SizedBox(height: 240, child: Center(child: CircularProgressIndicator())),
      errorBuilder: (_, __, ___) => const Padding(
            padding: EdgeInsets.all(28),
            child: Text('تعذّر عرض الصورة، تأكد من الإنترنت ثم أعد فتح الصفحة.', textAlign: TextAlign.center),
          ));

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 6, bottom: 8),
        child: GestureDetector(
          onTap: () => Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => Scaffold(
                    appBar: AppBar(title: const Text('الصورة')),
                    body: InteractiveViewer(maxScale: 6, child: Center(child: _image(BoxFit.contain))),
                  ))),
          child: ClipRRect(borderRadius: BorderRadius.circular(20), child: _image(BoxFit.fitWidth)),
        ),
      );
}

/// «ـــــ ◆ الجواب ◆ ـــــ»
class _Ornament extends StatelessWidget {
  final String label;
  const _Ornament({required this.label});

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        decoration: BoxDecoration(color: brandColor(context), borderRadius: BorderRadius.circular(20)),
        child: Text(label,
            style: const TextStyle(fontFamily: 'Tajawal', fontWeight: FontWeight.bold, fontSize: 15, color: Colors.white)),
      ),
    );
  }
}

/// The letters the reader chose for reading.
String? get readFont => Repository.instance.fontFamily.isEmpty ? null : Repository.instance.fontFamily;

class _Block extends StatelessWidget {
  final String? label;
  final IconData? icon;
  final String text;
  final bool highlight;
  final bool plain;
  final double scale;
  final String find;
  const _Block(
      {this.label,
      this.icon,
      required this.text,
      this.highlight = false,
      this.plain = false,
      this.scale = 1.0,
      this.find = ''});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final base = TextStyle(fontFamily: readFont, fontSize: 17.5 * scale, height: 2.0, color: scheme.onSurface);
    // Paragraphs get their own space, so long answers read easily.
    final paragraphs = text.split(RegExp(r'\n\s*\n')).map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < paragraphs.length; i++)
          Padding(
            padding: EdgeInsets.only(bottom: i == paragraphs.length - 1 ? 0 : 14),
            child: SelectableText.rich(
              TextSpan(style: base, children: highlightSpans(paragraphs[i], base, find)),
              textAlign: TextAlign.justify,
            ),
          ),
      ],
    );
    if (plain) return Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: body);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
      decoration: BoxDecoration(
        color: highlight ? kGold.withValues(alpha: 0.10) : null,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: highlight ? kGold.withValues(alpha: .7) : scheme.outlineVariant, width: 1.2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (label != null) ...[
            Row(children: [
              if (icon != null) ...[Icon(icon, size: 18, color: kGoldChip), const SizedBox(width: 6)],
              Text(label!,
                  style: const TextStyle(fontFamily: 'Tajawal', color: kGoldChip, fontWeight: FontWeight.bold)),
            ]),
            const SizedBox(height: 6),
          ],
          body,
        ],
      ),
    );
  }
}


/// «الخلاصة»: one line atop a long answer. The AI suggests it to the staff
/// only; it is shown to readers after the sheikh or an admin approves it ✓.
class _SummaryLine extends StatefulWidget {
  final Fatwa fatwa;
  final double scale;
  const _SummaryLine({required this.fatwa, required this.scale});

  @override
  State<_SummaryLine> createState() => _SummaryLineState();
}

class _SummaryLineState extends State<_SummaryLine> {
  bool _busy = false;

  Future<void> _review(String start) async {
    final c = TextEditingController(text: start);
    final ok = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('خلاصة الجواب'),
        content: TextField(
          controller: c,
          maxLines: 4,
          maxLength: 220,
          decoration: const InputDecoration(border: OutlineInputBorder(), hintText: 'سطر واحد من كلام الشيخ'),
        ),
        actions: [
          if (Cloud.instance.summaries.containsKey(widget.fatwa.id))
            TextButton(onPressed: () => Navigator.pop(ctx, ''), child: const Text('حذف', style: TextStyle(color: Colors.red))),
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          FilledButton.icon(
            icon: const Icon(Sf.check),
            label: const Text('اعتماد'),
            onPressed: () => Navigator.pop(ctx, c.text.trim()),
          ),
        ],
      ),
    );
    if (ok == null || !mounted) return;
    final err = await Cloud.instance.setSummary(widget.fatwa.id, ok, widget.fatwa.title);
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(err ?? (ok.isEmpty ? 'حُذفت الخلاصة' : 'اعتُمدت الخلاصة ✅'))));
    }
  }

  Future<void> _suggest() async {
    setState(() => _busy = true);
    final line = await Ai.summaryLine(widget.fatwa.question, widget.fatwa.answer);
    if (!mounted) return;
    setState(() => _busy = false);
    if (line == null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(Ai.supported ? 'لم يجد الذكاء الاصطناعي خلاصة واضحة' : 'هذا يعمل من التطبيق لا من الموقع')));
      return;
    }
    await _review(line);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Cloud.instance,
        builder: (context, _) {
          final line = Cloud.instance.summaries[widget.fatwa.id];
          final staff = Cloud.instance.isAdmin;
          if (line == null) {
            if (!staff || widget.fatwa.answer.length < 1200) return const SizedBox(height: 4);
            return Align(
              alignment: AlignmentDirectional.centerStart,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: TextButton.icon(
                  icon: _busy
                      ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Sf.lightbulb, size: 18),
                  label: const Text('اقترح خلاصة (يراها المشرفون فقط حتى تعتمدها)'),
                  onPressed: _busy ? null : _suggest,
                ),
              ),
            );
          }
          return Container(
            margin: const EdgeInsets.only(bottom: 14),
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            decoration: BoxDecoration(
              color: kGold.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: kGold.withValues(alpha: 0.5)),
            ),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Icon(Sf.lightbulb_outline, color: kGoldChip, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text.rich(
                  TextSpan(children: [
                    const TextSpan(text: 'الخلاصة: ', style: TextStyle(fontWeight: FontWeight.bold, color: kGoldChip)),
                    TextSpan(text: line),
                  ]),
                  style: TextStyle(fontSize: 15.5 * widget.scale, height: 1.7),
                ),
              ),
              if (staff)
                InkWell(onTap: () => _review(line), child: const Icon(Sf.edit_outlined, size: 18, color: Colors.grey)),
            ]),
          );
        },
      );
}
