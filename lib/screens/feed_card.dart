import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart' hide Icon;

import '../data/models.dart';
import '../data/repository.dart';
import '../services/site_data.dart';
import '../theme.dart';
import '../ui/cards.dart';
import '../ui/kit.dart';
import '../ui/sf.dart';
import '../widgets/common.dart' show openFatwa, readMinutes, readTimeText;
import '../widgets/source_book.dart' show openBook;
import 'audio_library.dart';
import 'content_screens.dart' show VideoCard;
import 'site_screens.dart' show playTracks;

/// A recording of the site as it stands in the long list: it plays inside its own series.
class FeedTrack {
  final SiteList list;
  final List<SiteTrack> all;
  final int at;
  const FeedTrack(this.list, this.all, this.at);
}

/// One piece of the long list on the home page, whatever it is.
class FeedCard extends StatelessWidget {
  final Object item;
  const FeedCard({super.key, required this.item});

  static const _gap = EdgeInsets.fromLTRB(16, 0, 16, 12);

  @override
  Widget build(BuildContext context) {
    final it = item;
    if (it is Fatwa) return _text(context, it);
    if (it is FeedTrack) return _sound(context, it.all[it.at].title, it.list.name, () => playTracks(context, it.list, it.all, it.at));
    if (it is Recording) {
      return _sound(context, it.title, [if (it.dur.isNotEmpty) it.dur, it.date].join(' · '), () => openRecording(context, it, list: [it]));
    }
    if (it is Book) return _book(context, it);
    if (it is Video) return Padding(padding: _gap, child: VideoCard(video: it));
    return const SizedBox.shrink();
  }

  Widget _tag(BuildContext context, IconData icon, String name) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(gradient: toneGrad(context, alpha: isDark(context) ? .18 : .10), borderRadius: BorderRadius.circular(20)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 13, color: accentOf(context)),
          const SizedBox(width: 5),
          Text(name, style: TextStyle(fontFamily: kUiFont, fontSize: 12, fontWeight: FontWeight.w700, color: accentOf(context))),
        ]),
      );

  /// The question, shaded, so it is told from the answer at a glance.
  Widget _questionBox(BuildContext context, Widget text) => Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
        decoration: BoxDecoration(
          color: accentOf(context).withValues(alpha: isDark(context) ? .16 : .08),
          borderRadius: BorderRadius.circular(16),
          border: BorderDirectional(start: BorderSide(color: accentOf(context), width: 3.5)),
        ),
        child: text,
      );

  Widget _text(BuildContext context, Fatwa f) {
    final repo = Repository.instance;
    final poem = f.tags.contains('القصائد');
    final body = (f.question.isNotEmpty ? f.question : f.answer).trim();
    final head = body.length > 420 ? body.substring(0, 420) : body;
    Widget words(String t, int lines) => Text(poem ? t : t.replaceAll(RegExp(r'\s*\n\s*'), ' '),
        maxLines: lines,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontFamily: 'Amiri', fontSize: 17.5, height: 1.8, color: inkOf(context).withValues(alpha: .82)));
    return Sheet(
      margin: _gap,
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
      onTap: () => openFatwa(context, f),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          _tag(context, poem ? CupertinoIcons.pencil_outline : (f.question.isNotEmpty ? CupertinoIcons.chat_bubble_text : CupertinoIcons.doc_text),
              poem ? 'قصيدة' : f.typeLabel),
          const SizedBox(width: 8),
          Expanded(
            child: Text(repo.chapterName(f.chapter),
                maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: kUiFont, fontSize: 12.5, color: mutedOf(context))),
          ),
          Text(readTimeText(readMinutes(f)), style: TextStyle(fontFamily: kUiFont, fontSize: 12, color: mutedOf(context))),
        ]),
        const SizedBox(height: 10),
        Text(f.title,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontFamily: kUiFont, fontSize: 17, fontWeight: FontWeight.w800, height: 1.55, color: inkOf(context))),
        if (head.isNotEmpty) ...[
          const SizedBox(height: 6),
          if (f.question.isNotEmpty) _questionBox(context, words(head, 4)) else words(head, poem ? 6 : 4),
        ],
        if (f.images.isNotEmpty) ...[
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: Image.network(f.images.first,
                width: double.infinity, height: 190, fit: BoxFit.cover, cacheWidth: 900, alignment: Alignment.topCenter,
                errorBuilder: (_, __, ___) => const SizedBox.shrink()),
          ),
        ],
        if (f.longDate.isNotEmpty && f.question.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(f.longDate, style: TextStyle(fontFamily: kUiFont, fontSize: 12, height: 1.5, color: mutedOf(context))),
        ],
      ]),
    );
  }

  Widget _sound(BuildContext context, String title, String sub, VoidCallback play) => SoftCard(
        radius: 26,
        tint: toneLesson,
        margin: _gap,
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        onTap: play,
        child: Row(children: [
          Container(
            width: 50,
            height: 50,
            decoration: BoxDecoration(shape: BoxShape.circle, gradient: toneGrad(context)),
            child: Icon(CupertinoIcons.play_fill, size: 22, color: isDark(context) ? Colors.black : Colors.white),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontFamily: kUiFont, fontSize: 16, fontWeight: FontWeight.w700, height: 1.5, color: inkOf(context))),
              const SizedBox(height: 2),
              Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: kUiFont, fontSize: 12.8, color: mutedOf(context))),
            ]),
          ),
        ]),
      );

  Widget _book(BuildContext context, Book b) => SoftCard(
        radius: 26,
        tint: toneBook,
        margin: _gap,
        onTap: () => openBook(context, b),
        child: Row(children: [
          BookFace(b, width: 62),
          const SizedBox(width: 16),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _tag(context, CupertinoIcons.book, 'كتاب'),
              const SizedBox(height: 8),
              Text(b.title,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontFamily: kUiFont, fontSize: 16.5, fontWeight: FontWeight.w700, height: 1.5, color: inkOf(context))),
            ]),
          ),
        ]),
      );
}

