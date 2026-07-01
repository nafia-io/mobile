import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Nafia Design System
// Identity: Indigo-violet gradient, clean typography, premium finance
// Font: Plus Jakarta Sans (Google Fonts)
// ─────────────────────────────────────────────────────────────────────────────

abstract final class NafiaColors {
  // ── Brand (Figma: BLUE = #1D4ED8, BLUE_DARK = #1E3A8A) ───────────────────
  static const Color brand = Color(0xFF1D4ED8); // blue-700
  static const Color brandDeep = Color(0xFF1E3A8A); // blue-900
  static const Color brandLight = Color(0xFFEFF6FF); // blue-50

  // ── Gold accent (Figma: GOLD = #C4962A) ────────────────────────────────────
  static const Color gold = Color(0xFFC4962A);
  static const Color goldLight = Color(0xFFFFFBEB);

  // ── Scaffold / Surfaces (Figma: bg = #F7F3EC, card = #FFFFFF) ─────────────
  static const Color scaffold = Color(0xFFF7F3EC); // warm cream
  static const Color surface = Color(0xFFFFFFFF);
  static const Color surfaceAlt = Color(0xFFF7F3EC); // card alt
  static const Color muted = Color(0xFFEDE8DF); // Figma MUTED

  // ── Text (Figma: FG = #1C1917, FG_MUTED = #78716C, FG_FAINT = #A8A29E) ───
  static const Color textPrimary = Color(0xFF1C1917);
  static const Color textSecondary = Color(0xFF78716C);
  static const Color textMuted = Color(0xFFA8A29E);

  // ── Semantic ───────────────────────────────────────────────────────────────
  static const Color positive = Color(0xFF059669);
  static const Color positiveSurface = Color(0xFFD1FAE5);
  static const Color negative = Color(0xFFDC2626);
  static const Color negativeSurface = Color(0xFFFEE2E2);
  static const Color warning = Color(0xFFD97706);
  static const Color warningSurface = Color(0xFFFEF3C7);

  // ── Borders (Figma: border = #F0EBE3) ─────────────────────────────────────
  static const Color border = Color(0xFFF0EBE3);
  static const Color borderLight = Color(0xFFEDE8DF);

  // ── Aliases for backward compatibility ─────────────────────────────────────
  static const Color brandViolet = Color(0xFF7C3AED);
  static const Color surfaceElevated = Color(0xFFEDE8DF); // = muted
}

abstract final class NafiaGradients {
  static const LinearGradient brand = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFF1D4ED8), Color(0xFF1E3A8A)],
  );

  // Alias used by existing screens (deen, giving)
  static const LinearGradient brandSoft = brand;

  static const LinearGradient positiveGrad = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF059669), Color(0xFF10B981)],
  );

  static const LinearGradient negativeGrad = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFDC2626), Color(0xFFF43F5E)],
  );
}

abstract final class NafiaShadows {
  static const List<BoxShadow> card = [
    BoxShadow(color: Color(0x0A0F172A), blurRadius: 16, offset: Offset(0, 4)),
    BoxShadow(color: Color(0x040F172A), blurRadius: 4, offset: Offset(0, 1)),
  ];

  static List<BoxShadow> brandGlow() => [
    BoxShadow(
      color: NafiaColors.brand.withValues(alpha: 0.30),
      blurRadius: 24,
      offset: const Offset(0, 8),
    ),
  ];
}

