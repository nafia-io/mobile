import 'package:flutter/material.dart';
import '../../config/theme.dart';
import '../../models/category.dart';
import '../../utils/category_color.dart';
import '../../utils/category_icons.dart';

/// A category's icon in a tinted circle — the shared building block for
/// list rows, the picker grid, and the editor's live preview.
class CategoryIconAvatar extends StatelessWidget {
  final Category category;
  final double size;

  const CategoryIconAvatar({super.key, required this.category, this.size = 40});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final color = parseCategoryColor(category.color, NafiaColors.brand);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: tintFor(color, isDark: isDark),
        shape: BoxShape.circle,
      ),
      child: Icon(iconForSlug(category.icon), color: color, size: size * 0.5),
    );
  }
}

/// A tappable category row: icon avatar + name, with a small gold dot for
/// sadaqah-flagged categories. Used in the Categories screen list and the
/// picker sheet grid/list. Meets the 48dp touch target minimum.
///
/// Two presentations: the default is a standalone bordered/rounded chip
/// (the picker sheet's selectable options, each its own tappable target).
/// Pass [flat] for a row meant to sit inside one shared grouped container
/// (e.g. the Categories screen's list) — no border or rounded corners of
/// its own, no `selected` highlight, just an optional bottom divider
/// (`showDivider`) so adjacent rows read as one continuous card rather
/// than a stack of separately-bordered boxes with gaps between them.
class CategoryChip extends StatelessWidget {
  final Category category;
  final bool selected;
  final VoidCallback? onTap;
  final String? subtitle;
  final bool flat;
  final bool showDivider;

  const CategoryChip({
    super.key,
    required this.category,
    this.selected = false,
    this.onTap,
    this.subtitle,
    this.flat = false,
    this.showDivider = false,
  });

  @override
  Widget build(BuildContext context) {
    final color = parseCategoryColor(category.color, NafiaColors.brand);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: flat ? BorderRadius.zero : BorderRadius.circular(14),
        child: Container(
          key: const Key('category_chip_container'),
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: flat
              ? BoxDecoration(
                  border: showDivider
                      ? Border(
                          bottom: BorderSide(color: context.nc.borderLight),
                        )
                      : null,
                )
              : BoxDecoration(
                  color: selected
                      ? color.withValues(alpha: 0.10)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: selected ? color : context.nc.border,
                    width: selected ? 1.5 : 1,
                  ),
                ),
          child: Row(
            children: [
              CategoryIconAvatar(category: category, size: 36),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(
                            category.name,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: context.nc.textPrimary,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (category.sadaqah) ...[
                          const SizedBox(width: 6),
                          Container(
                            key: const Key('sadaqah_dot'),
                            width: 6,
                            height: 6,
                            decoration: const BoxDecoration(
                              color: NafiaColors.gold,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ],
                      ],
                    ),
                    if (subtitle != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          subtitle!,
                          style: TextStyle(
                            fontSize: 12,
                            color: context.nc.textSecondary,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
