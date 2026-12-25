import 'benefit_card.dart';
import 'sections.dart';
import 'site_screens.dart';
import 'site_home.dart';
import 'ask_screen.dart';
import 'quiz_screens.dart';
import '../widgets/announcement.dart';
import '../widgets/sky_card.dart';
import '../widgets/auto_row.dart';
import 'prayer_screen.dart';
import 'tools_screens.dart';
import 'profile_screen.dart';
import 'compose_screen.dart';
import 'latest_screen.dart';
import 'hijri_screen.dart' show HijriScreen;
import 'live_tab.dart';
import 'more_tab.dart' show NotificationsScreen;
import '../services/audio_center.dart';
import '../services/live.dart';
import '../ui/cards.dart';
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/cupertino.dart' show CupertinoIcons;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart' hide Icon;
import 'package:url_launcher/url_launcher.dart';

import '../config.dart';
import '../services/update_check.dart';
import '../services/fresh_posts.dart';
import '../services/live_feed.dart';
import '../services/site_data.dart';

import '../data/hijri.dart';
import '../data/models.dart';
import '../data/repository.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/source_book.dart';
import '../services/cloud.dart';
import 'channel_screen.dart';
import 'content_screens.dart';
import 'chapter_screen.dart';
import 'audio_library.dart';
import 'trusted_screens.dart';
import 'quran_screen.dart';
import 'adhkar_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/safe_prefs.dart';
import '../ui/kit.dart' hide kTones;
import '../ui/sf.dart';
import 'feed_card.dart';

class HomeTab extends StatefulWidget {
  final VoidCallback onOpenSearch;
  final ScrollController controller;

  /// Opens another place of the bar («quran», «lessons»…).
  final ValueChanged<String> onOpen;

  const HomeTab({super.key, required this.controller, required this.onOpenSearch, required this.onOpen});

