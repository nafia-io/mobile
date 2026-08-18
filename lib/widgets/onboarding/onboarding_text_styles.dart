import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Shared typography for onboarding slides — an editorial serif headline
/// (matching the splash screen's "nafia" wordmark) over sans-serif body
/// copy, both in white for the brand-gradient background.
abstract final class OnboardingText {
  static TextStyle eyebrow = TextStyle(
    color: Colors.white.withValues(alpha: 0.65),
    fontSize: 12,
    fontWeight: FontWeight.w700,
    letterSpacing: 2.2,
  );

  static TextStyle headline({double fontSize = 34}) => GoogleFonts.fraunces(
    color: Colors.white,
    fontSize: fontSize,
    fontWeight: FontWeight.w600,
    height: 1.08,
    letterSpacing: -0.5,
  );

  static TextStyle subtitle = TextStyle(
    color: Colors.white.withValues(alpha: 0.78),
    fontSize: 15.5,
    fontWeight: FontWeight.w400,
    height: 1.45,
  );

  static TextStyle bigNumber = GoogleFonts.fraunces(
    color: Colors.white,
    fontSize: 44,
    fontWeight: FontWeight.w600,
    letterSpacing: -1,
  );
}
