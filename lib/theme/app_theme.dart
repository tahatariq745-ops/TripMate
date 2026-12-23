import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'font_config.dart';

class Gap {
  static const double xs = 4, s = 8, m = 16, l = 24;
}

class Radii {
  static const double card = 20, field = 15, pill = 30;
}

class Palette {
  static const deep = Color(0xFF12483E);
  static const teal = Color(0xFF236D5C);
  static const background = Color(0xFFF7F5EF);
  static const ink = Color(0xFF202C25);
  static const muted = Color(0xFF526158);
  static const gold = Color(0xFFE2B45E);
  static const line = Color(0xFFDAD5C9);
  static const pale = Color(0xFFE6EBD9);
  static const red = Color(0xFFAD4247);
  static const launchTop = Color(0xFFD8E9B9);
  static const launchMiddle = Color(0xFFA6C99B);
  static const launchBottom = Color(0xFF69977B);
  static const launchInk = Color(0xFF173F34);
  static const night = Color(0xFF101D19);
  static const nightCard = Color(0xFF22352B);
  static Color surface(BuildContext c) => Theme.of(c).colorScheme.surface;
  static Color subtle(BuildContext c) =>
      Theme.of(c).colorScheme.onSurfaceVariant;
  static Color accent(BuildContext c) => Theme.of(c).colorScheme.primary;
}

/// Provides a default for pages with custom headers, and an explicit
/// light-icon variant for the scenic destination header.
SystemUiOverlayStyle tripSystemBars({
  required bool dark,
  bool photoHeader = false,
}) {
  final background = dark ? Palette.night : Palette.background;
  final topDark = dark || photoHeader;
  return SystemUiOverlayStyle(
    statusBarColor: photoHeader ? Colors.transparent : background,
    statusBarIconBrightness: topDark ? Brightness.light : Brightness.dark,
    statusBarBrightness: topDark ? Brightness.dark : Brightness.light,
    systemNavigationBarColor: background,
    systemNavigationBarDividerColor: background,
    systemNavigationBarIconBrightness: dark
        ? Brightness.light
        : Brightness.dark,
    systemNavigationBarContrastEnforced: false,
    systemStatusBarContrastEnforced: false,
  );
}

/// A fallback under the Navigator; a route's AppBar may override the top bar.
/// This also restores the normal style when a scenic route is popped.
class TripSystemBars extends StatelessWidget {
  const TripSystemBars({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
    value: tripSystemBars(
      dark: Theme.of(context).brightness == Brightness.dark,
    ),
    child: child,
  );
}

ThemeData tripTheme({bool dark = false}) {
  final scheme = ColorScheme.fromSeed(
    seedColor: Palette.teal,
    brightness: dark ? Brightness.dark : Brightness.light,
    primary: dark ? const Color(0xFFA7D4B4) : Palette.deep,
    secondary: dark ? const Color(0xFFA7D4B4) : Palette.teal,
    surface: dark ? Palette.nightCard : const Color(0xFFFFFDFA),
    onSurface: dark ? const Color(0xFFF4F1E8) : Palette.ink,
    onSurfaceVariant: dark ? const Color(0xFFC9D6C8) : Palette.muted,
    onPrimary: dark ? Palette.night : Colors.white,
    onSecondary: dark ? Palette.night : Colors.white,
    primaryContainer: dark ? const Color(0xFF294438) : Palette.pale,
    onPrimaryContainer: dark ? const Color(0xFFC7E6CD) : Palette.deep,
    outlineVariant: dark ? const Color(0xFF465B4E) : Palette.line,
    error: dark ? const Color(0xFFFFB4AB) : Palette.red,
  );
  final background = dark ? Palette.night : Palette.background;
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: background,
    brightness: scheme.brightness,
    fontFamily: bodyFont,
    fontFamilyFallback: const ['Segoe UI', 'Roboto', 'Arial'],
  );
  return base.copyWith(
    textTheme: base.textTheme
        .apply(bodyColor: scheme.onSurface, displayColor: scheme.onSurface)
        .copyWith(
          titleLarge: TextStyle(
            color: scheme.onSurface,
            fontSize: 23,
            fontWeight: customFontsInstalled
                ? FontWeight.w400
                : FontWeight.w700,
            fontFamily: editorialFont,
            fontFamilyFallback: const ['Georgia', 'Noto Serif'],
            letterSpacing: -.6,
          ),
          bodyMedium: base.textTheme.bodyMedium?.copyWith(
            color: scheme.onSurface,
            fontSize: 14,
            height: 1.35,
          ),
        ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: scheme.primary,
      foregroundColor: scheme.onPrimary,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(19)),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: scheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
    ),
    appBarTheme: AppBarTheme(
      systemOverlayStyle: tripSystemBars(dark: dark),
      backgroundColor: background,
      surfaceTintColor: Colors.transparent,
      foregroundColor: scheme.onSurface,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        fontFamily: bodyFont,
        color: scheme.onSurface,
        fontSize: 19,
        fontWeight: FontWeight.w700,
      ),
    ),
    dividerTheme: DividerThemeData(color: scheme.outlineVariant),
    inputDecorationTheme: InputDecorationThemeData(
      filled: true,
      fillColor: scheme.surface,
      hintStyle: TextStyle(color: scheme.onSurfaceVariant),
      labelStyle: TextStyle(color: scheme.onSurfaceVariant),
      helperStyle: TextStyle(color: scheme.onSurfaceVariant),
      contentPadding: const EdgeInsets.symmetric(horizontal: 17, vertical: 13),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(Radii.field),
        borderSide: BorderSide(color: scheme.outlineVariant),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(Radii.field),
        borderSide: BorderSide(color: scheme.outlineVariant),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(Radii.field),
        borderSide: BorderSide(color: scheme.primary, width: 1.6),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: dark ? const Color(0xFFA7D4B4) : Palette.deep,
        foregroundColor: dark ? Palette.night : Colors.white,
        minimumSize: const Size(0, 50),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: const TextStyle(
          fontFamily: bodyFont,
          fontSize: 14,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 46),
        side: BorderSide(color: scheme.outlineVariant),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: scheme.surface,
      indicatorColor: dark ? const Color(0xFF345344) : Palette.pale,
      elevation: 0,
      labelTextStyle: WidgetStateProperty.all(
        const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
      ),
    ),
    chipTheme: base.chipTheme.copyWith(
      selectedColor: scheme.primary,
      labelStyle: TextStyle(
        color: scheme.onSurface,
        fontSize: 12,
        fontWeight: FontWeight.w600,
      ),
      secondaryLabelStyle: TextStyle(
        color: scheme.onPrimary,
        fontSize: 12,
        fontWeight: FontWeight.w700,
      ),
      backgroundColor: scheme.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
      side: BorderSide(color: scheme.outlineVariant),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? scheme.primary
              : scheme.surface,
        ),
        foregroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? scheme.onPrimary
              : scheme.onSurface,
        ),
        side: WidgetStateProperty.all(BorderSide(color: scheme.outlineVariant)),
        textStyle: WidgetStateProperty.all(
          const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
        ),
      ),
    ),
    snackBarTheme: const SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: Palette.deep,
      contentTextStyle: TextStyle(color: Colors.white),
    ),
  );
}
