import 'package:flutter/animation.dart';

/// The one clock the subscribe → connect transition runs on, so the paywall,
/// the welcome, the root and the arch move as one shot rather than as pieces
/// that happen to start together.
///
/// Its times are the Figma storyboard's, in seconds ("Subscribe → Connect —
/// 'its root firm'" in the onboarding file): the button closes into a tick,
/// dawn breaks on the good tree and the trial is welcomed, then the camera
/// follows the tree's root down until it becomes the finial of the
/// connect-a-bank arch, which draws itself and settles into the connect step.
///
/// [settled] is the same clock stopped at its end — what a widget is handed
/// once the shot is over, so it renders its final frame and nothing moves.
class TrialStartedClock {
  TrialStartedClock(this.animation);

  /// 0 → 1 over [duration].
  final Animation<double> animation;

  static const double seconds = 6.9;
  static const Duration duration = Duration(milliseconds: 6900);

  /// The camera's descent along the root, and its ease: slow to leave, quick
  /// through the middle, settling onto the arch.
  static const double cameraStart = 3.7;
  static const double cameraEnd = 5.3;
  static const Curve cameraCurve = Cubic(0.65, 0, 0.3, 1);

  /// How far the camera travels, as a share of the screen's height.
  static const double cameraTravel = 0.83;

  static final TrialStartedClock settled = TrialStartedClock(
    const AlwaysStoppedAnimation(1),
  );

  /// Now, in seconds.
  double get t => animation.value * seconds;

  /// How far through [start] → [end] the shot is, eased by [curve]: 0 before,
  /// 1 after.
  double phase(double start, double end, [Curve curve = Curves.easeOutCubic]) {
    final raw = ((t - start) / (end - start)).clamp(0.0, 1.0);
    return curve.transform(raw);
  }

  /// The camera's progress, 0 → 1.
  double get camera => phase(cameraStart, cameraEnd, cameraCurve);
}

/// What the device does at a beat. Mapped to Flutter's `HapticFeedback` by the
/// transition — iOS's own impact and notification generators, which respect
/// the system's "System Haptics" switch.
enum TrialHaptic { success, selection, light, medium }

/// The beats that are felt, in order: the tick lands; each of the trial's
/// nights is laid down; tonight's moon pulses; the root touches the finial;
/// the sill lands; the lock closes; the bank is marked connected.
const List<(double, TrialHaptic)> kTrialHaptics = [
  (0.9, TrialHaptic.success),
  (1.75, TrialHaptic.selection),
  (1.82, TrialHaptic.selection),
  (1.89, TrialHaptic.selection),
  (1.96, TrialHaptic.selection),
  (2.03, TrialHaptic.selection),
  (2.10, TrialHaptic.selection),
  (2.35, TrialHaptic.light),
  (4.7, TrialHaptic.medium),
  (5.4, TrialHaptic.light),
  (6.05, TrialHaptic.medium),
  (6.45, TrialHaptic.light),
];
