import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart' hide Icon;

import '../data/hijri.dart';
import '../data/models.dart';
import '../data/repository.dart';
import '../services/design.dart';
import '../services/site_data.dart';
import '../theme.dart';
import '../widgets/auto_row.dart';
import '../widgets/common.dart';
import '../widgets/source_book.dart' show openBook;
import 'content_screens.dart' show VideosScreen;
import 'books_tab.dart';
import 'sections.dart' show ChapterGrid;
import 'site_screens.dart';
import '../ui/board.dart' show Board;
import '../ui/cards.dart';
import '../ui/kit.dart' hide kTones;
import '../ui/sf.dart';
import 'feed_card.dart' show BookFace;

// The app follows the sheikh's own site: the same sections, in the same
// order, each with its own page, and the same «جديد …» rows on the home page.

void _push(BuildContext context, Widget page) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));

int _no(String id) => int.tryParse(id.split('-').last) ?? 0;

/// The written pieces of the site under these section names, newest first.
List<Fatwa> siteTexts(List<String> sections) {
  final list = [
    for (final f in Repository.instance.fatwas)
      if (f.id.startsWith('site-') && f.tags.any(sections.contains)) f
  ]..sort((a, b) => _no(b.id).compareTo(_no(a.id)));
  return list;
}

/// The name of the list that holds every answer of the sheikh, wherever he gave it.
const newestAnswers = 'أحدث الأجوبة';

/// Answers from the app, the site and the channel together, the newest first.
List<Fatwa> allAnswers() => [
      for (final f in Repository.instance.fatwas)
        if (f.type == 'fatwa' && f.question.isNotEmpty && f.date.isNotEmpty) f
    ]..sort((a, b) => b.date.compareTo(a.date));

/// What was written in the sheikh's channel, newest first.
List<Fatwa> channelTexts() => [
      for (final f in Repository.instance.fatwas)
        if (f.id.startsWith('tg-')) f
    ]..sort((a, b) => _no(b.id).compareTo(_no(a.id)));

SiteGroup? _group(String name) {
  for (final g in SiteData.instance.audio) {
    if (g.name == name) return g;
  }
  return null;
}

// ------------------------------------------------------------------ titles

/// The title of a row on the home page, with «الكل» at its end.
class SectionHead extends StatelessWidget {
  final String text;
  final VoidCallback? onMore;
  const SectionHead(this.text, {super.key, this.onMore});

  @override
  Widget build(BuildContext context) => GroupHead(text, onAll: onMore);
}

// ------------------------------------------------------------------ the sections

/// The sections, as this reader likes them: the buttons all together, or the large cards of the second design.
class HomeSections extends StatelessWidget {
  const HomeSections({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Design.I,
        builder: (context, _) => Design.I.second ? const Column(children: [BioLine(), SiteDoors()]) : const Board('home'),
      );
}

/// «ترجمة الشيخ»: one thin card, the whole width.
class BioLine extends StatelessWidget {
  const BioLine({super.key});
  @override
  Widget build(BuildContext context) => SoftCard(
        margin: const EdgeInsets.fromLTRB(16, 14, 16, 0),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        radius: 20,
        tint: toneMutun,
        onTap: () => _push(context, const BioScreen()),
        child: Row(children: [
          const IconSquare(CupertinoIcons.person_crop_circle_fill, color: toneMutun, size: 34),
          const SizedBox(width: 12),
          Expanded(
            child: Text('ترجمة الشيخ', style: TextStyle(fontFamily: kUiFont, fontSize: 16.5, fontWeight: FontWeight.w700, height: 1.35, color: inkOf(context))),
          ),
          Text('نبذة عن الشيخ', style: TextStyle(fontFamily: kUiFont, fontSize: 12.5, fontWeight: FontWeight.w500, height: 1.35, color: mutedOf(context))),
          const SizedBox(width: 6),
          Icon(CupertinoIcons.chevron_left, size: 15, color: mutedOf(context).withValues(alpha: .6)),
        ]),
      );
}

/// The sections of the sheikh's voice, two by two: the sermons, the recitations, the replies and the videos.
class SiteDoors extends StatelessWidget {
  const SiteDoors({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([SiteData.instance, Repository.instance]),
        builder: (context, _) {
          int count(String g) => _group(g)?.lists.fold<int>(0, (a, l) => a + l.count) ?? 0;
          String said(int n, String one, String few) => n == 0 ? 'استمع' : (n >= 3 && n <= 10 ? '$n $few' : '$n $one');
          final khutab = count('الخطب والمحاضرات'), reads = count('التلاوات'), replies = count('الردود');
          final videos = Repository.instance.videos.length;
          Widget door(String t, String line, String note, Color tone, IconData i, Widget page) =>
              Door(title: t, line: line, note: note, tone: tone, height: 166, art: Center(child: Orb(i, tone, size: 60)), onTap: () => _push(context, page));
          return Column(children: [
            doorPair(
              door('الخطب', said(khutab, 'مادة', 'مواد'), 'خطب الجمعة والمحاضرات', toneAsk, Sf.mosque, const AudioGroupScreen(group: 'الخطب والمحاضرات')),
              door('التلاوات', said(reads, 'تلاوة', 'تلاوات'), 'تلاوات من القرآن الكريم', toneStats, CupertinoIcons.waveform, const AudioGroupScreen(group: 'التلاوات')),
            ),
            doorPair(
              door('الردود', said(replies, 'مادة', 'مواد'), 'ردود الشيخ مسموعة ومكتوبة', toneLive, CupertinoIcons.shield_fill, const AudioGroupScreen(group: 'الردود')),
              door('المرئيات', videos == 0 ? 'شاهد' : said(videos, 'مقطعًا', 'مقاطع'), 'دروس الشيخ ومقاطعه', toneQuran, CupertinoIcons.play_rectangle_fill, const VideosScreen()),
            ),
          ]);
        },
      );
}

// ------------------------------------------------------------------ rows of the home page

/// «جديد …»: the newest recordings of one list of the site; one press plays.
class NewAudioRow extends StatefulWidget {
  final String listKey, title, group;
  /// Big cards with a «المزيد» bar under them (khutab, lectures, replies).
  final bool big;
  const NewAudioRow({super.key, required this.listKey, required this.title, required this.group, this.big = false});

