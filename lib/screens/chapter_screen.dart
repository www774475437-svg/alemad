import 'package:flutter/material.dart' hide Icon;

import '../data/models.dart';
import '../data/repository.dart';
import '../services/cloud.dart';
import '../services/quiz.dart';
import 'quiz_screens.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../ui/sf.dart';

class ChapterScreen extends StatefulWidget {
  final Chapter chapter;
  const ChapterScreen({super.key, required this.chapter});

  @override
  State<ChapterScreen> createState() => _ChapterScreenState();
}

class _ChapterScreenState extends State<ChapterScreen> {
  String _filter = 'all'; // all | fatwa | article | letter
  String _sort = 'new'; // new | old | popular | short | alpha
  bool _unreadOnly = false;
  String _sub = '';
  Map<String, int> _views = {};

  @override
  void initState() {
    super.initState();
    Quiz.instance.load();
    Cloud.instance.viewCounts().then((v) {
      if (mounted) setState(() => _views = v);
    });
  }

  @override
  Widget build(BuildContext context) {
    final repo = Repository.instance;
    return Scaffold(
      appBar: AppBar(
        title: Text('باب ${widget.chapter.name}'),
        actions: [
          ListenableBuilder(
            listenable: repo,
            builder: (context, _) {
              final on = repo.follows(widget.chapter.id);
              return IconButton(
                tooltip: on ? 'إلغاء متابعة الباب' : 'تابِع الباب: أُخبرك بكل جواب جديد فيه',
                icon: Icon(on ? Sf.notifications_active : Sf.notifications_none, color: on ? kGold : null),
                onPressed: () {
                  repo.toggleFollowChapter(widget.chapter.id);
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                      content: Text(on
                          ? 'ألغيت متابعة باب ${widget.chapter.name}'
                          : 'تابعت باب ${widget.chapter.name}: يصلك إشعار بكل جواب جديد فيه')));
                },
              );
            },
          ),
          PopupMenuButton<String>(
            tooltip: 'الترتيب',
            icon: const Icon(Sf.sort),
            initialValue: _sort,
            onSelected: (v) => setState(() => _sort = v),
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'new', child: Text('الأحدث أولاً')),
              PopupMenuItem(value: 'old', child: Text('الأقدم أولاً')),
              PopupMenuItem(value: 'popular', child: Text('الأكثر قراءة')),
              PopupMenuItem(value: 'short', child: Text('الأقصر أولاً')),
              PopupMenuItem(value: 'alpha', child: Text('ترتيب أبجدي')),
            ],
          ),
        ],
      ),
      body: ListenableBuilder(
        listenable: Listenable.merge([repo, Cloud.instance, Quiz.instance]),
        builder: (context, _) {
          final all = repo.byChapter(widget.chapter.id);
          final read = repo.everRead;
          final readCount = all.where((f) => read.contains(f.id)).length;
          final subs = [
            ...?Cloud.instance.subs[widget.chapter.id],
            for (final f in all)
              if (f.sub.isNotEmpty) f.sub,
          ].toSet().toList();
          var items = _filter == 'all' ? all : all.where((f) => f.type == _filter).toList();
          if (_sub.isNotEmpty) items = items.where((f) => f.sub == _sub).toList();
          if (_unreadOnly) items = items.where((f) => !read.contains(f.id)).toList();
          if (_sort == 'new') {
            items = items.reversed.toList();
          } else if (_sort == 'popular') {
            // From the counts file the server makes (no extra reads).
            items = [...items]..sort((a, b) => (_views[b.id] ?? 0).compareTo(_views[a.id] ?? 0));
          } else if (_sort == 'short') {
            items = [...items]..sort((a, b) => a.answer.length.compareTo(b.answer.length));
          } else if (_sort == 'alpha') {
            items = [...items]..sort((a, b) => normalizeArabic(a.title).compareTo(normalizeArabic(b.title)));
          }
          final tests = Quiz.instance.inSeries(widget.chapter.id);
          return Column(
            children: [
              if (tests.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(44)),
                    icon: const Icon(Sf.quiz_outlined),
                    label: Text('اختبر نفسك (${tests.length} أسئلة)'),
                    onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                        builder: (_) => SeriesTestScreen(chapter: widget.chapter.id, name: widget.chapter.name))),
                  ),
                ),
              if (subs.isNotEmpty)
                SizedBox(
                  height: 54,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
                    children: [
                      for (final name in ['', ...subs])
                        Padding(
                          padding: const EdgeInsetsDirectional.only(end: 8),
                          child: ChoiceChip(
                            avatar: name.isEmpty ? null : const Icon(Sf.subdirectory_arrow_left, size: 16),
                            label: Text(name.isEmpty ? 'كل الباب' : name),
                            selected: _sub == name,
                            onSelected: (_) => setState(() => _sub = name),
                          ),
                        ),
                    ],
                  ),
                ),
              if (all.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('قرأت $readCount من ${all.length}',
                                style: const TextStyle(fontSize: 13, color: Colors.grey)),
                            const SizedBox(height: 5),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(6),
                              child: LinearProgressIndicator(
                                  value: readCount / all.length, minHeight: 7),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      FilterChip(
                        label: const Text('ما لم أقرأه'),
                        selected: _unreadOnly,
                        onSelected: (v) => setState(() => _unreadOnly = v),
                      ),
                    ],
                  ),
                ),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.all(10),
                child: Row(
                  children: [
                    for (final (key, label) in const [
                      ('all', 'الكل'),
                      ('fatwa', 'أجوبة'),
                      ('article', 'مقالات'),
                      ('letter', 'رسائل'),
                    ])
                      Padding(
                        padding: const EdgeInsets.only(left: 6),
                        child: ChoiceChip(
                          label: Text(label),
                          selected: _filter == key,
                          onSelected: (_) => setState(() => _filter = key),
                        ),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: items.isEmpty
                    ? EmptyState(
                        icon: _unreadOnly && all.isNotEmpty ? Sf.task_alt : Sf.hourglass_empty,
                        text: _unreadOnly && all.isNotEmpty
                            ? 'قرأت كل ما في هذا الباب، بارك الله فيك.'
                            : 'لا توجد مواد في هذا الباب بعد،\nوستُضاف قريباً بإذن الله.')
                    : ListView.builder(
                        itemCount: items.length,
                        itemBuilder: (context, i) => FatwaTile(fatwa: items[i], showChapter: false),
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}
