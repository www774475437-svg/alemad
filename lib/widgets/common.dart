import 'package:flutter/material.dart';
import 'dart:ui' show ImageFilter;
import 'package:url_launcher/url_launcher.dart';

import '../data/hijri.dart';
import '../data/models.dart';
import '../data/repository.dart';
import '../theme.dart';

/// Icons the staff can give to any chapter.
const chapterIcons = <String, IconData>{
  'i_shield_outlined': Icons.shield_outlined,
  'i_mosque_outlined': Icons.mosque_outlined,
  'i_water_drop_outlined': Icons.water_drop_outlined,
  'i_volunteer_activism_outlined': Icons.volunteer_activism_outlined,
  'i_nightlight_round': Icons.nightlight_round,
  'i_flight_takeoff': Icons.flight_takeoff,
  'i_handshake_outlined': Icons.handshake_outlined,
  'i_family_restroom': Icons.family_restroom,
  'i_favorite_border': Icons.favorite_border,
  'i_alt_route': Icons.alt_route,
  'i_spa_outlined': Icons.spa_outlined,
  'i_library_books_outlined': Icons.library_books_outlined,
  'i_menu_book_outlined': Icons.menu_book_outlined,
  'i_auto_stories_outlined': Icons.auto_stories_outlined,
  'i_school_outlined': Icons.school_outlined,
  'i_gavel_outlined': Icons.gavel_outlined,
  'i_balance_outlined': Icons.balance_outlined,
  'i_account_balance_outlined': Icons.account_balance_outlined,
  'i_paid_outlined': Icons.paid_outlined,
  'i_storefront_outlined': Icons.storefront_outlined,
  'i_work_outline': Icons.work_outline,
  'i_home_outlined': Icons.home_outlined,
  'i_groups_outlined': Icons.groups_outlined,
  'i_person_outline': Icons.person_outline,
  'i_child_care_outlined': Icons.child_care_outlined,
  'i_elderly_outlined': Icons.elderly_outlined,
  'i_woman_outlined': Icons.woman_outlined,
  'i_man_outlined': Icons.man_outlined,
  'i_restaurant_outlined': Icons.restaurant_outlined,
  'i_local_drink_outlined': Icons.local_drink_outlined,
  'i_checkroom_outlined': Icons.checkroom_outlined,
  'i_medical_services_outlined': Icons.medical_services_outlined,
  'i_healing_outlined': Icons.healing_outlined,
  'i_psychology_outlined': Icons.psychology_outlined,
  'i_lightbulb_outline': Icons.lightbulb_outline,
  'i_star_border': Icons.star_border,
  'i_wb_sunny_outlined': Icons.wb_sunny_outlined,
  'i_bedtime_outlined': Icons.bedtime_outlined,
  'i_calendar_month_outlined': Icons.calendar_month_outlined,
  'i_schedule_outlined': Icons.schedule_outlined,
  'i_public_outlined': Icons.public_outlined,
  'i_travel_explore_outlined': Icons.travel_explore_outlined,
  'i_directions_car_outlined': Icons.directions_car_outlined,
  'i_phone_android_outlined': Icons.phone_android_outlined,
  'i_campaign_outlined': Icons.campaign_outlined,
  'i_record_voice_over_outlined': Icons.record_voice_over_outlined,
  'i_mic_none_outlined': Icons.mic_none_outlined,
  'i_edit_note_outlined': Icons.edit_note_outlined,
  'i_question_answer_outlined': Icons.question_answer_outlined,
  'i_help_outline': Icons.help_outline,
  'i_warning_amber_outlined': Icons.warning_amber_outlined,
  'i_block_outlined': Icons.block_outlined,
  'i_verified_outlined': Icons.verified_outlined,
  'i_security_outlined': Icons.security_outlined,
  'i_eco_outlined': Icons.eco_outlined,
  'i_park_outlined': Icons.park_outlined,
  'i_pets_outlined': Icons.pets_outlined,
  'i_agriculture_outlined': Icons.agriculture_outlined,
  'i_landscape_outlined': Icons.landscape_outlined,
  'i_terrain_outlined': Icons.terrain_outlined,
  'i_celebration_outlined': Icons.celebration_outlined,
  'i_card_giftcard_outlined': Icons.card_giftcard_outlined,
  'i_savings_outlined': Icons.savings_outlined,
  'i_receipt_long_outlined': Icons.receipt_long_outlined,
  'i_inventory_2_outlined': Icons.inventory_2_outlined,
  'i_bookmark_border': Icons.bookmark_border,
  'i_label_outline': Icons.label_outline,
  'i_flag_outlined': Icons.flag_outlined,
  'i_explore_outlined': Icons.explore_outlined,
  'i_diamond_outlined': Icons.diamond_outlined,
  'i_emoji_events_outlined': Icons.emoji_events_outlined,
  'i_front_hand_outlined': Icons.front_hand_outlined,
  'i_clean_hands_outlined': Icons.clean_hands_outlined,
  'i_self_improvement': Icons.self_improvement,
  'i_visibility_outlined': Icons.visibility_outlined,
  'i_hearing_outlined': Icons.hearing_outlined,
};

