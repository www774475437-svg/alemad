import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:shared_preferences/shared_preferences.dart';
import '../services/safe_prefs.dart';

import '../services/challenge.dart';
import 'models.dart';

final _tashkeel = RegExp(r'[ؐ-ًؚ-ٰٟۖ-ۭـ]');

/// Makes Arabic search forgiving: drops tashkeel and tatweel,
/// unifies alef / ya / ta marbuta / hamza forms.
String normalizeArabic(String s) {
  return s
      .replaceAll(_tashkeel, '')
      .replaceAll(RegExp('[إأآٱ]'), 'ا')
      .replaceAll('ى', 'ي')
      .replaceAll('ة', 'ه')
      .replaceAll('ؤ', 'و')
      .replaceAll('ئ', 'ي')
      .toLowerCase();
}

class Repository extends ChangeNotifier {
  Repository._();
  static final Repository instance = Repository._();

  late SharedPreferences _prefs;

  List<Chapter> chapters = [];
  /// Every answer and article, each one once.
  List<Fatwa> get fatwas => _fatwas;
  List<Fatwa> _fatwas = [];
  set fatwas(List<Fatwa> all) => _fatwas = _once(all);

  /// What the sheikh put both on his site and in his channel: {post: the same piece on the site}.
  Map<String, String> _twins = {};

  List<Fatwa> _once(List<Fatwa> all) {
    final ids = {for (final f in all) f.id}, seen = <String>{};
    return [
      for (final f in all)
        if (!ids.contains(_twins[f.id]) && seen.add(f.id)) f
    ];
  }

  void setTwins(Map m, {bool quiet = false}) {
    if (m.isEmpty) return;
    _twins = {for (final e in m.entries) '${e.key}': '${e.value}'};
    if (quiet) return;
    _prefs.setString('twins', jsonEncode(_twins));
    fatwas = fatwas;
    _moveSaved();
    notifyListeners();
  }

  /// What was saved under a post now shown as its twin stays saved.
  void _moveSaved() {
    final ids = {for (final f in fatwas) f.id};
    for (final (set, key) in [(favorites, 'favorites'), (readLater, 'readLater')]) {
      final add = {for (final id in set) if (ids.contains(_twins[id]) && !ids.contains(id)) _twins[id]!}.difference(set);
      if (add.isEmpty) continue;
      set.addAll(add);
      _prefs.setStringList(key, set.toList());
    }
    for (final id in notes.keys.toList()) {
      final to = _twins[id];
      if (to != null && ids.contains(to) && !notes.containsKey(to)) notes[to] = notes[id]!;
    }
  }
  List<Book> books = [];
  List<SocialLink> sheikhLinks = [];
  List<Video> videos = [];
  String lastBookId = '';

  /// The last answer or article opened, for «أكمل» on the home page.
  String lastFatwaId = '';
  String developerName = '';
  String developerUrl = '';

  Set<String> favorites = {};
  ThemeMode themeMode = ThemeMode.system;
  double fontScale = 1.0;

  /// «الوضع السهل»: larger letters and buttons with more room, for elders.
  bool get easyMode => _prefs.safeBool('easyMode') ?? false;
  void setEasyMode(bool v) {
    _prefs.setBool('easyMode', v);
    notifyListeners();
  }
  bool dailyNotification = true;
  int notifyHour = 8;
  int notifyMinute = 0;

  /// '' = system font, 'Amiri', 'ReemKufi'.
  String fontFamily = 'Amiri';

  /// Text size inside an answer (pinch to zoom).
  double readingScale = 1.0;

  /// Color theme: 'green' (green & gold), 'black' (black & gold), 'paper'.
  String palette = 'teal';

  /// Answers opened, per month: {'2026-11': {'id1', 'id2'}}.
  Map<String, Set<String>> readLog = {};

  Set<String> readLater = {};
  List<String> recentSearches = [];

  /// False while the site is still fetching the full library in the background.
  bool fullyLoaded = true;
  List<ChannelPost> _channelBase = [];
  List<Fatwa>? _lastPublished;
  Map<String, Map<String, dynamic>>? _lastEdits;

  /// Short channel posts, plus the channel posts that became answers.
  void _buildChannel() {
    channel = [
      ..._channelBase,
      for (final f in _bundled)
        if (f.id.startsWith('tg-') && int.tryParse(f.id.substring(3)) != null)
          ChannelPost(
            id: int.parse(f.id.substring(3)),
            text: f.question.isEmpty ? f.answer : '${f.question}\n\nالجواب:\n${f.answer}',
            date: f.date,
            fatwaId: f.id,
          ),
    ]..sort((a, b) => b.id.compareTo(a.id));
  }

  /// The site opens with the newest answers only; this brings the rest.
  Future<void> loadRest() async {
    if (fullyLoaded) return;
    try {
      final fw = jsonDecode(await rootBundle.loadString('assets/data/fatwas.json')) as List;
      final full = fw.map((e) => Fatwa.fromJson(e as Map<String, dynamic>)).toList();
      final have = {for (final f in full) f.id};
      for (final f in full) {
        _index(f);
      }
      _bundled = [...full, ..._bundled.where((f) => !have.contains(f.id))];
      fullyLoaded = true;
      _buildChannel();
      if (_lastEdits != null) {
        applyRemote(_lastPublished ?? const [], _lastEdits!);
      } else {
        fatwas = List.of(_bundled);
        notifyListeners();
      }
    } catch (_) {
      fullyLoaded = true;
      notifyListeners();
    }
  }