  @override
  State<HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends State<HomeTab> {
  List<Object> _feed = [];
  int _feedKey = -1;
  List<Recording> _recs = [];
  ScrollController get _home => widget.controller;
  bool _showTop = false;

  /// The long list under the sections: articles and answers, recordings, books and videos mixed, in an
  /// order that changes each day. When all was seen it begins again in a new order, so going down the
  /// page never comes to an end.
  Object _feedAt(Repository repo, int i) {
    final base = _feedBase(repo);
    if (base.isEmpty) return 0;
    final round = i ~/ base.length;
    if (round == 0) return base[i];
    if (_round != round) {
      _round = round;
      _again = [...base]..shuffle(math.Random(round * 977 + _day));
    }
    return _again[i % base.length];
  }

  int _round = 0;
  List<Object> _again = const [];
  int get _day => DateTime.now().difference(DateTime(2024)).inDays;

  List<Object> _feedBase(Repository repo) {
    final key = Object.hash(repo.fatwas.length, repo.books.length, _recs.length, _tracks.length, repo.videos.length);
    if (key == _feedKey) return _feed;
    _feedKey = key;
    _round = 0;
    final day = _day;
    final texts = [...repo.fatwas]..shuffle(math.Random(day));
    final books = [...repo.books]..shuffle(math.Random(day + 1));
    final sounds = <Object>[..._tracks, ..._recs]..shuffle(math.Random(day + 7));
    final videos = [...repo.videos]..shuffle(math.Random(day + 3));
    final out = <Object>[];
    var t = 0, b = 0, a = 0, v = 0;
    // a calm measure: two to read, one to hear, and a book or a video now and then
    for (var i = 0; t < texts.length || a < sounds.length; i++) {
      final k = i % 7;
      if (k == 2 || k == 5) {
        if (a < sounds.length) out.add(sounds[a++]);
      } else if (k == 6) {
        if ((i ~/ 7).isEven && v < videos.length) {
          out.add(videos[v++]);
        } else if (b < books.length) {
          out.add(books[b++]);
        }
      } else if (t < texts.length) {
        out.add(texts[t++]);
      } else if (a < sounds.length) {
        out.add(sounds[a++]);
      }
    }
    return _feed = out;
  }

  /// The newest of the sermons, lectures and lessons of the site, for the long list.
  Future<void> _bringTracks() async {
    final site = SiteData.instance;
    if (_tracksAsked || site.audio.isEmpty) return;
    _tracksAsked = true;
    final out = <FeedTrack>[];
    for (final key in const ['s6', 's7', 's16', 's1']) {
      final l = site.listOf(key);
      if (l == null) continue;
      try {
        final t = await site.tracks(key);
        final at = [for (var i = 0; i < t.length; i++) i]..shuffle(math.Random(_day + key.hashCode));
        out.addAll([for (final i in at.take(40)) FeedTrack(l, t, i)]);
      } catch (_) {}
    }
    if (mounted) setState(() => _tracks = out);
  }

  bool _tracksAsked = false;
  List<FeedTrack> _tracks = const [];

  DateTime? _updateAt;

  @override
  void initState() {
    super.initState();
    _home.addListener(_onHome);
    SiteData.instance.addListener(_bringTracks);
    Future.delayed(const Duration(milliseconds: 1500), _bringTracks);
    Recordings.load().then((l) {
      if (mounted) setState(() => _recs = l);
    }).catchError((_) {});
    updatePublishedAt().then((v) {
      if (mounted && v != null) setState(() => _updateAt = v);
    });
  }

  void _onHome() {
    if (!_home.hasClients) return;
    final far = _home.offset > 1400;
    if (far != _showTop) setState(() => _showTop = far);
  }

  @override
  void dispose() {
    _home.removeListener(_onHome);
    SiteData.instance.removeListener(_bringTracks);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final onOpenSearch = widget.onOpenSearch;
    final repo = Repository.instance;
    return ListenableBuilder(
      listenable: repo,
      builder: (context, _) => Stack(
        children: [
      RefreshIndicator(
        onRefresh: () async {
          await loadFreshPosts();
          await LiveFeed.refresh(force: true);
          await Future<void>.delayed(const Duration(milliseconds: 400));
        },
        child: CustomScrollView(
        controller: _home,
        physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
        cacheExtent: 900,
        slivers: [
          SliverToBoxAdapter(child: _Header(onOpenSearch: onOpenSearch)),
          const SliverToBoxAdapter(child: HomeAnnouncement(place: 'top')),
          SliverToBoxAdapter(
            child: ListenableBuilder(
              listenable: Listenable.merge([Cloud.instance, AudioCenter.instance]),
              builder: (context, _) => Column(children: [
                if (Cloud.instance.liveOn)
                  const LiveNowCard(margin: EdgeInsets.fromLTRB(16, 14, 16, 0))
                else if (Cloud.instance.liveNext case final n?)
                  SoftCard(
                    margin: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                    tint: toneLive,
                    onTap: () => widget.onOpen('live'),
                    child: CardHead(
                        icon: CupertinoIcons.dot_radiowaves_left_right,
                        color: rowTint(context, CupertinoIcons.dot_radiowaves_left_right),
                        title: n.$1.isEmpty ? 'بث الشيخ القادم' : n.$1,
                        line: 'بث مباشر · ${liveDay(n.$2)} ${liveHour(n.$2)}'),
                  ),
              ]),
            ),
          ),
          // «مفتاح العلوم» stands at the head of the page: its first three levels, and the way to the rest.
          const SliverToBoxAdapter(child: MutunHead()),
          const SliverToBoxAdapter(child: FridayKhutbaCard()),
          const SliverToBoxAdapter(child: ContinueListeningCard()),
          // The sections of the sheikh's site, in its own order.
          const SliverToBoxAdapter(child: SiteSectionsGrid()),
          // The large cards of the day: adhkar and mushaf, the coming season and the question to the sheikh.
          SliverToBoxAdapter(child: _Doors(onOpen: widget.onOpen)),
          SliverToBoxAdapter(child: PrayerCard(onTap: () => openPrayer(context))),
          SliverToBoxAdapter(
              child: ListenableBuilder(
                  listenable: Listenable.merge([Cloud.instance, AudioCenter.instance]),
                  builder: (context, _) => Live.radioOn ? const RadioCard() : const SizedBox.shrink())),
          const SliverToBoxAdapter(child: StatCards()),
          const SliverToBoxAdapter(child: _DailyVerse()),
          if (_updateAt != null)
            SliverToBoxAdapter(
              child: _Banner(
                icon: Sf.system_update,
                title: 'يوجد تحديث جديد للتطبيق',
                subtitle: 'اضغط لتحميل النسخة الجديدة',
                note: 'صدر ${updateTimeText(_updateAt!)}',
                url: AppConfig.apkUrl,
              ),
            ),
          // Then «جديد …», row after row, as the site's home page has them.
          const SliverToBoxAdapter(child: NewAudioRow(listKey: 's1', title: 'جديد التلاوات', group: 'التلاوات')),
          const SliverToBoxAdapter(
              child: NewAudioRow(listKey: 's6', title: 'جديد الخطب', group: 'الخطب والمحاضرات', big: true)),
          const SliverToBoxAdapter(
              child: NewAudioRow(listKey: 's7', title: 'جديد المحاضرات', group: 'الخطب والمحاضرات', big: true)),
          const SliverToBoxAdapter(
              child: NewAudioRow(listKey: 's16', title: 'جديد الردود', group: 'الردود', big: true)),
          const SliverToBoxAdapter(child: LessonFieldsRow()),
          SliverToBoxAdapter(
            child: TextsRow(
                title: 'المقالات والتنبيهات',
                items: [...siteTexts(const ['المقالات العامة', 'التنبيهات']), ...channelTexts().take(6)],
                more: const ArticlesScreen()),
          ),
          SliverToBoxAdapter(
            child: TextsRow(
                title: 'القصائد الشعرية',
                items: siteTexts(const ['القصائد']),
                poem: true,
                more: const TextsScreen(title: 'القصائد', sections: ['القصائد'])),
          ),
          SliverToBoxAdapter(
            child: TextsRow(
                title: 'جديد الفتاوى',
                items: siteTexts(const ['فقه العبادات', 'فقه المعاملات']),
                more: const TextsScreen(title: 'الفتاوى', sections: ['فقه العبادات', 'فقه المعاملات'])),
          ),
          const SliverToBoxAdapter(child: NewBooksRow()),
          if (repo.videos.isEmpty)
            SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const _SectionTitle('المرئيات'),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
                    child: Card(
                      margin: EdgeInsets.zero,
                      child: ListTile(
                        leading: const Icon(Sf.play_circle_fill, color: Colors.red, size: 34),
                        title: const Text('مقاطع الشيخ المرئية'),
                        subtitle: const Text('افتح قناة الشيخ في يوتيوب'),
                        trailing: const Icon(Sf.chevron_left),
                        onTap: () => Navigator.of(context)
                            .push(MaterialPageRoute(builder: (_) => const VideosScreen())),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          if (repo.videos.isNotEmpty) ...[
            SliverToBoxAdapter(
              child: _SectionTitle('أحدث المرئيات',
                  action: 'الكل',
                  onAction: () => Navigator.of(context)
                      .push(MaterialPageRoute(builder: (_) => const VideosScreen()))),
            ),
            SliverToBoxAdapter(
              child: _VideoStrip(videos: repo.videos.take(8).toList()),
            ),
          ],
          const SliverToBoxAdapter(child: HomeAnnouncement(place: 'bottom')),

          if (kIsWeb)
            const SliverToBoxAdapter(
              child: _Banner(
                icon: Sf.android,
                title: 'حمّل تطبيق «سلمان العماد»',
                color: Color(0xFFB3261E),
                subtitle: 'من جوجل بلاي — يعمل دون إنترنت',
                url: AppConfig.apkUrl,
              ),
            ),
          // The long list, which goes on as long as the reader goes down.
          if (_feedBase(repo).isNotEmpty) ...[
            const SliverToBoxAdapter(child: GroupHead('لك من علم الشيخ')),
            SliverList(
              delegate: SliverChildBuilderDelegate(
                (context, i) => FeedCard(item: _feedAt(repo, i)),
                addAutomaticKeepAlives: false,
              ),
            ),
          ] else
            const SliverToBoxAdapter(child: SizedBox(height: 150)),
        ],
        ),
      ),
          // The sheikh's «+», on the other side from the «back to top» arrow.
          PositionedDirectional(bottom: 96 + MediaQuery.paddingOf(context).bottom, end: 16, child: const ComposeFab()),
          // Back to the top, once the reader has gone far down.
          if (_showTop)
            PositionedDirectional(
              top: MediaQuery.paddingOf(context).top + 8,
              start: 16,
              child: GlassButton(
                CupertinoIcons.chevron_up,
                size: 42,
                tip: 'إلى الأعلى',
                onTap: () => _home.offset > 12000
                    ? _home.jumpTo(0)
                    : _home.animateTo(0, duration: const Duration(milliseconds: 600), curve: Curves.easeOutCubic),
              ),
            ),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  final VoidCallback onOpenSearch;
  const _Header({required this.onOpenSearch});

  @override
  Widget build(BuildContext context) {
    final repo = Repository.instance;
    final dark = isDark(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(16, MediaQuery.paddingOf(context).top + 12, 16, 0),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Container(
            decoration: BoxDecoration(
                shape: BoxShape.circle,
                boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: dark ? .4 : .12), blurRadius: 12, offset: const Offset(0, 4))]),
            child: const ClipOval(child: AppLogo(size: 52)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              ToneShade(
                child: Text('سلمان العماد',
                    maxLines: 1,
                    style: TextStyle(fontFamily: kUiFont, color: accentOf(context), fontSize: 25, height: 1.35, fontWeight: FontWeight.w800)),
              ),
              Text('التطبيق الرسمي للشيخ',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontFamily: kUiFont, color: mutedOf(context), fontSize: 12.8, height: 1.4)),
            ]),
          ),
          const SizedBox(width: 8),
          GlassButton(dark ? CupertinoIcons.sun_max_fill : CupertinoIcons.moon_fill,
              size: 44, tip: dark ? 'الوضع الفاتح' : 'الوضع الداكن', onTap: () => repo.setThemeMode(dark ? ThemeMode.light : ThemeMode.dark)),
          const SizedBox(width: 8),
          GlassButton(CupertinoIcons.bell_fill, size: 44, tip: 'الإشعارات', onTap: () => pushPage<void>(context, const NotificationsScreen())),
        ]),
        const SizedBox(height: 16),
        Pulse(
          low: .98,
          child: Material(
            color: Pal.card(context),
            borderRadius: BorderRadius.circular(26),
            child: InkWell(
              borderRadius: BorderRadius.circular(26),
              onTap: onOpenSearch,
              child: SizedBox(
                height: 52,
                child: Row(children: [
                  const SizedBox(width: 18),
                  Icon(CupertinoIcons.search, size: 21, color: accentOf(context)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text('ابحث في دروس الشيخ وأجوبته وكتبه',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontFamily: kUiFont, color: mutedOf(context), fontSize: 15.5)),
                  ),
                ]),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

/// Announcement and series (from the online database).
class _CloudSections extends StatelessWidget {
  const _CloudSections();

  @override
  Widget build(BuildContext context) {
    final cloud = Cloud.instance;
    return ListenableBuilder(
      listenable: cloud,
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const HomeAnnouncement(place: 'middle'),
          if (cloud.pinned.isNotEmpty) ...[
            const _SectionTitle('أجوبة مختارة'),
            for (final id in cloud.pinned.take(6))
              if (Repository.instance.findById(id) case final f?) FatwaTile(fatwa: f),
          ],
          if (cloud.tracks.isNotEmpty) ...[
            const _SectionTitle('مسارات التعلّم'),
            SizedBox(
              height: 96,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                itemCount: cloud.tracks.length,
                separatorBuilder: (_, __) => const SizedBox(width: 10),
                itemBuilder: (context, i) {
                  final s = cloud.tracks[i];
                  return SizedBox(
                    width: 190,
                    child: Card(
                      margin: EdgeInsets.zero,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(18),
                        onTap: () => Navigator.of(context).push(
                            MaterialPageRoute(builder: (_) => SeriesScreen(seriesId: s.id))),
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Row(children: [
                                const Icon(Sf.route_outlined, color: kGold, size: 20),
                                const SizedBox(width: 6),
                                Text('${s.ids.where(Repository.instance.everRead.contains).length} من ${s.ids.length}', style: const TextStyle(color: Colors.grey, fontSize: 12)),
                              ]),
                              const SizedBox(height: 6),
                              Text(s.title,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontWeight: FontWeight.bold)),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
          if (cloud.plainSeries.isNotEmpty) ...[
            const _SectionTitle('سلاسل الأجوبة'),
            SizedBox(
              height: 96,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                itemCount: cloud.plainSeries.length,
                separatorBuilder: (_, __) => const SizedBox(width: 10),
                itemBuilder: (context, i) {
                  final s = cloud.plainSeries[i];
                  return SizedBox(
                    width: 190,
                    child: Card(
                      margin: EdgeInsets.zero,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(18),
                        onTap: () => Navigator.of(context).push(
                            MaterialPageRoute(builder: (_) => SeriesScreen(seriesId: s.id))),
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Row(children: [
                                const Icon(Sf.collections_bookmark_outlined, color: kGold, size: 20),
                                const SizedBox(width: 6),
                                Text('${s.ids.length} جواب', style: const TextStyle(color: Colors.grey, fontSize: 12)),
                              ]),
                              const SizedBox(height: 6),
                              Text(s.title,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontWeight: FontWeight.bold)),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ContinueReading extends StatelessWidget {
  final Book book;
  const _ContinueReading({required this.book});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
        child: Card(
          margin: EdgeInsets.zero,
          child: ListTile(
            leading: const Icon(Sf.auto_stories, color: kGold, size: 30),
            title: const Text('أكمل القراءة', style: TextStyle(fontWeight: FontWeight.bold)),
            subtitle: Text(book.title, maxLines: 1, overflow: TextOverflow.ellipsis),
            trailing: const Icon(Sf.chevron_left),
            onTap: () => openBook(context, book),
          ),
        ),
      );
}

class _FatwaOfDay extends StatelessWidget {
  final Fatwa fatwa;
  const _FatwaOfDay({required this.fatwa});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 14, 12, 0),
      child: Material(
        color: kGold.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => openFatwa(context, fatwa),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Sf.wb_sunny_outlined, color: kGold, size: 20),
                    SizedBox(width: 6),
                    Text('جواب اليوم',
                        style: TextStyle(color: kGoldChip, fontWeight: FontWeight.bold)),
                  ],
                ),
                const SizedBox(height: 8),
                Text(fatwa.title,
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold, height: 1.5)),
                const SizedBox(height: 6),
                const Text('اضغط لقراءة الجواب', style: TextStyle(color: Colors.grey)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Banner extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final String url;
  final String? note;
  final Color? color;
  const _Banner(
      {required this.icon, required this.title, required this.subtitle, required this.url, this.note, this.color});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
      child: Card(
        color: color ?? brandColor(context),
        child: ListTile(
          leading: Icon(icon, color: color == null ? kGold : Colors.white, size: 30),
          title: Text(title,
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(subtitle, style: const TextStyle(color: Colors.white70)),
              if (note != null)
                Text(note!, style: const TextStyle(color: Colors.white60, fontSize: 12)),
            ],
          ),
          trailing: Icon(Sf.download, color: color == null ? kGold : Colors.white),
          onTap: () => openUrl(context, url),
        ),
      ),
    );
  }
}

/// A heading for a group of sections, with a gold bar.
class _GroupTitle extends StatelessWidget {
  final String text;
  final IconData icon;
  const _GroupTitle(this.text, this.icon);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 30, 16, 2),
        child: Row(
          children: [
            Container(width: 5, height: 26, decoration: BoxDecoration(color: kGold, borderRadius: BorderRadius.circular(3))),
            const SizedBox(width: 10),
            Icon(icon, color: kGold, size: 22),
            const SizedBox(width: 8),
            Text(text, style: const TextStyle(fontFamily: 'Tajawal', fontSize: 21, fontWeight: FontWeight.bold)),
            const SizedBox(width: 12),
            const Expanded(child: Divider()),
          ],
        ),
      );
}

/// «آخر ما قرأت»: the last answer, book and mushaf page, each one tap away.
class _Resume extends StatefulWidget {
  const _Resume();

  @override
  State<_Resume> createState() => _ResumeState();
}

class _ResumeState extends State<_Resume> {
  int? _page;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) {
      if (mounted) setState(() => _page = p.safeInt('quranPage'));
    });
  }

  @override
  Widget build(BuildContext context) {
    final repo = Repository.instance;
    final f = repo.lastFatwaId.isEmpty ? null : repo.findById(repo.lastFatwaId);
    final book = kIsWeb ? null : repo.lastBook;
    if (f == null && book == null && _page == null) return const SizedBox.shrink();
    Widget chip(IconData icon, String text, VoidCallback onTap) => Padding(
          padding: const EdgeInsetsDirectional.only(end: 8),
          child: ActionChip(
            avatar: Icon(icon, size: 18, color: kGoldChip),
            label: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 190),
              child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
            onPressed: onTap,
          ),
        );
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: SizedBox(
        height: 44,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          children: [
            const Center(
              child: Padding(
                padding: EdgeInsetsDirectional.only(end: 8),
                child: Text('أكمل:', style: TextStyle(fontWeight: FontWeight.bold)),
              ),
            ),
            if (f != null) chip(Sf.article_outlined, withoutSymbols(f.title), () => openFatwa(context, f)),
            if (_page != null)
              chip(Sf.auto_stories_outlined, 'المصحف · صفحة $_page',
                  () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const QuranScreen()))),
            if (book != null)
              chip(Sf.menu_book_outlined, withoutSymbols(book.title),
                  () => openBook(context, book)),
          ],
        ),
      ),
    );
  }
}