/// A sheet with all the icons; returns the key of the chosen one.
Future<String?> pickChapterIcon(BuildContext context) => showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: SizedBox(
          height: MediaQuery.of(ctx).size.height * 0.6,
          child: Column(
            children: [
              const Padding(
                padding: EdgeInsets.only(bottom: 8),
                child: Text('اختر رمز الباب', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              ),
              Expanded(
                child: GridView.count(
                  crossAxisCount: 6,
                  padding: const EdgeInsets.all(10),
                  children: [
                    for (final e in chapterIcons.entries)
                      IconButton(
                        icon: Icon(e.value, size: 28),
                        onPressed: () => Navigator.pop(ctx, e.key),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );

IconData chapterIcon(String key) {
  final chosen = chapterIcons[key];
  if (chosen != null) return chosen;
  switch (key) {
    case 'aqeedah':
      return Icons.shield_outlined;
    case 'taharah':
      return Icons.water_drop_outlined;
    case 'salah':
      return Icons.mosque_outlined;
    case 'zakah':
      return Icons.volunteer_activism_outlined;
    case 'siyam':
      return Icons.nightlight_round;
    case 'hajj':
      return Icons.flight_takeoff;
    case 'muamalat':
      return Icons.handshake_outlined;
    case 'nikah':
      return Icons.family_restroom;
    case 'akhlaq':
      return Icons.favorite_border;
    case 'manhaj':
      return Icons.alt_route;
    case 'mawaiz':
      return Icons.spa_outlined;
    default:
      return Icons.library_books_outlined;
  }
}

IconData platformIcon(String p) {
  switch (p) {
    case 'telegram':
      return Icons.send;
    case 'youtube':
      return Icons.play_circle_outline;
    case 'facebook':
      return Icons.facebook;
    case 'x':
      return Icons.alternate_email;
    case 'whatsapp':
      return Icons.chat;
    case 'instagram':
      return Icons.camera_alt_outlined;
    case 'tiktok':
      return Icons.music_note_outlined;
    case 'snapchat':
      return Icons.photo_camera_front_outlined;
    case 'audio':
      return Icons.headphones;
    case 'group':
      return Icons.groups;
    default:
      return Icons.link;
  }
}

Future<void> openUrl(BuildContext context, String url) async {
  final ok = url.isNotEmpty &&
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  if (!ok && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('تعذّر فتح الرابط')),
    );
  }
}

/// Opens a fatwa through its named route, so the web address becomes
/// its own shareable link (…/#/fatwa/<id>).
void openFatwa(BuildContext context, Fatwa fatwa) {
  Navigator.of(context).pushNamed('/fatwa/${Uri.encodeComponent(fatwa.id)}');
}

/// A question sent «بخصوص جواب «…»»: the answer it is about (by its saved id,
/// or for older messages by the title written in the text).
Fatwa? aboutAnswer(Map<String, dynamic> msg) {
  final repo = Repository.instance;
  final id = '${msg['about'] ?? ''}';
  if (id.isNotEmpty) {
    final f = repo.findById(id);
    if (f != null) return f;
  }
  final t = '${msg['text'] ?? ''}';
  const head = 'بخصوص جواب «';
  final i = t.indexOf(head);
  if (i < 0) return null;
  final end = t.indexOf('»', i + head.length);
  if (end < 0) return null;
  var title = t.substring(i + head.length, end).trim();
  if (title.isEmpty) return null;
  final cut = title.endsWith('…') || title.endsWith('...');
  title = title.replaceAll(RegExp(r'(…|\.\.\.)$'), '').trim();
  for (final f in repo.fatwas) {
    final ft = f.title.trim();
    if (ft == title || (cut && ft.startsWith(title)) || ft.replaceAll(RegExp(r'(…|\.\.\.)$'), '').trim() == title) return f;
  }
  return null;
}

/// The tappable «افتح الجواب» under such a message.
class AboutAnswerButton extends StatelessWidget {
  final Map<String, dynamic> msg;
  const AboutAnswerButton({super.key, required this.msg});

  @override
  Widget build(BuildContext context) {
    final f = aboutAnswer(msg);
    if (f == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: OutlinedButton.icon(
        style: OutlinedButton.styleFrom(visualDensity: VisualDensity.compact),
        icon: const Icon(Icons.article_outlined, size: 18),
        label: Text('افتح الجواب: ${f.title}', maxLines: 1, overflow: TextOverflow.ellipsis),
        onPressed: () => openFatwa(context, f),
      ),
    );
  }
}

class FatwaTile extends StatelessWidget {
  final Fatwa fatwa;
  final bool showChapter;

  const FatwaTile({super.key, required this.fatwa, this.showChapter = true});

  @override
  Widget build(BuildContext context) {
    final repo = Repository.instance;
    final scheme = Theme.of(context).colorScheme;
    final preview = fatwa.question.isNotEmpty ? fatwa.question : fatwa.answer;
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      child: InkWell(
        onTap: () => openFatwa(context, fatwa),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  _Chip(text: fatwa.typeLabel, color: scheme.primary),
                  if (showChapter) ...[
                    const SizedBox(width: 6),
                    Flexible(child: _Chip(text: repo.chapterName(fatwa.chapter), color: kGoldChip)),
                  ],
                  if (isRecent(fatwa.date)) ...[
                    const SizedBox(width: 6),
                    const _Chip(text: 'جديد', color: Color(0xFFD9534F)),
                  ],
                  const Spacer(),
                  Icon(Icons.schedule, size: 13, color: scheme.onSurface.withValues(alpha: 0.45)),
                  const SizedBox(width: 3),
                  Text(readTimeText(readMinutes(fatwa)),
                      style: TextStyle(fontSize: 11.5, color: scheme.onSurface.withValues(alpha: 0.55))),
                  if (repo.isFavorite(fatwa.id)) ...[
                    const SizedBox(width: 6),
                    const Icon(Icons.bookmark, size: 18, color: kGoldChip),
                  ],
                  // «قرأته»: answers this reader already opened.
                  if (repo.everRead.contains(fatwa.id)) ...[
                    const SizedBox(width: 6),
                    Tooltip(
                      message: 'قرأته',
                      child: Icon(Icons.done_all, size: 17, color: scheme.primary.withValues(alpha: 0.7)),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 8),
              Text(fatwa.title,
                  style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.bold, height: 1.5)),
              const SizedBox(height: 4),
              Text(preview,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: scheme.onSurface.withValues(alpha: 0.7))),
            ],
          ),
        ),
      ),
    );
  }
}