  @override
  State<NewAudioRow> createState() => _NewAudioRowState();
}

class _NewAudioRowState extends State<NewAudioRow> {
  SiteList? _list;
  List<SiteTrack> _tracks = const [];
  bool _asked = false;

  @override
  void initState() {
    super.initState();
    SiteData.instance.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    SiteData.instance.removeListener(_load);
    super.dispose();
  }

  void _load() {
    if (_asked) return;
    final list = SiteData.instance.listOf(widget.listKey);
    if (list == null) return;
    _asked = true;
    SiteData.instance.tracks(list.key).then((t) {
      if (!mounted || t.isEmpty) return;
      final newest = [...t]..sort((a, b) => b.id.compareTo(a.id));
      setState(() {
        _list = list;
        _tracks = newest.take(10).toList();
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final list = _list;
    if (list == null || _tracks.isEmpty) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SectionHead(widget.title, onMore: () => _push(context, AudioGroupScreen(group: widget.group))),
      AutoRow(
        height: 132,
        step: 262,
        gap: 12,
        every: const Duration(seconds: 6),
        itemCount: _tracks.length,
        itemBuilder: (context, i) => SizedBox(
          width: 250,
          child: SoftCard(
            radius: 26,
            tint: toneLesson,
            padding: const EdgeInsets.all(16),
            onTap: () => playTracks(context, list, _tracks, i),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: Text(_tracks[i].title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontFamily: kUiFont, height: 1.55, fontSize: 15.5, fontWeight: FontWeight.w700, color: inkOf(context))),
              ),
              Row(children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(shape: BoxShape.circle, gradient: toneGrad(context)),
                  child: Icon(CupertinoIcons.play_fill, color: isDark(context) ? Colors.black : Colors.white, size: 16),
                ),
                const SizedBox(width: 10),
                Text('استمع', style: TextStyle(fontFamily: kUiFont, fontSize: 13.5, fontWeight: FontWeight.w700, color: accentOf(context))),
              ]),
            ]),
          ),
        ),
      ),
    ]);
  }
}

/// «الدروس»: the fields of knowledge, each opening its lessons.
class LessonFieldsRow extends StatelessWidget {
  const LessonFieldsRow({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: SiteData.instance,
        builder: (context, _) {
          final fields = SiteData.instance.lessons;
          if (fields.isEmpty) return const SizedBox.shrink();
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SectionHead('الدروس', onMore: () => _push(context, const SiteLessonsScreen())),
            AutoRow(
              height: 134,
              step: 172,
              gap: 12,
              every: const Duration(seconds: 6),
              itemCount: fields.length,
              itemBuilder: (context, i) => SizedBox(
                width: 160,
                child: SoftCard(
                  radius: 26,
                  tint: toneLesson,
                  padding: const EdgeInsets.all(15),
                  onTap: () => _push(context, SiteLessonsScreen(initial: i)),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    IconSquare(fieldIcon(fields[i].name), color: fieldTint(fields[i].name), size: 42),
                    const Spacer(),
                    Text(fields[i].name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontFamily: kUiFont, color: inkOf(context), fontWeight: FontWeight.w700, fontSize: 15)),
                    Text('${fields[i].lists.length} شرحاً · ${fields[i].count} درساً',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontFamily: kUiFont, color: mutedOf(context), fontSize: 12)),
                  ]),
                ),
              ),
            ),
          ]);
        },
      );
}