/// A book as it stands on a shelf: its own cover, or one drawn in the app's colours, with the fold of the binding.
class BookFace extends StatelessWidget {
  final Book b;
  final double width;
  const BookFace(this.b, {super.key, this.width = 110});

  @override
  Widget build(BuildContext context) {
    final h = width * 1.42;
    final dark = isDark(context);
    const pairs = [
      (Color(0xFF8B5A27), Color(0xFF5C3D22)),
      (Color(0xFF7A5A1E), Color(0xFF473311)),
      (Color(0xFF2F5C66), Color(0xFF17323A)),
      (Color(0xFF3A4B6B), Color(0xFF1D2740)),
    ];
    final (c1, c2) = pairs[b.title.hashCode.abs() % pairs.length];
    const gold = Color(0xFFE6CF9A);
    final drawn = DecoratedBox(
      decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft, colors: [c1, c2])),
      child: Padding(
        padding: EdgeInsets.fromLTRB(width * .07, width * .08, width * .13, width * .08),
        child: DecoratedBox(
          decoration: BoxDecoration(border: Border.all(color: gold.withValues(alpha: .6), width: .9), borderRadius: BorderRadius.circular(width * .04)),
          child: Padding(
            padding: EdgeInsets.all(width * .05),
            child: Center(
              child: Text(b.title,
                  textAlign: TextAlign.center,
                  maxLines: 5,
                  overflow: TextOverflow.ellipsis,
                  textScaler: TextScaler.noScaling,
                  style: TextStyle(fontFamily: 'Amiri', fontWeight: FontWeight.w700, fontSize: width * .115, height: 1.45, color: gold)),
            ),
          ),
        ),
      ),
    );
    final r = BorderRadius.horizontal(right: Radius.circular(width * .025), left: Radius.circular(width * .05));
    return Container(
      width: width,
      height: h,
      decoration: BoxDecoration(borderRadius: r, boxShadow: [
        BoxShadow(color: Colors.black.withValues(alpha: dark ? .5 : .20), blurRadius: width * .12, offset: Offset(-width * .02, width * .06)),
      ]),
      child: ClipRRect(
        borderRadius: r,
        child: Stack(fit: StackFit.expand, children: [
          b.cover.startsWith('http')
              ? Image.network(b.cover, fit: BoxFit.cover, cacheWidth: (width * 3).round(), errorBuilder: (_, __, ___) => drawn, loadingBuilder: (_, w, p) => p == null ? w : drawn)
              : drawn,
          Positioned(
            right: 0,
            top: 0,
            bottom: 0,
            width: width * .11,
            child: const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                    begin: Alignment.centerRight,
                    end: Alignment.centerLeft,
                    stops: [0, .35, .55, 1],
                    colors: [Color(0x40000000), Color(0x0A000000), Color(0x30FFFFFF), Color(0x00FFFFFF)]),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}