/// «آية اليوم»: one verse a day from the bundled mushaf; opens its page.
/// Four large cards, two by two.
class _Doors extends StatelessWidget {
  final ValueChanged<String> onOpen;
  const _Doors({required this.onOpen});
  @override
  Widget build(BuildContext context) {
    final h = DateTime.now().hour, night = h >= 15 || h < 3;
    final coming = HijriScreen.coming(), now = Hijri.from(DateTime.now());
    final first = coming.isEmpty ? null : coming.first, next = coming.length > 1 ? coming[1] : null;
    final name = first == null ? 'التقويم' : first.$1.replaceFirst('أول رمضان', 'رمضان').replaceFirst('شهر ', '');
    String days(int n) => n == 1 ? 'يوم' : (n == 2 ? 'يومان' : (n <= 10 ? '$n أيام' : '$n يومًا'));
    return Column(children: [
      doorPair(
        Door(
          title: 'الأذكار',
          line: h >= 21 || h < 3 ? 'اقرأ أذكار النوم' : (night ? 'اقرأ أذكار المساء' : 'اقرأ أذكار الصباح'),
          note: 'حصن المسلم كاملًا وعدّاد التسبيح',
          tone: night ? toneNight : toneAdhkar,
          art: AdhkarArt(night: night),
          onTap: () => pushPage<void>(context, const AdhkarScreen()),
        ),
        FutureBuilder<SharedPreferences>(
          future: SharedPreferences.getInstance(),
          builder: (context, snap) {
            final page = snap.data?.safeInt('quranPage') ?? 0;
            final ink = isDark(context) ? Color.lerp(toneQuran, Colors.white, .5)! : toneQuran;
            return Door(
              title: 'المصحف',
              line: page < 1 ? 'ابدأ القراءة' : 'أكمل من صفحة $page',
              note: 'مصحف المدينة برواية حفص، بلا إنترنت',
              tone: toneQuran,
              art: RingArt(value: page / 604, color: ink, child: Icon(CupertinoIcons.book_fill, size: 27, color: ink)),
              onTap: () => pushPage<void>(context, const QuranScreen()),
            );
          },
        ),
      ),
      doorPair(
        Door(
          title: name,
          line: first == null ? '' : (first.$3 == 0 ? 'اليوم' : 'بقي ${days(first.$3)}'),
          note: '${now.day} ${Hijri.months[(now.month - 1).clamp(0, 11)]} ${now.year} هـ${next == null ? '' : '\nثم ${next.$1} ${HijriScreen.left(next.$3)}'}',
          tone: toneSeason,
          art: TwoOrbs(
            front: Orb(null, toneSeason,
                size: 58,
                child: Text('${first?.$3 ?? now.day}', style: const TextStyle(fontFamily: kUiFont, color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800, height: 1.2))),
            back: const Orb(CupertinoIcons.moon_fill, toneAdhkar, size: 44),
          ),
          onTap: () => pushPage<void>(context, const HijriScreen()),
        ),
        ListenableBuilder(
          listenable: Cloud.instance,
          builder: (context, _) {
            final n = Cloud.instance.unseenReplies;
            return Door(
              title: 'اسأل الشيخ',
              line: n > 0 ? (n == 1 ? 'وصلك جواب جديد' : 'وصلك $n أجوبة') : 'اكتب سؤالك',
              note: 'يصلك الجواب بإشعار، في محادثة خاصة بك',
              tone: toneAsk,
              art: Center(child: Badge(isLabelVisible: n > 0, label: Text('$n'), child: const Orb(CupertinoIcons.chat_bubble_2_fill, toneAsk, size: 62))),
              onTap: () => pushPage<void>(context, const AskScreen()),
            );
          },
        ),
      ),
    ]);
  }
}

