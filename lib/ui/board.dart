// The buttons of a page: what each opens, and how they stand together. The sheikh arranges them
// himself (lib/screens/design_screen.dart); the same faces are drawn there and here.
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart' hide Icon;
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../screens/account_screens.dart' show MostReadScreen;
import '../screens/accounts_screen.dart';
import '../screens/adhkar_screen.dart';
import '../screens/ask_screen.dart';
import '../screens/books_tab.dart';
import '../screens/channel_screen.dart';
import '../screens/content_screens.dart' show VideosScreen;
import '../screens/design_screen.dart';
import '../screens/favorites_tab.dart';
import '../screens/hijri_screen.dart';
import '../screens/lessons_search_screen.dart';
import '../screens/my_benefits.dart';
import '../screens/prayer_screen.dart';
import '../screens/quiz_screens.dart' show openQuiz;
import '../screens/quran_screen.dart';
import '../screens/reciters_screen.dart';
import '../screens/recommended_books.dart';
import '../screens/site_home.dart';
import '../screens/site_screens.dart';
import '../screens/tools_screens.dart' show LessonsScreen, lessonsVisible;
import '../screens/trusted_screens.dart';
import '../services/cloud.dart';
import '../services/design.dart';
import '../services/safe_prefs.dart';
import '../services/site_data.dart';
import '../theme.dart';
import 'cards.dart' show StatsScreen;
import 'kit.dart';
import 'sf.dart';

/// A button of the app: its own mark, name and colour, and what it opens.
class Kind {
  final IconData icon;
  final String name;
  final int color;
  final void Function(BuildContext) open;
  const Kind(this.icon, this.name, this.color, this.open);
}

void Function(BuildContext) _to(Widget Function() page) => (c) => pushPage<void>(c, page());

/// One list of the site by itself (the sermons apart from the lectures); its whole section while the list is not there yet.
void Function(BuildContext) _list(String key) => (c) {
      final l = SiteData.instance.listOf(key);
      pushPage<void>(c, l == null ? const AudioGroupScreen(group: 'الخطب والمحاضرات') : TrackListScreen(list: l, icon: key == 's6' ? Sf.mosque : CupertinoIcons.mic_fill));
    };

/// A page of the mushaf's tools, from any place in the app: what is chosen there opens in the mushaf.
void Function(BuildContext) _quran(Widget Function(QuranData q, int page) tool, {bool verse = false}) => (c) async {
      final nav = Navigator.of(c), q = await QuranData.load();
      final page = (await SharedPreferences.getInstance()).safeInt('quranPage') ?? 1;
      final v = await nav.push<int>(MaterialPageRoute(builder: (_) => tool(q, page < 1 ? 1 : page)));
      if (v != null) await nav.push(MaterialPageRoute<void>(builder: (_) => verse ? QuranScreen(openAt: v) : QuranScreen(page: v)));
    };

