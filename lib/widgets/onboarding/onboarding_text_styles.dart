import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Shared typography for the onboarding tour and sign-in — an editorial serif
/// headline (Fraunces, matching the splash wordmark) over sans-serif body copy,
/// with a gold eyebrow, all for the brand-gradient background.
abstract final class OnboardingText {
  /// Lighter than the brand gold (`NafiaColors.gold`) so it holds contrast on the blue.
  static const Color goldOnBlue = Color(0xFFE3B655);

  static const TextStyle eyebrow = TextStyle(
    color: goldOnBlue,
    fontSize: 11,
    fontWeight: FontWeight.w700,
    letterSpacing: 2.2,
  );

  static TextStyle headline({double fontSize = 32}) => GoogleFonts.fraunces(
    color: Colors.white,
    fontSize: fontSize,
    fontWeight: FontWeight.w600,
    height: 1.08,
    letterSpacing: -0.6,
  );

  static TextStyle subtitle = TextStyle(
    color: Colors.white.withValues(alpha: 0.78),
    fontSize: 15,
    fontWeight: FontWeight.w400,
    height: 1.48,
  );

  static TextStyle bigNumber = GoogleFonts.fraunces(
    color: Colors.white,
    fontSize: 44,
    fontWeight: FontWeight.w600,
    letterSpacing: -1,
  );

  /// Italic serif for a quotation or a gloss ("beneficial").
  static TextStyle quote({
    double fontSize = 13.5,
    Color color = Colors.white,
  }) => GoogleFonts.fraunces(
    color: color,
    fontSize: fontSize,
    fontStyle: FontStyle.italic,
    fontWeight: FontWeight.w400,
  );

  /// Arabic display text on the onboarding/sign-in surfaces. Amiri rather than
  /// [NafiaArabicText]'s Cairo: these are single ornamental words, not running
  /// Qur'an/hadith text, and want the naskh calligraphic shape.
  static TextStyle arabic({double fontSize = 19, Color color = goldOnBlue}) =>
      GoogleFonts.amiri(
        color: color,
        fontSize: fontSize,
        fontWeight: FontWeight.w700,
        height: 1.1,
      );
}