abstract final class NafiaTheme {
  static ThemeData get light {
    final base = ThemeData(
    useMaterial3: true,
    brightness: Brightness.light,
    scaffoldBackgroundColor: NafiaColors.scaffold,
    colorScheme: const ColorScheme.light(
      primary: NafiaColors.brand,
      secondary: NafiaColors.gold,
      surface: NafiaColors.surface,
      onPrimary: Colors.white,
      onSecondary: Colors.white,
      onSurface: NafiaColors.textPrimary,
      surfaceContainerHighest: NafiaColors.muted,
      onSurfaceVariant: NafiaColors.textSecondary,
      outline: NafiaColors.border,
    ),
    textTheme: const TextTheme(
      displayLarge: TextStyle(
        fontSize: 40,
        fontWeight: FontWeight.w800,
        color: NafiaColors.textPrimary,
        letterSpacing: -2.0,
      ),
      displayMedium: TextStyle(
        fontSize: 34,
        fontWeight: FontWeight.w800,
        color: NafiaColors.textPrimary,
        letterSpacing: -1.5,
      ),
      displaySmall: TextStyle(
        fontSize: 28,
        fontWeight: FontWeight.w700,
        color: NafiaColors.textPrimary,
        letterSpacing: -1.0,
      ),
      headlineLarge: TextStyle(
        fontSize: 24,
        fontWeight: FontWeight.w700,
        color: NafiaColors.textPrimary,
        letterSpacing: -0.5,
      ),
      headlineMedium: TextStyle(
        fontSize: 20,
        fontWeight: FontWeight.w700,
        color: NafiaColors.textPrimary,
        letterSpacing: -0.3,
      ),
      headlineSmall: TextStyle(
        fontSize: 18,
        fontWeight: FontWeight.w600,
        color: NafiaColors.textPrimary,
        letterSpacing: -0.2,
      ),
      titleLarge: TextStyle(
        fontSize: 17,
        fontWeight: FontWeight.w600,
        color: NafiaColors.textPrimary,
        letterSpacing: -0.2,
      ),
      titleMedium: TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w600,
        color: NafiaColors.textPrimary,
        letterSpacing: -0.1,
      ),
      titleSmall: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: NafiaColors.textPrimary,
      ),
      bodyLarge: TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.w400,
        color: NafiaColors.textPrimary,
      ),
      bodyMedium: TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w400,
        color: NafiaColors.textSecondary,
      ),
      bodySmall: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w400,
        color: NafiaColors.textMuted,
      ),
      labelLarge: TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w600,
        color: NafiaColors.textPrimary,
        letterSpacing: 0.1,
      ),
      labelMedium: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: NafiaColors.textSecondary,
        letterSpacing: 0.2,
      ),
      labelSmall: TextStyle(
        fontSize: 10,
        fontWeight: FontWeight.w500,
        color: NafiaColors.textMuted,
        letterSpacing: 0.5,
      ),
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.transparent,
      scrolledUnderElevation: 0,
      elevation: 0,
      centerTitle: true,
      systemOverlayStyle: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      iconTheme: IconThemeData(color: NafiaColors.textPrimary),
      titleTextStyle: TextStyle(
        color: NafiaColors.textPrimary,
        fontSize: 17,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.2,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: NafiaColors.surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: NafiaColors.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: NafiaColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: NafiaColors.brand, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: NafiaColors.negative),
      ),
      hintStyle: const TextStyle(color: NafiaColors.textMuted, fontSize: 15),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: NafiaColors.brand,
        foregroundColor: Colors.white,
        elevation: 0,
        shadowColor: Colors.transparent,
        minimumSize: const Size(double.infinity, 52),
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: NafiaColors.textPrimary,
        side: const BorderSide(color: NafiaColors.border, width: 1.5),
        minimumSize: const Size(double.infinity, 52),
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
      ),
    ),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      backgroundColor: NafiaColors.brand,
      foregroundColor: Colors.white,
      elevation: 2,
    ),
    chipTheme: const ChipThemeData(
      backgroundColor: NafiaColors.surfaceElevated,
      selectedColor: NafiaColors.brand,
      side: BorderSide.none,
      labelStyle: TextStyle(fontSize: 13),
      padding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    ),
    dividerTheme: const DividerThemeData(
      color: NafiaColors.border,
      thickness: 1,
      space: 0,
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      color: NafiaColors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      margin: EdgeInsets.zero,
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: NafiaColors.textPrimary,
      contentTextStyle: const TextStyle(color: Colors.white),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      behavior: SnackBarBehavior.floating,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: NafiaColors.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      titleTextStyle: const TextStyle(
        color: NafiaColors.textPrimary,
        fontSize: 20,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.3,
      ),
    ),
    );
    return base.copyWith(
      textTheme: GoogleFonts.plusJakartaSansTextTheme(base.textTheme),
    );
  }
}