final Map<String, Kind> kinds = {
  'bio': Kind(CupertinoIcons.person_crop_circle_fill, 'الترجمة', 0xFF8E8E93, _to(() => const BioScreen())),
  'reads': Kind(CupertinoIcons.waveform, 'التلاوات', 0xFFAF52DE, _to(() => const AudioGroupScreen(group: 'التلاوات'))),
  'khutab': Kind(Sf.mosque, 'الخطب', 0xFF34C759, _list('s6')),
  'talks': Kind(CupertinoIcons.mic_fill, 'المحاضرات', 0xFF007AFF, _list('s7')),
  'replies': Kind(CupertinoIcons.shield_fill, 'الردود', 0xFFFF3B30, _to(() => const AudioGroupScreen(group: 'الردود'))),
  'articles': Kind(CupertinoIcons.doc_text_fill, 'المقالات', 0xFF30B0C7, _to(() => const ArticlesScreen())),
  'fatwas': Kind(CupertinoIcons.chat_bubble_2_fill, 'الفتاوى', 0xFFFF9500, _to(() => const TextsScreen(title: 'الفتاوى', sections: [newestAnswers, 'فقه العبادات', 'فقه المعاملات']))),
  'poems': Kind(CupertinoIcons.pencil_outline, 'القصائد', 0xFFFF2D55, _to(() => const TextsScreen(title: 'القصائد', sections: ['القصائد']))),
  'books': Kind(CupertinoIcons.book_fill, 'المؤلفات', 0xFF5856D6, _to(() => const BooksTab())),
  'docs': Kind(CupertinoIcons.folder_fill, 'الوثائق', 0xFF32ADE6, _to(() => const DocsScreen())),
  'videos': Kind(CupertinoIcons.play_rectangle_fill, 'المرئيات', 0xFFFFB300, _to(() => const VideosScreen())),
  'scholars': Kind(CupertinoIcons.person_2_fill, 'المشايخ', 0xFFA2845E, _to(() => const TrustedScholarsScreen())),
  'asklessons': Kind(CupertinoIcons.lightbulb_fill, 'اسأل الدروس', 0xFFFF9500, _to(() => const LessonsSearchScreen())),
  'quiz': Kind(CupertinoIcons.checkmark_seal_fill, 'اختبر علمك', 0xFF34C759, (c) => openQuiz(c)),
  'timetable': Kind(CupertinoIcons.calendar_today, 'الجدول', 0xFFFF6B4A, _to(() => const LessonsScreen())),
  'mostread': Kind(CupertinoIcons.chart_bar_fill, 'الأكثر قراءة', 0xFFAF52DE, _to(() => const MostReadScreen())),
  'downloads': Kind(CupertinoIcons.cloud_download_fill, 'ما نزّلته', 0xFF32ADE6, _to(() => const StorageScreen())),
  'picked': Kind(CupertinoIcons.star_fill, 'كتب مختارة', 0xFFFF9500, _to(() => const RecommendedBooksScreen())),
  'reciters': Kind(CupertinoIcons.person_crop_circle_fill, 'القرّاء', 0xFFAF52DE, _to(() => const RecitersScreen())),
  'hifz': Kind(CupertinoIcons.checkmark_seal_fill, 'حفظي', 0xFF34C759, _quran((q, p) => HifzScreen(q: q, current: p))),
  'marks': Kind(CupertinoIcons.bookmark_fill, 'العلامات', 0xFFFF9500, _quran((q, p) => QuranMarksScreen(q: q), verse: true)),
  'tafsir': Kind(CupertinoIcons.book_fill, 'التفسير', 0xFF007AFF, _quran((q, p) => PageTafsirScreen(q: q, page: p))),
  'lessons': Kind(CupertinoIcons.mic_fill, 'الدروس', 0xFF007AFF, _to(() => const SiteLessonsScreen())),
  'ask': Kind(CupertinoIcons.question_circle_fill, 'اسأل الشيخ', 0xFFFFB300, _to(() => const AskScreen())),
  'mushaf': Kind(CupertinoIcons.book_fill, 'المصحف', 0xFF34C759, _to(() => const QuranScreen())),
  'adhkar': Kind(CupertinoIcons.leaf_arrow_circlepath, 'الأذكار', 0xFF34C759, _to(() => const AdhkarScreen())),
  'prayer': Kind(CupertinoIcons.clock_fill, 'الصلاة', 0xFF5856D6, (c) => openPrayer(c)),
  'hijri': Kind(CupertinoIcons.calendar, 'الهجري', 0xFFAF52DE, _to(() => const HijriScreen())),
  'stats': Kind(CupertinoIcons.chart_bar_fill, 'الإحصائيات', 0xFFFF9500, _to(() => const StatsScreen())),
  'saved': Kind(CupertinoIcons.bookmark_fill, 'المحفوظات', 0xFF30B0C7, _to(() => const FavoritesTab())),
  'notebook': Kind(CupertinoIcons.pencil_outline, 'دفتري', 0xFFA2845E, _to(() => const MyBenefitsScreen())),
  'channel': Kind(CupertinoIcons.paperplane_fill, 'القناة', 0xFF32ADE6, _to(() => const ChannelScreen())),
  'accounts': Kind(CupertinoIcons.speaker_2_fill, 'قنوات أنصح بها', 0xFF8E8E93, _to(() => const AccountsScreen())),
};

