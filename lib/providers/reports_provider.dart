import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/date_range.dart';
import '../models/insights_query.dart';
import '../models/report_query.dart';
import '../models/report_breakdown.dart';
import '../models/report_flow.dart';
import '../models/report_summary.dart';
import '../services/api_service.dart';
import 'monthly_summary_provider.dart';

/// `GET /api/reports/breakdown` — backs the Pie/Donut chart.
final reportBreakdownProvider =
    FutureProvider.family<ReportBreakdown, ReportQuery>(
      (ref, query) => ApiService.fetchReportBreakdown(
        range: query.range,
        flow: query.flow,
        groupBy: query.groupBy,
        tagIds: query.tags.tagIds,
      ),
    );

/// What [reportSummaryProvider] is keyed by: the tab's query, plus the pie slice the
/// summary is narrowed to (null = the whole flow) and, inside that slice, the subcategory
/// piece (null = the whole slice). A record, so two keys over the same query, slice and
/// piece are the same cache entry.
typedef ReportSummaryKey = ({
  ReportQuery query,
  String? bucketId,
  String? subcategoryId,
});

/// `GET /api/reports/summary` — backs the Summary section under the pie. Keyed by the
/// slice (and the subcategory piece inside it) as well as the query, so selecting either is
/// a fresh load (the section shows its skeleton) and going back to one already seen is
/// served from cache.
final reportSummaryProvider =
    FutureProvider.family<ReportSummary, ReportSummaryKey>(
      (ref, key) => ApiService.fetchReportSummary(
        range: key.query.range,
        flow: key.query.flow,
        groupBy: key.query.groupBy,
        tagIds: key.query.tags.tagIds,
        bucketId: key.bucketId,
        subcategoryId: key.subcategoryId,
      ),
    );

/// What [reportSubcategoriesProvider] is keyed by: the tab's query and the (non-null) pie
/// slice whose pieces are wanted. Like [ReportSummaryKey], a record so equal keys share a
/// cache entry.
typedef ReportSliceKey = ({ReportQuery query, String bucketId});

/// `GET /api/reports/subcategories` — what the selected pie slice breaks into. It feeds two
/// things that must agree — the pieces drawn inside the slice and the list under the
/// Summary — so both read this one provider rather than each fetching. Keyed by the slice, so
/// selecting one is a fresh load (the list shows its skeleton) and going back to a slice
/// already seen is served from cache. Only ever asked about a *category* pie: a merchant has
/// no subcategory.
final reportSubcategoriesProvider =
    FutureProvider.family<ReportBreakdown, ReportSliceKey>(
      (ref, key) => ApiService.fetchReportSubcategories(
        range: key.query.range,
        flow: key.query.flow,
        tagIds: key.query.tags.tagIds,
        bucketId: key.bucketId,
        // The query's own limit, so `other` means the same tail as in the flow the slice came from.
        // Null (every pie) leaves the server default, which is what those breakdowns use.
        limit: key.query.limit,
      ),
    );

/// `GET /api/reports/flow` — backs the Sankey cash-flow chart. The backend
/// emits income -> hub -> category directly (no group tier), so the chart
/// reads as income -> hub -> category (3 columns, every expense category
/// fanning directly out of the hub) — matching Monarch's layout.
///
/// [ReportQuery.limit] is honored here (unlike breakdown, which never sets
/// it) — the fullscreen Sankey re-queries this same family with a much
/// higher cap than the inline preview's default, so panning/zooming around
/// the full diagram isn't still truncated to a handful of categories plus
/// an "Other" bucket.
final reportFlowProvider = FutureProvider.family<ReportFlowResult, ReportQuery>(
  (ref, query) => ApiService.fetchReportFlow(
    range: query.range,
    tagIds: query.tags.tagIds,
    limit: query.limit,
  ),
);

