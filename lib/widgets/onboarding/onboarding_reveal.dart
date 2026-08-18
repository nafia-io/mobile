import 'package:flutter/material.dart';

/// Fades and lifts [child] into place as [focus] sweeps through [start]..[end].
///
/// [focus] is how "in view" the parent slide is (0 = off-screen, 1 = centered),
/// driven directly by the onboarding [PageView]'s scroll position rather than a
/// fixed-duration entrance animation — so each element cascades in relative to
/// how far the user has swiped, and reverses cleanly if they swipe back.
class Reveal extends StatelessWidget {
  const Reveal({
    super.key,
    required this.focus,
    required this.child,
    this.start = 0.3,
    this.end = 0.85,
    this.dy = 16,
  });

  final double focus;
  final Widget child;
  final double start;
  final double end;
  final double dy;

  @override
  Widget build(BuildContext context) {
    final raw = end <= start
        ? (focus >= end ? 1.0 : 0.0)
        : ((focus - start) / (end - start)).clamp(0.0, 1.0);
    final t = Curves.easeOutCubic.transform(raw);
    return Opacity(
      opacity: t,
      child: Transform.translate(offset: Offset(0, (1 - t) * dy), child: child),
    );
  }
}
