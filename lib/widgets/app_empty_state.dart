import 'package:flutter/material.dart';
import '../config/theme.dart';

/// The app-wide "nothing here yet" pattern: an icon in a soft tinted badge,
/// a title, a short description, and (optionally) one outlined call-to-action
/// button. Omit [buttonLabel] / [onButtonTap] when the screen already surfaces
/// the action elsewhere (e.g. a floating "+"), so the empty state doesn't
/// double up on it.
///
/// Use this instead of building a bespoke empty state per screen. Two rules
/// this widget deliberately follows, so don't reintroduce what it removed:
///
/// - **No card.** Earlier per-screen empty states wrapped this content in a
///   `Container` with its own surface color/border, which read as a
///   different-colored block floating on the page. This widget paints
///   nothing behind itself — it sits directly on whatever background
///   (scaffold, sheet, etc.) the caller already has, so drop it straight
///   into a `Center` or `NavAwareEmptyState` without adding a box around it.
/// - **Outlined button, not a filled/gradient one.** A big saturated CTA is
///   appropriate for a handful of primary actions per screen, not for every
///   empty state in the app — most of these are secondary, low-frequency
///   entry points. The button here is a light tint + border in [accentColor],
///   matching the "Add a Fund" / "Add New Card" buttons in the donation and
///   round-ups setup flows, not `NafiaGradients.brand`.
///
/// [accentColor] drives the icon, its badge tint, and the button — pick
/// whatever color already represents this feature elsewhere (e.g. gold for
/// Zakat, the round-ups green) rather than defaulting every empty state in
/// the app to the same blue.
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
              color: accentColor.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Icon(icon, color: accentColor, size: 30),
          ),
          const SizedBox(height: 20),
          Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: context.nc.textPrimary,
              letterSpacing: -0.4,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 14, color: context.nc.textSecondary, height: 1.5),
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
                      border: Border.all(color: accentColor.withValues(alpha: 0.4), width: 1.4),
                    ),
                    child: Center(
                      child: Text(
                        buttonLabel!,
                        style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: accentColor),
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
