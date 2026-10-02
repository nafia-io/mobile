import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

/// A merchant's logo — or, when Plaid has none, a coloured tile with its
/// initials.
///
/// The fallback colour is a pure function of [name], so a merchant keeps the
/// same colour on Home, the Recurring list and its detail page, and a failed
/// image load lands on the same tile the no-logo case draws instead of a
/// broken-image glyph.
class MerchantLogo extends StatelessWidget {
  const MerchantLogo({
    super.key,
    required this.name,
    this.logoUrl,
    this.size = 40,
    this.radius,
  });

  final String name;
  final String? logoUrl;
  final double size;

  /// Defaults to ~30% of [size] — the 12 / 14 the list and detail tiles use.
  final double? radius;

  static const _palette = [
    Color(0xFF1D4ED8),
    Color(0xFF059669),
    Color(0xFF7C3AED),
    Color(0xFFEA580C),
    Color(0xFF0284C7),
    Color(0xFF0D9488),
    Color(0xFFDC2626),
    Color(0xFFC4962A),
  ];

  static Color colorFor(String name) =>
      _palette[name.hashCode.abs() % _palette.length];

  static String initialsFor(String name) {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty);
    final list = parts.toList();
    if (list.length >= 2) return '${list[0][0]}${list[1][0]}'.toUpperCase();
    if (list.isEmpty) return '?';
    final only = list.first;
    return (only.length >= 2 ? only.substring(0, 2) : only).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final r = BorderRadius.circular(radius ?? size * 0.3);
    final url = logoUrl;
    final fallback = _InitialsTile(name: name, size: size, borderRadius: r);
    if (url == null || url.isEmpty) return fallback;

    return SizedBox(
      width: size,
      height: size,
      child: ClipRRect(
        borderRadius: r,
        child: CachedNetworkImage(
          imageUrl: url,
          width: size,
          height: size,
          fit: BoxFit.cover,
          // The initials tile while the logo loads *and* if it never does —
          // one fewer state than a spinner plus a separate error glyph.
          placeholder: (_, _) => fallback,
          errorWidget: (_, _, _) => fallback,
        ),
      ),
    );
  }
}

class _InitialsTile extends StatelessWidget {
  const _InitialsTile({
    required this.name,
    required this.size,
    required this.borderRadius,
  });

  final String name;
  final double size;
  final BorderRadius borderRadius;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: MerchantLogo.colorFor(name),
        borderRadius: borderRadius,
      ),
      alignment: Alignment.center,
      child: Text(
        MerchantLogo.initialsFor(name),
        style: TextStyle(
          color: Colors.white,
          fontSize: size * 0.33,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
