import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../config/theme.dart';
import '../models/goal.dart';
import '../models/monthly_snapshot.dart';
import '../models/spending_breakdown.dart';
import '../providers/auth_provider.dart';
import '../providers/budgets_provider.dart';
import '../providers/goals_provider.dart';
import '../providers/insights_provider.dart';
import '../providers/monthly_summary_provider.dart';
import '../providers/spending_provider.dart';
import '../widgets/budget_card.dart';
import '../widgets/islamic_header_background.dart';

// ── Goal colour palette (mirrors GoalsScreen) ────────────────────────────────
const _kGoalColors = [
  Color(0xFF6366F1),
  Color(0xFF8B5CF6),
  Color(0xFF3B82F6),
  Color(0xFF10B981),
  Color(0xFFF59E0B),
  Color(0xFFEC4899),
  Color(0xFF0891B2),
  Color(0xFF65A30D),
];

Color _goalColor(int index) => _kGoalColors[index % _kGoalColors.length];

// ─────────────────────────────────────────────────────────────────────────────

class InsightsScreen extends ConsumerStatefulWidget {
  const InsightsScreen({super.key});

  @override
  ConsumerState<InsightsScreen> createState() => _InsightsScreenState();
}

class _InsightsScreenState extends ConsumerState<InsightsScreen> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kIslamicHeaderScaffoldBg,
      body: Column(
        children: [
          _InsightsHeader(
            selectedTab: _tab,
            onTabChanged: (i) => setState(() => _tab = i),
          ),
          Expanded(
            child: ColoredBox(
              color: NafiaColors.scaffold,
              child: IndexedStack(
                index: _tab,
                children: const [
                  _SnapshotsTab(),
                  _RecurringTab(),
                  _BudgetTab(),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Header with tab selector ─────────────────────────────────────────────────

class _InsightsHeader extends StatelessWidget {
  final int selectedTab;
  final ValueChanged<int> onTabChanged;

  const _InsightsHeader({
    required this.selectedTab,
    required this.onTabChanged,
  });

  static const _tabs = ['Snapshots', 'Recurring', 'Budget'];

  @override
  Widget build(BuildContext context) {
    return IslamicHeaderBackground(
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Insights',
                style: GoogleFonts.fraunces(
                  fontSize: 22,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 16),
              Container(
                height: 44,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(
                  children: List.generate(_tabs.length, (i) {
                    final isActive = selectedTab == i;
                    return Expanded(
                      child: GestureDetector(
                        onTap: () => onTabChanged(i),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          margin: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            color: isActive ? Colors.white : Colors.transparent,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            _tabs[i],
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: isActive
                                  ? NafiaColors.brand
                                  : Colors.white.withValues(alpha: 0.7),
                            ),
                          ),
                        ),
                      ),
                    );
                  }),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Snapshots tab — spending breakdown ───────────────────────────────────────

class _SnapshotsTab extends ConsumerWidget {
  const _SnapshotsTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selectedMonth = ref.watch(selectedMonthProvider);
    final breakdownAsync = ref.watch(spendingBreakdownProvider(selectedMonth));
    final snapshotAsync  = ref.watch(monthlySnapshotProvider(selectedMonth));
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
          // ── Cashflow chart ───────────────────────────────────────────────
          const _CashflowCard(),
          const SizedBox(height: 16),
          // ── Month selector ───────────────────────────────────────────────
          Center(
            child: GestureDetector(
              onTap: () => _showMonthPicker(context, ref, selectedMonth),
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
          // ── Spending breakdown card ──────────────────────────────────────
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
                ? _BreakdownContent(breakdown: breakdown, monthLabel: monthLabel)
                : const _NoDataState(),
          ),
          const SizedBox(height: 12),
          // ── Monthly snapshot card ────────────────────────────────────────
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

void _showMonthPicker(
    BuildContext context, WidgetRef ref, DateTime selected) {
  showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    backgroundColor: NafiaColors.surface,
    builder: (ctx) => _MonthPickerSheet(
      selected: selected,
      onSelected: (month) {
        ref.read(selectedMonthProvider.notifier).setMonth(month);
        Navigator.of(ctx).pop();
      },
    ),
  );
}

class _MonthPickerSheet extends StatefulWidget {
  final DateTime selected;
  final ValueChanged<DateTime> onSelected;

  const _MonthPickerSheet(
      {required this.selected, required this.onSelected});

  @override
  State<_MonthPickerSheet> createState() => _MonthPickerSheetState();
}

class _MonthPickerSheetState extends State<_MonthPickerSheet> {
  late int _year;

  @override
  void initState() {
    super.initState();
    _year = widget.selected.year;
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr',
      'May', 'Jun', 'Jul', 'Aug',
      'Sep', 'Oct', 'Nov', 'Dec',
    ];

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: NafiaColors.borderLight,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.chevron_left_rounded),
                  color: NafiaColors.textPrimary,
                  onPressed: () => setState(() => _year--),
                ),
                Text(
                  '$_year',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: NafiaColors.textPrimary,
                    letterSpacing: -0.3,
                  ),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.chevron_right_rounded),
                  color: _year < now.year
                      ? NafiaColors.textPrimary
                      : NafiaColors.textMuted,
                  onPressed:
                      _year < now.year ? () => setState(() => _year++) : null,
                ),
              ],
            ),
            const SizedBox(height: 8),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 4,
                childAspectRatio: 2.2,
                crossAxisSpacing: 6,
                mainAxisSpacing: 6,
              ),
              itemCount: 12,
              itemBuilder: (ctx, i) {
                final monthNum = i + 1;
                final date = DateTime(_year, monthNum);
                final isSelected = date.year == widget.selected.year &&
                    date.month == widget.selected.month;
                final isFuture = date.year > now.year ||
                    (date.year == now.year && monthNum > now.month);
                return GestureDetector(
                  onTap: isFuture ? null : () => widget.onSelected(date),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    decoration: BoxDecoration(
                      color: isSelected ? NafiaColors.brand : NafiaColors.scaffold,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: isSelected
                            ? NafiaColors.brand
                            : NafiaColors.borderLight,
                      ),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      months[i],
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight:
                            isSelected ? FontWeight.w700 : FontWeight.w500,
                        color: isSelected
                            ? Colors.white
                            : isFuture
                                ? NafiaColors.textMuted
                                : NafiaColors.textPrimary,
                      ),
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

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

class _BreakdownContent extends ConsumerStatefulWidget {
  final SpendingBreakdown breakdown;
  final String monthLabel;

  const _BreakdownContent({required this.breakdown, required this.monthLabel});

  @override
  ConsumerState<_BreakdownContent> createState() => _BreakdownContentState();
}

class _BreakdownContentState extends ConsumerState<_BreakdownContent> {
  int? _touchedIndex;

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
          // Title
          Text(
            'Spending Breakdown',
            style: const TextStyle(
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
          // Donut chart
          SizedBox(
            height: 200,
            child: PieChart(
              PieChartData(
                pieTouchData: PieTouchData(
                  touchCallback: (event, response) {
                    setState(() {
                      if (!event.isInterestedForInteractions ||
                          response == null ||
                          response.touchedSection == null) {
                        _touchedIndex = null;
                        return;
                      }
                      _touchedIndex =
                          response.touchedSection!.touchedSectionIndex;
                    });
                  },
                ),
                sectionsSpace: 3,
                centerSpaceRadius: 60,
                sections: List.generate(cats.length, (i) {
                  final cat = cats[i];
                  final isTouched = i == _touchedIndex;
                  return PieChartSectionData(
                    color: _categoryColor(cat.categoryId),
                    value: cat.totalSpent,
                    title: isTouched ? currencyFmt.format(cat.totalSpent) : '',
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
          // 2-column legend: ● CategoryName XX%
          ...List.generate((cats.length / 2).ceil(), (row) {
            final l = row * 2;
            final r = row * 2 + 1;
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                children: [
                  Expanded(child: _LegendItem(
                    cat: cats[l],
                    displayName: categoryNames[cats[l].categoryName] ?? cats[l].categoryName,
                    highlighted: l == _touchedIndex,
                    currencyFmt: currencyFmt,
                  )),
                  if (r < cats.length)
                    Expanded(child: _LegendItem(
                      cat: cats[r],
                      displayName: categoryNames[cats[r].categoryName] ?? cats[r].categoryName,
                      highlighted: r == _touchedIndex,
                      currencyFmt: currencyFmt,
                    ))
                  else
                    const Expanded(child: SizedBox()),
                ],
              ),
            );
          }),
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
                    color: highlighted ? NafiaColors.textPrimary : NafiaColors.textSecondary,
                  ),
                ),
                TextSpan(
                  text: '${currencyFmt.format(cat.totalSpent)} · ${cat.percentage.round()}%',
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

// ── Monthly snapshot cards (2×2 grid matching Figma) ────────────────────────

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
    final isNeutral  = pct != null && pct == 0;
    final isGood     = pct == null || isNeutral
        ? null
        : positiveIsGood ? isPositive : !isPositive;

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

const _kCategoryPalette = [
  Color(0xFF4F46E5), // indigo
  Color(0xFF059669), // green
  Color(0xFF3B82F6), // blue
  Color(0xFFF59E0B), // amber
  Color(0xFF7C3AED), // purple
  Color(0xFFEC4899), // pink
  Color(0xFF0891B2), // cyan
  Color(0xFF65A30D), // lime
  Color(0xFFDC2626), // red
  Color(0xFFEA580C), // orange
];

Color _categoryColor(String categoryId) =>
    _kCategoryPalette[categoryId.hashCode.abs() % _kCategoryPalette.length];

// ── Cashflow bar chart (last 7 months) ───────────────────────────────────────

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
      error: (_, __) => const SizedBox.shrink(),
      data: (summaries) {
        final sorted = [...summaries]
          ..sort((a, b) => a.month.compareTo(b.month));
        final last7 = sorted.length > 7
            ? sorted.sublist(sorted.length - 7)
            : sorted;

        if (last7.isEmpty) return const SizedBox.shrink();

        final maxY = last7
            .expand((s) => [s.totalIncome, s.totalExpenses])
            .fold(0.0, (m, v) => v > m ? v : m);
        final topY = (maxY * 1.25).ceilToDouble();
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
                  _CashflowLegendDot(
                    color: NafiaColors.brand,
                    label: 'Income',
                  ),
                  SizedBox(width: 16),
                  _CashflowLegendDot(
                    color: NafiaColors.gold,
                    label: 'Expenses',
                  ),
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

// ── Recurring tab — placeholder ───────────────────────────────────────────────

class _RecurringTab extends StatelessWidget {
  const _RecurringTab();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.loop_rounded,
              size: 52,
              color: NafiaColors.textMuted,
            ),
            SizedBox(height: 14),
            Text(
              'Recurring coming soon',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: NafiaColors.textPrimary,
              ),
            ),
            SizedBox(height: 6),
            Text(
              'Recurring transactions will appear here.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                color: NafiaColors.textMuted,
                height: 1.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Budget tab ────────────────────────────────────────────────────────────────

class _BudgetTab extends ConsumerWidget {
  const _BudgetTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final spendingState = ref.watch(spendingProvider);
    final budgetsState = ref.watch(budgetsProvider);
    final goalsState = ref.watch(goalsProvider);
    final overview = ref.watch(spendingOverviewProvider);

    final isLoading = spendingState.isLoading || budgetsState.isLoading;

    if (isLoading) {
      return const Center(
        child: CircularProgressIndicator(
          color: NafiaColors.brand,
          strokeWidth: 2,
        ),
      );
    }

    final budgetedItems = overview.where((i) => i.hasBudget).toList();
    final totalBudgeted = budgetedItems.fold(
      0.0,
      (s, i) => s + i.budget!.monthlyLimit,
    );
    final totalSpent = budgetedItems.fold(
      0.0,
      (s, i) => s + i.totalSpent,
    );
    final overBudget = totalBudgeted > 0 && totalSpent > totalBudgeted;

    return RefreshIndicator(
      color: NafiaColors.brand,
      onRefresh: () async {
        await Future.wait([
          ref.read(spendingProvider.notifier).fetch(),
          ref.read(budgetsProvider.notifier).fetch(),
          ref.read(goalsProvider.notifier).fetch(),
        ]);
      },
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 110),
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          // ── Summary row ──────────────────────────────────────────────────
          Row(
            children: [
              Expanded(
                child: _SummaryTile(
                  label: 'Budgeted',
                  value: '\$${totalBudgeted.toStringAsFixed(2)}',
                  valueColor: NafiaColors.textPrimary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _SummaryTile(
                  label: 'Spent',
                  value: '\$${totalSpent.toStringAsFixed(2)}',
                  valueColor: overBudget
                      ? NafiaColors.negative
                      : NafiaColors.warning,
                ),
              ),
            ],
          ),

          // ── Budget categories ────────────────────────────────────────────
          if (budgetedItems.isNotEmpty) ...[
            const SizedBox(height: 28),
            const Text(
              'Budget Categories',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: NafiaColors.textPrimary,
                letterSpacing: -0.5,
              ),
            ),
            const SizedBox(height: 12),
            Container(
              decoration: BoxDecoration(
                color: NafiaColors.surface,
                borderRadius: BorderRadius.circular(20),
                boxShadow: NafiaShadows.card,
              ),
              child: Column(
                children: [
                  for (int i = 0; i < budgetedItems.length; i++) ...[
                    SpendingItemCard(
                      item: budgetedItems[i],
                      onTap: () {},
                    ),
                    if (i < budgetedItems.length - 1)
                      const Divider(
                        height: 1,
                        indent: 64,
                        endIndent: 16,
                        color: NafiaColors.borderLight,
                      ),
                  ],
                ],
              ),
            ),
          ] else ...[
            const SizedBox(height: 28),
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: NafiaColors.surface,
                borderRadius: BorderRadius.circular(20),
                boxShadow: NafiaShadows.card,
              ),
              child: const Column(
                children: [
                  Icon(
                    Icons.pie_chart_outline_rounded,
                    size: 40,
                    color: NafiaColors.textMuted,
                  ),
                  SizedBox(height: 10),
                  Text(
                    'No budgets set yet',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: NafiaColors.textPrimary,
                    ),
                  ),
                  SizedBox(height: 4),
                  Text(
                    'Set budgets from the Budgets screen\nto track your spending here.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13,
                      color: NafiaColors.textMuted,
                      height: 1.5,
                    ),
                  ),
                ],
              ),
            ),
          ],

          // ── Goals ────────────────────────────────────────────────────────
          const SizedBox(height: 28),
          const Text(
            'Goals',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: NafiaColors.textPrimary,
              letterSpacing: -0.5,
            ),
          ),
          const SizedBox(height: 12),
          if (goalsState.isLoading)
            const Center(
              child: Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: CircularProgressIndicator(
                  color: NafiaColors.brand,
                  strokeWidth: 2,
                ),
              ),
            )
          else if (goalsState.goals.isEmpty)
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: NafiaColors.surface,
                borderRadius: BorderRadius.circular(20),
                boxShadow: NafiaShadows.card,
              ),
              child: const Column(
                children: [
                  Icon(
                    Icons.flag_outlined,
                    size: 40,
                    color: NafiaColors.textMuted,
                  ),
                  SizedBox(height: 10),
                  Text(
                    'No goals yet',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: NafiaColors.textPrimary,
                    ),
                  ),
                  SizedBox(height: 4),
                  Text(
                    'Create savings goals to track your progress here.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13,
                      color: NafiaColors.textMuted,
                      height: 1.5,
                    ),
                  ),
                ],
              ),
            )
          else
            Container(
              decoration: BoxDecoration(
                color: NafiaColors.surface,
                borderRadius: BorderRadius.circular(20),
                boxShadow: NafiaShadows.card,
              ),
              child: Column(
                children: [
                  for (int i = 0; i < goalsState.goals.length; i++) ...[
                    _GoalRow(
                      goal: goalsState.goals[i],
                      color: _goalColor(i),
                    ),
                    if (i < goalsState.goals.length - 1)
                      const Divider(
                        height: 1,
                        indent: 68,
                        endIndent: 16,
                        color: NafiaColors.borderLight,
                      ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}

// ── Summary tile ──────────────────────────────────────────────────────────────

class _SummaryTile extends StatelessWidget {
  final String label;
  final String value;
  final Color valueColor;

  const _SummaryTile({
    required this.label,
    required this.value,
    required this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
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
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: NafiaColors.textMuted,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            value,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: valueColor,
              letterSpacing: -0.5,
            ),
          ),
        ],
      ),
    );
  }
}

// ── Goal row inside the grouped card ─────────────────────────────────────────

class _GoalRow extends StatelessWidget {
  final Goal goal;
  final Color color;

  const _GoalRow({required this.goal, required this.color});

  @override
  Widget build(BuildContext context) {
    final fmt = NumberFormat.simpleCurrency(decimalDigits: 0);
    final progress = goal.progress.clamp(0.0, 1.0);
    final percent = (progress * 100).round();
    final accentColor = goal.isCompleted ? NafiaColors.positive : color;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      child: Row(
        children: [
          // Emoji icon
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: accentColor.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(13),
            ),
            child: Center(
              child: Text(goal.emoji, style: const TextStyle(fontSize: 22)),
            ),
          ),
          const SizedBox(width: 14),

          // Name + progress bar
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        goal.name,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: NafiaColors.textPrimary,
                          letterSpacing: -0.2,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (goal.isCompleted)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: NafiaColors.positiveSurface,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Text(
                          'Reached',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: NafiaColors.positive,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  '${fmt.format(goal.currentAmount)} of ${fmt.format(goal.targetAmount)}',
                  style: const TextStyle(
                    fontSize: 12,
                    color: NafiaColors.textMuted,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: progress,
                    backgroundColor: NafiaColors.borderLight,
                    color: accentColor,
                    minHeight: 6,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 14),

          // Percentage
          Text(
            '$percent%',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: accentColor,
              letterSpacing: -0.3,
            ),
          ),
        ],
      ),
    );
  }
}
