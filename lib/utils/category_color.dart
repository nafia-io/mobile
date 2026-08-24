import 'package:flutter/material.dart';

/// Parses a `#RRGGBB` hex string (as stored by the server) into a [Color].
/// Falls back to [fallback] for a null/malformed value rather than throwing —
/// a category with a bad/missing color should still render, just neutrally.
Color parseCategoryColor(String? hex, Color fallback) {
  if (hex == null) return fallback;
  final match = RegExp(r'^#([0-9A-Fa-f]{6})$').firstMatch(hex);
  if (match == null) return fallback;
  return Color(int.parse('FF${match.group(1)}', radix: 16));
}

/// A legible foreground for text/icons drawn on top of [background], in
/// either theme — computed from relative luminance rather than assuming the
/// stored hex is always dark-on-light or light-on-dark.
Color foregroundFor(Color background) {
  return background.computeLuminance() > 0.5 ? Colors.black87 : Colors.white;
}

/// Background tint for a category swatch/icon circle: ~12% in light mode,
/// ~22% in dark — painting the raw hex behind text/icons would be too loud
/// and often illegible, especially in dark mode.
Color tintFor(Color color, {required bool isDark}) {
  return color.withValues(alpha: isDark ? 0.22 : 0.12);
}
