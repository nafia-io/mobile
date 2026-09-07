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

  // Dark-mode variant of the header gradient (Figma: hdr=#0F1A33, dhdr=#0A1128)
  static const LinearGradient brandDark = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFF0F1A33), Color(0xFF0A1128)],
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

// ── Arabic text (Qur'an / Hadith) ───────────────────────────────────────────
// Cairo — used app-wide for every Qur'an verse and hadith so this content
// always reads consistently rather than each screen picking its own font.
abstract final class NafiaArabicText {
  static TextStyle style({
    double fontSize = 20,
    FontWeight fontWeight = FontWeight.w600,
    Color? color,
    double height = 1.6,
  }) => GoogleFonts.cairo(
    fontSize: fontSize,
    fontWeight: fontWeight,
    color: color,
    height: height,
  );
}

// ── Numeric display (money, stats) ──────────────────────────────────────────
// Fraunces — the serif display font used for the Home screen's net worth
// figure. Used app-wide for other prominent monetary/numeric displays (e.g.
// donation amounts) so they carry the same distinctive, premium look.
abstract final class NafiaNumberText {
  static TextStyle style({
    required double fontSize,
    FontWeight fontWeight = FontWeight.w600,
    Color? color,
    double? letterSpacing,
    double? height,
  }) => GoogleFonts.fraunces(
    fontSize: fontSize,
    fontWeight: fontWeight,
    color: color,
    letterSpacing: letterSpacing,
    height: height,
  );
}

abstract final class NafiaTheme {
  /// Material 3's default OFF-state switch track resolves to
  /// `colorScheme.surfaceContainerHighest`, which both themes deliberately
  /// alias to their own `muted` color (so filled text fields etc. pick it up
  /// automatically) — but that means a Switch sitting on a `context.nc.muted`
  /// container (every `_SwitchRow`-style toggle in this app) renders its OFF
  /// track the *same color as its own background* and effectively disappears.
  ///
  /// This is a safety net for a bare `Switch` slipping in somewhere — prefer
  /// `NafiaSwitch` (`widgets/nafia_switch.dart`) everywhere, which resolves
  /// its OFF track from `context.nc.textSecondary` (the actual per-theme
  /// color, not the static approximation this has to use since ThemeData
  /// construction has no BuildContext to read from).
  static SwitchThemeData _switchTheme(Color offTrack) => SwitchThemeData(
    thumbColor: WidgetStateProperty.resolveWith((states) {
      if (states.contains(WidgetState.selected)) return NafiaColors.brand;
      return Colors.white;
    }),
    trackColor: WidgetStateProperty.resolveWith((states) {
      if (states.contains(WidgetState.selected)) return NafiaColors.brand;
      return offTrack;
    }),
    trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
  );