  Future<void> load(SharedPreferences prefs, {bool quick = false}) async {
    _prefs = prefs;

    final ch = jsonDecode(await rootBundle.loadString('assets/data/chapters.json')) as List;
    chapters = ch.map((e) => Chapter.fromJson(e as Map<String, dynamic>)).toList();
    _baseChapters = List.of(chapters);

    try {
      setTwins(jsonDecode(prefs.safeString('twins') ?? await rootBundle.loadString('assets/data/twins.json')) as Map, quiet: true);
    } catch (_) {}

    List fw = const [];
    if (quick) {
      try {
        fw = jsonDecode(await rootBundle.loadString('assets/data/latest.json')) as List;
      } catch (_) {}
      fullyLoaded = fw.isEmpty;
    }
    if (fw.isEmpty) fw = jsonDecode(await rootBundle.loadString('assets/data/fatwas.json')) as List;
    fatwas = fw.map((e) => Fatwa.fromJson(e as Map<String, dynamic>)).toList();
    for (final f in fatwas) {
      _index(f);
    }
    _bundled = List.of(fatwas);

    final bk = jsonDecode(await rootBundle.loadString('assets/data/books.json')) as List;
    books = bk.map((e) => Book.fromJson(e as Map<String, dynamic>)).toList();

    try {
      final cp = jsonDecode(await rootBundle.loadString('assets/data/channel.json')) as List;
      channel = cp.map((e) => ChannelPost.fromJson(e as Map<String, dynamic>)).toList();
    } catch (_) {
      channel = [];
    }
    // Channel posts that became answers/articles appear in «من قناة الشيخ» too.
    _channelBase = channel;
    _buildChannel();

    try {
      final vd = jsonDecode(await rootBundle.loadString('assets/data/videos.json')) as List;
      videos = vd.map((e) => Video.fromJson(e as Map<String, dynamic>)).toList();
      _fetchedVideos = videos;
    } catch (_) {
      videos = [];
    }
    // If this build came without videos, keep showing the last list we had.
    if (videos.isEmpty) {
      try {
        final vd = jsonDecode(prefs.safeString('videosSaved') ?? '[]') as List;
        videos = vd.map((e) => Video.fromJson(e as Map<String, dynamic>)).toList();
        _fetchedVideos = videos;
      } catch (_) {}
    } else {
      prefs.setString('videosSaved', jsonEncode([for (final v in videos) v.toJson()]));
    }
    lastBookId = prefs.safeString('lastBookId') ?? '';
    lastFatwaId = prefs.safeString('lastFatwaId') ?? '';

    final ln = jsonDecode(await rootBundle.loadString('assets/data/links.json')) as Map<String, dynamic>;
    sheikhLinks = ((ln['sheikh'] ?? []) as List)
        .map((e) => SocialLink.fromJson(e as Map<String, dynamic>))
        .toList();
    final dev = (ln['developer'] ?? {}) as Map<String, dynamic>;
    developerName = (dev['name'] ?? '') as String;
    developerUrl = (dev['url'] ?? '') as String;

    favorites = (prefs.safeStringList('favorites') ?? []).toSet();
    try {
      final raw = jsonDecode(prefs.safeString('notes') ?? '{}') as Map<String, dynamic>;
      notes = raw.map((k, v) => MapEntry(k, '$v'));
    } catch (_) {
      notes = {};
    }
    try {
      final raw = jsonDecode(prefs.safeString('dayLog') ?? '{}') as Map<String, dynamic>;
      dayLog = raw.map((k, v) => MapEntry(k, (v as List).map((e) => '$e').toSet()));
    } catch (_) {
      dayLog = {};
    }
    wirdTarget = prefs.safeInt('wirdTarget') ?? 0;
    try {
      final raw = jsonDecode(prefs.safeString('folders') ?? '{}') as Map<String, dynamic>;
      folders = raw.map((k, v) => MapEntry(k, (v as List).map((e) => '$e').toList()));
    } catch (_) {
      folders = {};
    }
    themeMode = ThemeMode.values[prefs.safeInt('themeMode') ?? ThemeMode.system.index];
    autoNight = prefs.safeBool('autoNight') ?? false;
    fontScale = prefs.safeDouble('fontScale') ?? 1.0;
    dailyNotification = prefs.safeBool('dailyNotification') ?? true;
    notifyHour = prefs.safeInt('notifyHour') ?? 8;
    notifyMinute = prefs.safeInt('notifyMinute') ?? 0;
    fontFamily = prefs.safeString('fontFamily') ?? 'Amiri';
    readingScale = prefs.safeDouble('readingScale') ?? 1.0;
    readLater = (prefs.safeStringList('readLater') ?? []).toSet();
    palette = prefs.safeString('palette') ?? 'teal';
    try {
      final raw = jsonDecode(prefs.safeString('readLog') ?? '{}') as Map<String, dynamic>;
      readLog = raw.map((k, v) => MapEntry(k, (v as List).map((e) => '$e').toSet()));
    } catch (_) {
      readLog = {};
    }
    recentSearches = prefs.safeStringList('recentSearches') ?? [];
    _moveSaved();
  }

  late List<Fatwa> _bundled;

  /// Called after saved lists change (to sync with the signed-in account).
  static VoidCallback? onSavedListsChanged;

  void _index(Fatwa f) {
    f.resetSearch(chapterName(f.chapter));
  }

  /// Answers the staff hid from the app (still listed for them to restore).
  List<Fatwa> hidden = [];

  /// Answers the sheikh or a staff member checked themselves.
  Set<String> verifiedIds = {};