/// A row of written pieces (articles, fatwas, poems).
class TextsRow extends StatelessWidget {
  final String title;
  final List<Fatwa> items;
  final Widget more;
  /// Poems: the first verses are shown with their line breaks kept.
  final bool poem;
  const TextsRow({super.key, required this.title, required this.items, required this.more, this.poem = false});

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    final shown = items.take(10).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SectionHead(title, onMore: () => _push(context, more)),
      AutoRow(
        height: 198,
        step: 296,
        gap: 12,
        every: const Duration(seconds: 7),
        itemCount: shown.length,
        itemBuilder: (context, i) {
          final f = shown[i];
          final body = poem ? f.answer.trim() : f.answer.replaceAll('\n', ' ').trim();
          final cut = body.length > 260 ? body.substring(0, 260) : body;
          return SizedBox(
            width: 284,
            child: Sheet(
              margin: EdgeInsets.zero,
              padding: const EdgeInsets.fromLTRB(18, 15, 18, 12),
              onTap: () => openFatwa(context, f),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(f.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontFamily: kUiFont, height: 1.5, fontSize: 16, fontWeight: FontWeight.w800, color: inkOf(context))),
                const SizedBox(height: 6),
                Expanded(
                  child: cut.isEmpty && f.images.isNotEmpty
                      ? ClipRRect(
                          borderRadius: BorderRadius.circular(14),
                          child: Image.network(f.images.first,
                              width: double.infinity, fit: BoxFit.cover, cacheWidth: 760, alignment: const Alignment(0, -.55),
                              errorBuilder: (_, __, ___) => const SizedBox.shrink()),
                        )
                      : Text(cut,
                          maxLines: f.question.isEmpty ? 4 : 3,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontFamily: 'Amiri', height: 1.75, fontSize: 15.5, color: inkOf(context).withValues(alpha: .75))),
                ),
                if (f.question.isNotEmpty && Hijri.parse(f.date) != null)
                  Text('${Hijri.parse(f.date)}', style: TextStyle(fontFamily: kUiFont, fontSize: 12, color: mutedOf(context))),
              ]),
            ),
          );
        },
      ),
    ]);
  }
}

/// «جديد المؤلفات»: the newest books of the sheikh.
class NewBooksRow extends StatelessWidget {
  const NewBooksRow({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: SiteData.instance,
        builder: (context, _) {
          final books = [...SiteData.instance.books]..sort((a, b) => _no(b.id).compareTo(_no(a.id)));
          if (books.isEmpty) return const SizedBox.shrink();
          final shown = books.take(10).toList();
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SectionHead('جديد المؤلفات', onMore: () => _push(context, const BooksTab())),
            AutoRow(
              height: 226,
              step: 136,
              gap: 16,
              every: const Duration(seconds: 6),
              itemCount: shown.length,
              itemBuilder: (context, i) => SizedBox(
                width: 120,
                child: Pulse(
                  low: .96,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => openBook(context, shown[i]),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const SizedBox(height: 4),
                      BookFace(shown[i], width: 116),
                      const SizedBox(height: 10),
                      Text(shown[i].title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          textScaler: TextScaler.noScaling,
                          style: TextStyle(fontFamily: kUiFont, fontSize: 13, height: 1.4, fontWeight: FontWeight.w700, color: inkOf(context))),
                    ]),
                  ),
                ),
              ),
            ),
          ]);
        },
      );
}

// ------------------------------------------------------------------ the pages of the sections

/// «الترجمة»
class BioScreen extends StatelessWidget {
  const BioScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('ترجمة الشيخ')),
        body: ListenableBuilder(
          listenable: SiteData.instance,
          builder: (context, _) {
            final bio = SiteData.instance.bio.trim();
            if (bio.isEmpty) {
              return const EmptyState(icon: Sf.badge_outlined, text: 'تُحمَّل الترجمة…\nتأكد من الإنترنت ثم عد بعد قليل.');
            }
            return SelectionArea(
              child: ListView(padding: const EdgeInsets.fromLTRB(18, 14, 18, 120), children: [
                Text(bio, style: const TextStyle(fontFamily: 'Amiri', fontSize: 19, height: 1.95)),
              ]),
            );
          },
        ),
      );
}