  static ThemeData get light {
    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      scaffoldBackgroundColor: NafiaColors.scaffold,
      switchTheme: _switchTheme(NafiaColors.textSecondary),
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
      // Android's default ZoomPageTransitionsBuilder snapshots the outgoing
      // route (a visible hitch on mid-range devices) and paints an opaque
      // backdrop in colorScheme.surface — pure white, against this app's cream
      // scaffold — so every push flashed white. A plain horizontal slide has
      // no snapshot and no backdrop.
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: CupertinoPageTransitionsBuilder(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        },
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
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 18,
          vertical: 16,
        ),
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
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: NafiaColors.textPrimary,
          side: const BorderSide(color: NafiaColors.border, width: 1.5),
          minimumSize: const Size(double.infinity, 52),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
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
      // Deep brand blue rather than a generic near-black — this is the one
      // surface in the app that's intentionally the same color in both themes
      // (see dark's snackBarTheme below), so a toast/snackbar always reads as
      // distinctly Nafia's rather than a stock Material chip.
      snackBarTheme: SnackBarThemeData(
        backgroundColor: NafiaColors.brandDeep,
        contentTextStyle: const TextStyle(color: Colors.white),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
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
      extensions: const [NafiaThemeExt.light],
    );
    return base.copyWith(
      textTheme: GoogleFonts.plusJakartaSansTextTheme(base.textTheme),
    );
  }

  // Dark palette sourced from Figma Make (DskZL9X87jMYG5Wzx0DsoE) getC() helper
  static ThemeData get dark {
    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: const Color(0xFF0C1223),
      switchTheme: _switchTheme(NafiaThemeExt.dark.textSecondary),
      colorScheme: ColorScheme.dark(
        primary: NafiaColors.brand,
        secondary: NafiaColors.gold,
        surface: const Color(0xFF162033),
        onPrimary: Colors.white,
        onSecondary: Colors.white,
        onSurface: const Color(0xFFE2E8F0),
        surfaceContainerHighest: const Color(0xFF1A2640),
        onSurfaceVariant: const Color(0xFF94A3B8),
        outline: const Color(0xFF1E3A5F),
      ),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: CupertinoPageTransitionsBuilder(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        },
      ),
      textTheme: TextTheme(
        displayLarge: TextStyle(
          fontSize: 40,
          fontWeight: FontWeight.w800,
          color: NafiaThemeExt.dark.textPrimary,
          letterSpacing: -2.0,
        ),
        displayMedium: TextStyle(
          fontSize: 34,
          fontWeight: FontWeight.w800,
          color: NafiaThemeExt.dark.textPrimary,
          letterSpacing: -1.5,
        ),
        displaySmall: TextStyle(
          fontSize: 28,
          fontWeight: FontWeight.w700,
          color: NafiaThemeExt.dark.textPrimary,
          letterSpacing: -1.0,
        ),
        headlineLarge: TextStyle(
          fontSize: 24,
          fontWeight: FontWeight.w700,
          color: NafiaThemeExt.dark.textPrimary,
          letterSpacing: -0.5,
        ),
        headlineMedium: TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w700,
          color: NafiaThemeExt.dark.textPrimary,
          letterSpacing: -0.3,
        ),
        headlineSmall: TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w600,
          color: NafiaThemeExt.dark.textPrimary,
          letterSpacing: -0.2,
        ),
        titleLarge: TextStyle(
          fontSize: 17,
          fontWeight: FontWeight.w600,
          color: NafiaThemeExt.dark.textPrimary,
          letterSpacing: -0.2,
        ),
        titleMedium: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          color: NafiaThemeExt.dark.textPrimary,
          letterSpacing: -0.1,
        ),
        titleSmall: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: NafiaThemeExt.dark.textPrimary,
        ),
        bodyLarge: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w400,
          color: NafiaThemeExt.dark.textPrimary,
        ),
        bodyMedium: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w400,
          color: NafiaThemeExt.dark.textSecondary,
        ),
        bodySmall: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w400,
          color: NafiaThemeExt.dark.textMuted,
        ),
        labelLarge: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: NafiaThemeExt.dark.textPrimary,
          letterSpacing: 0.1,
        ),
        labelMedium: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: NafiaThemeExt.dark.textSecondary,
          letterSpacing: 0.2,
        ),
        labelSmall: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w500,
          color: NafiaThemeExt.dark.textMuted,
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
          statusBarIconBrightness: Brightness.light,
          statusBarBrightness: Brightness.dark,
          systemNavigationBarColor: Colors.transparent,
          systemNavigationBarIconBrightness: Brightness.light,
        ),
        iconTheme: IconThemeData(color: Color(0xFFE2E8F0)),
        titleTextStyle: TextStyle(
          color: Color(0xFFE2E8F0),
          fontSize: 17,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.2,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: NafiaThemeExt.dark.surface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 18,
          vertical: 16,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: NafiaThemeExt.dark.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: NafiaThemeExt.dark.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: NafiaColors.brand, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: NafiaColors.negative),
        ),
        hintStyle: TextStyle(color: NafiaThemeExt.dark.textMuted, fontSize: 15),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: NafiaColors.brand,
          foregroundColor: Colors.white,
          elevation: 0,
          shadowColor: Colors.transparent,
          minimumSize: const Size(double.infinity, 52),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: NafiaThemeExt.dark.textPrimary,
          side: BorderSide(color: NafiaThemeExt.dark.border, width: 1.5),
          minimumSize: const Size(double.infinity, 52),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: NafiaColors.brand,
        foregroundColor: Colors.white,
        elevation: 2,
      ),
      chipTheme: ChipThemeData(
        backgroundColor: NafiaThemeExt.dark.muted,
        selectedColor: NafiaColors.brand,
        side: BorderSide.none,
        labelStyle: const TextStyle(fontSize: 13),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      ),
      dividerTheme: DividerThemeData(
        color: NafiaThemeExt.dark.border,
        thickness: 1,
        space: 0,
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: NafiaThemeExt.dark.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        margin: EdgeInsets.zero,
      ),
      // Same deep brand blue as light's snackBarTheme, deliberately not
      // inverted with the theme — a toast is a fixed "chip" surface, and
      // matching light exactly keeps its accent (gold) readable in both.
      snackBarTheme: SnackBarThemeData(
        backgroundColor: NafiaColors.brandDeep,
        contentTextStyle: const TextStyle(color: Colors.white),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        behavior: SnackBarBehavior.floating,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: NafiaThemeExt.dark.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        titleTextStyle: TextStyle(
          color: NafiaThemeExt.dark.textPrimary,
          fontSize: 20,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
        ),
      ),
      extensions: const [NafiaThemeExt.dark],
    );
    return base.copyWith(
      textTheme: GoogleFonts.plusJakartaSansTextTheme(
        base.textTheme.apply(
          bodyColor: NafiaThemeExt.dark.textPrimary,
          displayColor: NafiaThemeExt.dark.textPrimary,
        ),
      ),
    );
  }
}

