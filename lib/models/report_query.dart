import 'date_range.dart';
import 'insights_query.dart';

/// Mirrors the backend's `ReportsService.MAX_LIMIT` — the highest per-branch
/// category cap the server will honor. Used to re-query `/api/reports/flow`
/// for the fullscreen Sankey view (see [ReportQuery.limit]) so it isn't
/// still capped to the inline preview's much smaller default.
const kFullFlowLimit = 50;

/// Mirrors the backend's `CategoryFlow` (income|expense) — named `Type` to
/// avoid colliding with the `/api/reports/flow` (Sankey) response model,
/// [ReportFlowResult].
enum ReportFlowType {
  income,
  expense,

  /// Sadaqah is a flow of its own on the server (money given, which is not spending). No tab shows
  /// it as a pie; it exists so the Cash Flow diagram can open a sadaqah category into its
  /// subcategories.
  sadaqah,
}

extension ReportFlowTypeX on ReportFlowType {
  String get value => name;
}

/// Mirrors the backend's `ReportsService.GroupBy`.
enum ReportGroupBy { category, merchant }

extension ReportGroupByX on ReportGroupBy {
  String get value => name;
}

/// The full Reports screen selector state: month, flow, grouping and tag
/// scope. One object keys every `FutureProvider.family` fetch
/// (breakdown/flow) — mirrors [InsightsQuery], but for the Reports screen
/// rather than Insights.
///
/// Not every field affects every fetch (e.g. [flow] isn't sent to
/// `/reports/flow` at all), which can create a
/// family entry that duplicates an existing one's data — harmless, just a
/// little extra caching, and far simpler than separate query keys per
/// endpoint for what is a single on-screen selection.
class ReportQuery {
  final DateRange range;
  final ReportFlowType flow;
  final ReportGroupBy groupBy;
  final InsightsTagScope tags;

  /// Per-branch category cap, forwarded to `/api/reports/flow` only (see
  /// [reportFlowProvider]) — `null` leaves the backend's own default (12)
  /// in place, matching every other query field's "unset means default"
  /// convention. The Sankey preview never sets this; the fullscreen Sankey
  /// re-queries with a much higher cap (see `SankeyChart.expandedQuery`) so
  /// panning/zooming around the full-screen diagram isn't still truncated
  /// to a handful of "Other"-bucketed categories.
  final int? limit;

  const ReportQuery({
    required this.range,
    this.flow = ReportFlowType.expense,
    this.groupBy = ReportGroupBy.category,
    this.tags = InsightsTagScope.none,
    this.limit,
  });

  ReportQuery copyWith({
    DateRange? range,
    ReportFlowType? flow,
    ReportGroupBy? groupBy,
    InsightsTagScope? tags,
    int? limit,
  }) => ReportQuery(
    range: range ?? this.range,
    flow: flow ?? this.flow,
    groupBy: groupBy ?? this.groupBy,
    tags: tags ?? this.tags,
    limit: limit ?? this.limit,
  );

  @override
  bool operator ==(Object other) =>
      other is ReportQuery &&
      other.range == range &&
      other.flow == flow &&
      other.groupBy == groupBy &&
      other.tags == tags &&
      other.limit == limit;

  @override
  int get hashCode =>
      Object.hash(range, flow, groupBy, tags, limit);

  @override
  String toString() =>
      'ReportQuery($range, $flow, $groupBy, $tags, $limit)';
}
