import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../models/report_breakdown.dart';
import '../../models/report_query.dart';
import '../../providers/reports_provider.dart';
import '../../utils/settled.dart';
import '../fetch_error.dart';
import '../empty_state_placeholder.dart';
import '../transaction_detail_sheet.dart';
import 'report_breakdown_chart.dart';
import 'report_group_by_toggle.dart';
import 'report_legend.dart';
import 'report_subcategory_section.dart';
import 'report_summary_section.dart';
import 'report_transactions_section.dart';
import 'report_tab_body.dart';

/// The Spending and Income tabs — one widget over whichever [flow] the tab
/// represents. They are the same screen (month pill, Tags, a pie of where the month's money
/// went with its Display-by toggle beside it, and a Summary of it), so nothing here is
/// specific to either direction; a change to one tab is a change to both.
///
/// The pie, its legend and the Summary are one interaction: tapping a slice (or its legend
/// chip) selects it ([reportSelectionProvider]) and the Summary narrows to that slice;
/// tapping anywhere else on the chart clears the selection and the Summary returns to the
/// whole flow.
///
/// On a *category* pie the selected slice also opens into its subcategories: the slice breaks
/// into smaller pieces inside the pie (same size, same place) and the same pieces are listed
/// under the Summary. Both read one fetch, [reportSubcategoriesProvider]; a merchant has no
/// subcategory, so a merchant pie never asks.
///
/// That is a second level of selection: tapping a piece — on the pie or in the list — raises it
/// further ([reportPieceSelectionProvider]) and the Summary narrows to it. The first expansion
/// loads on demand (the pieces are fetched when a slice is selected); so does the second (the
/// piece's Summary), each behind its own skeleton.
///
/// Under the Summary, a selected slice (or piece) also lists the transactions it counts
/// ([ReportTransactionsSection]) — newest first, ten at a time — each opening the usual transaction
/// sheet. Like the Summary it follows the selection, and shows nothing for the whole flow.
class BreakdownTab extends ConsumerWidget {
  const BreakdownTab({
    super.key,
    required this.flow,
    required this.emptyMessage,
  });

  final ReportFlowType flow;
  final String emptyMessage;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Each tab pins its own `flow` regardless of whatever the shared query
    // last had it set to (switching tabs shouldn't require re-deriving flow
    // from the tab index elsewhere) — a per-tab `copyWith` view onto the one
    // shared query, not a second piece of state.
    final query = ref.watch(reportQueryProvider).copyWith(flow: flow);
    final breakdownAsync = ref.watch(reportBreakdownProvider(query));
    final selectedId = ref.watch(reportSelectionProvider(flow));
    final selection = ref.read(reportSelectionProvider(flow).notifier);
    final selectedPieceId = ref.watch(reportPieceSelectionProvider(flow));
    final pieceSelection = ref.read(
      reportPieceSelectionProvider(flow).notifier,
    );
    final queryNotifier = ref.read(reportQueryProvider.notifier);

    final breakdown = breakdownAsync.value;
    // A selection only means something while the slice it names is on the chart — a pull
    // to refresh can drop it (its last transaction was recategorized away).
    final ReportBucket? selected = selectedId == null || breakdown == null
        ? null
        : breakdown.buckets.where((b) => b.id == selectedId).firstOrNull;

    // The toggle floats over the chart's right edge, vertically centred on the ring, and stays
    // put through a load (it sits over the skeleton too) so switching never makes it blink.
    // Not over a failed load: the error state is centred content of its own to keep clear of.
    Widget withGroupByToggle(Widget chart) => Stack(
      children: [
        chart,
        Positioned(
          top: 0,
          bottom: 0,
          right: 0,
          child: Center(
            child: ReportGroupByToggle(
              value: query.groupBy,
              onChanged: queryNotifier.setGroupBy,
            ),
          ),
        ),
      ],
    );

    // What the selected slice breaks into — only a category pie has subcategories. Watched
    // here (not just in the list beneath) because the pie draws the same pieces; a slice still
    // loading, or one that failed to load, simply leaves the pie whole.
    final subcategoryKey =
        selected != null && query.groupBy == ReportGroupBy.category
        ? (query: query, bucketId: selected.id)
        : null;
    final subcategories = subcategoryKey == null
        ? null
        : ref.watch(reportSubcategoriesProvider(subcategoryKey)).value;

    // The selected piece: only one the loaded pieces actually contain (a refresh can drop it), and
    // the colour it wears on the pie and in the list.
    final pieceIndex = selectedPieceId == null || subcategories == null
        ? -1
        : subcategories.buckets.indexWhere((b) => b.id == selectedPieceId);
    final ReportBucket? selectedPiece = pieceIndex < 0
        ? null
        : subcategories!.buckets[pieceIndex];
    final Color? pieceColor = selectedPiece == null || selected == null
        ? null
        : reportSubcategoryColors(
            reportBucketColor(selected),
            subcategories!.buckets.length,
          )[pieceIndex];

