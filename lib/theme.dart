import 'dart:ui' show ImageFilter;

import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart' hide Icon;
import 'package:flutter/material.dart' as m show Icon;
import 'ui/sf.dart';

const kGreen = Color(0xFF1E3A5F); // navy palette
const kGold = Color(0xFFC9A54C);
const kPaper = Color(0xFFF4ECD8);
const kInk = Color(0xFF3B2F1E);
const kTeal = Color(0xFF8B5A27);
const kTealDark = Color(0xFF6A4220);

/// The quiet UI font of buttons, bars and titles (the reading text keeps the
/// font the reader chose in the settings).
const kUiFont = 'Tajawal';

/// Who shows the video: YouTube refuses to play without it (errors 152 and 153).
const kYoutubeOrigin = 'https://com.alemad.alemad';

/// Soft colours of the current palette, in the spirit of «منتقيات الشعر»:
/// a calm background, cards a shade deeper with a thin line, one accent.
class Pal {
  static bool dark(BuildContext c) => Theme.of(c).brightness == Brightness.dark;
  static Color bg(BuildContext c) => Theme.of(c).scaffoldBackgroundColor;
  static Color card(BuildContext c) => Theme.of(c).cardTheme.color ?? Colors.white;
  static Color line(BuildContext c) => dark(c) ? Colors.white12 : _lineOf(Theme.of(c).colorScheme.primary);
  static Color ink(BuildContext c) => Theme.of(c).colorScheme.onSurface;
  static Color muted(BuildContext c) => Theme.of(c).colorScheme.onSurface.withValues(alpha: .62);
  static Color accent(BuildContext c) => Theme.of(c).colorScheme.primary;
  static Color soft(BuildContext c) =>
      dark(c) ? const Color(0xFF262B31) : Color.lerp(card(c), Theme.of(c).colorScheme.primary, .10)!;
  static Color _lineOf(Color p) => Color.lerp(const Color(0xFFE3E3DE), p, .10)!;
}