/// The Reports screen's selector state (month, flow, group-by, tags) — the
/// single family key behind [reportBreakdownProvider] and
/// [reportFlowProvider].
///
/// **The month is not owned here.** It is `selectedMonthProvider`, the same
/// one every month pill in the app reads and writes, so picking a month on
/// the Income tab moves Spending and Cash Flow with it. [ReportQuery.range]
/// only mirrors it: this notifier listens and rewrites the range rather than
/// *watching* the month inside `build()`, which would rebuild the whole
/// notifier and reset group-by/tags back to their defaults on every month
/// change (`SelectedMonthNotifier` uses the same `ref.listen` shape for the
/// clock).
///
/// [ReportQuery.tags] is likewise **not** kept in sync automatically here.
/// Instead the Reports screen is expected to `ref.listen(
/// insightsTagScopeProvider, (_, next) =>
/// ref.read(reportQueryProvider.notifier).setTags(next))` once, at the top of
/// its widget tree — the same tag scope the Insights → Snapshots tab used
/// (per the "reuse insightsTagScopeProvider" decision), just mirrored into
/// this query rather than owned by it.
class ReportQueryNotifier extends Notifier<ReportQuery> {
  @override
  ReportQuery build() {
    ref.listen(selectedMonthProvider, (_, month) {
      state = state.copyWith(range: DateRange.month(month));
    });
    return ReportQuery(range: DateRange.month(ref.read(selectedMonthProvider)));
  }

  void setFlow(ReportFlowType flow) => state = state.copyWith(flow: flow);

  void setGroupBy(ReportGroupBy groupBy) =>
      state = state.copyWith(groupBy: groupBy);

  void setTags(InsightsTagScope tags) => state = state.copyWith(tags: tags);
}

final reportQueryProvider = NotifierProvider<ReportQueryNotifier, ReportQuery>(
  ReportQueryNotifier.new,
);

/// Which slice of a tab's pie is selected — its id, or null for none (the whole flow).
/// One selection per [ReportFlowType], so Income and Spending each keep their own.
///
/// A selection is dropped whenever the month, grouping or tag scope changes. That is
/// what **watching** the query inside `build()` buys here (the opposite of
/// [ReportQueryNotifier], which must not): a new month, or Category → Merchant, names a
/// different set of slices, and an id carried across would either match nothing or —
/// worse — a different slice that happens to share it.
class ReportSelectionNotifier extends Notifier<String?> {
  ReportSelectionNotifier(this.flow);

  final ReportFlowType flow;

  @override
  String? build() {
    ref.watch(reportQueryProvider.select((q) => (q.range, q.groupBy, q.tags)));
    return null;
  }

  void select(String? id) => state = id;
}

final reportSelectionProvider =
    NotifierProvider.family<ReportSelectionNotifier, String?, ReportFlowType>(
      (flow) => ReportSelectionNotifier(flow),
    );

/// Which subcategory piece of the selected slice is selected — its id, or null for none (the
/// whole slice). The second level of [reportSelectionProvider], one per [ReportFlowType].
///
/// Dropped whenever the slice selection changes, and — like the slice selection — whenever
/// the month, grouping or tag scope does: a piece id belongs to one slice of one query, and
/// one carried to another would name a different piece, or none. Watching the slice
/// selection is what does the first; setting the *same* slice again does not reset it (the
/// state is equal, so nothing notifies).
class ReportPieceSelectionNotifier extends Notifier<String?> {
  ReportPieceSelectionNotifier(this.flow);

  final ReportFlowType flow;

  @override
  String? build() {
    ref.watch(reportQueryProvider.select((q) => (q.range, q.groupBy, q.tags)));
    ref.watch(reportSelectionProvider(flow));
    return null;
  }

  void select(String? id) => state = id;
}

final reportPieceSelectionProvider =
    NotifierProvider.family<
      ReportPieceSelectionNotifier,
      String?,
      ReportFlowType
    >((flow) => ReportPieceSelectionNotifier(flow));