class _DailyVerse extends StatelessWidget {
  const _DailyVerse();

  @override
  Widget build(BuildContext context) => FutureBuilder<QuranData>(
        future: QuranData.load(),
        builder: (context, snap) {
          final q = snap.data;
          if (q == null) return const SizedBox.shrink();
          final day = DateTime.now().difference(DateTime(2024)).inDays;
          var i = (day * 2459) % q.verses.length;
          // A verse of a fitting length for a small card.
          for (var n = 0; n < 60; n++) {
            final len = q.words(i).length;
            if (len >= 40 && len <= 220) break;
            i = (i + 1) % q.verses.length;
          }
          final (s, v) = q.at(i);
          return Sheet(
            margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
            onTap: () => pushPage<void>(context, QuranScreen(openAt: i)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Icon(CupertinoIcons.book, color: accentOf(context), size: 17),
                const SizedBox(width: 7),
                Text('آية اليوم', style: TextStyle(fontFamily: kUiFont, color: accentOf(context), fontSize: 13.5, fontWeight: FontWeight.w700)),
                const Spacer(),
                Text('${q.names[s - 1]} · $v', style: TextStyle(fontFamily: kUiFont, color: mutedOf(context), fontSize: 12.5)),
              ]),
              const SizedBox(height: 8),
              Text(q.words(i),
                  textDirection: TextDirection.rtl,
                  style: TextStyle(fontFamily: 'UthmanicHafs', fontSize: 22, height: 1.95, color: inkOf(context))),
            ]),
          );
        },
      );
}