// ── Theme Extension (adaptive colors) ─────────────────────────────────────────

class NafiaThemeExt extends ThemeExtension<NafiaThemeExt> {
  const NafiaThemeExt({
    required this.scaffold,
    required this.surface,
    required this.surfaceAlt,
    required this.muted,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.border,
    required this.borderLight,
    required this.brandLight,
    required this.goldLight,
    required this.positiveSurface,
    required this.negativeSurface,
    required this.warningSurface,
    required this.navBg,
    required this.headerScaffoldBg,
  });

  final Color scaffold;
  final Color surface;
  final Color surfaceAlt;
  final Color muted;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final Color border;
  final Color borderLight;
  final Color brandLight;
  final Color goldLight;
  final Color positiveSurface;
  final Color negativeSurface;
  final Color warningSurface;
  // Nav bar background (distinct from surface in dark mode)
  final Color navBg;
  // Scaffold bg behind the Islamic header (brand blue in light, dark navy in dark)
  final Color headerScaffoldBg;

  // Alias kept for backward compat — same as muted
  Color get surfaceElevated => muted;

  static const NafiaThemeExt light = NafiaThemeExt(
    scaffold: Color(0xFFF7F3EC),
    surface: Color(0xFFFFFFFF),
    surfaceAlt: Color(0xFFF7F3EC),
    muted: Color(0xFFEDE8DF),
    textPrimary: Color(0xFF1C1917),
    textSecondary: Color(0xFF78716C),
    textMuted: Color(0xFFA8A29E),
    border: Color(0xFFF0EBE3),
    borderLight: Color(0xFFEDE8DF),
    brandLight: Color(0xFFEFF6FF),
    goldLight: Color(0xFFFFFBEB),
    positiveSurface: Color(0xFFD1FAE5),
    negativeSurface: Color(0xFFFEE2E2),
    warningSurface: Color(0xFFFEF3C7),
    navBg: Color(0xFFFFFFFF),
    headerScaffoldBg: Color(0xFF1D4ED8),
  );