  /// Answers whose chapter a staff member already chose by hand.
  Set<String> sortedIds = {};

  /// Newest answers by date (for «أُضيف حديثاً»).
  List<Fatwa> latest({int limit = 10}) {
    final list = fatwas.where((f) => f.date.isNotEmpty).toList()..sort((a, b) => b.date.compareTo(a.date));
    return list.take(limit).toList();
  }

  /// Posts published after this build was made, fetched from the site.
  void addFresh(List<Fatwa> items) {
    // Posts read straight from the channel are replaced by the site's copy,
    // which is already sorted into its chapter.
    final better = {for (final f in items) if (_liveIds.contains(f.id)) f.id: f};
    if (better.isNotEmpty) {
      for (final f in better.values) {
        _index(f);
      }
      _bundled = [for (final f in _bundled) better[f.id] ?? f];
      fatwas = [for (final f in fatwas) better[f.id] ?? f];
      _liveIds.removeAll(better.keys);
    }
    final have = {for (final f in _bundled) f.id};
    final fresh = items.where((f) => !have.contains(f.id)).toList();
    if (fresh.isEmpty) {
      if (better.isNotEmpty) notifyListeners();
      return;
    }
    for (final f in fresh) {
      _index(f);
    }
    _bundled = [..._bundled, ...fresh];
    fatwas = [...fatwas, ...fresh];
    notifyListeners();
    onFreshAnswers?.call(fresh);
  }

  // ---- «اسأل المكتبة»: ranked search for a question in plain words ------
  static const _stop = {
    'ما', 'ماذا', 'هل', 'في', 'من', 'عن', 'على', 'الى', 'ان', 'او', 'ام', 'هو', 'هي', 'هذا', 'هذه', 'ذلك',
    'حكم', 'يجوز', 'لا', 'كيف', 'اذا', 'لي', 'انا', 'مع', 'ثم', 'قد', 'كان', 'التي', 'الذي', 'يا', 'لو',
    'بعد', 'قبل', 'عند', 'شيخ', 'شيخنا', 'السلام', 'عليكم', 'ورحمه', 'الله', 'وبركاته', 'وهل', 'فهل', 'لم',
    'لن', 'كل', 'بعض', 'غير', 'حتى', 'لان', 'ولا', 'وما', 'فما', 'اريد', 'عندي', 'فيه', 'فيها', 'به',
  };

  static String _stem(String w) {
    var s = w;
    if (s.length > 4 && (s.startsWith('و') || s.startsWith('ف'))) s = s.substring(1);
    if (s.length > 4 && (s.startsWith('ب') || s.startsWith('ل') || s.startsWith('ك'))) {
      if (s.substring(1).startsWith('ال')) s = s.substring(1);
    }
    if (s.length > 4 && s.startsWith('ال')) s = s.substring(2);
    if (s.length > 4 && s.startsWith('لل')) s = s.substring(2);
    for (final suf in const ['هما', 'هم', 'ها', 'كم', 'نا', 'ات', 'ين', 'ون', 'ه', 'ي']) {
      if (s.length - suf.length >= 3 && s.endsWith(suf)) {
        s = s.substring(0, s.length - suf.length);
        break;
      }
    }
    return s;
  }

  /// The sheikh's answers closest to a question written in everyday words.
  /// Only ranks existing texts; never writes anything of its own.
  List<Fatwa> smartSearch(String query, {int limit = 20}) {
    final words =
        normalizeArabic(query).split(RegExp(r'\s+')).where((w) => w.length > 1 && !_stop.contains(w)).toList();
    if (words.isEmpty) return [];
    final groups = <List<String>>[
      for (final w in words) {for (final f in _forms(w)) _stem(f)}.where((e) => e.length >= 3).toList(),
    ].where((g) => g.isNotEmpty).toList();
    if (groups.isEmpty) return [];
    final n = fatwas.length;
    final hits = List.generate(groups.length, (_) => <int>[]);
    for (var i = 0; i < n; i++) {
      final t = fatwas[i].searchText;
      for (var g = 0; g < groups.length; g++) {
        if (groups[g].any(t.contains)) hits[g].add(i);
      }
    }
    final score = <int, double>{};
    final matched = <int, int>{};
    for (var g = 0; g < groups.length; g++) {
      if (hits[g].isEmpty) continue;
      // Rare words tell more about the question than common ones.
      final ratio = n / hits[g].length;
      final w = ratio > 200 ? 4.0 : ratio > 40 ? 3.0 : ratio > 8 ? 2.0 : 1.0;
      for (final i in hits[g]) {
        final title = fatwas[i].titleNorm;
        score[i] = (score[i] ?? 0) + w * (groups[g].any(title.contains) ? 2.5 : 1.0);
        matched[i] = (matched[i] ?? 0) + 1;
      }
    }
    final live = hits.where((h) => h.isNotEmpty).length;
    final need = live <= 2 ? live : (live + 1) ~/ 2;
    final order = score.keys.where((i) => (matched[i] ?? 0) >= need).toList()
      ..sort((a, b) {
        final c = score[b]!.compareTo(score[a]!);
        if (c != 0) return c;
        // Real answers before general articles.
        return (fatwas[a].type == 'fatwa' ? 0 : 1).compareTo(fatwas[b].type == 'fatwa' ? 0 : 1);
      });
    return [for (final i in order.take(limit)) fatwas[i]];
  }

  /// Merges answers published from inside the app and edited titles.
  /// New posts that arrived after this build (from the site's daily data or
  /// read from the channel directly). Nothing already known is replaced.
  final Set<String> _liveIds = {};