/// What the library holds, in one line of numbers.
class _Counts extends StatelessWidget {
  const _Counts();

  @override
  Widget build(BuildContext context) {
    final repo = Repository.instance;
    final answers = repo.fatwas.where((f) => f.question.isNotEmpty).length;
    Widget cell(String n, String label) => Expanded(
          child: Column(
            children: [
              Text(n, style: const TextStyle(fontFamily: 'Tajawal', fontSize: 20, fontWeight: FontWeight.bold, color: kGoldChip)),
              Text(label, style: const TextStyle(fontSize: 12, color: Colors.grey)),
            ],
          ),
        );
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 14, 12, 0),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          border: Border.all(color: kGold.withValues(alpha: 0.5)),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          children: [
            cell('$answers', 'جواباً'),
            cell('${repo.fatwas.length - answers}', 'مقالاً'),
            cell('${repo.books.length}', 'كتاباً'),
            cell('${repo.videos.length}', 'مرئياً'),
          ],
        ),
      ),
    );
  }
}

/// The three answers people read most.
class _MostRead extends StatefulWidget {
  const _MostRead();

  @override
  State<_MostRead> createState() => _MostReadState();
}

class _MostReadState extends State<_MostRead> {
  late final Future<List<(String, int)>> _load = Cloud.instance.mostRead(limit: 15);