const kGoldChip = Color(0xFFB8913A);

/// True when the date (yyyy-MM-dd) is within the last 7 days.
bool isRecent(String date) {
  final d = DateTime.tryParse(date);
  return d != null && DateTime.now().difference(d).inDays < 7;
}

class _Chip extends StatelessWidget {
  final String text;
  final Color color;
  const _Chip({required this.text, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(text,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontFamily: kUiFont, fontSize: 12, fontWeight: FontWeight.w700, color: color)),
    );
  }
}

class EmptyState extends StatelessWidget {
  final IconData icon;
  final String text;
  const EmptyState({super.key, required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.5);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 86,
              height: 86,
              decoration: BoxDecoration(color: Pal.soft(context), shape: BoxShape.circle),
              child: Icon(icon, size: 40, color: Pal.accent(context)),
            ),
            const SizedBox(height: 16),
            Text(text, textAlign: TextAlign.center, style: TextStyle(fontFamily: kUiFont, color: c, fontSize: 16, height: 1.6)),
          ],
        ),
      ),
    );
  }
}


// ------------------------------------------------------------ App logo
/// The logos the reader may choose from (settings → «شعار التطبيق»).
/// The first is the official one; the green and the third are alternatives.
const logoAssets = ['assets/icon/logo_2.jpg', 'assets/icon/icon.png', 'assets/icon/logo_3.jpg'];

/// Which logo is shown inside the app (and as the phone icon on Android).
final appLogo = ValueNotifier<int>(0);

/// The chosen logo, updated at once when the choice changes.
class AppLogo extends StatelessWidget {
  final double size;
  const AppLogo({super.key, required this.size});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
        valueListenable: appLogo,
        builder: (_, i, __) => Image.asset(logoAssets[i.clamp(0, logoAssets.length - 1)],
            width: size, height: size, fit: BoxFit.cover, cacheWidth: (size * 3).round()),
      );
}


// ------------------------------------------------------------ small helpers
/// Reading time of an answer, in minutes (about 180 words a minute).
int readMinutes(Fatwa f) => ('${f.question} ${f.answer}'.split(RegExp(r'\s+')).length / 180).ceil().clamp(1, 999);

