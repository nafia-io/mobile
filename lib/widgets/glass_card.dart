import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import '../config/theme.dart';
import 'pressable_scale.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Nafia's glass system, v2.
//
// v1 leaned on a two-tone gradient fill (bright top → dimmer bottom) plus a
// 1px highlight border to *suggest* glass without ever blurring anything.
// That reads exactly like it is: a flat gradient-filled shape with a
// stroke around it — the glossy-button skeuomorphism of a much older UI
// era, not glass. Two changes fix that, and they go together:
//
//  1. Where something actually floats over other content (a chip/track on
//     the brand header, a sheet over the page beneath it), it gets a real
//     `BackdropFilter` blur, exactly like the bottom nav bar. Blur is what
//     makes a surface read as glass; a tint alone never does.
//  2. Everywhere, the fill is a **flat, single-alpha tint** — never a
//     gradient — and there is **no stroked border**. A border draws a hard
//     line no real pane of glass has; a flat tint plus blur (or, on an
//     opaque card, plus a soft shadow) is what a contemporary frosted
//     surface actually looks like.
//
// Opaque content cards (dense financial figures that must stay fully
// legible) don't get blur at all — blurring what's behind a fully opaque
// fill is invisible by construction, so those surfaces are just a flat
// color and a soft shadow. That's not a compromise; a data-dense card
// reading as a clean flat surface rather than translucent chrome is the
// correct call for legibility regardless of the glass question.
// ─────────────────────────────────────────────────────────────────────────────

/// An opaque content card — Quick Actions, the Islamic Tools row, the
/// Overview bento tiles. Flat surface color, a soft ambient shadow tinted
/// faintly toward [tint] for a touch of identity, and nothing else: no
/// gradient fill, no border. The card has to stay fully opaque for the
/// financial figures on it to read cleanly, so there is nothing here for a
/// `BackdropFilter` to reveal — the shadow alone carries the "lifted off
/// the page" read.
class GlassCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final BorderRadius borderRadius;
  final VoidCallback? onTap;

  /// Tints the shadow, faintly. Defaults to the brand blue.
  final Color? tint;

  const GlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.borderRadius = const BorderRadius.all(Radius.circular(20)),
    this.onTap,
    this.tint,
  });

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final tintColor = tint ?? NafiaColors.brand;

    final card = RepaintBoundary(
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: nc.surface,
          borderRadius: borderRadius,
          boxShadow: [
            BoxShadow(
              color: Color.alphaBlend(
                tintColor.withValues(alpha: isDark ? 0.10 : 0.06),
                const Color(0xFF0F172A),
              ).withValues(alpha: isDark ? 0.30 : 0.09),
              blurRadius: 24,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Padding(padding: padding, child: child),
      ),
    );

    if (onTap == null) return card;
    // See widgets/pressable_scale.dart — every tappable GlassCard (Home's
    // bento tiles, the Islamic Tools row) gets the same press-sink feedback
    // for free.
    return PressableScale(onTap: onTap, child: card);
  }
}

