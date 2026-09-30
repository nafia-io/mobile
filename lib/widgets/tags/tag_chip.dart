import 'package:flutter/material.dart';
import '../../config/theme.dart';
import '../../models/tag.dart';
import '../../utils/category_color.dart';

/// One tag, rendered as a small pill.
///
/// Deliberately flatter and quieter than `CategoryChip`: a transaction has one
/// category and many tags, so tags have to read as secondary or a row of five
/// would shout down the thing that actually decides where the money counted.
class TagChip extends StatelessWidget {
  final Tag tag;
  final bool selected;
  final VoidCallback? onTap;

  /// Shows a small × and calls [onRemove] — used where the row is editable.
  final VoidCallback? onRemove;

  const TagChip({
    super.key,
    required this.tag,
    this.selected = false,
    this.onTap,
    this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final accent = parseCategoryColor(tag.color, NafiaColors.brand);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final background = selected
        ? accent.withValues(alpha: isDark ? 0.24 : 0.12)
        : context.nc.muted;

    return Material(
      color: background,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Padding(
          padding: EdgeInsets.fromLTRB(10, 6, onRemove != null ? 4 : 10, 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  color: accent,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 7),
              Text(
                tag.name,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: context.nc.textPrimary,
                ),
              ),
              if (onRemove != null) ...[
                const SizedBox(width: 2),
                // Below 48dp on purpose: the chip itself is the primary target
                // and this is a shortcut, the same reasoning as the toast's ×.
                IconButton(
                  onPressed: onRemove,
                  icon: const Icon(Icons.close_rounded, size: 14),
                  color: context.nc.textSecondary,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 24,
                    minHeight: 24,
                  ),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