/// One group of recordings of the site («التلاوات», «الخطب والمحاضرات»,
/// «الردود») with its lists as the site orders them, and what is written of it.
class AudioGroupScreen extends StatelessWidget {
  final String group;
  const AudioGroupScreen({super.key, required this.group});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(group)),
        body: ListenableBuilder(
          listenable: Listenable.merge([SiteData.instance, Repository.instance]),
          builder: (context, _) {
            final g = _group(group);
            final written = siteTexts(group == 'الردود'
                ? const ['الردود المكتوبة']
                : group == 'الخطب والمحاضرات'
                    ? const ['الخطب المفرغة']
                    : const []);
            if (g == null && written.isEmpty) {
              return const EmptyState(icon: Sf.headphones_outlined, text: 'تُحمَّل القائمة…');
            }
            return ListView(padding: const EdgeInsets.fromLTRB(0, 12, 0, 40), children: [
              if (g != null)
                RowsCard(indent: 78, children: [
                  for (final l in g.lists) SeriesRow(key: ValueKey(l.key), list: l, icon: fieldIcon(group), lessons: false),
                ]),
              if (written.isNotEmpty) ...[
                SectionHead(group == 'الردود' ? 'الردود المكتوبة' : 'الخطب المفرغة'),
                for (final f in written) FatwaTile(fatwa: f),
              ],
            ]);
          },
        ),
      );
}

/// «الدروس»
class SiteLessonsScreen extends StatelessWidget {
  final int initial;
  const SiteLessonsScreen({super.key, this.initial = 0});

  @override
  Widget build(BuildContext context) =>
      Scaffold(appBar: AppBar(title: const Text('الدروس')), body: SiteLessonsView(initial: initial));
}

/// Written pieces under one or more section names, a tab for each.
class TextsScreen extends StatelessWidget {
  final String title;
  final List<String> sections;
  const TextsScreen({super.key, required this.title, required this.sections});

  @override
  Widget build(BuildContext context) => DefaultTabController(
        length: sections.length,
        child: Scaffold(
          appBar: AppBar(
            title: Text(title),
            bottom: sections.length < 2 ? null : TabBar(tabs: [for (final s in sections) Tab(text: s)]),
          ),
          body: ListenableBuilder(
            listenable: Repository.instance,
            builder: (context, _) => TabBarView(children: [for (final s in sections) _TextList(items: s == newestAnswers ? allAnswers() : siteTexts([s]))]),
          ),
        ),
      );
}

class _TextList extends StatelessWidget {
  final List<Fatwa> items;
  const _TextList({required this.items});

  @override
  Widget build(BuildContext context) => items.isEmpty
      ? const EmptyState(icon: Sf.article_outlined, text: 'لا شيء هنا بعد.')
      : ListView.builder(
          padding: const EdgeInsets.fromLTRB(0, 8, 0, 120),
          itemCount: items.length,
          itemBuilder: (context, i) => FatwaTile(fatwa: items[i]),
        );
}

/// «المقالات»: the site's two kinds, then what was written in the channel.
class ArticlesScreen extends StatelessWidget {
  const ArticlesScreen({super.key});

  @override
  Widget build(BuildContext context) => DefaultTabController(
        length: 3,
        child: Scaffold(
          appBar: AppBar(
            title: const Text('المقالات'),
            bottom: const TabBar(tabs: [Tab(text: 'المقالات العامة'), Tab(text: 'التنبيهات'), Tab(text: 'من القناة')]),
          ),
          body: ListenableBuilder(
            listenable: Repository.instance,
            builder: (context, _) => TabBarView(children: [
              _TextList(items: siteTexts(const ['المقالات العامة'])),
              _TextList(items: siteTexts(const ['التنبيهات'])),
              ListView(padding: const EdgeInsets.only(bottom: 120), children: [
                const ChapterGrid(),
                const SizedBox(height: 8),
                for (final f in channelTexts().take(40)) FatwaTile(fatwa: f),
              ]),
            ]),
          ),
        ),
      );
}

/// «الوثائق»: the sections of documents; each opens in place.
class DocsScreen extends StatelessWidget {
  const DocsScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('الوثائق')),
        body: ListenableBuilder(
          listenable: SiteData.instance,
          builder: (context, _) {
            final cats = SiteData.instance.docs;
            if (cats.isEmpty) {
              return const EmptyState(icon: Sf.folder_copy_outlined, text: 'تُحمَّل الوثائق…\nتأكد من الإنترنت ثم عد بعد قليل.');
            }
            return ListView(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 120),
              children: [for (final c in cats) _DocCat(key: ValueKey(c.key), cat: c)],
            );
          },
        ),
      );
}