/// palette: 'teal' (light, teal & gold — default), 'green' (green & gold),
/// 'black' (black & gold, always dark), 'paper' (warm paper, always light).
ThemeData buildTheme(Brightness brightness, [String fontFamily = '', String palette = 'teal']) {
  if (palette == 'black') brightness = Brightness.dark;
  if (palette == 'paper') brightness = Brightness.light;
  final dark = brightness == Brightness.dark;
  final paper = palette == 'paper';
  final teal = palette == 'teal';

  final brand = paper ? const Color(0xFF6B5326) : (teal ? kTealDark : kGreen);
  final accent = dark ? const Color(0xFFD6B47C) : (teal ? kTeal : brand);
  final surface = dark
      ? Colors.black
      : (paper ? const Color(0xFFF6EFDF) : const Color(0xFFF2F2F7));
  final cardColor = dark
      ? const Color(0xFF1C1C1E)
      : (paper ? const Color(0xFFEFE6D1) : Colors.white);
  final ink = dark ? const Color(0xFFF5F3EF) : (paper ? kInk : const Color(0xFF1C1C1E));
  final line = dark ? const Color(0x1FFFFFFF) : (paper ? Color.lerp(const Color(0xFFE0DED7), accent, .12)! : const Color(0xFFE5E5EA));
  final ui = TextStyle(fontFamily: kUiFont, color: ink);

  final scheme = ColorScheme.fromSeed(
    seedColor: paper ? const Color(0xFF8A6A2F) : (teal ? kTeal : kGreen),
    brightness: brightness,
  ).copyWith(
    primary: accent,
    secondary: kGold,
    surface: surface,
    onSurface: ink,
    surfaceContainerLowest: cardColor,
    surfaceContainerLow: cardColor,
  );

  return ThemeData(
    useMaterial3: true,
    fontFamily: fontFamily.isEmpty ? null : fontFamily,
    colorScheme: scheme,
    scaffoldBackgroundColor: surface,
    extensions: [
      BrandColors(
          brand: dark ? const Color(0xFF1C1C1E) : brand,
          shade: dark ? const Color(0xFFE2A692) : (teal ? const Color(0xFF7C3F30) : Color.lerp(accent, Colors.black, .28)!)),
    ],
    // Bars blend with the page: no coloured band, a bold title at the start.
    // The way back: a round crystal button, the same on every page (as in «تبيان القرآن»).
    actionIconTheme: ActionIconThemeData(backButtonIconBuilder: (c) => const CrystalBack()),
    appBarTheme: AppBarTheme(
      centerTitle: true,
      backgroundColor: surface,
      surfaceTintColor: Colors.transparent,
      foregroundColor: ink,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleTextStyle: ui.copyWith(fontSize: 19, fontWeight: FontWeight.w700),
      toolbarTextStyle: ui,
      iconTheme: IconThemeData(color: ink),
      actionsIconTheme: IconThemeData(color: ink.withValues(alpha: .86)),
    ),
    // Soft rounded cards a shade deeper than the page, with a thin line.
    cardTheme: CardThemeData(
      elevation: 0,
      color: cardColor,
      surfaceTintColor: Colors.transparent,
      margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 5),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(26), side: BorderSide.none),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: dark ? const Color(0xF21C1C1F) : const Color(0xF5FFFFFF),
      surfaceTintColor: Colors.transparent,
      elevation: 14,
      shadowColor: Colors.black38,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24), side: BorderSide(color: Colors.white.withValues(alpha: dark ? 0.12 : 0.9))),
      textStyle: ui.copyWith(fontSize: 15.5, fontWeight: FontWeight.w500),
      menuPadding: const EdgeInsets.symmetric(vertical: 8),
    ),
    dialogTheme: DialogThemeData(
      surfaceTintColor: Colors.transparent,
      backgroundColor: dark ? const Color(0xFF161618) : (paper ? surface : Colors.white),
      titleTextStyle: ui.copyWith(fontSize: 20, fontWeight: FontWeight.w700),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      surfaceTintColor: Colors.transparent,
      backgroundColor: dark ? const Color(0xFF121214) : surface,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    ),
    listTileTheme: ListTileThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      iconColor: accent,
      titleTextStyle: ui.copyWith(fontSize: 16, fontWeight: FontWeight.w500),
      subtitleTextStyle: ui.copyWith(fontSize: 13.5, color: ink.withValues(alpha: .62)),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: cardColor,
      selectedColor: accent.withValues(alpha: dark ? .22 : .14),
      labelStyle: ui.copyWith(fontSize: 14, fontWeight: FontWeight.w500),
      shape: StadiumBorder(side: BorderSide(color: line)),
      side: BorderSide(color: line),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: cardColor,
      hintStyle: ui.copyWith(color: ink.withValues(alpha: .5)),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(20), borderSide: BorderSide(color: line)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(20), borderSide: BorderSide(color: line)),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(20),
        borderSide: BorderSide(color: accent, width: 1.6),
      ),
    ),
    dividerTheme: DividerThemeData(color: line, space: 1),
    tabBarTheme: TabBarThemeData(
      labelStyle: ui.copyWith(fontSize: 15, fontWeight: FontWeight.w700),
      unselectedLabelStyle: ui.copyWith(fontSize: 15, fontWeight: FontWeight.w500),
      labelColor: accent,
      unselectedLabelColor: ink.withValues(alpha: .58),
      dividerColor: Colors.transparent,
      indicatorSize: TabBarIndicatorSize.tab,
      overlayColor: const WidgetStatePropertyAll(Colors.transparent),
      splashFactory: NoSplash.splashFactory,
      indicator: ShapeDecoration(
        color: dark ? Colors.white.withValues(alpha: .14) : Colors.white,
        shape: StadiumBorder(side: BorderSide(color: Colors.white.withValues(alpha: dark ? .14 : 1))),
        shadows: [BoxShadow(color: Colors.black.withValues(alpha: .08), blurRadius: 8, offset: const Offset(0, 3))],
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: cardColor,
      indicatorColor: kGold.withValues(alpha: 0.25),
      elevation: 3,
    ),
    // Strong, rounded buttons with the UI font.
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        shape: const StadiumBorder(),
        minimumSize: const Size(64, 50),
        padding: const EdgeInsets.symmetric(horizontal: 22),
        backgroundColor: accent,
        foregroundColor: dark ? Colors.black : Colors.white,
        disabledBackgroundColor: dark ? const Color(0xFF1C1C1E) : const Color(0xFFE4E4EA),
        elevation: 0,
        textStyle: const TextStyle(fontFamily: kUiFont, fontSize: 15.5, fontWeight: FontWeight.w700),
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        shape: const StadiumBorder(),
        minimumSize: const Size(64, 50),
        elevation: 1.5,
        shadowColor: Colors.black.withValues(alpha: .22),
        backgroundColor: dark ? Colors.white.withValues(alpha: .12) : Colors.white.withValues(alpha: .78),
        foregroundColor: accent,
        textStyle: const TextStyle(fontFamily: kUiFont, fontSize: 16, fontWeight: FontWeight.w700),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        shape: const StadiumBorder(),
        minimumSize: const Size(64, 50),
        backgroundColor: dark ? Colors.white.withValues(alpha: .10) : Colors.white.withValues(alpha: .72),
        foregroundColor: dark ? Colors.white : ink,
        side: BorderSide(color: dark ? Colors.white12 : const Color(0x1F000000)),
        textStyle: const TextStyle(fontFamily: kUiFont, fontSize: 16, fontWeight: FontWeight.w700),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: accent,
        shape: const StadiumBorder(),
        textStyle: const TextStyle(fontFamily: kUiFont, fontSize: 15.5, fontWeight: FontWeight.w700),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        foregroundColor: ink,
        backgroundColor: dark ? Colors.white.withValues(alpha: .07) : Colors.white.withValues(alpha: .72),
        highlightColor: accent.withValues(alpha: .12),
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: accent,
      foregroundColor: dark ? Colors.black : Colors.white,
      shape: const CircleBorder(),
      elevation: 4,
    ),
    switchTheme: SwitchThemeData(
      thumbColor: const WidgetStatePropertyAll(Colors.white),
      thumbIcon: const WidgetStatePropertyAll(m.Icon(Sf.circle, color: Colors.transparent)),
      trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? const Color(0xFF34C759) : (dark ? Colors.white24 : const Color(0xFFE3E3E8))),
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
      trackOutlineWidth: const WidgetStatePropertyAll(0),
      overlayColor: const WidgetStatePropertyAll(Colors.transparent),
    ),
    sliderTheme: SliderThemeData(
      activeTrackColor: accent,
      inactiveTrackColor: dark ? Colors.white12 : const Color(0xFFE6E1D6),
      thumbColor: accent,
      trackHeight: 5,
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: dark ? const Color(0xFF202022) : const Color(0xFF1F1B14),
      contentTextStyle: const TextStyle(fontFamily: kUiFont, color: Colors.white, fontSize: 15, fontWeight: FontWeight.w600),
      elevation: 6,
      shape: const StadiumBorder(),
    ),
    // Smooth side slide between pages, like «منتقيات الشعر» on every phone.
    pageTransitionsTheme: const PageTransitionsTheme(builders: {
      TargetPlatform.android: CupertinoPageTransitionsBuilder(),
      TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
    }),
  );
}

