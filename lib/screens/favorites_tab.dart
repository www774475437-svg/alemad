import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart' hide Icon;

import '../data/models.dart';
import '../data/repository.dart';
import '../services/cloud.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../ui/kit.dart' hide kTones;
import '../ui/sf.dart';
import 'site_screens.dart' show SeriesRow, playTracks, fieldIcon;
import '../services/site_data.dart';

/// Saved answers, «اقرأ لاحقاً», and the reader's own folders.
class FavoritesTab extends StatelessWidget {
  const FavoritesTab({super.key});

  @override
  Widget build(BuildContext context) {
    final repo = Repository.instance;
    return DefaultTabController(
      length: 4,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('المحفوظات'),
          bottom: const TabBar(
            tabAlignment: TabAlignment.fill,
            tabs: [
              Tab(icon: Icon(CupertinoIcons.star_fill), text: 'الدروس'),
              Tab(icon: Icon(Sf.bookmark), text: 'الأجوبة'),
              Tab(icon: Icon(Sf.watch_later), text: 'اقرأ لاحقاً'),
              Tab(icon: Icon(Sf.folder), text: 'مجلداتي'),
            ],
          ),
        ),
        body: ListenableBuilder(
          listenable: repo,
          builder: (context, _) => TabBarView(
            children: [
              const StarredLessons(),
              _List(
                edited: true,
                items: repo.favoriteFatwas,
                empty: const EmptyState(
                  icon: Sf.bookmark_border,
                  text: 'لم تحفظ شيئاً بعد.\nاضغط علامة الحفظ في أي جواب لتجده هنا.',
                ),
              ),
              _List(
                items: repo.readLaterFatwas,
                empty: const EmptyState(
                  icon: Sf.watch_later_outlined,
                  text: 'القائمة فارغة.\nاضغط علامة الساعة في أي جواب لتقرأه لاحقاً.',
                ),
              ),
              const _Folders(),
            ],
          ),
        ),
      ),
    );
  }
}

class _List extends StatelessWidget {
  final List<Fatwa> items;
  final Widget empty;
  final bool edited;
  const _List({required this.items, required this.empty, this.edited = false});

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return empty;
    return ListenableBuilder(
      listenable: Cloud.instance,
      builder: (context, _) {
        final changed = edited ? Cloud.instance.editedSaved : const <String>{};
        return ListView.builder(
          itemCount: items.length,
          itemBuilder: (context, i) => changed.contains(items[i].id)
              ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Container(
                    margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(color: kGold.withValues(alpha: .18), borderRadius: BorderRadius.circular(8)),
                    child: const Text('✎ عدّل الشيخ هذا الجواب', style: TextStyle(color: kGoldChip, fontSize: 12.5, fontWeight: FontWeight.bold)),
                  ),
                  FatwaTile(fatwa: items[i]),
                ])
              : FatwaTile(fatwa: items[i]),
        );
      },
    );
  }
}

/// Asks for a folder name and creates it. Returns the name, or null.
Future<String?> askNewFolder(BuildContext context) async {
  final c = TextEditingController();
  final name = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('مجلد جديد'),
      content: TextField(
        controller: c,
        autofocus: true,
        maxLength: 30,
        decoration: const InputDecoration(hintText: 'مثل: للخطبة', border: OutlineInputBorder()),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
        FilledButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: const Text('إنشاء')),
      ],
    ),
  );
  if (name == null || name.isEmpty) return null;
  Repository.instance.addFolder(name);
  return name;
}

/// Bottom sheet: put this answer in (or take it out of) the reader's folders.
void showFolderSheet(BuildContext context, Fatwa fatwa) {
  final repo = Repository.instance;
  showModalBottomSheet(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: ListenableBuilder(
        listenable: repo,
        builder: (ctx, _) => ListView(
          shrinkWrap: true,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text('أضف الجواب إلى مجلد',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            ),
            for (final name in repo.folders.keys)
              CheckboxListTile(
                value: repo.folders[name]!.contains(fatwa.id),
                title: Text(name),
                secondary: const Icon(Sf.folder_outlined, color: kGold),
                onChanged: (_) => repo.toggleInFolder(name, fatwa.id),
              ),
            ListTile(
              leading: const Icon(Sf.create_new_folder_outlined),
              title: const Text('مجلد جديد'),
              onTap: () async {
                final name = await askNewFolder(ctx);
                if (name != null) repo.toggleInFolder(name, fatwa.id);
              },
            ),
          ],
        ),
      ),
    ),
  );
}

class _Folders extends StatelessWidget {
  const _Folders();

