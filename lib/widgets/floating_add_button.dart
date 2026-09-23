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

  /// When false the button is dimmed and [onTap] does not fire.
  final bool enabled;

  /// Whether the disabled state above is specifically a lapsed subscription — only
  /// then does a tap on the dimmed button open the renewal screen instead of doing
  /// nothing, so the app stays "answer every tap" while genuinely view-only, without
  /// also answering a tap that landed on the button for an unrelated, temporary
  /// reason (e.g. a request already in flight). Defaults to `!enabled`, which is
  /// correct for every call site whose only reason to disable is a lapsed
  /// subscription — pass this explicitly wherever [enabled] can also be false for a
  /// different reason (see `wallet_screen.dart`/`accounts_screen.dart`'s `_isLinking`).
  final bool? subscriptionLocked;

  const FloatingAddButton({
    super.key,
    required this.onTap,
    this.icon = Icons.add_rounded,
    this.enabled = true,
    this.subscriptionLocked,
  });

  @override
  Widget build(BuildContext context) {
    final locked = subscriptionLocked ?? !enabled;
    return GestureDetector(
      onTap: enabled
          ? onTap
          : (locked ? () => SubscriptionEndedPrompt.open(context) : null),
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