  void addLive(List<Fatwa> items, List<ChannelPost> posts) {
    final have = {for (final f in _bundled) f.id};
    final fresh = [for (final f in items) if (have.add(f.id)) f];
    _liveIds.addAll(fresh.map((f) => f.id));
    final haveP = {for (final p in _channelBase) p.id, for (final f in _bundled) if (f.id.startsWith('tg-')) int.tryParse(f.id.substring(3)) ?? -1};
    final freshP = [for (final p in posts) if (haveP.add(p.id)) p];
    if (fresh.isEmpty && freshP.isEmpty) return;
    for (final f in fresh) {
      _index(f);
    }
    _bundled = [..._bundled, ...fresh];
    _channelBase = [...freshP, ..._channelBase];
    _buildChannel();
    if (fresh.isNotEmpty) Future.microtask(() => onFreshAnswers?.call(fresh));
    if (_lastEdits != null) {
      applyRemote(_lastPublished ?? const [], _lastEdits!);
    } else {
      fatwas = [...fatwas, ...fresh];
      notifyListeners();
    }
  }

  /// The highest channel post number this copy knows.
  int get lastChannelId {
    var m = 0;
    for (final p in _channelBase) {
      if (p.id > m) m = p.id;
    }
    for (final f in _bundled) {
      if (f.id.startsWith('tg-')) {
        final n = int.tryParse(f.id.substring(3)) ?? 0;
        if (n > m) m = n;
      }
    }
    return m;
  }

  void applyRemote(List<Fatwa> published, Map<String, Map<String, dynamic>> edits) {
    _lastPublished = published;
    _lastEdits = edits;
    final all = [..._bundled, ...published];
    final known = {for (final c in chapters) c.id};
    // Chapters chosen by «رتّب بالذكاء الاصطناعي» (one document). A chapter
    // the staff chose or a verified post always wins over it.
    final ai = (edits['_ai']?['m'] as Map?) ?? const {};
    for (final f in all) {
      final e = edits[f.id];
      final byAi = ai[f.id];
      if (byAi != null && e?['verified'] != true && '${e?['chapter'] ?? ''}'.isEmpty && known.contains('$byAi')) {
        f.chapter = '$byAi';
      }
      if (e != null) {
        final t = '${e['title'] ?? ''}';
        if (t.isNotEmpty) f.title = t;
        final c = '${e['chapter'] ?? ''}';
        if (c.isNotEmpty && known.contains(c)) f.chapter = c;
        if (e['sub'] != null) f.sub = '${e['sub']}';
        // Text corrected by the staff (e.g. a wrongly split question).
        if (e['answer'] is String && (e['answer'] as String).trim().isNotEmpty) {
          f.question = '${e['question'] ?? ''}';
          f.answer = e['answer'] as String;
        }
      }
      _index(f);
    }
    hidden = [for (final f in all) if (edits[f.id]?['hidden'] == true) f];
    final hiddenIds = {for (final f in hidden) f.id};
    fatwas = hiddenIds.isEmpty ? all : all.where((f) => !hiddenIds.contains(f.id)).toList();
    sortedIds = {for (final e in edits.entries) if ('${e.value['chapter'] ?? ''}'.isNotEmpty) e.key};
    verifiedIds = {for (final e in edits.entries) if (e.value['verified'] == true) e.key};
    notifyListeners();
  }

  List<Chapter> _baseChapters = [];

  /// Renamed chapters and chapters added from the admin panel.
  /// Icons the staff chose for chapters: {chapter id: icon key}.
  Map<String, String> chapterIconChoice = {};

  void applyChapterConfig(List<Chapter> extra, Map<String, String> names,
      [Map<String, String> icons = const {}]) {
    chapterIconChoice = Map.of(icons);
    chapters = [
      for (final c in [..._baseChapters, ...extra])
        Chapter(
          id: c.id,
          name: (names[c.id] ?? '').isNotEmpty ? names[c.id]! : c.name,
          icon: (icons[c.id] ?? '').isNotEmpty ? icons[c.id]! : c.icon,
        ),
    ];
    for (final f in fatwas) {
      _index(f);
    }
    notifyListeners();
  }

  bool isBaseChapter(String id) => _baseChapters.any((c) => c.id == id);

  void setSheikhLinks(List<SocialLink> links) {
    sheikhLinks = links;
    notifyListeners();
  }

  /// Answers that look like the text of a question being typed.
  List<Fatwa> similarToText(String text, {int limit = 3}) {
    final words = normalizeArabic(text)
        .split(RegExp(r'[^\p{L}]+', unicode: true))
        .where((w) => w.length > 2 && !_stopWords.contains(w))
        .map((w) => w.startsWith('ال') && w.length > 4 ? w.substring(2) : w)
        .toSet();
    if (words.isEmpty) return [];
    final scored = <(Fatwa, int)>[];
    for (final f in fatwas) {
      final n = _keywords(f).intersection(words).length;
      if (n >= (words.length >= 3 ? 2 : 1)) scored.add((f, n));
    }
    scored.sort((a, b) => b.$2.compareTo(a.$2));
    return scored.take(limit).map((e) => e.$1).toList();
  }

  void setLastBook(String id) {
    lastBookId = id;
    _prefs.setString('lastBookId', id);
    notifyListeners();
  }

  Book? get lastBook {
    for (final b in books) {
      if (b.id == lastBookId) return b;
    }
    return null;
  }

  void setBooks(List<Book> list) {
    books = list;
    notifyListeners();
  }

