import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart' hide Icon;

import '../data/models.dart';
import '../data/repository.dart';
import '../services/cloud.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/auto_row.dart';
import 'audio_library.dart';
import 'books_tab.dart';
import 'chapter_screen.dart';
import 'content_screens.dart';
import 'favorites_tab.dart';
import 'my_benefits.dart';
import 'feed_card.dart' show BookFace;
import 'lessons_search_screen.dart';
import 'account_screens.dart' show MostReadScreen;
import 'tools_screens.dart' show LessonsScreen, lessonsVisible;
import 'quiz_screens.dart' show openQuiz;
import 'recommended_books.dart';
import 'site_home.dart' show ArticlesScreen, DocsScreen, SiteLessonsScreen, TextsScreen, siteTexts;
import 'site_screens.dart';
import '../services/site_data.dart';
import '../ui/kit.dart' hide kTones;
import '../ui/sf.dart';
import '../widgets/source_book.dart' show openBook;

/// Whether a title is a Friday sermon.
bool isKhutba(String title) => title.contains('خطبة') || title.contains('خطب ') || title.contains('الخطبة');

/// «الدروس»: everything one listens to, in one tidy place: the lessons by their field, the mutun, the
/// recitations, the sermons, the replies, the videos and the reading paths.
class LessonsTab extends StatefulWidget {
  final ScrollController controller;
  const LessonsTab({super.key, required this.controller});
  @override
  State<LessonsTab> createState() => _LessonsTabState();
}

class _LessonsTabState extends State<LessonsTab> {
  static const _places = ['الدروس العلمية', 'المتون', 'الخطب والمحاضرات', 'التلاوات', 'الردود', 'المرئيات', 'مسارات القراءة', 'تسجيلات القناة'];
  int _at = 0;
  List<Recording> _recs = const [];