/// The marks he may give a button in place of its own.
final Map<String, IconData> marks = {
  'mosque': Sf.mosque, 'book': CupertinoIcons.book_fill, 'mic': CupertinoIcons.mic_fill, 'wave': CupertinoIcons.waveform, 'ear': CupertinoIcons.headphones, //
  'sound': CupertinoIcons.speaker_2_fill, 'video': CupertinoIcons.play_rectangle_fill, 'air': CupertinoIcons.dot_radiowaves_left_right, 'text': CupertinoIcons.doc_text_fill, //
  'pen': CupertinoIcons.pencil_outline, 'folder': CupertinoIcons.folder_fill, 'mark': CupertinoIcons.bookmark_fill, 'star': CupertinoIcons.star_fill, //
  'lamp': CupertinoIcons.lightbulb_fill, 'shield': CupertinoIcons.shield_fill, 'talk': CupertinoIcons.chat_bubble_2_fill, 'q': CupertinoIcons.question_circle_fill, //
  'ok': CupertinoIcons.checkmark_seal_fill, 'leaf': CupertinoIcons.leaf_arrow_circlepath, 'moon': CupertinoIcons.moon_fill, 'sun': CupertinoIcons.sun_max_fill, //
  'clock': CupertinoIcons.clock_fill, 'day': CupertinoIcons.calendar, 'bell': CupertinoIcons.bell_fill, 'chart': CupertinoIcons.chart_bar_fill, //
  'send': CupertinoIcons.paperplane_fill, 'link': CupertinoIcons.link, 'globe': CupertinoIcons.globe, 'home': CupertinoIcons.house_fill, 'grid': CupertinoIcons.square_grid_2x2_fill,
};

Color colorOf(Btn b) => Color(b.color ?? kinds[b.id]!.color);
IconData markOf(Btn b) => marks[b.icon] ?? kinds[b.id]!.icon;
String nameOf(Btn b) => b.name.isNotEmpty ? b.name : kinds[b.id]!.name;

/// Some buttons are there only at their time (the timetable, when there is one).
bool shownNow(String id) => id != 'timetable' || lessonsVisible() || Cloud.instance.isAdmin;

LinearGradient _face(Btn b) {
  final c = colorOf(b);
  return b.color2 != null
      ? LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft, colors: [c, Color(b.color2!)])
      : LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color.lerp(c, Colors.white, .22)!.withValues(alpha: .90), c.withValues(alpha: .80)]);
}

/// White on a deep colour, near-black on a light one, so that the name is always read.
Color _inkOn(Btn b) {
  final c = colorOf(b), m = b.color2 == null ? c : Color.lerp(c, Color(b.color2!), .5)!;
  return m.computeLuminance() > .62 ? const Color(0xFF1C1C1E) : Colors.white;
}

/// The look of one button. [icon] is how large its mark is when it is small.
class BtnFace extends StatelessWidget {
  final Btn b;
  final double icon;
  final String? name;
  const BtnFace(this.b, {super.key, this.icon = 54, this.name});

  Widget _ring(Widget child, double radius) => !b.line
      ? child
      : Container(
          padding: const EdgeInsets.all(2.5),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(radius + 4), border: Border.all(color: colorOf(b), width: 1.8)),
          child: child,
        );

  @override
  Widget build(BuildContext context) {
    final said = name ?? nameOf(b), ink = _inkOn(b), mark = markOf(b);
    if (b.size == BtnSize.small) {
      final side = b.line ? icon - 9 : icon, r = b.round ? side / 2 : side * .27;
      return Column(mainAxisSize: MainAxisSize.min, children: [
        _ring(
            Container(
              width: side,
              height: side,
              decoration: BoxDecoration(gradient: _face(b), borderRadius: BorderRadius.circular(r), border: Border.all(color: Colors.white.withValues(alpha: .28), width: .8)),
              child: Icon(mark, color: ink, size: side * .58),
            ),
            r),
        const SizedBox(height: 7),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 3),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(said,
                maxLines: 1,
                textScaler: TextScaler.noScaling,
                style: TextStyle(fontFamily: kUiFont, fontSize: 12.8, fontWeight: FontWeight.w600, height: 1.4, color: inkOf(context))),
          ),
        ),
      ]);
    }
    final big = b.size == BtnSize.big, r = b.round ? 44.0 : 20.0;
    final word = Text(said,
        maxLines: 1,
        textScaler: TextScaler.noScaling,
        style: TextStyle(fontFamily: kUiFont, fontSize: big ? 19 : 16.5, fontWeight: FontWeight.w700, height: 1.4, color: ink));
    return Padding(
      padding: const EdgeInsets.fromLTRB(5, 2, 5, 12),
      child: _ring(
          Container(
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(gradient: _face(b), borderRadius: BorderRadius.circular(r), border: Border.all(color: Colors.white.withValues(alpha: .28), width: .8)),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: big
                  ? Column(mainAxisSize: MainAxisSize.min, children: [Icon(mark, color: ink, size: 50), const SizedBox(height: 9), word])
                  : Row(mainAxisSize: MainAxisSize.min, children: [Icon(mark, color: ink, size: 27), const SizedBox(width: 10), word]),
            ),
          ),
          r),
    );
  }
}