  void replaceSavedLists(Set<String> favs, Set<String> later) {
    favorites = favs;
    readLater = later;
    _prefs.setStringList('favorites', favorites.toList());
    _prefs.setStringList('readLater', readLater.toList());
    notifyListeners();
  }

  String chapterName(String id) {
    for (final c in chapters) {
      if (c.id == id) return c.name;
    }
    return 'متفرقات';
  }

  List<Fatwa> byChapter(String id) => fatwas.where((f) => f.chapter == id).toList();

  int countInChapter(String id) => fatwas.where((f) => f.chapter == id).length;

  /// Chapters holding answers from the last two weeks that the reader has
  /// not opened yet («جديد» on the chapter).
  Set<String> get newChapters {
    final key = fatwas.length * 7919 + readLog.values.fold<int>(0, (a, b) => a + b.length);
    if (key == _newKey) return _newChapters;
    _newKey = key;
    final read = everRead;
    final since = DateTime.now().subtract(const Duration(days: 14));
    final out = <String>{};
    for (final f in fatwas) {
      if (out.contains(f.chapter) || read.contains(f.id)) continue;
      final d = DateTime.tryParse(f.date);
      if (d != null && d.isAfter(since)) out.add(f.chapter);
    }
    return _newChapters = out;
  }

  int _newKey = -1;
  Set<String> _newChapters = {};

  /// Every word of the query must appear (in any order).
  List<Video> _fetchedVideos = [];

  /// Videos fetched later (from the site) replace an empty list.
  void setFetchedVideos(List<Video> list) {
    if (list.isEmpty) return;
    final extra = videos.where((v) => !_fetchedVideos.any((f) => f.id == v.id)).toList();
    _fetchedVideos = list;
    _prefs.setString('videosSaved', jsonEncode([for (final v in list) v.toJson()]));
    setExtraVideos(extra);
  }

  void setExtraVideos(List<Video> extra) {
    final ids = {for (final v in extra) v.id};
    videos = [...extra, ..._fetchedVideos.where((v) => !ids.contains(v.id))];
    notifyListeners();
  }

  /// Posts from the sheikh's Telegram channel (newest first).
  List<ChannelPost> channel = [];

  List<ChannelPost> searchChannel(String query) {
    final words = normalizeArabic(query).split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    if (words.isEmpty) return channel;
    return channel.where((p) => words.every(p.searchText.contains)).toList();
  }

  /// Words that mean the same thing for search, e.g. الحواجب → النمص.
  /// Built-in pairs plus those the staff add from the admin panel.
  static const _builtinSynonyms = <String, List<String>>{
    'الحواجب': ['النمص'],
    'الحاجب': ['النمص'],
    'نتف': ['النمص'],
    'الاغاني': ['الغناء', 'المعازف'],
    'الموسيقي': ['المعازف', 'الغناء'],
    'الدخان': ['التدخين'],
    'السجاير': ['التدخين'],
    'الشمه': ['التدخين'],
    'القات': ['القات'],
    'الربا': ['الفوائد', 'الربا'],
    'البنك': ['الربا', 'البنوك'],
    'الطلاق': ['الطلاق'],
    'الحيض': ['الحيض', 'الدوره'],
    'الدوره': ['الحيض'],
  };
  Map<String, List<String>> extraSynonyms = {};

  /// Every form a search word may take: itself plus its related words.
  List<String> _forms(String w) {
    final out = <String>{w};
    void add(Map<String, List<String>> m) {
      for (final e in m.entries) {
        final k = normalizeArabic(e.key);
        final vals = e.value.map(normalizeArabic).toList();
        if (k == w || (w.length > 3 && (k.contains(w) || w.contains(k)))) out.addAll(vals);
        if (vals.contains(w)) out.add(k);
      }
    }

    add(_builtinSynonyms);
    add(extraSynonyms);
    return out.where((e) => e.isNotEmpty).toList();
  }

  static int _count(String text, String word) {
    var n = 0, i = 0;
    while ((i = text.indexOf(word, i)) != -1) {
      n++;
      i += word.length;
    }
    return n;
  }

  /// Exact search, best first. [strong]: the answer is about the words
  /// (they are in its title or question, or repeated in it). [weak]: the
  /// words are only mentioned in passing inside a long text.
  ({List<Fatwa> strong, List<Fatwa> weak}) searchRanked(String query, {String type = ''}) {
    final words = normalizeArabic(query).split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    if (words.isEmpty) return (strong: <Fatwa>[], weak: <Fatwa>[]);
    var pool = fatwas.where((f) => words.every(f.searchText.contains));
    if (type.isNotEmpty) pool = pool.where((f) => f.type == type);
    final score = <String, int>{};
    final strong = <Fatwa>[], weak = <Fatwa>[];
    for (final f in pool) {
      final inTitle = words.every(f.titleNorm.contains);
      var least = 1 << 30;
      for (final w in words) {
        final c = _count(f.searchText, w);
        if (c < least) least = c;
      }
      final short = f.searchText.length < 700;
      final s = (inTitle ? 1000 : 0) + (f.type == 'fatwa' ? 200 : 0) + (least > 50 ? 50 : least) + (short ? 20 : 0);
      score[f.id] = s;
      if (inTitle || least >= 3 || short) {
        strong.add(f);
      } else {
        weak.add(f);
      }
    }
    int by(Fatwa a, Fatwa b) => score[b.id]!.compareTo(score[a.id]!);
    strong.sort(by);
    weak.sort(by);
    return (strong: strong, weak: weak);
  }

