import 'repository.dart' show normalizeArabic;
import '../config.dart';
import 'hijri.dart';

class Chapter {
  final String id;
  final String name;
  final String icon;

  Chapter({required this.id, required this.name, required this.icon});

  factory Chapter.fromJson(Map<String, dynamic> j) => Chapter(
        id: j['id'] as String,
        name: j['name'] as String,
        icon: (j['icon'] ?? '') as String,
      );
}

/// A fatwa, article or دعوية letter.
class Fatwa {
  final String id;
  String chapter;
  final String type; // fatwa | article | letter
  String title;
  String question;
  String answer;
  final List<String> tags;
  final String date;
  final String source;

  /// Sub-chapter name inside the chapter ('' = none).
  String sub;

  /// Link to a voice recording of the answer ('' = none).
  final String audio;

  /// A piece the sheikh kept as a picture (most of his short poems), and the file beside a text.
  final List<String> images;
  final String file;

  /// Normalized text for search, built the first time it is needed
  /// (so opening the app stays fast with thousands of answers).
  String? _search;
  String _chapterName = '';
  String get searchText => _search ??= normalizeArabic('$title $question $answer ${tags.join(' ')} $_chapterName');
  set searchText(String v) => _search = v;

  String? _titleNorm;
  String get titleNorm => _titleNorm ??= normalizeArabic('$title $question');

  void resetSearch(String chapterName) {
    _chapterName = chapterName;
    _search = null;
    _titleNorm = null;
  }

  Fatwa({
    required this.id,
    required this.chapter,
    required this.type,
    required this.title,
    required this.question,
    required this.answer,
    required this.tags,
    required this.date,
    required this.source,
    this.sub = '',
    this.audio = '',
    this.images = const [],
    this.file = '',
  });

  /// What the server writes for the apps that cannot show the picture.
  static String textOf(Map j, String text) =>
      (j['img'] as List? ?? const []).isNotEmpty && text.startsWith('هذا المكتوب محفوظ صورةً') ? '' : text;

  factory Fatwa.fromJson(Map<String, dynamic> j) => Fatwa(
        id: '${j['id']}',
        chapter: (j['chapter'] ?? 'mutafarriq') as String,
        type: (j['type'] ?? 'fatwa') as String,
        title: (j['title'] ?? '') as String,
        question: (j['question'] ?? '') as String,
        answer: textOf(j, (j['answer'] ?? '') as String),
        tags: ((j['tags'] ?? []) as List).map((e) => '$e').toList(),
        date: (j['date'] ?? '') as String,
        source: (j['source'] ?? '') as String,
        sub: '${j['sub'] ?? ''}',
        audio: '${j['audio'] ?? ''}',
        images: [for (final u in (j['img'] as List? ?? const [])) '$u'],
        file: '${j['file'] ?? ''}',
      );

  /// «الاثنين 19 رجب 1448 هـ، الموافق 28 ديسمبر 2026 م», or '' without a date.
  String get longDate => Hijri.long(date);

  String get typeLabel {
    if (tags.contains('القصائد')) return 'قصيدة';
    switch (type) {
      case 'article':
        return 'مقال';
      case 'letter':
        return 'رسالة دعوية';
      default:
        return 'جواب';
    }
  }

  String get shareText {
    final b = StringBuffer('📜 $title\n\n');
    if (question.isNotEmpty) b.write('❓ السؤال:\n$question\n\n');
    if (answer.isNotEmpty) b.write(question.isNotEmpty ? '✅ الجواب:\n$answer\n\n' : '$answer\n\n');
    if (question.isNotEmpty && longDate.isNotEmpty) b.write('📅 $longDate\n');
    b.write('— الشيخ سلمان بن صالح العماد حفظه الله\n\n');
    b.write('🔗 رابط الجواب:\n${AppConfig.fatwaLink(id)}');
    return b.toString();
  }
}

class Book {
  final String id; // Google Drive file id, or «site-N» for a book of the sheikh's site
  final String title;
  final String folder;

  /// For a book of the sheikh's site: where its PDF is, its other copy, its
  /// cover, a word about it, and its level in «مفتاح العلوم» (1-7, 0 for the
  /// whole set, -1 for other books).
  final String url, source, cover, about;
  final int level;

  Book({
    required this.id,
    required this.title,
    required this.folder,
    this.url = '',
    this.source = '',
    this.cover = '',
    this.about = '',
    this.level = -1,
  });

  factory Book.fromJson(Map<String, dynamic> j) => Book(
        id: '${j['id']}',
        title: (j['title'] ?? '') as String,
        folder: (j['folder'] ?? '') as String,
      );

  /// Direct download (used inside the app; the link is never shown).
  String get downloadUrl =>
      url.isNotEmpty ? url : 'https://drive.usercontent.google.com/download?id=$id&export=download&confirm=t';

  /// The links tried in turn when the app downloads the book.
  List<String> get downloadUrls => url.isNotEmpty
      ? [url, if (source.isNotEmpty && source != url) source]
      : [downloadUrl, 'https://drive.google.com/uc?export=download&id=$id&confirm=t'];

  /// On the website, books open in the browser's own viewer.
  String get previewUrl => url.isNotEmpty ? url : 'https://drive.google.com/file/d/$id/view';
}

class SocialLink {
  final String platform;
  final String name;
  final String url;

  SocialLink({required this.platform, required this.name, required this.url});

  factory SocialLink.fromJson(Map<String, dynamic> j) => SocialLink(
        platform: (j['platform'] ?? '') as String,
        name: (j['name'] ?? '') as String,
        url: (j['url'] ?? '') as String,
      );
}

/// One post from the sheikh's Telegram channel, word for word.
class ChannelPost {
  final int id;
  final String text;
  final String date;
  late final String searchText = normalizeArabic(text);

  /// When the post became an answer in the app, its id.
  final String fatwaId;

  ChannelPost({required this.id, required this.text, required this.date, this.fatwaId = ''});

  factory ChannelPost.fromJson(Map<String, dynamic> j) =>
      ChannelPost(id: (j['id'] as num).toInt(), text: '${j['text'] ?? ''}', date: '${j['date'] ?? ''}');

  String get link => 'https://t.me/salmansalehalemad/$id';

  String get firstLine {
    final l = text.split('\n').map((e) => e.trim()).firstWhere((e) => e.isNotEmpty, orElse: () => '');
    return l.length > 90 ? '${l.substring(0, 90)}…' : l;
  }
}

class Video {
  final String id; // YouTube video id
  final String title;
  final String published;

  Video({required this.id, required this.title, required this.published});

  factory Video.fromJson(Map<String, dynamic> j) => Video(
        id: '${j['id']}',
        title: (j['title'] ?? '') as String,
        published: (j['published'] ?? '') as String,
      );

  Map<String, dynamic> toJson() => {'id': id, 'title': title, 'published': published};

  String get url => 'https://www.youtube.com/watch?v=$id';
  String get thumbnail => 'https://i.ytimg.com/vi/$id/hqdefault.jpg';
}