/// «دقيقة قراءة» · «دقيقتان» · «3 دقائق».
String readTimeText(int m) => m == 1
    ? 'دقيقة قراءة'
    : m == 2
        ? 'دقيقتان'
        : m <= 10
            ? '$m دقائق'
            : '$m دقيقة';

/// «اليوم» · «أمس» · «قبل 3 أيام», then the Hijri date.
String friendlyDate(String iso) {
  final d = DateTime.tryParse(iso);
  if (d == null) return iso;
  final now = DateTime.now();
  final days = DateTime(now.year, now.month, now.day).difference(DateTime(d.year, d.month, d.day)).inDays;
  if (days <= 0) return 'اليوم';
  if (days == 1) return 'أمس';
  if (days == 2) return 'قبل يومين';
  if (days <= 10) return 'قبل $days أيام';
  final h = Hijri.from(d);
  return '${h.day} ${Hijri.months[(h.month - 1).clamp(0, 11)]} ${h.year} هـ';
}

/// A post's text for a small card: long links become «🔗 رابط».
String withShortLinks(String text) =>
    text.replaceAll(RegExp(r'(https?://|www\.|t\.me/)\S+'), '🔗 رابط').replaceAll(RegExp(r'\n{3,}'), '\n\n');

/// Text without emoji and symbols, for short labels.
String withoutSymbols(String text) => text
    .replaceAll(RegExp(r'[\u{1F000}-\u{1FAFF}\u{2600}-\u{27BF}\u{2B00}-\u{2BFF}\u{FE0F}\u{200D}]', unicode: true), '')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

/// A grey shape that shines softly while something loads.
class Skeleton extends StatefulWidget {
  final double height;
  final double? width;
  final double radius;
  const Skeleton({super.key, required this.height, this.width, this.radius = 12});

  @override
  State<Skeleton> createState() => _SkeletonState();
}

class _SkeletonState extends State<Skeleton> with SingleTickerProviderStateMixin {
  late final AnimationController _a = AnimationController(vsync: this, duration: const Duration(milliseconds: 1300))
    ..repeat();

  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final base = dark ? const Color(0xFF2A3236) : const Color(0xFFE6E9EA);
    final shine = dark ? const Color(0xFF3A4448) : const Color(0xFFF6F7F7);
    return AnimatedBuilder(
      animation: _a,
      builder: (context, _) => Container(
        height: widget.height,
        width: widget.width,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(widget.radius),
          gradient: LinearGradient(
            begin: Alignment(-1.5 + 3 * _a.value, 0),
            end: Alignment(-0.5 + 3 * _a.value, 0),
            colors: [base, shine, base],
          ),
        ),
      ),
    );
  }
}

/// A list card that is still loading.
class SkeletonTile extends StatelessWidget {
  const SkeletonTile({super.key});

  @override
  Widget build(BuildContext context) => const Card(
        margin: EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        child: Padding(
          padding: EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Skeleton(height: 16, width: 90, radius: 8),
            SizedBox(height: 10),
            Skeleton(height: 18),
            SizedBox(height: 8),
            Skeleton(height: 14, width: 220, radius: 8),
          ]),
        ),
      );
}


/// A quick pulse when a button is pressed: it sinks a little, then springs
/// back. It only watches the finger, so the button's own tap still works.
class PressPulse extends StatefulWidget {
  final Widget child;
  final double depth;
  const PressPulse({super.key, required this.child, this.depth = .92});

  @override
  State<PressPulse> createState() => _PressPulseState();
}

class _PressPulseState extends State<PressPulse> {
  bool _down = false;

  void _set(bool v) {
    if (_down != v && mounted) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) => Listener(
        onPointerDown: (_) => _set(true),
        onPointerUp: (_) => _set(false),
        onPointerCancel: (_) => _set(false),
        child: AnimatedScale(
          scale: _down ? widget.depth : 1,
          duration: Duration(milliseconds: _down ? 90 : 380),
          curve: _down ? Curves.easeOut : Curves.elasticOut,
          child: widget.child,
        ),
      );
}

/// Rich, calm colour pairs for icons: each section has its own (no green).
const kTones = <(Color, Color)>[
  // One family of deep, calm colours (same depth and softness), so the icons
  // sit together like the iPhone's own settings.
  (Color(0xFF7E2533), Color(0xFFB4485A)), // maroon (the brand)
  (Color(0xFFA57A2A), Color(0xFFD9B060)), // gold
  (Color(0xFF1F6470), Color(0xFF3E98A3)), // teal
  (Color(0xFF2D4E7E), Color(0xFF5582BF)), // navy
  (Color(0xFF5B4688), Color(0xFF8B74BD)), // violet
  (Color(0xFF9A5530), Color(0xFFCF8657)), // copper
  (Color(0xFF3F4C5E), Color(0xFF75859A)), // slate
  (Color(0xFF2F6B4F), Color(0xFF5AA07D)), // olive
];

