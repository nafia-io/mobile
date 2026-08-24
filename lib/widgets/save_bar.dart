import 'package:flutter/material.dart';
import '../config/theme.dart';

/// A full-width primary action pinned to the bottom of a full-screen editor
/// (Save, Create, etc.), matching the same brand button style used by
/// `GoalFormSheet`'s submit button. Replaces the old top-AppBar `TextButton`
/// pattern, which put the primary action in a low-visibility spot with no
/// weight relative to the rest of the form.
class SaveBar extends StatelessWidget {
  final String label;
  final bool loading;
  final bool enabled;
  final VoidCallback onPressed;

  /// Background behind the button. Pass the color of whatever sits directly
  /// above (e.g. `context.nc.muted` to merge with a preview bar) so the two
  /// read as one footer instead of two stacked bars.
  final Color? backgroundColor;

  /// A divider above the bar, separating it from scrollable content. Turn
  /// off when another widget above (e.g. a rounded-top preview bar) already
  /// provides that separation.
  final bool topBorder;

  const SaveBar({
    super.key,
    required this.label,
    required this.onPressed,
    this.loading = false,
    this.enabled = true,
    this.backgroundColor,
    this.topBorder = true,
  });

  @override
  Widget build(BuildContext context) {
    final canSubmit = enabled && !loading;
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
      decoration: BoxDecoration(
        color: backgroundColor ?? context.nc.scaffold,
        border: topBorder
            ? Border(top: BorderSide(color: context.nc.border))
            : null,
      ),
      child: SizedBox(
        width: double.infinity,
        child: ElevatedButton(
          onPressed: canSubmit ? onPressed : null,
          style: ElevatedButton.styleFrom(
            backgroundColor: NafiaColors.brand,
            foregroundColor: Colors.white,
            disabledBackgroundColor: NafiaColors.brand.withValues(alpha: 0.5),
            padding: const EdgeInsets.symmetric(vertical: 16),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            elevation: 0,
          ),
          child: loading
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : Text(
                  label,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
        ),
      ),
    );
  }
}
