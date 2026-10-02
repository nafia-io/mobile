import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../tap_scale_button.dart';

/// The frosted round back button that sits on the brand header banner
/// (Profile's header, and [PageTabHeader] when a tabbed page is pushed rather
/// than being a bottom-nav destination).
class HeaderBackButton extends StatelessWidget {
  const HeaderBackButton({super.key, required this.onTap});

  /// Side of the (square) tap target.
  static const double size = 36;

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    // TapScaleButton, like every other icon-only round button in the app, so
    // the press sinks on touch-down instead of waiting for the pop.
    return TapScaleButton(
      onTap: onTap,
      semanticLabel: 'Back',
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.12),
          shape: BoxShape.circle,
        ),
        child: const Icon(
          Icons.arrow_back_rounded,
          color: Colors.white,
          size: 18,
        ),
      ),
    );
  }
}

/// Pops when there is something underneath; otherwise goes Home. A screen
/// reached with `go` (a notification tap, a deep link) has no page below it,
/// and `maybePop` would silently do nothing, leaving the user stuck.
void popOrGoHome(BuildContext context) {
  final navigator = Navigator.of(context);
  if (navigator.canPop()) {
    navigator.maybePop();
  } else {
    GoRouter.of(context).go('/home');
  }
}

/// A trailing icon button on the brand header banner — the back button's
/// frosted round shape, for an action (a menu, a delete). A null [onTap]
/// shows it disabled.
class HeaderActionButton extends StatelessWidget {
  const HeaderActionButton({
    super.key,
    required this.icon,
    required this.semanticLabel,
    required this.onTap,
  });

  final IconData icon;
  final String semanticLabel;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: onTap == null ? 0.4 : 1,
      child: TapScaleButton(
        onTap: onTap,
        semanticLabel: semanticLabel,
        child: Container(
          width: HeaderBackButton.size,
          height: HeaderBackButton.size,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.12),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, color: Colors.white, size: 19),
        ),
      ),
    );
  }
}