  List<Fatwa> search(String query) {
    final words = normalizeArabic(query)
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
    if (words.isEmpty) return [];
    var results = fatwas.where((f) => words.every(f.searchText.contains)).toList();
    if (results.isEmpty) {
      // Search by meaning: try the related words too.
      final forms = [for (final w in words) _forms(w)];
      results = fatwas.where((f) => forms.every((alts) => alts.any(f.searchText.contains))).toList();
    }
    // Title matches first.
    results.sort((a, b) {
      final at = words.every(normalizeArabic(a.title).contains) ? 0 : 1;
      final bt = words.every(normalizeArabic(b.title).contains) ? 0 : 1;
      return at.compareTo(bt);
    });
    return results;
  }

  Fatwa? findById(String id) {
    for (final f in fatwas) {
      if (f.id == id) return f;
    }
    final twin = _twins[id];
    return twin == null || twin == id ? null : findById(twin);
  }

  /// One fatwa per day, the same for everyone, changing at midnight.
  Fatwa? get fatwaOfDay {
    final pool = fatwas.where((f) => f.type == 'fatwa').toList();
    final list = pool.isEmpty ? fatwas : pool;
    if (list.isEmpty) return null;
    final now = DateTime.now();
    final day = DateTime.utc(now.year, now.month, now.day).millisecondsSinceEpoch ~/ 86400000;
    return list[day % list.length];
  }

  static final _stopWords = {
    'ما', 'حكم', 'في', 'من', 'علي', 'الي', 'عن', 'هل', 'او', 'ان', 'لا', 'مع', 'هذا', 'هذه',
    'التي', 'الذي', 'ذلك', 'يجوز', 'السوال', 'الجواب', 'كان', 'اذا', 'قد', 'به', 'بها', 'له', 'لها',
  };

  Set<String> _keywords(Fatwa f) => normalizeArabic('${f.title} ${f.question} ${f.tags.join(' ')}')
      .split(RegExp(r'[^\p{L}]+', unicode: true))
      .where((w) => w.length > 2 && !_stopWords.contains(w))
      .map((w) => w.startsWith('ال') && w.length > 4 ? w.substring(2) : w)
      .toSet();

  /// Fatwas on the same topic: shared keywords first, then the same chapter.
  List<Fatwa> related(Fatwa f, {int limit = 5}) {
    final mine = _keywords(f);
    final scored = <(Fatwa, int)>[];
    for (final o in fatwas) {
      if (o.id == f.id) continue;
      var score = _keywords(o).intersection(mine).length * 3;
      if (o.chapter == f.chapter) score += 1;
      if (score > 0) scored.add((o, score));
    }
    scored.sort((a, b) => b.$2.compareTo(a.$2));
    return scored.take(limit).map((e) => e.$1).toList();
  }

  void setNotifyTime(int hour, int minute) {
    notifyHour = hour;
    notifyMinute = minute;
    _prefs.setInt('notifyHour', hour);
    _prefs.setInt('notifyMinute', minute);
    notifyListeners();
  }

  void setFontFamily(String f) {
    fontFamily = f;
    _prefs.setString('fontFamily', f);
    notifyListeners();
  }

  /// Saved without notifying: pinch-zoom updates its own screen.
  void saveReadingScale(double v) {
    readingScale = v;
    _prefs.setDouble('readingScale', v);
  }

  void setPalette(String p) {
    palette = p;
    _prefs.setString('palette', p);
    notifyListeners();
  }

  static String _monthKey(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}';

  // ---- Personal notes (kept on this device) ----------------------------
  Map<String, String> notes = {};

  void setNote(String id, String text) {
    final t = text.trim();
    if (t.isEmpty) {
      notes.remove(id);
    } else {
      notes[id] = t;
    }
    _prefs.setString('notes', jsonEncode(notes));
    notifyListeners();
  }

  // ---- Daily reading (وِرد) and streak ---------------------------------
  Map<String, Set<String>> dayLog = {};
  int wirdTarget = 0; // answers a day; 0 = off

