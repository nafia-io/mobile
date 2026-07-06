import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../config/theme.dart';
import '../../models/monthly_snapshot.dart';
import '../../models/spending_breakdown.dart';
import '../../providers/auth_provider.dart';
import '../../providers/insights_provider.dart';
import '../../providers/monthly_summary_provider.dart';
import 'month_picker.dart';

class SnapshotsTab extends ConsumerWidget {
  const SnapshotsTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selectedMonth = ref.watch(selectedMonthProvider);
    final breakdownAsync = ref.watch(spendingBreakdownProvider(selectedMonth));
    final snapshotAsync = ref.watch(monthlySnapshotProvider(selectedMonth));
    final monthLabel = DateFormat('MMMM yyyy').format(selectedMonth);

    return RefreshIndicator(
      color: NafiaColors.brand,
      onRefresh: () async {
        ref.invalidate(spendingBreakdownProvider(selectedMonth));
        ref.invalidate(monthlySnapshotProvider(selectedMonth));
        ref.invalidate(cashflowHistoryProvider);
      },
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 110),
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          const _CashflowCard(),
          const SizedBox(height: 16),
          Center(
            child: GestureDetector(
              onTap: () => showMonthPicker(context, ref, selectedMonth),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                decoration: BoxDecoration(
                  color: NafiaColors.surface,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: NafiaShadows.card,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      monthLabel,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: NafiaColors.textPrimary,
                        letterSpacing: -0.2,
                      ),
                    ),
                    const SizedBox(width: 4),
                    const Icon(
                      Icons.keyboard_arrow_down_rounded,
                      size: 20,
                      color: NafiaColors.textSecondary,
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          breakdownAsync.when(
            loading: () => const Center(
              child: Padding(
                padding: EdgeInsets.only(top: 60),
                child: CircularProgressIndicator(
                  color: NafiaColors.brand,
                  strokeWidth: 2,
                ),
              ),
            ),
            error: (_, __) => _BreakdownError(
              onRetry: () =>
                  ref.invalidate(spendingBreakdownProvider(selectedMonth)),
            ),
            data: (breakdown) => breakdown.hasData
                ? _BreakdownContent(
                    breakdown: breakdown, monthLabel: monthLabel)
                : const _NoDataState(),
          ),
          const SizedBox(height: 12),
          snapshotAsync.when(
            loading: () => const SizedBox.shrink(),
            error: (_, __) => const SizedBox.shrink(),
            data: (snap) => _MonthlySnapshotCard(snapshot: snap),
          ),
        ],
      ),
    );
  }
}

// ── No data ───────────────────────────────────────────────────────────────────

class _NoDataState extends StatelessWidget {
  const _NoDataState();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 24),
      decoration: BoxDecoration(
        color: NafiaColors.surface,
        borderRadius: BorderRadius.circular(20),
        boxShadow: NafiaShadows.card,
      ),
      child: const Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.insert_chart_outlined_rounded,
            size: 48,
            color: NafiaColors.textMuted,
          ),
          SizedBox(height: 12),
          Text(
            'No data yet',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: NafiaColors.textPrimary,
            ),
          ),
          SizedBox(height: 6),
          Text(
            'Sync your accounts and check back soon.\nSpending for this month will appear here.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              color: NafiaColors.textMuted,
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }
}

class _BreakdownError extends StatelessWidget {
  final VoidCallback onRetry;