  // Dark palette from Figma Make (DskZL9X87jMYG5Wzx0DsoE) — cool dark navy.
  // goldLight/positiveSurface/negativeSurface/warningSurface are pill/badge
  // accents that Figma's getC() never darkens — they render as the same
  // light pastel chip in dark mode, so we keep them identical to Figma's
  // unconditional hex values rather than a darkened tint.
  static const NafiaThemeExt dark = NafiaThemeExt(
    scaffold: Color(0xFF0C1223),
    surface: Color(0xFF162033),
    surfaceAlt: Color(0xFF1A2640),
    muted: Color(0xFF1A2640),
    textPrimary: Color(0xFFE2E8F0),
    textSecondary: Color(0xFF94A3B8),
    textMuted: Color(0xFF475569),
    border: Color(0xFF1E3A5F),
    borderLight: Color(0xFF162033),
    brandLight: Color(0xFF0F1A33),
    goldLight: Color(0xFFFFFBEB),
    positiveSurface: Color(0xFFF0FDF4),
    negativeSurface: Color(0xFFFEF2F2),
    warningSurface: Color(0xFFFEF3C7),
    navBg: Color(0xFF0F1A33),
    headerScaffoldBg: Color(0xFF0F1A33),
  );

  @override
  NafiaThemeExt copyWith({
    Color? scaffold,
    Color? surface,
    Color? surfaceAlt,
    Color? muted,
    Color? textPrimary,
    Color? textSecondary,
    Color? textMuted,
    Color? border,
    Color? borderLight,
    Color? brandLight,
    Color? goldLight,
    Color? positiveSurface,
    Color? negativeSurface,
    Color? warningSurface,
    Color? navBg,
    Color? headerScaffoldBg,
  }) => NafiaThemeExt(
    scaffold: scaffold ?? this.scaffold,
    surface: surface ?? this.surface,
    surfaceAlt: surfaceAlt ?? this.surfaceAlt,
    muted: muted ?? this.muted,
    textPrimary: textPrimary ?? this.textPrimary,
    textSecondary: textSecondary ?? this.textSecondary,
    textMuted: textMuted ?? this.textMuted,
    border: border ?? this.border,
    borderLight: borderLight ?? this.borderLight,
    brandLight: brandLight ?? this.brandLight,
    goldLight: goldLight ?? this.goldLight,
    positiveSurface: positiveSurface ?? this.positiveSurface,
    negativeSurface: negativeSurface ?? this.negativeSurface,
    warningSurface: warningSurface ?? this.warningSurface,
    navBg: navBg ?? this.navBg,
    headerScaffoldBg: headerScaffoldBg ?? this.headerScaffoldBg,
  );

  @override
  NafiaThemeExt lerp(ThemeExtension<NafiaThemeExt>? other, double t) {
    if (other is! NafiaThemeExt) return this;
    return NafiaThemeExt(
      scaffold: Color.lerp(scaffold, other.scaffold, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceAlt: Color.lerp(surfaceAlt, other.surfaceAlt, t)!,
      muted: Color.lerp(muted, other.muted, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      textMuted: Color.lerp(textMuted, other.textMuted, t)!,
      border: Color.lerp(border, other.border, t)!,
      borderLight: Color.lerp(borderLight, other.borderLight, t)!,
      brandLight: Color.lerp(brandLight, other.brandLight, t)!,
      goldLight: Color.lerp(goldLight, other.goldLight, t)!,
      positiveSurface: Color.lerp(positiveSurface, other.positiveSurface, t)!,
      negativeSurface: Color.lerp(negativeSurface, other.negativeSurface, t)!,
      warningSurface: Color.lerp(warningSurface, other.warningSurface, t)!,
      navBg: Color.lerp(navBg, other.navBg, t)!,
      headerScaffoldBg: Color.lerp(
        headerScaffoldBg,
        other.headerScaffoldBg,
        t,
      )!,
    );
  }
}

extension NafiaThemeContext on BuildContext {
  NafiaThemeExt get nc => Theme.of(this).extension<NafiaThemeExt>()!;
}
