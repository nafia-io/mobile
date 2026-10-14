import 'package:flutter/material.dart';
import '../goals/set_aside_cards.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../models/insights_query.dart';
import '../../models/report_query.dart';
import '../../providers/insights_filter_provider.dart';
import '../../providers/insights_provider.dart';
import '../../providers/monthly_summary_provider.dart';
import '../../providers/reports_provider.dart';
import '../../utils/settled.dart';
import '../fetch_error.dart';
import 'cash_flow_summary_card.dart';
import 'report_tab_body.dart';
import 'sankey/sankey_chart.dart';
import 'sankey/sankey_skeleton.dart';

/// The Reports screen's "Cash Flow" tab — a single month-scoped view: a
/// summary card (stat tiles + Allocation breakdown) and, below it, a
/// full-bleed Sankey chart of income → hub → expense groups.
///
/// Everything on this tab — the summary card and the Sankey below it — is
/// scoped to one single month ([selectedMonthProvider]), shown via the month
/// pill every Reports tab shares. [reportQueryProvider] already carries that
/// month as its range, so the Sankey simply requests it.
class CashFlowTab extends ConsumerWidget {
  const CashFlowTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selectedMonth = ref.watch(selectedMonthProvider);
    final query = ref.watch(reportQueryProvider);
    final flowAsync = ref.watch(reportFlowProvider(query));
    final tagScope = ref.watch(insightsTagScopeProvider);
    final snapshotQuery = InsightsQuery(month: selectedMonth, tags: tagScope);
    final snapshotAsync = ref.watch(monthlySnapshotProvider(snapshotQuery));

    // Debt is only ever computed for the *actual* current calendar month (see
    // `currentMonthDebtProvider`), so the summary card's debt-to-income row
    // only asks for it when the month picker is sitting on that same month —
    // browsing to a past month simply omits the row rather than showing this
    // month's debt mislabeled as that one's.
    final now = DateTime.now();
    final isCurrentMonth =
        selectedMonth.year == now.year && selectedMonth.month == now.month;
    final debtAsync = isCurrentMonth
        ? ref.watch(currentMonthDebtProvider)
        : null;

    return ReportTabBody(
      // Reloaded in place and awaited: the figures shown stay (no skeletons) and the pull
      // indicator stays down until they have all come back.
      onRefresh: () => Future.wait([
        settled(ref.refresh(reportFlowProvider(query).future)),
        settled(ref.refresh(monthlySnapshotProvider(snapshotQuery).future)),
        if (isCurrentMonth)
          settled(ref.refresh(currentMonthDebtProvider.future)),
      ]),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: snapshotAsync.when(
            skipLoadingOnRefresh: true,
            skipLoadingOnReload: true,
            loading: () => const CashFlowSummaryCardSkeleton(),
            error: (_, __) => FetchErrorState(
              title: 'Could not load your monthly snapshot.',
              onRetry: () =>
                  ref.invalidate(monthlySnapshotProvider(snapshotQuery)),
            ),
            data: (snap) =>
                CashFlowSummaryCard(snapshot: snap, debt: debtAsync?.value),
          ),
        ),
        // What goals and debts reserve out of this month: context for the figures above. Hidden
        // while a tag scope is on (a reservation is not a slice of tagged spending) and when
        // nothing is reserved.
        if (!tagScope.isActive)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: SetAsideSection(
              month: selectedMonth,
              builder: (s) => SetAsideCard(setAside: s),
            ),
          ),
        const SizedBox(height: 20),
        flowAsync.when(
          skipLoadingOnRefresh: true,
          skipLoadingOnReload: true,
          loading: () => const Padding(
            padding: EdgeInsets.symmetric(horizontal: 12),
            child: SankeyChartSkeleton(),
          ),
          error: (e, st) => FetchErrorState(
            title: 'Couldn\'t load cash flow.',
            onRetry: () => ref.invalidate(reportFlowProvider(query)),
          ),
          // A small horizontal inset (rather than full-bleed) keeps node
          // bars/labels from sitting flush against the true screen edge.
          // The inline chart is deliberately a fixed preview of the whole
          // diagram (no pan/zoom, nothing selectable) so it can never end up
          // stuck zoomed or panned away from its default view; a tap on it,
          // or on its Expand icon, opens an unobstructed pan/zoom view.
          data: (flow) => Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: SankeyChart(
              flow: flow,
              interactive: false,
              expandedQuery: query.copyWith(limit: kFullFlowLimit),
            ),
          ),
        ),
      ],
    );
  }
}