class _DocCat extends StatefulWidget {
  final SiteList cat;
  const _DocCat({super.key, required this.cat});

  @override
  State<_DocCat> createState() => _DocCatState();
}

class _DocCatState extends State<_DocCat> {
  bool _open = false;
  List<Map>? _items;

  void _toggle() {
    setState(() => _open = !_open);
    if (_open && _items == null) {
      SiteData.instance.docItems(widget.cat.key).then((i) {
        if (mounted) setState(() => _items = i);
      });
    }
  }

  static String _first(Map m, String k) {
    final v = m[k];
    return v is List && v.isNotEmpty ? '${v.first}' : '';
  }

  void _openDoc(List<Map> items, int at) {
    final d = items[at];
    final audio = _first(d, 'audio'), img = _first(d, 'img');
    if (audio.isNotEmpty) {
      // Every sound document of the section, as one queue.
      final sounds = [
        for (final x in items)
          if (_first(x, 'audio').isNotEmpty) SiteTrack((x['id'] as num).toInt(), '${x['t'] ?? ''}', _first(x, 'audio'))
      ];
      final i = sounds.indexWhere((t) => t.id == (d['id'] as num).toInt());
      playTracks(context, widget.cat, sounds, i < 0 ? 0 : i);
    } else if (img.isNotEmpty) {
      _push(context, _DocImage(title: '${d['t'] ?? ''}', urls: [for (final u in (d['img'] as List)) '$u']));
    } else {
      final other = _first(d, 'video').isNotEmpty ? _first(d, 'video') : _first(d, 'file');
      if (other.isNotEmpty) openUrl(context, other);
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      clipBehavior: Clip.antiAlias,
      child: Column(children: [
        ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          leading: CircleAvatar(
              radius: 24,
              backgroundColor: kGold.withValues(alpha: .18),
              child: const Icon(Sf.folder_copy_outlined, color: kGoldChip)),
          title: Text(widget.cat.name,
              style: const TextStyle(fontFamily: kUiFont, fontWeight: FontWeight.bold, fontSize: 14.5, height: 1.6)),
          subtitle: Text('${widget.cat.count} وثيقة'),
          trailing: Icon(_open ? Sf.expand_less : Sf.expand_more),
          onTap: _toggle,
        ),
        if (_open && items == null)
          const Padding(padding: EdgeInsets.all(18), child: Center(child: CircularProgressIndicator())),
        if (_open && items != null && items.isEmpty)
          const Padding(padding: EdgeInsets.all(16), child: Text('تعذّر التحميل، تأكد من الإنترنت ثم أعد المحاولة.')),
        if (_open && items != null && items.isNotEmpty) ...[
          const Divider(height: 1),
          for (var i = 0; i < items.length; i++)
            ListTile(
              dense: true,
              leading: Icon(
                  _first(items[i], 'audio').isNotEmpty
                      ? Sf.play_circle_outline_rounded
                      : _first(items[i], 'img').isNotEmpty
                          ? Sf.image_outlined
                          : _first(items[i], 'video').isNotEmpty
                              ? Sf.smart_display_outlined
                              : Sf.insert_drive_file_outlined,
                  color: kGoldChip),
              title: Text('${items[i]['t'] ?? ''}', style: const TextStyle(fontSize: 14.5, height: 1.6)),
              onTap: () => _openDoc(items, i),
            ),
        ],
      ]),
    );
  }
}

/// A document that is a picture (or several): shown inside the app, zoomable.
class _DocImage extends StatelessWidget {
  final String title;
  final List<String> urls;
  const _DocImage({required this.title, required this.urls});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis)),
        body: ListView(padding: const EdgeInsets.fromLTRB(8, 8, 8, 120), children: [
          Padding(
            padding: const EdgeInsets.all(8),
            child: Text(title, style: const TextStyle(fontWeight: FontWeight.bold, height: 1.8)),
          ),
          for (final u in urls)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: InteractiveViewer(
                maxScale: 5,
                child: Image.network(u,
                    fit: BoxFit.fitWidth,
                    loadingBuilder: (context, child, p) => p == null
                        ? child
                        : const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator())),
                    errorBuilder: (context, e, s) => Padding(
                          padding: const EdgeInsets.all(20),
                          child: Column(children: [
                            const Text('تعذّر عرض الصورة هنا.'),
                            TextButton(onPressed: () => openUrl(context, u), child: const Text('افتحها من موقع الشيخ')),
                          ]),
                        )),
              ),
            ),
        ]),
      );
}