  static String _dayKey(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  void setWirdTarget(int n) {
    wirdTarget = n;
    _prefs.setInt('wirdTarget', n);
    notifyListeners();
  }

  int get readToday => dayLog[_dayKey(DateTime.now())]?.length ?? 0;

  /// Days in a row (ending today or yesterday) the daily target was met.
  int get streak {
    final need = wirdTarget > 0 ? wirdTarget : 1;
    var d = DateTime.now();
    if ((dayLog[_dayKey(d)]?.length ?? 0) < need) d = d.subtract(const Duration(days: 1));
    var n = 0;
    while ((dayLog[_dayKey(d)]?.length ?? 0) >= need) {
      n++;
      d = d.subtract(const Duration(days: 1));
    }
    return n;
  }

  void _logDay(String id) {
    final key = _dayKey(DateTime.now());
    final set = dayLog.putIfAbsent(key, () => <String>{});
    if (!set.add(id)) return;
    // Keep about three months.
    if (dayLog.length > 100) {
      final keys = dayLog.keys.toList()..sort();
      for (final k in keys.take(dayLog.length - 100)) {
        dayLog.remove(k);
      }
    }
    _prefs.setString('dayLog', jsonEncode(dayLog.map((k, v) => MapEntry(k, v.toList()))));
    // Deferred: this can be called while a screen is being built.
    Future.microtask(notifyListeners);
  }

  void markRead(String id) {
    _logDay(id);
    if (lastFatwaId != id) {
      lastFatwaId = id;
      _prefs.setString('lastFatwaId', id);
    }
    final key = _monthKey(DateTime.now());
    final set = readLog.putIfAbsent(key, () => <String>{});
    if (set.add(id)) {
      _prefs.setString('readLog', jsonEncode(readLog.map((k, v) => MapEntry(k, v.toList()))));
      Challenges.instance.onRead(); // reading points, when the sheikh turns them on
    }
  }

  int get readThisMonth => readLog[_monthKey(DateTime.now())]?.length ?? 0;

  // Kept until the reading log changes (the lists ask for it for every tile).
  /// New answers that just arrived (for «تابِع باباً»).
  static void Function(List<Fatwa> fresh)? onFreshAnswers;

  /// Chapters the reader follows: a notification when a new answer comes in one.
  Set<String> get followedChapters => (_prefs.safeStringList('followChapters') ?? const []).toSet();
  bool follows(String chapter) => followedChapters.contains(chapter);
  void toggleFollowChapter(String chapter) {
    final s = followedChapters;
    s.contains(chapter) ? s.remove(chapter) : s.add(chapter);
    _prefs.setStringList('followChapters', s.toList());
    notifyListeners();
  }

  Set<String>? _everRead;
  int _everReadKey = -1;
  Set<String> get everRead {
    final k = readLog.values.fold<int>(readLog.length, (a, b) => a + b.length);
    if (_everRead == null || k != _everReadKey) {
      _everRead = readLog.values.expand((e) => e).toSet();
      _everReadKey = k;
    }
    return _everRead!;
  }

  /// A random answer the reader hasn't opened yet (or any, if all read).
  Fatwa? randomUnread() {
    if (fatwas.isEmpty) return null;
    final read = everRead;
    final pool = fatwas.where((f) => !read.contains(f.id)).toList();
    final list = pool.isEmpty ? fatwas : pool;
    return list[DateTime.now().microsecondsSinceEpoch % list.length];
  }

  /// Words to suggest while typing in search.
  List<String> suggestions(String query, List<String> extraTopics) {
    final q = normalizeArabic(query.trim());
    if (q.isEmpty) return [];
    final seen = <String>{};
    final out = <String>[];
    void consider(String w) {
      final n = normalizeArabic(w);
      if (n.length < 2 || n == q || !seen.add(n)) return;
      if (n.startsWith(q) || (n.startsWith('ال') && n.substring(2).startsWith(q))) out.add(w);
    }
    for (final t in extraTopics) {
      consider(t);
    }
    for (final c in chapters) {
      consider(c.name);
    }
    for (final f in fatwas) {
      for (final w in '${f.title} ${f.tags.join(' ')}'.split(RegExp(r'[^\p{L}]+', unicode: true))) {
        consider(w);
      }
      if (out.length > 12) break;
    }
    return out.take(6).toList();
  }

  // ---- Backup -----------------------------------------------------------
  String exportBackup() => jsonEncode({
        'app': 'alemad',
        'favorites': favorites.toList(),
        'readLater': readLater.toList(),
        'recentSearches': recentSearches,
        'readLog': readLog.map((k, v) => MapEntry(k, v.toList())),
        'fontFamily': fontFamily,
        'palette': palette,
        'fontScale': fontScale,
        'readingScale': readingScale,
        'myBenefits': myBenefits,
        'audioMarks': audioMarks,
      });

  /// Returns false if the text isn't a valid backup.
  bool importBackup(String text) {
    try {
      final m = jsonDecode(text.trim()) as Map<String, dynamic>;
      if (m['app'] != 'alemad') return false;
      favorites = ((m['favorites'] ?? []) as List).map((e) => '$e').toSet();
      readLater = ((m['readLater'] ?? []) as List).map((e) => '$e').toSet();
      recentSearches = ((m['recentSearches'] ?? []) as List).map((e) => '$e').toList();
      readLog = ((m['readLog'] ?? {}) as Map<String, dynamic>)
          .map((k, v) => MapEntry(k, (v as List).map((e) => '$e').toSet()));
      fontFamily = (m['fontFamily'] ?? fontFamily) as String;
      palette = (m['palette'] ?? palette) as String;
      fontScale = ((m['fontScale'] ?? fontScale) as num).toDouble();
      readingScale = ((m['readingScale'] ?? readingScale) as num).toDouble();
      mergePersonal(m['myBenefits'] as List?, m['audioMarks'] as List?);
      _prefs.setStringList('favorites', favorites.toList());
      _prefs.setStringList('readLater', readLater.toList());
      _prefs.setStringList('recentSearches', recentSearches);
      _prefs.setString('readLog', jsonEncode(readLog.map((k, v) => MapEntry(k, v.toList()))));
      _prefs.setString('fontFamily', fontFamily);
      _prefs.setString('palette', palette);
      _prefs.setDouble('fontScale', fontScale);
      _prefs.setDouble('readingScale', readingScale);
      notifyListeners();
      return true;
    } catch (_) {
      return false;
    }
  }

  // ---- «فوائدي المحفوظة» and audio bookmarks (kept on the phone, backed up
  // with the saved lists in the same account document — no extra reads).
  List<Map<String, dynamic>> _jsonList(String key) {
    try {
      return [for (final e in jsonDecode(_prefs.safeString(key) ?? '[]') as List) Map<String, dynamic>.from(e as Map)];
    } catch (_) {
      return [];
    }
  }

  /// {t: text, s: source, at: millis}
  List<Map<String, dynamic>> get myBenefits => _jsonList('myBenefits');

  /// {u: play link, title: recording, sec: position, note, at}
  List<Map<String, dynamic>> get audioMarks => _jsonList('audioMarks');

  void _saveList(String key, List<Map<String, dynamic>> l) {
    _prefs.setString(key, jsonEncode(l));
    notifyListeners();
    onSavedListsChanged?.call();
  }

  void addBenefit(String text, String source) {
    final t = text.trim();
    if (t.isEmpty) return;
    _saveList('myBenefits', [
      {'t': t.length > 1200 ? t.substring(0, 1200) : t, 's': source, 'at': DateTime.now().millisecondsSinceEpoch},
      ...myBenefits,
    ]);
  }

  void removeBenefit(int at) => _saveList('myBenefits', myBenefits.where((b) => b['at'] != at).toList());

  void addAudioMark(String url, String title, int sec, String note) => _saveList('audioMarks', [
        {'u': url, 'title': title, 'sec': sec, 'note': note.trim(), 'at': DateTime.now().millisecondsSinceEpoch},
        ...audioMarks,
      ]);

  void removeAudioMark(int at) => _saveList('audioMarks', audioMarks.where((b) => b['at'] != at).toList());

  /// Joins the lists from the account with the ones on this phone (by time).
  void mergePersonal(List? benefits, List? marks) {
    List<Map<String, dynamic>> join(List<Map<String, dynamic>> mine, List? theirs) {
      final out = {for (final e in mine) '${e['at']}': e};
      for (final e in theirs ?? const []) {
        if (e is Map) out.putIfAbsent('${e['at']}', () => Map<String, dynamic>.from(e));
      }
      return out.values.toList()..sort((a, b) => ((b['at'] ?? 0) as num).compareTo((a['at'] ?? 0) as num));
    }

    _prefs.setString('myBenefits', jsonEncode(join(myBenefits, benefits)));
    _prefs.setString('audioMarks', jsonEncode(join(audioMarks, marks)));
    notifyListeners();
  }

  bool isReadLater(String id) => readLater.contains(id);

  void toggleReadLater(String id) {
    if (!readLater.remove(id)) readLater.add(id);
    _prefs.setStringList('readLater', readLater.toList());
    notifyListeners();
    onSavedListsChanged?.call();
  }

  List<Fatwa> get readLaterFatwas => fatwas.where((f) => readLater.contains(f.id)).toList();

  void addRecentSearch(String q) {
    q = q.trim();
    if (q.length < 2) return;
    recentSearches.remove(q);
    recentSearches.insert(0, q);
    if (recentSearches.length > 10) recentSearches = recentSearches.sublist(0, 10);
    _prefs.setStringList('recentSearches', recentSearches);
    notifyListeners();
  }

  void removeRecentSearch(String q) {
    recentSearches = [...recentSearches]..remove(q);
    _prefs.setStringList('recentSearches', recentSearches);
    notifyListeners();
  }

  void clearRecentSearches() {
    recentSearches = [];
    _prefs.setStringList('recentSearches', recentSearches);
    notifyListeners();
  }

  void setDailyNotification(bool v) {
    dailyNotification = v;
    _prefs.setBool('dailyNotification', v);
    notifyListeners();
  }

  // ---- Folders of saved answers (named by the reader) -------------------
  Map<String, List<String>> folders = {};

  void _saveFolders() {
    _prefs.setString('folders', jsonEncode(folders));
    notifyListeners();
  }

  bool addFolder(String name) {
    final n = name.trim();
    if (n.isEmpty || folders.containsKey(n)) return false;
    folders[n] = [];
    _saveFolders();
    return true;
  }

  void deleteFolder(String name) {
    folders.remove(name);
    _saveFolders();
  }

  void toggleInFolder(String name, String id) {
    final list = folders.putIfAbsent(name, () => []);
    if (!list.remove(id)) list.add(id);
    _saveFolders();
  }

  List<Fatwa> folderFatwas(String name) {
    final ids = folders[name] ?? const [];
    return fatwas.where((f) => ids.contains(f.id)).toList();
  }

  List<Fatwa> byTag(String tag) => fatwas.where((f) => f.tags.contains(tag)).toList();

  bool isFavorite(String id) => favorites.contains(id);

  void toggleFavorite(String id) {
    if (!favorites.remove(id)) favorites.add(id);
    _prefs.setStringList('favorites', favorites.toList());
    notifyListeners();
    onSavedListsChanged?.call();
  }

  List<Fatwa> get favoriteFatwas => fatwas.where((f) => favorites.contains(f.id)).toList();

  /// Optional: dark from sunset to dawn (about 6 pm to 5 am), light by day.
  bool autoNight = false;

  void setAutoNight(bool v) {
    autoNight = v;
    _prefs.setBool('autoNight', v);
    notifyListeners();
  }

  ThemeMode get effectiveThemeMode {
    if (!autoNight) return themeMode;
    final h = DateTime.now().hour;
    return h >= 18 || h < 5 ? ThemeMode.dark : ThemeMode.light;
  }

  /// Where the reader stopped inside a long answer (scroll offset).
  double readPosition(String id) => _prefs.safeDouble('pos_$id') ?? 0;

  void saveReadPosition(String id, double offset) {
    if (offset < 400) {
      _prefs.remove('pos_$id');
    } else {
      _prefs.setDouble('pos_$id', offset);
    }
  }

  void setThemeMode(ThemeMode m) {
    themeMode = m;
    _prefs.setInt('themeMode', m.index);
    notifyListeners();
  }

  void setFontScale(double v) {
    fontScale = v;
    _prefs.setDouble('fontScale', v);
    notifyListeners();
  }

  bool get onboarded => _prefs.safeBool('onboarded') ?? false;

  void setOnboarded() => _prefs.setBool('onboarded', true);
}
