import 'package:flutter/material.dart';
import '../../config/theme.dart';
import '../../models/category.dart';
import '../../models/rule.dart';
import '../../utils/rule_summary.dart';
import '../nafia_switch.dart';

/// A rule row for the Rules screen list — name, plain-English summary, the
/// target category, a match count, and an enable/disable switch that
/// mutates immediately. Swipe-to-delete is wired by the caller via Dismissible.
///
/// [matchCount] comes from one batched fetch shared across every card on the
/// list (`rulesProvider`'s `matchCounts`) rather than each card scanning for
/// its own — null while that batch hasn't resolved yet, in which case the
/// count is simply omitted rather than shown as a spinner.
class RuleCard extends StatelessWidget {
  final Rule rule;
  final Category? targetCategory;
  final int? matchCount;
  final bool matchCountApproximate;
  final ValueChanged<bool> onToggle;
  final VoidCallback? onTap;

  const RuleCard({
    super.key,
    required this.rule,
    required this.targetCategory,
    this.matchCount,
    this.matchCountApproximate = true,
    required this.onToggle,
    this.onTap,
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
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  ruleSummary(rule.condition),
                  style: TextStyle(fontSize: 13, color: context.nc.textSecondary, height: 1.4),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Icon(Icons.arrow_forward_rounded, size: 14, color: context.nc.textMuted),
                    const SizedBox(width: 6),
                    if (targetCategory != null)
                      Flexible(
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              targetCategory!.name,
                              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: context.nc.textPrimary),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                    const Spacer(),
                    if (matchCount != null)
                      Text(
                        '${matchCountApproximate ? '~' : ''}$matchCount match${matchCount == 1 ? '' : 'es'}',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: context.nc.textMuted),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
