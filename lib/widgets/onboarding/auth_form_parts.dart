import 'package:flutter/material.dart';

import '../../config/theme.dart';

// Pieces the sign-in sheet's steps share — the email form and the code step
// that follows it — so the two read as one sheet.

/// The hairline around a field (and the outlined buttons beside it) on the
/// cream sheet; the dark theme's own border otherwise.
Color authFieldBorder(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
    ? context.nc.border
    : const Color(0xFFE6DDCD);

/// The form's primary action. Its [label] is replaced in place when the mode
/// flips — the old word slides away as the new one rises in.
class AuthPrimaryButton extends StatelessWidget {
  final VoidCallback? onPressed;
  final bool isLoading;
  final String label;

  const AuthPrimaryButton({
    super.key,
    required this.onPressed,
    required this.isLoading,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onPressed,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        height: 54,
        decoration: BoxDecoration(
          gradient: onPressed == null
              ? const LinearGradient(
                  colors: [Color(0xFF9CA3AF), Color(0xFF9CA3AF)],
                )
              : const LinearGradient(
                  colors: [Color(0xFF2A5FE6), NafiaColors.brandDeep],
                ),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Center(
          child: isLoading
              ? const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    color: Colors.white,
                  ),
                )
              : AnimatedSwitcher(
                  duration: const Duration(milliseconds: 280),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeIn,
                  transitionBuilder: (child, animation) => FadeTransition(
                    opacity: animation,
                    child: SlideTransition(
                      position: Tween<Offset>(
                        begin: const Offset(0, 0.5),
                        end: Offset.zero,
                      ).animate(animation),
                      child: child,
                    ),
                  ),
                  child: Text(
                    label,
                    key: ValueKey(label),
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                      letterSpacing: -0.2,
                    ),
                  ),
                ),
        ),
      ),
    );
  }
}