  @override
  void initState() {
    super.initState();
    Recordings.load().then((l) {
      if (mounted) setState(() => _recs = l);
    }).catchError((_) {});
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: ListenableBuilder(
          listenable: Listenable.merge([SiteData.instance, Repository.instance, Cloud.instance]),
          builder: (context, _) => CustomScrollView(
            controller: widget.controller,
            slivers: [
              SliverToBoxAdapter(child: SizedBox(height: MediaQuery.paddingOf(context).top)),
              const SliverToBoxAdapter(
                child: PageHead(title: 'الدروس'),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.only(top: 4, bottom: 4),
                  child: Pills<int>(
                    scroll: true,
                    values: [for (var i = 0; i < _places.length; i++) i],
                    selected: _at,
                    label: (i) => _places[i],
                    onChanged: (i) => setState(() => _at = i),
                  ),
                ),
              ),
              ..._body(context),
              SliverToBoxAdapter(child: SizedBox(height: barRoom(context))),
            ],
          ),
        ),
      );

  Widget _wait(IconData i, String t) => SliverToBoxAdapter(child: Padding(padding: const EdgeInsets.only(top: 60), child: EmptyState(icon: i, text: t)));

  List<Widget> _body(BuildContext context) => switch (_at) {
        0 => _lessons(context),
        1 => [
            SiteData.instance.levels.isEmpty
                ? _wait(CupertinoIcons.book, 'تُحمَّل المتون…')
                : const SliverToBoxAdapter(child: Padding(padding: EdgeInsets.only(top: 10), child: MutunBody())),
          ],
        2 => _group(context, 'الخطب والمحاضرات', 'الخطب المفرغة'),
        3 => _group(context, 'التلاوات', null),
        4 => _group(context, 'الردود', 'الردود المكتوبة'),
        5 => _videos(),
        6 => _paths(context),
        _ => _channel(context),
      };

  /// The fields of knowledge one after another, each with its first series and «الكل».
  List<Widget> _lessons(BuildContext context) {
    final fields = SiteData.instance.lessons;
    if (fields.isEmpty) return [_wait(CupertinoIcons.mic, 'تُحمَّل قائمة الدروس…')];
    return [
      SliverToBoxAdapter(
        child: Sheet(
          margin: const EdgeInsets.fromLTRB(16, 10, 16, 0),
          padding: const EdgeInsets.fromLTRB(8, 15, 8, 12),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            QuickSign(CupertinoIcons.lightbulb_fill, 'اسأل الدروس', const Color(0xFFFF9500), () => pushPage<void>(context, const LessonsSearchScreen())),
            QuickSign(CupertinoIcons.checkmark_seal_fill, 'اختبر علمك', const Color(0xFF34C759), () => openQuiz(context)),
            if (lessonsVisible() || Cloud.instance.isAdmin)
              QuickSign(CupertinoIcons.calendar_today, 'الجدول', const Color(0xFFFF6B4A), () => pushPage<void>(context, const LessonsScreen())),
            QuickSign(CupertinoIcons.chart_bar_fill, 'الأكثر قراءة', const Color(0xFFAF52DE), () => pushPage<void>(context, const MostReadScreen())),
            QuickSign(CupertinoIcons.cloud_download_fill, 'ما نزّلته', const Color(0xFF32ADE6), () => pushPage<void>(context, const StorageScreen())),
          ]),
        ),
      ),
      const SliverToBoxAdapter(child: ContinueListeningCard()),
      SliverList.builder(
        itemCount: fields.length,
        itemBuilder: (context, i) {
          final f = fields[i];
          final lists = [...f.lists]..sort((a, b) => b.count.compareTo(a.count));
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            GroupHead(f.name,
                all: 'الكل ${f.lists.length}', onAll: f.lists.length > 4 ? () => pushPage<void>(context, SiteLessonsScreen(initial: i)) : null),
            RowsCard(indent: 78, children: [
              for (final l in lists.take(4)) SeriesRow(key: ValueKey(l.key), list: l, icon: fieldIcon(f.name)),
            ]),
          ]);
        },
      ),
    ];
  }

  List<Widget> _group(BuildContext context, String name, String? written) {
    SiteGroup? g;
    for (final x in SiteData.instance.audio) {
      if (x.name == name) g = x;
    }
    final texts = written == null ? const <Fatwa>[] : siteTexts([written]);
    if (g == null && texts.isEmpty) return [_wait(CupertinoIcons.waveform, 'تُحمَّل القائمة…')];
    return [
      if (g != null)
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.only(top: 10),
            child: RowsCard(indent: 78, children: [
              for (final l in g.lists) SeriesRow(key: ValueKey(l.key), list: l, icon: name == 'التلاوات' ? CupertinoIcons.waveform : fieldIcon(name), lessons: false),
            ]),
          ),
        ),
      if (texts.isNotEmpty) ...[
        SliverToBoxAdapter(child: GroupHead(written!)),
        SliverList.builder(itemCount: texts.length, itemBuilder: (context, i) => FatwaTile(fatwa: texts[i])),
      ],
    ];
  }

  List<Widget> _videos() {
    final list = Repository.instance.videos;
    if (list.isEmpty) return [_wait(CupertinoIcons.play_rectangle, 'لا مقاطع بعد')];
    return [
      const SliverToBoxAdapter(child: SizedBox(height: 10)),
      SliverList.builder(
        itemCount: list.length,
        itemBuilder: (context, i) => Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 12), child: VideoCard(video: list[i])),
      ),
    ];
  }

  List<Widget> _paths(BuildContext context) {
    final repo = Repository.instance;
    final list = Cloud.instance.series;
    if (list.isEmpty) {
      return [_wait(CupertinoIcons.map, 'لم تُضف مسارات بعد.\nتظهر هنا مسارات لقراءة مقالات الشيخ مرتّبة، مع ما أنجزته من كل مسار.')];
    }
    final read = repo.everRead;
    return [
      const SliverToBoxAdapter(child: SizedBox(height: 10)),
      SliverList.builder(
        itemCount: list.length,
        itemBuilder: (context, i) {
          final s = list[i];
          final total = s.ids.where((id) => repo.findById(id) != null).length;
          final done = s.ids.where(read.contains).length;
          final part = total == 0 ? 0.0 : (done / total).clamp(0.0, 1.0);
          return ListCell(
            first: i == 0,
            last: i == list.length - 1,
            indent: 78,
            child: InkWell(
              onTap: () => pushPage<void>(context, SeriesScreen(seriesId: s.id)),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                child: Row(children: [
                  SeriesMark(CupertinoIcons.doc_text_fill, part: part),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(s.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontFamily: kUiFont, fontSize: 16, fontWeight: FontWeight.w700, height: 1.5, color: inkOf(context))),
                      Text(done >= total && total > 0 ? 'أتممت السلسلة ($total)' : 'أنجزت $done من $total',
                          style: TextStyle(fontFamily: kUiFont, color: mutedOf(context), fontSize: 13)),
                    ]),
                  ),
                  Icon(CupertinoIcons.chevron_left, size: 15, color: mutedOf(context).withValues(alpha: .5)),
                ]),
              ),
            ),
          );
        },
      ),
    ];
  }

  List<Widget> _channel(BuildContext context) {
    if (_recs.isEmpty) return [_wait(CupertinoIcons.mic, 'تُحمَّل تسجيلات القناة…')];
    return [
      SliverToBoxAdapter(child: GroupHead('${_recs.length} تسجيلاً', all: 'السلاسل والبحث', onAll: () => pushPage<void>(context, const AudioLibraryScreen()))),
      SliverList.builder(
        itemCount: _recs.length,
        itemBuilder: (context, i) {
          final r = _recs[i];
          return ListCell(
            first: i == 0,
            last: i == _recs.length - 1,
            indent: 66,
            child: InkWell(
              onTap: () => openRecording(context, r, list: _recs),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                child: Row(children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(shape: BoxShape.circle, gradient: toneGrad(context, alpha: isDark(context) ? .20 : .11)),
                    child: Icon(r.playable ? CupertinoIcons.play_fill : CupertinoIcons.paperplane_fill, size: 16, color: accentOf(context)),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(r.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontFamily: kUiFont, fontSize: 15.5, height: 1.45, fontWeight: FontWeight.w600, color: inkOf(context))),
                      Text([if (r.dur.isNotEmpty) r.dur, r.date].join(' · '),
                          style: TextStyle(fontFamily: kUiFont, fontSize: 12.5, color: mutedOf(context))),
                    ]),
                  ),
                ]),
              ),
            ),
          );
        },
      ),
    ];
  }
}