  @override
  Widget build(BuildContext context) {
    final repo = Repository.instance;
    final names = repo.folders.keys.toList();
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        if (names.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 40),
            child: EmptyState(
              icon: Sf.folder_open,
              text: 'لا مجلدات بعد.\nأنشئ مجلداً باسم تختاره، ثم أضف إليه الأجوبة من زر «أضف إلى مجلد» تحت الجواب.',
            ),
          ),
        for (final name in names)
          Card(
            child: ListTile(
              leading: const Icon(Sf.folder, color: kGold),
              title: Text(name, style: const TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Text('${repo.folderFatwas(name).length} جواب'),
              trailing: IconButton(
                tooltip: 'حذف المجلد',
                icon: const Icon(Sf.delete_outline),
                onPressed: () async {
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: Text('حذف مجلد «$name»؟'),
                      content: const Text('يُحذف المجلد فقط، والأجوبة نفسها تبقى في التطبيق.'),
                      actions: [
                        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
                        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حذف')),
                      ],
                    ),
                  );
                  if (ok == true) repo.deleteFolder(name);
                },
              ),
              onTap: () => Navigator.of(context)
                  .push(MaterialPageRoute(builder: (_) => FolderScreen(name: name))),
            ),
          ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
          icon: const Icon(Sf.create_new_folder_outlined),
          label: const Text('مجلد جديد'),
          onPressed: () => askNewFolder(context),
        ),
      ],
    );
  }
}

class FolderScreen extends StatelessWidget {
  final String name;
  const FolderScreen({super.key, required this.name});

  @override
  Widget build(BuildContext context) {
    final repo = Repository.instance;
    return Scaffold(
      appBar: AppBar(title: Text(name)),
      body: ListenableBuilder(
        listenable: repo,
        builder: (context, _) {
          final items = repo.folderFatwas(name);
          if (items.isEmpty) {
            return const EmptyState(
                icon: Sf.folder_open, text: 'المجلد فارغ.\nأضف إليه من زر «أضف إلى مجلد» تحت أي جواب.');
          }
          return ListView.builder(
            itemCount: items.length,
            itemBuilder: (context, i) => FatwaTile(fatwa: items[i]),
          );
        },
      ),
    );
  }
}

/// All answers that carry one tag.
class TagScreen extends StatelessWidget {
  final String tag;
  const TagScreen({super.key, required this.tag});

  @override
  Widget build(BuildContext context) {
    final repo = Repository.instance;
    return Scaffold(
      appBar: AppBar(title: Text('#$tag')),
      body: ListenableBuilder(
        listenable: repo,
        builder: (context, _) {
          final items = repo.byTag(tag);
          if (items.isEmpty) {
            return const EmptyState(icon: Sf.tag, text: 'لا توجد أجوبة بهذا الوسم.');
          }
          return ListView.builder(
            itemCount: items.length,
            itemBuilder: (context, i) => FatwaTile(fatwa: items[i]),
          );
        },
      ),
    );
  }
}


/// The series and the lessons he marked with a star.
class StarredLessons extends StatefulWidget {
  const StarredLessons({super.key});
  @override
  State<StarredLessons> createState() => _StarredLessonsState();
}

class _StarredLessonsState extends State<StarredLessons> {
  final _lists = <String, List<SiteTrack>>{};
  final _asked = <String>{};

  void _want(String key) {
    if (!_asked.add(key)) return;
    SiteData.instance.tracks(key).then((t) {
      if (mounted) setState(() => _lists[key] = t);
    });
  }

  @override
  Widget build(BuildContext context) {
    final repo = Repository.instance, site = SiteData.instance;
    final series = [
      for (final f in repo.favorites)
        if (f.startsWith('series:')) if (site.listOf(f.substring(7)) case final l?) l
    ];
    final tracks = <(SiteList, List<SiteTrack>, int)>[];
    var waiting = false;
    for (final f in repo.favorites) {
      if (!f.startsWith('track:')) continue;
      final p = f.substring(6).split('/');
      final l = p.length == 2 ? site.listOf(p[0]) : null;
      if (l == null) continue;
      _want(l.key);
      final t = _lists[l.key];
      if (t == null) {
        waiting = true;
        continue;
      }
      final i = t.indexWhere((x) => '${x.id}' == p[1]);
      if (i >= 0) tracks.add((l, t, i));
    }
    if (series.isEmpty && tracks.isEmpty) {
      return waiting
          ? const Center(child: CircularProgressIndicator())
          : const EmptyState(icon: CupertinoIcons.star, text: 'لا دروس في المفضلة بعد.\nاضغط النجمة بجانب أي درس أو سلسلة لتجدها هنا.');
    }
    return ListView(padding: const EdgeInsets.only(top: 6, bottom: 40), children: [
      if (series.isNotEmpty) GroupCard(title: 'السلاسل', children: [for (final l in series) SeriesRow(list: l, icon: fieldIcon(l.name), lessons: l.key.startsWith('c'))]),
      if (tracks.isNotEmpty)
        GroupCard(title: 'الدروس', children: [
          for (final (l, t, i) in tracks)
            GroupTile(
              icon: CupertinoIcons.mic_fill,
              title: t[i].title,
              subtitle: l.name,
              trailing: InkResponse(
                  onTap: () => repo.toggleFavorite('track:${l.key}/${t[i].id}'), child: const Icon(CupertinoIcons.star_fill, size: 20, color: Color(0xFFFF9500))),
              onTap: () => playTracks(context, l, t, i),
            ),
        ]),
    ]);
  }
}
