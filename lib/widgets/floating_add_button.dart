import 'package:flutter/material.dart';
import '../config/theme.dart';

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

  const FloatingAddButton({super.key, required this.onTap, this.icon = Icons.add_rounded});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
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
    );
  }
}
