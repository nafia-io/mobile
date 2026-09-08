import 'package:flutter/material.dart';

import '../../config/theme.dart';
import '../../models/insights_query.dart';
import '../../models/tag.dart';
import '../../utils/category_color.dart';

/// Picks the tags Insights → Snapshots is scoped to.
///
/// Returns the chosen scope on Apply, and **null on any other dismissal** —
/// swipe, tap-outside, back — which abandons the change rather than guessing
/// what a half-made selection meant. That is the rule every committing sheet in
/// this app follows (`currency_change_sheet`, `apply_rule_scope_sheet`, the
/// subcategory picker).
///
/// Deliberately *not* [showTagPickerSheet]: that one edits a single
/// transaction's manual tags, so it saves live, caps at five and can create a
/// tag. None of that applies here — this is a filter, every toggle costs three
/// network fetches, and there is no reason to invent a tag from a screen that
/// can only look at spending. Hence a Reset/Apply footer instead.
Future<InsightsTagScope?> showInsightsTagFilterSheet(
  BuildContext context, {
  required List<Tag> tags,
  required InsightsTagScope selected,
}) {
  return showModalBottomSheet<InsightsTagScope>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: context.nc.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => _InsightsTagFilterSheet(tags: tags, selected: selected),
  );
}

class _InsightsTagFilterSheet extends StatefulWidget {
  const _InsightsTagFilterSheet({required this.tags, required this.selected});

  final List<Tag> tags;
  final InsightsTagScope selected;

  @override
  State<_InsightsTagFilterSheet> createState() =>
      _InsightsTagFilterSheetState();
}

class _InsightsTagFilterSheetState extends State<_InsightsTagFilterSheet> {
  late final Set<String> _selected = widget.selected.tagIds.toSet();

  @override
  Widget build(BuildContext context) {
    final count = _selected.length;

    return SafeArea(
      top: false,
      child: ConstrainedBox(
        // A cap, not a fixed height: three tags size to three tags, thirty
        // scroll. Same shape as currency_change_sheet.dart.
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.8,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 16),
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: context.nc.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 24),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Filter by tag',
                          style: TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.3,
                            color: context.nc.textPrimary,
                          ),
                        ),
                      ),
                      if (count > 0)
                        Text(
                          '$count selected',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: context.nc.textSecondary,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    // ANY, not ALL — the opposite of the Wallet list's tag
                    // filter, and not what a row of pills usually implies, so
                    // it is spelled out rather than left to be discovered.
                    count > 1
                        ? 'Showing spending tagged with any of these $count tags.'
                        : 'Spending, income and sadaqah below cover only the '
                            'transactions carrying a tag you pick.',
                    style: TextStyle(
                      fontSize: 12.5,
                      height: 1.45,
                      color: context.nc.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(24, 20, 24, 0),
                itemCount: widget.tags.length,
                itemBuilder: (_, i) {
                  final tag = widget.tags[i];
                  return _TagRow(
                    tag: tag,
                    selected: _selected.contains(tag.id),
                    onTap: () => setState(() {
                      _selected.contains(tag.id)
                          ? _selected.remove(tag.id)
                          : _selected.add(tag.id);
                    }),
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
              child: Row(
                children: [
                  Expanded(
                    child: TextButton(
                      // Applies the cleared scope immediately rather than only
                      // emptying the list — "Reset" that still needs an Apply
                      // tap to take effect is a button that looks done and
                      // isn't.
                      onPressed: () =>
                          Navigator.pop(context, InsightsTagScope.none),
                      style: TextButton.styleFrom(
                        backgroundColor: context.nc.muted,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: Text(
                        'Reset',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: context.nc.textSecondary,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () =>
                          Navigator.pop(context, InsightsTagScope(_selected)),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: NafiaColors.brand,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        elevation: 0,
                      ),
                      child: const Text(
                        'Apply',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A full-width row rather than a pill: the whole row is the 48dp tap target,
/// and a checkbox says "several of these at once" where a pill row reads as a
/// single choice.
class _TagRow extends StatelessWidget {
  const _TagRow({
    required this.tag,
    required this.selected,
    required this.onTap,
  });

  final Tag tag;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final accent = parseCategoryColor(tag.color, NafiaColors.brand);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: selected
            ? accent.withValues(
                alpha: Theme.of(context).brightness == Brightness.dark
                    ? 0.20
                    : 0.10,
              )
            : context.nc.muted,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
            child: Row(
              children: [
                Container(
                  width: 10,
                  height: 10,
                  decoration:
                      BoxDecoration(color: accent, shape: BoxShape.circle),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    tag.name,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                      color: context.nc.textPrimary,
                    ),
                  ),
                ),
                Icon(
                  selected
                      ? Icons.check_circle_rounded
                      : Icons.circle_outlined,
                  size: 20,
                  color: selected ? accent : context.nc.textMuted,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
