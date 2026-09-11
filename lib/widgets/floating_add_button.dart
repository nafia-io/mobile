import 'package:flutter/material.dart';
import '../config/theme.dart';
import '../services/subscription_ended_prompt.dart';

/// The app's standard "add" affordance on list screens — a circular
/// brand-colored button with a soft shadow. Never a square/rounded-square
/// FAB and never `.extended` with a text label; this is the one shape used
/// everywhere (originally duplicated per-screen in Budget/Goals, extracted
/// here so it stays one definition).
///
/// Works equally well passed to `Scaffold.floatingActionButton` (its
/// standard position already handles safe-area/keyboard avoidance) or
/// placed manually via `Positioned` inside a `Stack` body.
class FloatingAddButton extends StatelessWidget {
  final VoidCallback onTap;
  final IconData icon;

  /// When false the button is dimmed and a tap opens the renewal screen instead of
  /// firing [onTap] — the app is view-only while a subscription is lapsed. Still a real
  /// tap target (not `IgnorePointer`) so a tap gets an answer rather than silence.
  final bool enabled;

  const FloatingAddButton({
    super.key,
    required this.onTap,
    this.icon = Icons.add_rounded,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: enabled ? onTap : () => SubscriptionEndedPrompt.open(context),
      child: AnimatedOpacity(
        opacity: enabled ? 1 : 0.4,
        duration: const Duration(milliseconds: 200),
        child: Container(
          width: 56,
          height: 56,
          decoration: BoxDecoration(
            color: NafiaColors.brand,
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: NafiaColors.brand.withValues(alpha: 0.35),
                blurRadius: 14,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Icon(icon, color: Colors.white, size: 26),
        ),
      ),
    );
  }
}
