import 'package:flutter/widgets.dart';

/// How long a figure takes to grow to its value: a progress bar filling, a bar in a chart rising, a
/// percentage counting up. Slower than a row sliding (`kListItemMotion`, 260ms) because the eye has
/// something to read as it moves, and always on `Curves.easeOutCubic`, the app's one curve.
const Duration kFillMotion = Duration(milliseconds: 700);

/// How long a chart takes to draw itself in.
const Duration kChartMotion = Duration(milliseconds: 900);

/// [d], or nothing at all for someone who has asked their device to reduce motion: a figure that
/// would have grown to its value simply is that value.
Duration motionFor(BuildContext context, [Duration d = kFillMotion]) =>
    MediaQuery.disableAnimationsOf(context) ? Duration.zero : d;

/// A number that counts up (and, when it changes, on to its new value) instead of appearing. Reads
/// [value] as it moves, so `builder` can format it however it likes.
class CountUp extends StatelessWidget {
  final double value;
  final Widget Function(BuildContext context, double current) builder;
  final Duration duration;

  const CountUp({super.key, required this.value, required this.builder, this.duration = kFillMotion});

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween<double>(begin: 0, end: value),
    duration: motionFor(context, duration),
    curve: Curves.easeOutCubic,
    builder: (context, v, _) => builder(context, v),
  );
}

/// [fraction] (0..1) as it grows: from nothing the first time it is shown, and from wherever it has got
/// to when it changes. [builder] draws it at the current fraction.
class GrowingFraction extends StatelessWidget {
  final double fraction;
  final Widget Function(BuildContext context, double current) builder;
  final Duration duration;

  const GrowingFraction({super.key, required this.fraction, required this.builder, this.duration = kFillMotion});

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween<double>(begin: 0, end: fraction.clamp(0.0, 1.0)),
    duration: motionFor(context, duration),
    curve: Curves.easeOutCubic,
    builder: (context, v, _) => builder(context, v),
  );
}