/// «المكتبة»: the books on their shelf, what the reader saved, and his own notebook.
class LibraryTab extends StatelessWidget {
  final ScrollController controller;
  const LibraryTab({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    final repo = Repository.instance;
    return Scaffold(
      body: ListenableBuilder(
        listenable: repo,
        builder: (context, _) {
          final books = repo.books;
          return CustomScrollView(controller: controller, slivers: [
            SliverToBoxAdapter(child: SizedBox(height: MediaQuery.paddingOf(context).top)),
            const SliverToBoxAdapter(child: PageHead(title: 'المكتبة')),
            SliverToBoxAdapter(
              child: GroupCard(children: [
                GroupTile(
                    icon: CupertinoIcons.bookmark_fill,
                    title: 'المحفوظات',
                    subtitle: 'ما حفظته، وما أجّلته للقراءة، ومجلداتك',
                    onTap: () => pushPage<void>(context, const FavoritesTab())),
                GroupTile(
                    icon: CupertinoIcons.pencil_outline,
                    title: 'دفتري',
                    subtitle: repo.myBenefits.isEmpty ? 'فوائد تقتبسها أو تكتبها بنفسك' : '${repo.myBenefits.length} فائدة في دفترك',
                    onTap: () => pushPage<void>(context, const MyBenefitsScreen())),
                GroupTile(
                    icon: CupertinoIcons.clock_fill,
                    title: 'علاماتي الصوتية',
                    subtitle: 'الدقائق التي حفظتها من الدروس',
                    onTap: () => pushPage<void>(context, const AudioMarksScreen())),
              ]),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                child: Sheet(
                  margin: EdgeInsets.zero,
                  padding: const EdgeInsets.fromLTRB(8, 15, 8, 12),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    QuickSign(CupertinoIcons.doc_text_fill, 'المقالات', const Color(0xFF30B0C7), () => pushPage<void>(context, const ArticlesScreen())),
                    QuickSign(CupertinoIcons.pencil_outline, 'القصائد', const Color(0xFFFF2D55),
                        () => pushPage<void>(context, const TextsScreen(title: 'القصائد', sections: ['القصائد']))),
                    QuickSign(CupertinoIcons.folder_fill, 'الوثائق', const Color(0xFF007AFF), () => pushPage<void>(context, const DocsScreen())),
                    QuickSign(CupertinoIcons.star_fill, 'كتب مختارة', const Color(0xFFFF9500), () => pushPage<void>(context, const RecommendedBooksScreen())),
                  ]),
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: GroupHead(books.isEmpty ? 'كتب الشيخ' : 'كتب الشيخ · ${books.length}', all: 'بحث وخطة قراءة', onAll: () => pushPage<void>(context, const BooksTab())),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 6, 20, 0),
              sliver: SliverLayoutBuilder(builder: (context, c) {
                final n = (c.crossAxisExtent / 125).floor().clamp(3, 8);
                final w = (c.crossAxisExtent - (n - 1) * 18) / n;
                return SliverGrid.builder(
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: n, crossAxisSpacing: 18, mainAxisSpacing: 18, mainAxisExtent: w * 1.42 + 52),
                  itemCount: books.length,
                  itemBuilder: (context, i) => Pulse(
                    low: .96,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => openBook(context, books[i]),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        BookFace(books[i], width: w),
                        const SizedBox(height: 10),
                        Text(books[i].title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            textScaler: TextScaler.noScaling,
                            style: TextStyle(fontFamily: kUiFont, fontSize: 13, height: 1.4, fontWeight: FontWeight.w700, color: inkOf(context))),
                      ]),
                    ),
                  ),
                );
              }),
            ),
            SliverToBoxAdapter(child: SizedBox(height: barRoom(context))),
          ]);
        },
      ),
    );
  }
}

