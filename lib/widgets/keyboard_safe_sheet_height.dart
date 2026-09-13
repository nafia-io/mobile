import 'package:flutter/material.dart';

/// Shared duration for animating a bottom sheet's own height when its
/// content changes size in place (a search narrowing to an empty state, a
/// list gaining/losing rows) — matches the app's other `AnimatedSize` uses
/// (the Insights month pill, the round-ups notification gutter) so a resize
/// reads as the same motion everywhere rather than a new speed per sheet.
/// Pair with `Curves.easeOutCubic`.
const kSheetContentResizeDuration = Duration(milliseconds: 260);

/// The tallest a bottom sheet's content may be without the keyboard's bottom
/// padding pushing the sheet's top past the status bar.
///
/// A sheet that caps its height as a flat fraction of the *raw* screen height
/// (`ConstrainedBox(maxHeight: screen * 0.7)`) and separately pads its own
/// bottom by `MediaQuery.viewInsetsOf(context).bottom` to dodge the keyboard
/// is sizing those two independently — the keyboard padding is added on top
/// of a cap that already assumed the full screen was available. Once a search
/// field opens the keyboard, `contentHeight + keyboardHeight` can exceed the
/// screen, and the sheet's top edge is pushed above y=0 — on Android this
/// renders under/behind the status bar and notification shade rather than
/// being clipped, which is exactly the "popup expands into the notification
/// area" bug. This computes the cap from the room actually left *above* the
/// keyboard and *below* the status bar, so the two can never fight.
double keyboardSafeSheetMaxHeight(
  BuildContext context, {
  double fraction = 0.7,
}) {
  final media = MediaQuery.of(context);
  final capped = media.size.height * fraction;
  final available =
      media.size.height - media.padding.top - media.viewInsets.bottom;
  // Floored rather than left to go arbitrarily small: a keyboard that
  // genuinely leaves almost no room above it should still hand back a usable
  // (scrollable) sheet instead of collapsing to a sliver.
  const minHeight = 120.0;
  if (available >= capped) return capped;
  return available < minHeight ? minHeight : available;
}

/// Wraps [child] in the keyboard-avoiding bottom padding + height cap every
/// scrollable, [TextField]-driven bottom sheet in this app needs, using
/// [keyboardSafeSheetMaxHeight] so the two can't independently push the sheet
/// past the screen. See that function for the bug this exists to prevent.
class KeyboardSafeSheetHeight extends StatelessWidget {
  const KeyboardSafeSheetHeight({
    super.key,
    required this.child,
    this.fraction = 0.7,
  });

  final Widget child;

  /// The sheet's height cap as a fraction of the full screen height, applied
  /// whenever the keyboard leaves enough room for it.
  final double fraction;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: keyboardSafeSheetMaxHeight(context, fraction: fraction),
        ),
        child: child,
      ),
    );
  }
}