    // Everything on the page is reloaded in place and awaited: the figures already shown stay
    // (a refresh never goes back to skeletons) and the pull indicator stays down until the last
    // of them has come back.
    Future<void> onRefresh() => Future.wait([
      settled(ref.refresh(reportBreakdownProvider(query).future)),
      settled(
        ref.refresh(
          reportSummaryProvider((
            query: query,
            bucketId: selected?.id,
            subcategoryId: selectedPiece?.id,
          )).future,
        ),
      ),
      if (subcategoryKey != null)
        settled(
          ref.refresh(reportSubcategoriesProvider(subcategoryKey).future),
        ),
      if (selected != null)
        settled(
          ref
              .read(
                reportTransactionsProvider((
                  query: query,
                  bucketId: selected.id,
                  subcategoryId: selectedPiece?.id,
                )).notifier,
              )
              .refresh(),
        ),
    ]);

    // A month with nothing in it: no chart, legend or Summary — one centred placeholder.
    if (breakdown != null && !breakdown.hasData) {
      return ReportTabBody(
        onRefresh: onRefresh,
        emptyState: EmptyStatePlaceholder(
          icon: query.tags.isActive
              ? Icons.sell_outlined
              : Icons.insert_chart_outlined_rounded,
          title: query.tags.isActive
              ? 'Nothing tagged this month'
              : flow == ReportFlowType.expense
              ? 'No spending this month'
              : 'No income this month',
          subtitle: query.tags.isActive
              ? 'Nothing this month carries the tags you picked. '
                    'Try another month, or change the filter.'
              : "Once transactions come in for this month, they'll show up here, inshaAllah.",
        ),
      );
    }

    return ReportTabBody(
      onRefresh: onRefresh,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: breakdownAsync.when(
            skipLoadingOnRefresh: true,
            skipLoadingOnReload: true,
            loading: () =>
                withGroupByToggle(const ReportBreakdownChartSkeleton()),
            error: (e, st) => SizedBox(
              height: 280,
              child: FetchErrorState(
                title: emptyMessage,
                onRetry: () => ref.invalidate(reportBreakdownProvider(query)),
              ),
            ),
            data: (breakdown) => withGroupByToggle(
              ReportBreakdownChart(
                breakdown: breakdown,
                selectedId: selected?.id,
                onSelectionChanged: selection.select,
                keepClear: reportGroupByToggleKeepClear,
                subcategories: subcategories,
                selectedPieceId: selectedPiece?.id,
                onPieceSelected: pieceSelection.select,
              ),
            ),
          ),
        ),
        // Nothing to legend or summarize when the breakdown failed (the chart area offers the
        // retry). While it loads, both load beside it rather than popping in after.
        if (breakdownAsync.isLoading && !breakdownAsync.hasValue) ...[
          const ReportLegendSkeleton(),
          const SizedBox(height: 12),
          ReportSummarySection(
            query: query,
            selected: null,
            onOpenTransaction: (tx) => showTransactionDetail(context, tx),
          ),
        ] else if (breakdown != null) ...[
          ReportLegend(
            buckets: breakdown.buckets,
            selectedId: selected?.id,
            onSelectionChanged: selection.select,
            searchLabel: query.groupBy == ReportGroupBy.category
                ? 'Search categories'
                : 'Search merchants',
          ),
          // What the selected slice is made of comes straight after the chart it opens out of —
          // before the Summary, which then describes whichever of the slice or a piece is
          // selected. Always mounted so it can ease out on a deselect (and its own margin with it,
          // so an unselected pie has exactly the gap it always had); it hides itself for a
          // merchant pie.
          ReportSubcategorySection(
            query: query,
            selected: query.groupBy == ReportGroupBy.category ? selected : null,
            selectedPieceId: selectedPiece?.id,
            onPieceSelected: pieceSelection.select,
          ),
          const SizedBox(height: 12),
          ReportSummarySection(
            query: query,
            selected: selected,
            selectedPiece: selectedPiece,
            pieceColor: pieceColor,
            onOpenTransaction: (tx) => showTransactionDetail(context, tx),
          ),
          // What the Summary above counts, row by row — only while a slice is selected, narrowed
          // to a piece when one is. Draws nothing otherwise.
          ReportTransactionsSection(
            query: query,
            selected: selected,
            selectedPiece: selectedPiece,
            onOpenTransaction: (tx) => showTransactionDetail(context, tx),
          ),
        ],
      ],
    );
  }
}
