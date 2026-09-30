import 'package:flutter/material.dart';
import '../config/theme.dart';

/// The app-wide "nothing here yet" pattern: an icon in a muted circular
/// badge, a title, a short description, and (optionally) one outlined
/// call-to-action button. Omit [buttonLabel] / [onButtonTap] when the screen
/// already surfaces the action elsewhere (e.g. a floating "+"), so the empty
/// state doesn't double up on it.
///
/// Use this instead of building a bespoke empty state per screen. Rules this
/// widget deliberately follows, so don't reintroduce what it removed:
///
/// - **No card.** Earlier per-screen empty states wrapped this content in a
///   `Container` with its own surface color/border, which read as a
///   different-colored block floating on the page. This widget paints
///   nothing behind itself — it sits directly on whatever background
///   (scaffold, sheet, etc.) the caller already has, so drop it straight
///   into a `Center` or `NavAwareEmptyState` without adding a box around it.
/// - **One neutral tone everywhere, not a per-feature accent.** The icon and
///   its badge always render in the same muted gray (`context.nc.muted` /
///   `context.nc.textMuted`), matching the Wallet empty states this pattern
///   was unified against — a red debt icon next to a green loan icon next to
///   a gray "no accounts" icon reads as three different standards, not one.
///   [accentColor] is used **only** for the optional CTA button, never for
///   the icon or badge; leave it unset when there's no button.
/// - **Outlined button, not a filled/gradient one.** A big saturated CTA is
///   appropriate for a handful of primary actions per screen, not for every
///   empty state in the app — most of these are secondary, low-frequency
///   entry points. The button here is a light tint + border in [accentColor],
///   matching the "Add a Fund" / "Add New Card" buttons in the donation and
///   round-ups setup flows, not `NafiaGradients.brand`.
class AppEmptyState extends StatelessWidget {
  final IconData icon;
  final Color accentColor;
  final String title;
  final String message;

  /// The CTA. Both must be set for the button to render; leave both null when
  /// the action lives elsewhere on the screen.
  final String? buttonLabel;
  final VoidCallback? onButtonTap;

  const AppEmptyState({
    super.key,
    required this.icon,
    this.accentColor = NafiaColors.brand,
    required this.title,
    required this.message,
    this.buttonLabel,
    this.onButtonTap,
  }) : assert(
         (buttonLabel == null) == (onButtonTap == null),
         'provide both buttonLabel and onButtonTap, or neither',
       );

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: context.nc.muted,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: context.nc.textMuted, size: 28),
          ),
          const SizedBox(height: 16),
          Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: context.nc.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              color: context.nc.textMuted,
              height: 1.5,
            ),
          ),
          if (buttonLabel != null) ...[
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: Material(
                color: accentColor.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(14),
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: onButtonTap,
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: accentColor.withValues(alpha: 0.4),
                        width: 1.4,
                      ),
                    ),
                    child: Center(
                      child: Text(
                        buttonLabel!,
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800,
                          color: accentColor,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