/// How many columns the buttons of a page stand in.
int boardCols(List<Btn> items, double width, {bool home = false}) {
  if (home && width > 860) return 6;
  final small = items.every((b) => b.size == BtnSize.small);
  return !home && small && items.length >= 3 && items.length <= 5 ? items.length : 4;
}

/// The buttons of [page] as they stand for everyone. [over]: what the page itself says of a button of its own.
class Board extends StatelessWidget {
  final String page;
  final EdgeInsets margin;
  final Map<String, (String?, VoidCallback)> over;
  const Board(this.page, {super.key, this.margin = const EdgeInsets.fromLTRB(16, 14, 16, 0), this.over = const {}});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([Design.I, Cloud.instance]),
        builder: (context, _) {
          final items = [for (final b in Design.I.plan.boards[page]!) if (shownNow(b.id)) b];
          if (items.isEmpty) return const SizedBox.shrink();
          final home = page == 'home';
          return Sheet(
            margin: margin,
            padding: EdgeInsets.fromLTRB(6, home ? 16 : 15, 6, home ? 8 : 4),
            child: BoardGrid(
              items: items,
              home: home,
              builder: (context, i, icon) => Pulse(
                low: .92,
                child: InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: () {
                    HapticFeedback.selectionClick();
                    final o = over[items[i].id];
                    o != null ? o.$2() : kinds[items[i].id]!.open(context);
                  },
                  // the sheikh's long press takes him to arranging them
                  onLongPress: !Design.canEdit ? null : () => pushPage<void>(context, DesignScreen(page: page)),
                  child: BtnFace(items[i], icon: icon, name: items[i].name.isEmpty ? over[items[i].id]?.$1 : null),
                ),
              ),
            ),
          );
        },
      );
}

/// The places of the buttons, sliding to their new ones when they change.
class BoardGrid extends StatelessWidget {
  final List<Btn> items;
  final bool home;
  final Widget Function(BuildContext, int, double icon) builder;

  /// Told where each one stands, for the one who arranges them.
  final void Function(List<Rect>)? placed;
  const BoardGrid({super.key, required this.items, required this.builder, this.home = false, this.placed});

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final cols = boardCols(items, c.maxWidth, home: home), icon = home ? 54.0 : 46.0;
        final (at, rows) = packButtons(items, cols);
        final w = c.maxWidth / cols, h = icon + 38;
        // right to left: the first column is at the right
        final rects = [for (final p in at) Rect.fromLTWH(c.maxWidth - (p.$1 + p.$3) * w, p.$2 * h, p.$3 * w, p.$4 * h)];
        placed?.call(rects);
        return SizedBox(
          height: rows * h,
          child: Stack(clipBehavior: Clip.none, children: [
            for (var i = 0; i < items.length; i++)
              AnimatedPositioned.fromRect(
                key: ValueKey(items[i].id),
                rect: rects[i],
                duration: placed == null ? Duration.zero : const Duration(milliseconds: 260),
                curve: Curves.easeOutCubic,
                child: builder(context, i, icon),
              ),
          ]),
        );
      });
}