/// The dark brand colour of the palette, for the coloured cards (gold on it).
class BrandColors extends ThemeExtension<BrandColors> {
  final Color brand;

  /// What the accent shades into (buttons, lines, marks).
  final Color shade;
  const BrandColors({required this.brand, required this.shade});
  @override
  BrandColors copyWith({Color? brand, Color? shade}) => BrandColors(brand: brand ?? this.brand, shade: shade ?? this.shade);
  @override
  BrandColors lerp(ThemeExtension<BrandColors>? other, double t) =>
      other is BrandColors ? BrandColors(brand: Color.lerp(brand, other.brand, t)!, shade: Color.lerp(shade, other.shade, t)!) : this;
}

/// The dark brand color of the current palette (cards, icon boxes).
Color brandColor(BuildContext context) => Theme.of(context).extension<BrandColors>()?.brand ?? kTealDark;

/// Kept for older call sites.
Color headerColor(BuildContext context, String palette) => brandColor(context);


/// The round way back: white and a little see-through, like the phone's own.
class CrystalBack extends StatelessWidget {
  const CrystalBack({super.key});

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: dark ? 0.3 : 0.10), blurRadius: 12, offset: const Offset(0, 3))],
      ),
      child: ClipOval(
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
          child: Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: dark
                    ? [Colors.white.withValues(alpha: 0.18), Colors.white.withValues(alpha: 0.09)]
                    : [Colors.white.withValues(alpha: 0.82), Colors.white.withValues(alpha: 0.60)],
              ),
              border: Border.all(color: Colors.white.withValues(alpha: dark ? 0.18 : 0.95), width: 1),
            ),
            child: Icon(rtl ? Sf.chevron_right_rounded : Sf.chevron_left_rounded,
                size: 21, color: dark ? Colors.white : const Color(0xFF1F1B14)),
          ),
        ),
      ),
    );
  }
}