/// The big card at the top of home: the sheikh's newest lesson.
class LatestLessonCard extends StatelessWidget {
  final List<Recording> recordings;
  const LatestLessonCard({super.key, required this.recordings});

  @override
  Widget build(BuildContext context) {
    final videos = Repository.instance.videos;
    final Video? v = videos.isEmpty ? null : videos.first;
    final Recording? r = v == null && recordings.isNotEmpty ? recordings.first : null;
    if (v == null && r == null) return const SizedBox.shrink();
    final title = v?.title ?? r!.title;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
      child: Material(
        borderRadius: BorderRadius.circular(24),
        clipBehavior: Clip.antiAlias,
        elevation: 3,
        child: Ink(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topRight,
              end: Alignment.bottomLeft,
              colors: [Color(0xFF4A3220), Color(0xFF8B5A27), Color(0xFF4A3220)],
            ),
          ),
          child: InkWell(
            onTap: () {
              if (v != null) {
                Navigator.of(context).push(MaterialPageRoute(builder: (_) => VideoPlayerScreen(video: v)));
              } else {
                openRecording(context, r!, list: recordings);
              }
            },
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                        color: kGold.withValues(alpha: .18),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: kGold.withValues(alpha: .7))),
                    child: Text(v != null ? 'آخر درس مرئي' : 'آخر درس صوتي',
                        style: const TextStyle(color: kGold, fontSize: 12.5, fontWeight: FontWeight.bold)),
                  ),
                ]),
                const SizedBox(height: 12),
                Text(title,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontFamily: kUiFont, color: Colors.white, fontSize: 19, height: 1.6, fontWeight: FontWeight.bold)),
                const SizedBox(height: 14),
                Row(children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: const BoxDecoration(color: kGold, shape: BoxShape.circle),
                    child: Icon(v != null ? Sf.play_arrow_rounded : Sf.headphones_rounded, color: Colors.black, size: 26),
                  ),
                  const SizedBox(width: 10),
                  Text(v != null ? 'شاهد الآن' : 'استمع الآن',
                      style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold)),
                ]),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// The chapters as a grid of squares.
class ChapterGrid extends StatelessWidget {
  const ChapterGrid({super.key});

  @override
  Widget build(BuildContext context) {
    final repo = Repository.instance;
    // Only the chapters that have something in them, in one row that slides.
    final chapters = [
      for (final c in repo.chapters)
        if (repo.countInChapter(c.id) > 0 || repo.newChapters.contains(c.id)) c
    ];
    if (chapters.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Padding(
          padding: EdgeInsetsDirectional.only(start: 16, bottom: 10),
          child: Text('الأبواب', style: TextStyle(fontFamily: kUiFont, fontSize: 18, fontWeight: FontWeight.bold)),
        ),
        SizedBox(
          height: 118,
          child: AutoRow(
          height: 118,
          step: 256,
          gap: 10,
          every: const Duration(milliseconds: 2600),
          itemCount: chapters.length,
          itemBuilder: (context, i) {
            final c = chapters[i];
            final fresh = repo.newChapters.contains(c.id);
            return SizedBox(
              width: 118,
              child: Material(
              color: Pal.card(context),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20), side: BorderSide(color: Pal.line(context))),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ChapterScreen(chapter: c))),
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Icon(chapterIcon(c.icon), color: kGoldChip, size: 30),
                    const SizedBox(height: 8),
                    Text(c.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 2),
                    Text(fresh ? 'جديد' : '${repo.countInChapter(c.id)}',
                        style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: fresh ? FontWeight.bold : FontWeight.normal,
                            color: fresh ? const Color(0xFFC62828) : Pal.muted(context))),
                  ]),
                ),
              ),
              ),
            );
          },
          ),
        ),
      ]),
    );
  }
}