  @override
  Widget build(BuildContext context) => FutureBuilder<List<(String, int)>>(
        future: _load,
        builder: (context, snap) {
          final repo = Repository.instance;
          final list = [
            for (final e in snap.data ?? const <(String, int)>[])
              if (repo.findById(e.$1) != null) repo.findById(e.$1)!,
          ].take(3).toList();
          if (snap.connectionState == ConnectionState.waiting) {
            return const Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              _SectionTitle('الأكثر قراءة'),
              SkeletonTile(),
              SkeletonTile(),
            ]);
          }
          if (list.isEmpty) return const SizedBox.shrink();
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const _SectionTitle('الأكثر قراءة'),
              for (final f in list) FatwaTile(fatwa: f),
            ],
          );
        },
      );
}

/// A book among the answers of the long list.
class _BookRow extends StatelessWidget {
  final Book book;
  const _BookRow({required this.book});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        child: Card(
          margin: EdgeInsets.zero,
          color: kGold.withValues(alpha: 0.12),
          child: ListTile(
            leading: const Icon(Sf.menu_book, color: kGold, size: 30),
            title: Text(book.title, style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: const Text('من كتب الشيخ'),
            trailing: const Icon(Sf.chevron_left),
            onTap: () => openBook(context, book),
          ),
        ),
      );
}

/// A trusted scholar's short biography among the answers of the long list.
class _ScholarRow extends StatelessWidget {
  final TrustedScholar scholar;
  const _ScholarRow({required this.scholar});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        child: Card(
          margin: EdgeInsets.zero,
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () =>
                Navigator.of(context).push(MaterialPageRoute(builder: (_) => ScholarPage(scholar: scholar))),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    const Icon(Sf.person_outline, color: kGold),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text('من سيرة ${scholar.name}',
                          style: const TextStyle(fontFamily: 'Tajawal', fontWeight: FontWeight.bold, fontSize: 16)),
                    ),
                    const Icon(Sf.chevron_left),
                  ]),
                  const SizedBox(height: 6),
                  Text(scholar.bio, maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(height: 1.8)),
                ],
              ),
            ),
          ),
        ),
      );
}

/// The newest videos in a row that moves by itself, and by the finger.
class _VideoStrip extends StatefulWidget {
  final List<Video> videos;
  const _VideoStrip({required this.videos});

  @override
  State<_VideoStrip> createState() => _VideoStripState();
}

class _VideoStripState extends State<_VideoStrip> {
  @override
  Widget build(BuildContext context) => AutoRow(
        height: 215,
        step: 250,
        gap: 10,
        itemCount: widget.videos.length,
        itemBuilder: (context, i) =>
            Align(alignment: Alignment.topCenter, child: VideoCard(video: widget.videos[i], width: 240)),
      );
}

/// A row that moves right and left by itself every few seconds, and by the finger.
class _SectionTitle extends StatelessWidget {
  final String text;
  final String? action;
  final VoidCallback? onAction;
  const _SectionTitle(this.text, {this.action, this.onAction});

  @override
  Widget build(BuildContext context) => GroupHead(text, onAll: action == null ? null : onAction, all: action ?? 'الكل');
}


/// Today's Hijri date, a greeting on Ramadan and the Eids, and the
/// reader's daily reading with their streak.
class _TodayStrip extends StatelessWidget {
  final VoidCallback onSetWird;
  const _TodayStrip({required this.onSetWird});

