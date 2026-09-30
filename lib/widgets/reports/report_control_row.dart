import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../models/insights_query.dart';
import '../../models/tag.dart';
import '../../providers/categories_provider.dart';
import '../../providers/insights_filter_provider.dart';
import '../../providers/monthly_summary_provider.dart';
import '../../providers/reports_provider.dart';
import '../insights/insights_tag_filter_sheet.dart';
import '../insights/month_picker.dart';
import 'month_pill.dart';
import 'report_pill.dart';

/// The control row every Reports tab shares — the month pill and the Tags pill. (Category /
/// Merchant is not here: it is a toggle beside the pie itself, see `ReportGroupByToggle`,
/// since only the Income and Spending pies have that axis.)
///
/// The month pill is one date control for the whole screen: it reads and
/// writes `selectedMonthProvider`, the same month the rest of the app uses,
/// and [reportQueryProvider] follows it. Earlier revisions gave Spending and
/// Income their own Timeframe preset pill (plus a Chart pill) while Cash Flow
/// had the month pill, which read as three different date filters on one
/// screen.
class ReportControlRow extends ConsumerWidget {
  const ReportControlRow({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selectedMonth = ref.watch(selectedMonthProvider);
    final query = ref.watch(reportQueryProvider);
    final allTags = ref.watch(cachedTagsProvider);

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          MonthPill(
            month: selectedMonth,
            onTap: () => showMonthPicker(context, ref, selectedMonth),
          ),
          const SizedBox(width: 10),
          if (allTags.isNotEmpty)
            ReportPill(
              label: query.tags.isActive
                  ? 'Tags (${query.tags.tagIds.length})'
                  : 'Tags',
              icon: Icons.sell_rounded,
              active: query.tags.isActive,
              onTap: () => _pickTags(context, ref, allTags, query.tags),
            ),
        ],
      ),
    );
  }

  Future<void> _pickTags(
    BuildContext context,
    WidgetRef ref,
    List<Tag> allTags,
    InsightsTagScope scope,
  ) async {
    final picked = await showInsightsTagFilterSheet(
      context,
      tags: allTags,
      selected: scope,
    );
    if (picked != null) {
      ref.read(insightsTagScopeProvider.notifier).set(picked);
      ref.read(reportQueryProvider.notifier).setTags(picked);
    }
  }
}