  const _BreakdownError({required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.only(top: 48),
        child: Column(
          children: [
            const Icon(Icons.error_outline_rounded,
                size: 40, color: NafiaColors.textMuted),
            const SizedBox(height: 12),
            const Text(
              'Could not load spending data',
              style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: NafiaColors.textSecondary),
            ),
            const SizedBox(height: 12),
            TextButton(
              onPressed: onRetry,
              child: const Text('Retry',
                  style: TextStyle(color: NafiaColors.brand)),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Spending breakdown card ───────────────────────────────────────────────────

class _BreakdownContent extends ConsumerStatefulWidget {
  final SpendingBreakdown breakdown;
  final String monthLabel;

  const _BreakdownContent({required this.breakdown, required this.monthLabel});

  @override
  ConsumerState<_BreakdownContent> createState() => _BreakdownContentState();
}

class _BreakdownContentState extends ConsumerState<_BreakdownContent> {
  final _touchedIndex = ValueNotifier<int?>(null);

  @override
  void dispose() {
    _touchedIndex.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cats = widget.breakdown.categories;
    final categoryNames = ref.watch(categoryNamesProvider);
    final currencyFmt =
        NumberFormat.currency(locale: 'en_US', symbol: r'$', decimalDigits: 0);

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: NafiaColors.surface,
        borderRadius: BorderRadius.circular(20),
        boxShadow: NafiaShadows.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Spending Breakdown',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: NafiaColors.textPrimary,
              letterSpacing: -0.2,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            widget.monthLabel,
            style: const TextStyle(
              fontSize: 12,
              color: NafiaColors.textMuted,
            ),
          ),
          const SizedBox(height: 20),
          ValueListenableBuilder<int?>(
            valueListenable: _touchedIndex,
            builder: (_, touched, __) => Column(
              children: [
                SizedBox(
                  height: 200,
                  child: PieChart(
                    PieChartData(
                      pieTouchData: PieTouchData(
                        touchCallback: (event, response) {
                          if (!event.isInterestedForInteractions ||
                              response == null ||
                              response.touchedSection == null) {
                            _touchedIndex.value = null;
                          } else {
                            _touchedIndex.value =
                                response.touchedSection!.touchedSectionIndex;
                          }
                        },
                      ),
                      sectionsSpace: 3,
                      centerSpaceRadius: 60,
                      sections: List.generate(cats.length, (i) {
                        final cat = cats[i];
                        final isTouched = i == touched;
                        return PieChartSectionData(
                          color: _categoryColor(cat.categoryId),
                          value: cat.totalSpent,
                          title: isTouched
                              ? currencyFmt.format(cat.totalSpent)
                              : '',
                          radius: isTouched ? 46 : 34,
                          titleStyle: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        );
                      }),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                ...List.generate((cats.length / 2).ceil(), (row) {
                  final l = row * 2;
                  final r = row * 2 + 1;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Row(
                      children: [
                        Expanded(
                          child: _LegendItem(
                            cat: cats[l],
                            displayName: categoryNames[cats[l].categoryName] ??
                                cats[l].categoryName,
                            highlighted: l == touched,
                            currencyFmt: currencyFmt,
                          ),
                        ),
                        if (r < cats.length)
                          Expanded(
                            child: _LegendItem(
                              cat: cats[r],
                              displayName:
                                  categoryNames[cats[r].categoryName] ??
                                      cats[r].categoryName,
                              highlighted: r == touched,
                              currencyFmt: currencyFmt,
                            ),
                          )
                        else
                          const Expanded(child: SizedBox()),
                      ],
                    ),
                  );
                }),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _LegendItem extends StatelessWidget {
  final CategoryBreakdown cat;
  final String displayName;
  final bool highlighted;
  final NumberFormat currencyFmt;

  const _LegendItem({
    required this.cat,
    required this.displayName,
    required this.highlighted,
    required this.currencyFmt,
  });

  @override
  Widget build(BuildContext context) {
    final color = _categoryColor(cat.categoryId);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 7),
        Flexible(
          child: RichText(
            overflow: TextOverflow.ellipsis,
            text: TextSpan(
              children: [
                TextSpan(
                  text: '$displayName ',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w400,
                    color: highlighted
                        ? NafiaColors.textPrimary
                        : NafiaColors.textSecondary,
                  ),
                ),
                TextSpan(
                  text:
                      '${currencyFmt.format(cat.totalSpent)} · ${cat.percentage.round()}%',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: highlighted ? color : NafiaColors.textPrimary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

// ── Monthly snapshot cards ────────────────────────────────────────────────────

class _MonthlySnapshotCard extends StatelessWidget {
  final MonthlySnapshot snapshot;

  const _MonthlySnapshotCard({required this.snapshot});

  @override
  Widget build(BuildContext context) {
    final snap = snapshot;
    final currencyFmt =
        NumberFormat.currency(locale: 'en_US', symbol: r'$', decimalDigits: 0);

    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _SnapshotTile(
                label: 'Monthly Income',
                amount: currencyFmt.format(snap.current.income),
                changePct: snap.incomeChangePct,
                positiveIsGood: true,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _SnapshotTile(
                label: 'Total Spent',
                amount: currencyFmt.format(snap.current.expenses),
                changePct: snap.expensesChangePct,
                positiveIsGood: false,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _SnapshotTile(
                label: 'Net Saved',
                amount: currencyFmt.format(snap.current.netFlow),
                changePct: snap.netFlowChangePct,
                positiveIsGood: true,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _SnapshotTile(
                label: 'Sadaqah Given',
                amount: currencyFmt.format(snap.current.sadaqah),
                changePct: snap.sadaqahChangePct,
                positiveIsGood: true,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _SnapshotTile extends StatelessWidget {
  final String label;
  final String amount;
  final double? changePct;
  final bool positiveIsGood;

  const _SnapshotTile({
    required this.label,
    required this.amount,
    required this.changePct,
    required this.positiveIsGood,
  });

  @override
  Widget build(BuildContext context) {
    final pct = changePct;
    final isPositive = pct != null && pct > 0;
    final isNeutral = pct != null && pct == 0;
    final isGood = pct == null || isNeutral
        ? null
        : positiveIsGood
            ? isPositive
            : !isPositive;

    final changeColor = isGood == null || isNeutral
        ? NafiaColors.textMuted
        : isGood
            ? const Color(0xFF059669)
            : const Color(0xFFDC2626);

    final changeLabel = pct == null
        ? null
        : isNeutral
            ? '+0% vs last mo.'
            : '${isPositive ? '+' : ''}${pct.toStringAsFixed(1)}% vs last mo.';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: NafiaColors.surface,
        borderRadius: BorderRadius.circular(16),
        boxShadow: NafiaShadows.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 11,
              color: NafiaColors.textMuted,
              fontWeight: FontWeight.w400,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            amount,
            style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: NafiaColors.textPrimary,
              letterSpacing: -0.5,
              fontFamily: 'monospace',
            ),
          ),
          if (changeLabel != null) ...[
            const SizedBox(height: 6),
            Text(
              changeLabel,
              style: TextStyle(
                fontSize: 11,
                color: changeColor,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ── Category color ────────────────────────────────────────────────────────────

const _kCategoryPalette = [
  Color(0xFF4F46E5),
  Color(0xFF059669),
  Color(0xFF3B82F6),
  Color(0xFFF59E0B),
  Color(0xFF7C3AED),
  Color(0xFFEC4899),
  Color(0xFF0891B2),
  Color(0xFF65A30D),
  Color(0xFFDC2626),
  Color(0xFFEA580C),
];

Color _categoryColor(String categoryId) =>
    _kCategoryPalette[categoryId.hashCode.abs() % _kCategoryPalette.length];

// ── Cashflow bar chart ────────────────────────────────────────────────────────

class _CashflowCard extends ConsumerWidget {
  const _CashflowCard();

  static const _kMonthAbbr = [
    '', 'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cashflowAsync = ref.watch(cashflowHistoryProvider);

    return cashflowAsync.when(
      loading: () => _buildCard(
        child: const SizedBox(
          height: 220,
          child: Center(
            child: CircularProgressIndicator(
              color: NafiaColors.brand,
              strokeWidth: 2,
            ),
          ),
        ),
      ),
      error: (_, __) => _buildCard(
        child: const SizedBox(
          height: 120,
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.bar_chart_rounded,
                  size: 36,
                  color: NafiaColors.textMuted,
                ),
                SizedBox(height: 8),
                Text(
                  'Cashflow · Last 7 months',
                  style: TextStyle(
                    fontSize: 13,
                    color: NafiaColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      data: (summaries) {
        final sorted = [...summaries]
          ..sort((a, b) => a.month.compareTo(b.month));
        final last7 = sorted.length > 7
            ? sorted.sublist(sorted.length - 7)
            : sorted;

        if (last7.isEmpty) {
          return _buildCard(
            child: const SizedBox(
              height: 120,
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.bar_chart_rounded,
                      size: 36,
                      color: NafiaColors.textMuted,
                    ),
                    SizedBox(height: 8),
                    Text(
                      'No cashflow data yet',
                      style: TextStyle(
                        fontSize: 13,
                        color: NafiaColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }

        final maxY = last7
            .expand((s) => [s.totalIncome, s.totalExpenses])
            .fold(0.0, (m, v) => v > m ? v : m);
        final topY = maxY > 0 ? (maxY * 1.25).ceilToDouble() : 1000.0;
        final interval = _niceInterval(topY);

        final groups = last7.asMap().entries.map((e) {
          return BarChartGroupData(
            x: e.key,
            barsSpace: 3,
            barRods: [
              BarChartRodData(
                toY: e.value.totalIncome,
                color: NafiaColors.brand,
                width: 14,
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(4),
                  topRight: Radius.circular(4),
                ),
              ),
              BarChartRodData(
                toY: e.value.totalExpenses,
                color: NafiaColors.gold,
                width: 14,
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(4),
                  topRight: Radius.circular(4),
                ),
              ),
            ],
          );
        }).toList();

        return _buildCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Cashflow · Last 7 months',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: NafiaColors.textPrimary,
                  letterSpacing: -0.2,
                ),
              ),
              const SizedBox(height: 2),
              const Text(
                'Income vs. Expenses',
                style: TextStyle(
                  fontSize: 12,
                  color: NafiaColors.textMuted,
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                height: 200,
                child: BarChart(
                  BarChartData(
                    alignment: BarChartAlignment.spaceAround,
                    maxY: topY,
                    barGroups: groups,
                    gridData: FlGridData(
                      show: true,
                      drawVerticalLine: false,
                      horizontalInterval: interval,
                      getDrawingHorizontalLine: (_) => const FlLine(
                        color: NafiaColors.borderLight,
                        strokeWidth: 1,
                        dashArray: [3, 3],
                      ),
                    ),
                    borderData: FlBorderData(show: false),
                    titlesData: FlTitlesData(
                      topTitles: const AxisTitles(
                        sideTitles: SideTitles(showTitles: false),
                      ),
                      rightTitles: const AxisTitles(
                        sideTitles: SideTitles(showTitles: false),
                      ),
                      bottomTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          reservedSize: 22,
                          getTitlesWidget: (value, meta) {
                            final i = value.toInt();
                            if (i < 0 || i >= last7.length) {
                              return const SizedBox.shrink();
                            }
                            return Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Text(
                                _kMonthAbbr[last7[i].month.month],
                                style: const TextStyle(
                                  fontSize: 10,
                                  color: NafiaColors.textMuted,
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                      leftTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          reservedSize: 38,
                          interval: interval,
                          getTitlesWidget: (value, meta) {
                            return Text(
                              _yLabel(value),
                              style: const TextStyle(
                                fontSize: 10,
                                color: NafiaColors.textMuted,
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                    barTouchData: BarTouchData(
                      touchTooltipData: BarTouchTooltipData(
                        getTooltipColor: (_) =>
                            NafiaColors.textPrimary.withValues(alpha: 0.9),
                        getTooltipItem: (group, groupIndex, rod, rodIndex) {
                          final label = rodIndex == 0 ? 'Income' : 'Expenses';
                          final amount = NumberFormat.currency(
                            locale: 'en_US',
                            symbol: r'$',
                            decimalDigits: 0,
                          ).format(rod.toY);
                          return BarTooltipItem(
                            '$label\n$amount',
                            const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              const Row(
                children: [
                  _CashflowLegendDot(color: NafiaColors.brand, label: 'Income'),
                  SizedBox(width: 16),
                  _CashflowLegendDot(color: NafiaColors.gold, label: 'Expenses'),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  static Widget _buildCard({required Widget child}) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: NafiaColors.surface,
        borderRadius: BorderRadius.circular(20),
        boxShadow: NafiaShadows.card,
      ),
      child: child,
    );
  }

  static double _niceInterval(double topY) {
    if (topY <= 2000) return 500;
    if (topY <= 5000) return 1000;
    if (topY <= 10000) return 2000;
    return (topY / 4).roundToDouble();
  }

  static String _yLabel(double v) {
    if (v == 0) return '\$0';
    final k = v / 1000;
    if (k == k.truncate()) return '\$${k.toInt()}k';
    return '\$${k.toStringAsFixed(1)}k';
  }
}

class _CashflowLegendDot extends StatelessWidget {
  final Color color;
  final String label;

  const _CashflowLegendDot({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: const TextStyle(
            fontSize: 11,
            color: NafiaColors.textMuted,
          ),
        ),
      ],
    );
  }
}