  @override
  Widget build(BuildContext context) {
    final repo = Repository.instance;
    final today = Hijri.from(DateTime.now());
    final greeting = today.greeting;
    final target = repo.wirdTarget;
    final done = repo.readToday;
    final streak = repo.streak;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (greeting != null)
            Card(
              color: kGold.withValues(alpha: 0.16),
              margin: const EdgeInsets.only(bottom: 8),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(children: [
                  const Icon(Sf.celebration_outlined, color: kGoldChip),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(greeting,
                        style: const TextStyle(fontWeight: FontWeight.bold, height: 1.7, color: kGoldChip)),
                  ),
                ]),
              ),
            ),
          Card(
            margin: EdgeInsets.zero,
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: target == 0 ? onSetWird : null,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(children: [
                      const Icon(Sf.calendar_month_outlined, size: 18, color: kGold),
                      const SizedBox(width: 6),
                      Expanded(child: Text('$today', style: const TextStyle(fontWeight: FontWeight.w600))),
                      if (streak > 0) ...[
                        const Icon(Sf.local_fire_department, size: 18, color: Colors.deepOrange),
                        Text(' $streak ${streak == 1 ? 'يوم' : streak == 2 ? 'يومان' : streak <= 10 ? 'أيام' : 'يوماً'} متتالية',
                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                      ],
                    ]),
                    const SizedBox(height: 8),
                    if (target == 0)
                      const Text('اجعل لك وِرداً يومياً من الأجوبة: اضغط هنا ثم اختره من الإعدادات.',
                          style: TextStyle(color: Colors.grey, fontSize: 13))
                    else ...[
                      ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: LinearProgressIndicator(value: (done / target).clamp(0.0, 1.0), minHeight: 7),
                      ),
                      const SizedBox(height: 6),
                      Text(
                          done >= target
                              ? 'أتممت وِرد اليوم ✅ ($done من $target)'
                              : 'وِرد اليوم: قرأت $done من $target',
                          style: const TextStyle(color: Colors.grey, fontSize: 13)),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}


/// «الأكثر بحثاً هذا الأسبوع»: answers people reached most through search.
class _MostSearched extends StatefulWidget {
  const _MostSearched();

  @override
  State<_MostSearched> createState() => _MostSearchedState();
}

class _MostSearchedState extends State<_MostSearched> {
  List<Fatwa> _items = [];

  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(seconds: 2), _load);
  }

  Future<void> _load() async {
    final ids = await Cloud.instance.mostSearched();
    final repo = Repository.instance;
    final items = [
      for (final id in ids)
        if (repo.findById(id) != null) repo.findById(id)!,
    ];
    if (mounted && items.length >= 3) setState(() => _items = items);
  }

  @override
  Widget build(BuildContext context) {
    if (_items.isEmpty) return const SizedBox.shrink();
    final repo = Repository.instance;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _SectionTitle('الأكثر بحثاً هذا الأسبوع'),
        SizedBox(
          height: 132,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            itemCount: _items.length,
            separatorBuilder: (_, __) => const SizedBox(width: 10),
            itemBuilder: (context, i) {
              final f = _items[i];
              return SizedBox(
                width: 240,
                child: Card(
                  margin: EdgeInsets.zero,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(18),
                    onTap: () => openFatwa(context, f),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(children: [
                            const Icon(Sf.trending_up, size: 16, color: kGold),
                            const SizedBox(width: 4),
                            Text(repo.chapterName(f.chapter),
                                style: const TextStyle(color: kGoldChip, fontSize: 12)),
                          ]),
                          const SizedBox(height: 6),
                          Expanded(
                            child: Text(f.title,
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(height: 1.6, fontWeight: FontWeight.w600)),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}


/// «أحدث ما نُشر»: the newest answers and recordings in one moving row.
class _LatestBoard extends StatelessWidget {
  final List<Recording> recordings;
  const _LatestBoard({required this.recordings});

  @override
  Widget build(BuildContext context) {
    final repo = Repository.instance;
    final answers = repo.latest().take(8).toList();
    final recs = recordings.take(8).toList();
    // One answer, one recording, in turn.
    final items = <Object>[];
    for (var i = 0; i < math.max(answers.length, recs.length); i++) {
      if (i < answers.length) items.add(answers[i]);
      if (i < recs.length) items.add(recs[i]);
    }
    if (items.isEmpty) return const SizedBox.shrink();
    final brand = brandColor(context);
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 14, 12, 4),
      padding: const EdgeInsets.only(top: 12, bottom: 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: LinearGradient(
          begin: AlignmentDirectional.topStart,
          end: AlignmentDirectional.bottomEnd,
          colors: [brand, Color.lerp(brand, Colors.black, 0.35)!],
        ),
        border: Border.all(color: kGold.withValues(alpha: 0.7), width: 1.2),
        boxShadow: [BoxShadow(color: brand.withValues(alpha: 0.25), blurRadius: 14, offset: const Offset(0, 6))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: () => Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => LatestScreen(recordings: recordings))),
            child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
            child: Row(children: [
              const Icon(Sf.campaign_rounded, color: kGold, size: 24),
              const SizedBox(width: 8),
              const Text('أحدث ما نُشر',
                  style: TextStyle(fontFamily: 'Tajawal', fontSize: 19, fontWeight: FontWeight.bold, color: Colors.white)),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(color: kGold, borderRadius: BorderRadius.circular(20)),
                child: const Text('جديد', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: Colors.black)),
              ),
              const Spacer(),
              const Text('عرض الكل',
                  style: TextStyle(fontFamily: 'Tajawal', fontSize: 14, fontWeight: FontWeight.bold, color: kGold)),
              const Icon(Sf.chevron_left_rounded, color: kGold),
            ]),
          ),
          ),
          const SizedBox(height: 10),
          AutoRow(
            height: 128,
            step: 232,
            gap: 10,
            itemCount: items.length,
            itemBuilder: (context, i) {
              final it = items[i];
              final rec = it is Recording ? it : null;
              final ans = it is Fatwa ? it : null;
              final isRec = rec != null;
              final title = rec?.title ?? ans!.title;
              final sub = rec != null
                  ? [if (rec.dur.isNotEmpty) '⏱ ${rec.dur}', rec.date].join('  ·  ')
                  : '${repo.chapterName(ans!.chapter)} · ${Hijri.parse(ans.date) ?? ans.date}';
              return SizedBox(
                width: 222,
                child: Material(
                  color: Colors.white.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(16),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () => rec != null ? openRecording(context, rec) : openFatwa(context, ans!),
                    child: Padding(
                      padding: const EdgeInsets.all(11),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(children: [
                            Icon(isRec ? Sf.headphones : Sf.article_outlined, color: kGold, size: 17),
                            const SizedBox(width: 5),
                            Text(isRec ? 'تسجيل صوتي' : (ans!.type == 'fatwa' ? 'جواب' : 'مقال'),
                                style: const TextStyle(color: kGold, fontSize: 12, fontWeight: FontWeight.bold)),
                          ]),
                          const SizedBox(height: 6),
                          Expanded(
                            child: Text(title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: Colors.white, height: 1.55, fontWeight: FontWeight.w600)),
                          ),
                          Text(sub,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: Colors.white.withValues(alpha: 0.75), fontSize: 11.5)),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

/// A recording in the moving row of «التسجيلات الصوتية».
class _RecordingCard extends StatelessWidget {
  final Recording rec;
  const _RecordingCard({required this.rec});

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 212,
        child: Card(
          margin: EdgeInsets.zero,
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () => openRecording(context, rec),
            child: Padding(
              padding: const EdgeInsets.all(11),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    CircleAvatar(
                      radius: 15,
                      backgroundColor: kGold.withValues(alpha: 0.2),
                      child: Icon(rec.playable ? Sf.play_arrow : Sf.send_outlined, color: kGoldChip, size: 18),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text([if (rec.dur.isNotEmpty) rec.dur, rec.date].join('  ·  '),
                          maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: kGoldChip, fontSize: 12)),
                    ),
                  ]),
                  const SizedBox(height: 6),
                  Expanded(
                    child: Text(rec.title,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(height: 1.5, fontWeight: FontWeight.w600)),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
}

/// A recording between the answers of the long list.
class _RecordingRow extends StatelessWidget {
  final Recording rec;
  const _RecordingRow({required this.rec});

  @override
  Widget build(BuildContext context) => Card(
        margin: const EdgeInsets.fromLTRB(12, 6, 12, 6),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: kGold.withValues(alpha: 0.6)),
        ),
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          leading: CircleAvatar(
            radius: 22,
            backgroundColor: kGold,
            child: Icon(rec.playable ? Sf.play_arrow : Sf.send_outlined, color: Colors.black, size: 26),
          ),
          title: Text(rec.title,
              maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(height: 1.55, fontWeight: FontWeight.w600)),
          subtitle: Text(
            ['🎧 تسجيل صوتي', if (rec.by.isNotEmpty) rec.by, if (rec.dur.isNotEmpty) rec.dur].join('  ·  '),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          onTap: () => openRecording(context, rec),
        ),
      );
}


/// A coloured card between the items of the long list.
class _Promo extends StatelessWidget {
  final IconData icon;
  final String title, subtitle;
  final List<Color> colors;
  final VoidCallback onTap;
  const _Promo({required this.icon, required this.title, required this.subtitle, required this.colors, required this.onTap});

  @override
  Widget build(BuildContext context) => Material(
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        elevation: 1.5,
        child: Ink(
          decoration: BoxDecoration(
            gradient: LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft, colors: colors),
          ),
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(children: [
                Icon(icon, color: kGold, size: 34),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(title,
                        style: const TextStyle(
                            fontFamily: 'Tajawal', color: Colors.white, fontSize: 19, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 2),
                    Text(subtitle, style: const TextStyle(color: Colors.white, fontSize: 13.5)),
                  ]),
                ),
                const Icon(Sf.chevron_left, color: Colors.white),
              ]),
            ),
          ),
        ),
      );
}