/// The drop-in `decoration:` value for the many plain
/// `Container(decoration: BoxDecoration(color: context.nc.surface, ...))`
/// cards across the app (list rows, section cards, skeletons) — same idea
/// as [GlassCard] (flat opaque fill, soft shadow, no border, no gradient),
/// just as a decoration rather than a widget so it drops into an existing
/// `Container` without restructuring the surrounding padding/child tree.
BoxDecoration glassSurfaceDecoration(
  BuildContext context, {
  double radius = 20,
  BorderRadius? borderRadius,
  Color? base,
  Border? border,
  List<BoxShadow>? shadow,
}) {
  final nc = context.nc;
  final isDark = Theme.of(context).brightness == Brightness.dark;
  return BoxDecoration(
    color: base ?? nc.surface,
    borderRadius: borderRadius ?? BorderRadius.circular(radius),
    border: border,
    boxShadow:
        shadow ??
        [
          BoxShadow(
            color: const Color(
              0xFF0F172A,
            ).withValues(alpha: isDark ? 0.28 : 0.07),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
  );
}

/// True glass: a chip or pill-track that floats directly over the brand
/// gradient (the Home hero, the Islamic header) rather than the
/// cream/navy scaffold — [SlidingTabBar]'s track and Home's income/spent/
/// sadaqah stat chips. Reproduces the bottom nav bar's own recipe
/// (`_NafiaNavBar` in `widgets/navigation/scaffold_with_nav_bar.dart`) at
/// chip scale: a real `BackdropFilter` blur, a flat single-alpha tint —
/// never a gradient — and deliberately no border. A blur is what actually
/// earns the word "glass"; skipping it and reaching for a gradient instead
/// is what read as a dated, glossy sticker rather than a frosted surface.
class GlassOnColor extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final BorderRadius borderRadius;

  /// Strength of the flat tint over the blurred backdrop.
  final double baseAlpha;

  /// Some call sites (a track that already sits flush inside a header) read
  /// better with no shadow at all rather than a doubled-up lift.
  final bool shadow;

  const GlassOnColor({
    super.key,
    required this.child,
    this.padding = EdgeInsets.zero,
    this.borderRadius = const BorderRadius.all(Radius.circular(14)),
    this.baseAlpha = 0.14,
    this.shadow = true,
  });

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: borderRadius,
          boxShadow: shadow
              ? [
                  // Soft and low-contrast on purpose — this chip sits on the
                  // very gradient it would be casting a shadow onto, so
                  // anything stronger reads as a dark halo rather than lift.
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.08),
                    blurRadius: 16,
                    offset: const Offset(0, 4),
                  ),
                ]
              : null,
        ),
        child: ClipRRect(
          borderRadius: borderRadius,
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
            child: Container(
              color: Colors.white.withValues(alpha: baseAlpha),
              padding: padding,
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

/// A small icon or emoji badge, flat-tinted to [color] — the same "opaque
/// fill, soft shadow, no border/gradient" language [GlassCard] uses, scaled
/// to badge size.
BoxDecoration glassBadgeDecoration(
  BuildContext context, {
  required Color color,
  required BorderRadius borderRadius,
}) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  return BoxDecoration(
    color: color.withValues(alpha: isDark ? 0.20 : 0.13),
    borderRadius: borderRadius,
    boxShadow: [
      BoxShadow(
        color: color.withValues(alpha: isDark ? 0.22 : 0.14),
        blurRadius: 10,
        offset: const Offset(0, 4),
      ),
    ],
  );
}

/// A glass-badged icon — replaces a flat tinted square/circle with the same
/// material [GlassCard] uses, so an icon badge and the card it sits on read
/// as one system.
class GlassIconBadge extends StatelessWidget {
  final IconData icon;
  final Color color;
  final double size;
  final double iconSize;
  final BorderRadius borderRadius;

  const GlassIconBadge({
    super.key,
    required this.icon,
    required this.color,
    this.size = 52,
    this.iconSize = 22,
    this.borderRadius = const BorderRadius.all(Radius.circular(16)),
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: glassBadgeDecoration(
        context,
        color: color,
        borderRadius: borderRadius,
      ),
      child: Icon(icon, color: color, size: iconSize),
    );
  }
}

/// The emoji-orb counterpart to [GlassIconBadge], for the Islamic Finance
/// Tools row's Amana/Sadaqah/Zakat glyphs.
class GlassEmojiBadge extends StatelessWidget {
  final String emoji;
  final Color color;
  final double size;
  final double emojiSize;
  final BorderRadius borderRadius;

  const GlassEmojiBadge({
    super.key,
    required this.emoji,
    required this.color,
    this.size = 48,
    this.emojiSize = 22,
    this.borderRadius = const BorderRadius.all(Radius.circular(14)),
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: glassBadgeDecoration(
        context,
        color: color,
        borderRadius: borderRadius,
      ),
      child: Text(emoji, style: TextStyle(fontSize: emojiSize)),
    );
  }
}
