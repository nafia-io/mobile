import 'package:flutter/material.dart';
import '../config/theme.dart';

/// The app's one Switch — every toggle in the app should use this instead
/// of a bare Material `Switch`. Explicit, `context`-aware colors for every
/// state (on/off × enabled/disabled) in both themes, so a toggle never
/// silently blends into whatever container it happens to be sitting on.
///
/// Why this exists: Material 3's default Switch derives its OFF-state track
/// from `colorScheme.surfaceContainerHighest`, which both of this app's
/// themes deliberately alias to their own `muted` color (so filled text
/// fields etc. pick it up automatically) — with no explicit override, any
/// switch placed on a `context.nc.muted` container (which is most of them:
/// every `_SwitchRow`-style toggle) renders its OFF track the *exact same
/// color* as its own background and disappears completely. Several call
/// sites had each independently discovered and half-worked-around this
/// (one bypassed it entirely by hiding the switch behind a badge instead)
/// with inconsistent results — this widget is the one place that fix lives.
///
/// Custom-drawn rather than wrapping Material's `Switch`: that widget's
/// thumb-slide duration is a hardcoded internal constant with no public
/// parameter to slow it down (`_SwitchConfig.toggleDuration`, not exposed
/// via `Switch`, `SwitchThemeData`, or `ThemeData`) — the only way to
/// control the animation speed is to own the animation.
class NafiaSwitch extends StatelessWidget {
  final bool value;
  final ValueChanged<bool>? onChanged;

  /// Material 3's own switch animates over 200ms; this is deliberately a
  /// little slower so the slide reads as a smooth glide rather than a snap.
  static const Duration duration = Duration(milliseconds: 260);

  static const double _trackWidth = 51;
  static const double _trackHeight = 31;
  static const double _thumbSize = 25;
  static const double _thumbInset = 3;

  const NafiaSwitch({super.key, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final enabled = onChanged != null;
    // Full-strength colors always — disabled state just dims them via
    // Opacity, rather than swapping to a different color that could
    // coincidentally collide with a background again.
    final trackColor = value ? NafiaColors.brand : context.nc.textSecondary;

    return Semantics(
      toggled: value,
      enabled: enabled,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: enabled ? () => onChanged!(!value) : null,
        child: Opacity(
          opacity: enabled ? 1 : 0.4,
          child: AnimatedContainer(
            duration: duration,
            curve: Curves.easeOut,
            width: _trackWidth,
            height: _trackHeight,
            decoration: BoxDecoration(
              color: trackColor,
              borderRadius: BorderRadius.circular(_trackHeight / 2),
            ),
            child: AnimatedAlign(
              duration: duration,
              curve: Curves.easeOut,
              alignment: value ? Alignment.centerRight : Alignment.centerLeft,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: _thumbInset),
                child: Container(
                  width: _thumbSize,
                  height: _thumbSize,
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: Color(0x33000000),
                        blurRadius: 2,
                        offset: Offset(0, 1),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
