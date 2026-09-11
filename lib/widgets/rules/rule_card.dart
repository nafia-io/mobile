import 'package:flutter/material.dart';
import '../../config/theme.dart';
import '../../models/category.dart';
import '../../models/rule.dart';
import '../../models/tag.dart';
import '../../utils/category_color.dart';
import '../../utils/category_icons.dart';
import '../../utils/rule_summary.dart';
import '../nafia_switch.dart';
import '../tags/tag_chip.dart';

/// A rule row for the Rules screen list — name, plain-English summary, the
/// target category, any tags it applies, and an enable/disable switch that
/// mutates immediately. Tapping the row opens the editor, which is also the
/// only place a rule is deleted (its AppBar trash icon).
///
/// Deliberately shows no match count: that would mean a bounded scan of this
/// user's transactions per card, per screen visit, for a number nobody acts
/// on — see `RulesNotifier`. What a rule *does* is legible from the sentence
/// and the destination chip alone.
class RuleCard extends StatelessWidget {
  final Rule rule;
  final Category? targetCategory;
  final List<Tag> tags;
  final ValueChanged<bool> onToggle;
  final VoidCallback? onTap;

  /// Resolves an id operand in the rule summary (an account id) to a name.
  final String? Function(RuleField, String)? labelFor;

  /// A drag handle wired by the caller (a `ReorderableDragStartListener`), shown
  /// at the row's right edge. Null on surfaces that don't reorder.
  final Widget? dragHandle;

  const RuleCard({
    super.key,
    required this.rule,
    required this.targetCategory,
    this.tags = const [],
    required this.onToggle,
    this.onTap,
    this.labelFor,
    this.dragHandle,
  });

  @override
  Widget build(BuildContext context) {
    final dimmed = !rule.enabled;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: context.nc.muted, borderRadius: BorderRadius.circular(16)),
          child: Opacity(
            key: const Key('rule_card_opacity'),
            opacity: dimmed ? 0.55 : 1.0,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        rule.name,
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: context.nc.textPrimary),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    NafiaSwitch(value: rule.enabled, onChanged: onToggle),
                    if (dragHandle != null) ...[
                      const SizedBox(width: 4),
                      dragHandle!,
                    ],
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  ruleSummary(rule.condition, labelFor: labelFor),
                  style: TextStyle(fontSize: 13, color: context.nc.textSecondary, height: 1.4),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                if (targetCategory != null || tags.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      // The arrow rides with the destination chip specifically
                      // — "leads to" — so it never gets confused with a tag,
                      // which merely "also applies".
                      if (targetCategory != null)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.arrow_forward_rounded, size: 13, color: context.nc.textMuted),
                            const SizedBox(width: 5),
                            _DestinationChip(category: targetCategory!),
                          ],
                        ),
                      for (final t in tags) TagChip(tag: t),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The category a matching transaction lands in — an icon-and-name chip, the
/// same visual weight `CategoryChip` gives a category everywhere else in the
/// app, so a rule card reads consistently with the Categories screen.
class _DestinationChip extends StatelessWidget {
  final Category category;
  const _DestinationChip({required this.category});

  @override
  Widget build(BuildContext context) {
    final color = parseCategoryColor(category.color, NafiaColors.brand);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: tintFor(color, isDark: isDark),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(iconForSlug(category.icon), size: 12, color: color),
          const SizedBox(width: 5),
          Text(
            category.name,
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: context.nc.textPrimary),
          ),
        ],
      ),
    );
  }
}
