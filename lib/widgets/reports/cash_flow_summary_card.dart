import 'package:flutter/material.dart';
import '../../config/theme.dart';
import '../../models/monthly_snapshot.dart';
import '../../services/api_service.dart' show DebtSummary;
import '../glass_card.dart';
import 'charts/allocation_section.dart';
import 'monthly_snapshot_card.dart';

/// The Cash Flow tab's single summary card: the four stat tiles (income /
/// spent / net saved / sadaqah) at a glance, and — inside the very same
/// glass surface, not a second card stacked below it — the Allocation
/// bar: where that income went, and how much of it was kept.
///
/// These used to be two separate cards. Kept apart, the Allocation chart
/// re-stated Income as its own bar right under a tile that had just shown
/// the identical figure, and read as a bolted-on afterthought rather than
/// part of one "this month" story — merging them into one card with a
/// single divider is what actually fixes that, not just renaming the chart.
class CashFlowSummaryCard extends StatelessWidget {
  const CashFlowSummaryCard({super.key, required this.snapshot, this.debt});

  final MonthlySnapshot snapshot;

  /// This month's outstanding debt, for the debt hairline under the bar — see
  /// [AllocationSection.debt] for why this is only ever passed for the
  /// actual current calendar month.
  final DebtSummary? debt;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: glassSurfaceDecoration(context, radius: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          MonthlySnapshotCard(snapshot: snapshot),
          const SizedBox(height: 20),
          Divider(height: 1, color: context.nc.border),
          const SizedBox(height: 20),
          AllocationSection(snapshot: snapshot, debt: debt),
        ],
      ),
    );
  }
}

/// Loading placeholder for [CashFlowSummaryCard], shown while the monthly
/// snapshot fetch is in flight.
class CashFlowSummaryCardSkeleton extends StatelessWidget {
  const CashFlowSummaryCardSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: glassSurfaceDecoration(context, radius: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const MonthlySnapshotCardSkeleton(),
          const SizedBox(height: 20),
          Divider(height: 1, color: context.nc.border),
          const SizedBox(height: 20),
          const AllocationSectionSkeleton(),
        ],
      ),
    );
  }
}