(Color, Color) toneOf(int i) => kTones[i.abs() % kTones.length];

/// An icon on a soft gradient tile, with a light sheen at the top
/// (the same on the home page, in «المزيد» and in the settings).
class GradIcon extends StatelessWidget {
  final IconData icon;
  final int tone;
  final double size;
  final bool circle;
  const GradIcon(this.icon, {super.key, this.tone = 0, this.size = 44, this.circle = true});

  @override
  Widget build(BuildContext context) {
    final (a, b) = toneOf(tone);
    final r = circle ? BorderRadius.circular(size) : BorderRadius.circular(size * .28);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: r,
        gradient: LinearGradient(begin: Alignment.bottomLeft, end: Alignment.topRight, colors: [a, b]),
        boxShadow: [BoxShadow(color: a.withValues(alpha: .28), blurRadius: size * .28, offset: Offset(0, size * .1))],
      ),
      child: Stack(alignment: Alignment.center, children: [
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: size * .5,
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.vertical(top: r.topLeft),
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Colors.white.withValues(alpha: .28), Colors.white.withValues(alpha: 0)],
              ),
            ),
          ),
        ),
        Icon(icon, color: Colors.white, size: size * .52),
      ]),
    );
  }
}

/// A round crystal button (the same as the way back on every page).
class GlassCircle extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  final String? tooltip;
  final double size;
  const GlassCircle({super.key, required this.icon, required this.onTap, this.tooltip, this.size = 42});

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final b = PressPulse(
      depth: .86,
      child: GestureDetector(
        onTap: onTap,
        child: DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(color: Colors.black.withValues(alpha: dark ? .3 : .10), blurRadius: 12, offset: const Offset(0, 3))
            ],
          ),
          child: ClipOval(
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
              child: Container(
                width: size,
                height: size,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: dark
                        ? [Colors.white.withValues(alpha: .18), Colors.white.withValues(alpha: .08)]
                        : [Colors.white.withValues(alpha: .85), Colors.white.withValues(alpha: .58)],
                  ),
                  border: Border.all(color: Colors.white.withValues(alpha: dark ? .18 : .95)),
                ),
                child: Icon(icon, size: size * .52, color: dark ? Colors.white : const Color(0xFF1F1B14)),
              ),
            ),
          ),
        ),
      ),
    );
    return tooltip == null ? b : Tooltip(message: tooltip!, child: b);
  }
}


/// One row card for the whole app (المكتبة, المصحف, المزيد…): a white card,
/// an icon on its colour tile, a title, a quiet line, and the arrow.
class TileCard extends StatelessWidget {
  final IconData icon;
  final int tone;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;
  final Widget? trailing;
  final bool big;
  const TileCard(
      {super.key,
      required this.icon,
      required this.title,
      required this.onTap,
      this.subtitle,
      this.tone = 0,
      this.trailing,
      this.big = false});

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final ink = Theme.of(context).colorScheme.onSurface;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: PressPulse(
        child: Material(
          color: dark ? const Color(0xFF1C1C1E) : Colors.white,
          borderRadius: BorderRadius.circular(22),
          clipBehavior: Clip.antiAlias,
          child: Ink(
            decoration: BoxDecoration(
              color: dark ? const Color(0xFF1C1C1E) : Colors.white,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: dark ? Colors.white10 : const Color(0x0F000000)),
              boxShadow: dark
                  ? null
                  : [BoxShadow(color: Colors.black.withValues(alpha: .045), blurRadius: 14, offset: const Offset(0, 4))],
            ),
            child: InkWell(
              onTap: onTap,
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: 14, vertical: big ? 18 : 13),
                child: Row(children: [
                  GradIcon(icon, tone: tone, size: big ? 50 : 42, circle: false),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(title,
                          style: TextStyle(
                              fontFamily: kUiFont, fontSize: big ? 18.5 : 16.5, fontWeight: FontWeight.w800, color: ink)),
                      if (subtitle != null) ...[
                        const SizedBox(height: 3),
                        Text(subtitle!,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontFamily: kUiFont, fontSize: 13, height: 1.45, color: ink.withValues(alpha: .58))),
                      ],
                    ]),
                  ),
                  trailing ?? Icon(Icons.chevron_left_rounded, color: ink.withValues(alpha: .35)),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