/// «المصحف», with «أكمل من صفحة …» when the reader has a page.
class _QuranPromo extends StatelessWidget {
  const _QuranPromo();

  @override
  Widget build(BuildContext context) => FutureBuilder<SharedPreferences>(
        future: SharedPreferences.getInstance(),
        builder: (context, snap) {
          final page = snap.data?.safeInt('quranPage');
          return TileCard(
            big: true,
            icon: Sf.auto_stories_rounded,
            tone: 0,
            title: 'المصحف الشريف',
            subtitle: page == null ? 'مصحف المدينة برواية حفص، يعمل بلا إنترنت' : 'أكمل القراءة من صفحة $page',
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const QuranScreen())),
          );
        },
      );
}


/// «للقراءة»: the newest written pieces of the sheikh in one moving row.
class _ReadRow extends StatelessWidget {
  const _ReadRow();

  @override
  Widget build(BuildContext context) {
    final repo = Repository.instance;
    final items = repo.latest().take(14).toList();
    if (items.isEmpty) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const _SectionTitle('أحدث المقالات'),
      AutoRow(
        height: 150,
        step: 242,
        gap: 10,
        itemCount: items.length,
        itemBuilder: (context, i) {
          final f = items[i];
          return SizedBox(
            width: 232,
            child: Card(
              margin: EdgeInsets.zero,
              child: InkWell(
                borderRadius: BorderRadius.circular(18),
                onTap: () => openFatwa(context, f),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      const Icon(Sf.article_outlined, color: kGoldChip, size: 17),
                      const SizedBox(width: 5),
                      Expanded(
                        child: Text(repo.chapterName(f.chapter),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: kGoldChip, fontSize: 12, fontWeight: FontWeight.bold)),
                      ),
                    ]),
                    const SizedBox(height: 6),
                    Expanded(
                      child: Text(f.title,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(height: 1.55, fontWeight: FontWeight.w600)),
                    ),
                  ]),
                ),
              ),
            ),
          );
        },
      ),
    ]);
  }
}

/// «التسجيلات الصوتية»: the newest sermons and talks from the sheikh's site,
/// each playing with one press.
class _SiteAudioRow extends StatefulWidget {
  const _SiteAudioRow();

  @override
  State<_SiteAudioRow> createState() => _SiteAudioRowState();
}

class _SiteAudioRowState extends State<_SiteAudioRow> {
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
    final list = SiteData.instance.listOf('s6');
    if (list == null) return;
    _asked = true;
    SiteData.instance.tracks(list.key).then((t) {
      if (!mounted || t.isEmpty) return;
      final newest = [...t]..sort((a, b) => b.id.compareTo(a.id));
      setState(() {
        _list = list;
        _tracks = newest.take(14).toList();
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final list = _list;
    if (list == null || _tracks.isEmpty) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _SectionTitle('التسجيلات الصوتية',
          action: 'الكل',
          onAction: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SiteAudioTab()))),
      AutoRow(
        height: 138,
        step: 222,
        gap: 10,
        itemCount: _tracks.length,
        itemBuilder: (context, i) => SizedBox(
          width: 212,
          child: Card(
            margin: EdgeInsets.zero,
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: () => playTracks(context, list, _tracks, i),
              child: Padding(
                padding: const EdgeInsets.all(11),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    CircleAvatar(
                      radius: 15,
                      backgroundColor: kGold.withValues(alpha: 0.2),
                      child: const Icon(Sf.play_arrow, color: kGoldChip, size: 18),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(list.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: kGoldChip, fontSize: 12)),
                    ),
                  ]),
                  const SizedBox(height: 6),
                  Expanded(
                    child: Text(_tracks[i].title,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(height: 1.5, fontWeight: FontWeight.w600)),
                  ),
                ]),
              ),
            ),
          ),
        ),
      ),
    ]);
  }
}
