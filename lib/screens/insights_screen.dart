import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../config/theme.dart';
import '../models/budget.dart';
import '../models/monthly_snapshot.dart';
import '../models/recurring_stream.dart';
import '../models/spending_breakdown.dart';
import '../providers/auth_provider.dart';
import '../providers/budgets_provider.dart';
import '../providers/insights_provider.dart';
import '../providers/monthly_summary_provider.dart';
import '../providers/recurring_provider.dart';
import '../screens/category_detail_screen.dart';
import '../widgets/budget_card.dart';
import '../widgets/islamic_header_background.dart';
import '../widgets/sliding_tab_bar.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Budget sheet helpers (top-level so _BudgetTab can call them directly)
// ─────────────────────────────────────────────────────────────────────────────

void _showBudgetSheet(
  BuildContext context,
  WidgetRef ref, {
  required String categoryId,
  required String categoryName,
  Budget? existing,
}) {
  final color = budgetCategoryColor(categoryId);
  final icon = budgetCategoryIcon(categoryId);
  final isEdit = existing != null;
  final controller = TextEditingController(
    text: isEdit ? existing.monthlyLimit.toStringAsFixed(0) : '',
  );
  double amount = existing?.monthlyLimit ?? 0.0;

  showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: NafiaColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetCtx) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(sheetCtx).viewInsets.bottom),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40, height: 4,
                  decoration: BoxDecoration(
                    color: NafiaColors.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 22),
              Row(
                children: [
                  Container(
                    width: 46, height: 46,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(icon, color: color, size: 22),
                  ),
                  const SizedBox(width: 14),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isEdit ? 'Edit Budget' : 'Set Budget',
                        style: const TextStyle(
                          fontSize: 11, fontWeight: FontWeight.w600,
                          color: NafiaColors.textMuted, letterSpacing: 0.8,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        categoryName,
                        style: const TextStyle(
                          fontSize: 18, fontWeight: FontWeight.w800,
                          color: NafiaColors.textPrimary, letterSpacing: -0.5,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 28),
              const Text(
                'Monthly limit',
                style: TextStyle(
                  fontSize: 13, fontWeight: FontWeight.w600,
                  color: NafiaColors.textSecondary,
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: controller,
                autofocus: true,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                style: const TextStyle(
                  fontSize: 18, fontWeight: FontWeight.w700,
                  color: NafiaColors.textPrimary, letterSpacing: -0.3,
                ),
                decoration: InputDecoration(
                  hintText: '0',
                  prefixText: '\$ ',
                  prefixStyle: const TextStyle(
                    fontSize: 18, fontWeight: FontWeight.w700,
                    color: NafiaColors.textMuted,
                  ),
                  filled: true,
                  fillColor: NafiaColors.surfaceElevated,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide(color: color, width: 1.5),
                  ),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
                ),
                onChanged: (val) => amount = double.tryParse(val) ?? 0.0,
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () {
                    amount = double.tryParse(controller.text) ?? amount;
                    if (amount > 0) {
                      if (isEdit) {
                        ref.read(budgetsProvider.notifier).update(existing.categoryId, amount);
                      } else {
                        ref.read(budgetsProvider.notifier).create(categoryId, categoryName, amount);
                      }
                      Navigator.pop(sheetCtx);
                    }
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: NafiaColors.brand,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    elevation: 0,
                  ),
                  child: Text(
                    isEdit ? 'Save Changes' : 'Set Budget',
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

void _showCategoryPicker(BuildContext context, WidgetRef ref) {
  final allCategories = ref.read(categoriesProvider);
  final budgetedIds = ref.read(budgetsProvider).overview.budgets.map((b) => b.categoryId).toSet();
  final available = allCategories.where((c) => !budgetedIds.contains(c.id)).toList()
    ..sort((a, b) => a.name.compareTo(b.name));

  if (available.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('All categories already have a budget.'),
        behavior: SnackBarBehavior.floating,
      ),
    );
    return;
  }

  showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: NafiaColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetCtx) => DraggableScrollableSheet(
      initialChildSize: 0.55,
      minChildSize: 0.3,
      maxChildSize: 0.85,
      expand: false,
      builder: (_, scrollController) => Column(
        children: [
          const SizedBox(height: 12),
          Container(
            width: 40, height: 4,
            decoration: BoxDecoration(
              color: NafiaColors.border,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 20),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 24),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Choose a category',
                style: TextStyle(
                  fontSize: 18, fontWeight: FontWeight.w800,
                  color: NafiaColors.textPrimary, letterSpacing: -0.5,
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Expanded(
            child: ListView.builder(
              controller: scrollController,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: available.length,
              itemBuilder: (_, index) {
                final cat = available[index];
                final color = budgetCategoryColor(cat.id);
                final icon = budgetCategoryIcon(cat.id);
                return ListTile(
                  onTap: () {
                    Navigator.pop(sheetCtx);
                    _showBudgetSheet(context, ref, categoryId: cat.id, categoryName: cat.name);
                  },
                  leading: Container(
                    width: 40, height: 40,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(icon, color: color, size: 18),
                  ),
                  title: Text(
                    cat.name,
                    style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w600,
                      color: NafiaColors.textPrimary,
                    ),
                  ),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                );
              },
            ),
          ),
        ],
      ),
    ),
  );
}

void _showBudgetActions(
  BuildContext context,
  WidgetRef ref,
  SpendingBudgetItem item,
) {
  final budget = item.budget!;
  final color = budgetCategoryColor(item.categoryId);
  final icon = budgetCategoryIcon(item.categoryId);

  showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    backgroundColor: NafiaColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetCtx) => SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: NafiaColors.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: Icon(icon, color: color, size: 20),
                ),
                const SizedBox(width: 14),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.categoryName,
                      style: GoogleFonts.fraunces(
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                        color: NafiaColors.textPrimary,
                      ),
                    ),
                    Text(
                      '\$${budget.monthlyLimit.toStringAsFixed(0)} / month',
                      style: const TextStyle(
                        fontSize: 13,
                        color: NafiaColors.textMuted,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 20),
            const Divider(height: 1, color: NafiaColors.border),
            const SizedBox(height: 8),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
              leading: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: NafiaColors.textPrimary.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: const Icon(Icons.edit_outlined, color: NafiaColors.textPrimary, size: 20),
              ),
              title: const Text(
                'Adjust Budget',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: NafiaColors.textPrimary,
                ),
              ),
              subtitle: const Text(
                'Changes apply from this month onwards',
                style: TextStyle(fontSize: 12, color: NafiaColors.textMuted),
              ),
              onTap: () {
                Navigator.pop(sheetCtx);
                _showBudgetSheet(
                  context,
                  ref,
                  categoryId: item.categoryId,
                  categoryName: item.categoryName,
                  existing: budget,
                );
              },
            ),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
              leading: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: NafiaColors.textPrimary.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: const Icon(Icons.receipt_long_outlined, color: NafiaColors.textPrimary, size: 20),
              ),
              title: const Text(
                'View Transactions',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: NafiaColors.textPrimary,
                ),
              ),
              onTap: () {
                Navigator.pop(sheetCtx);
                Navigator.of(context, rootNavigator: true).push(
                  MaterialPageRoute<void>(
                    builder: (_) => CategoryDetailScreen(item: item),
                  ),
                );
              },
            ),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
              leading: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: NafiaColors.negative.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: const Icon(Icons.delete_outline_rounded, color: NafiaColors.negative, size: 20),
              ),
              title: const Text(
                'Remove Budget',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: NafiaColors.negative,
                ),
              ),
              subtitle: const Text(
                'Removes budget from this month onwards',
                style: TextStyle(fontSize: 12, color: NafiaColors.textMuted),
              ),
              onTap: () {
                Navigator.pop(sheetCtx);
                ref.read(budgetsProvider.notifier).delete(budget.categoryId);
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    ),
  );
}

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
              SlidingTabBar(
                tabs: _tabs,
                selectedIndex: selectedTab,
                onChanged: onTabChanged,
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
  BuildContext context,
  WidgetRef ref,
  DateTime selected, {
  NotifierProvider<SelectedMonthNotifier, DateTime>? provider,
}) {
  final target = provider ?? selectedMonthProvider;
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
        ref.read(target.notifier).setMonth(month);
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

// ── Recurring tab ─────────────────────────────────────────────────────────────

class _RecurringTab extends ConsumerWidget {
  const _RecurringTab();

  static const _avatarColors = [
    Color(0xFF1D4ED8),
    Color(0xFF059669),
    Color(0xFF7C3AED),
    Color(0xFFEA580C),
    Color(0xFF0284C7),
    Color(0xFF0D9488),
    Color(0xFFDC2626),
    Color(0xFFC4962A),
  ];

  static Color _avatarColor(String name) =>
      _avatarColors[name.hashCode.abs() % _avatarColors.length];

  static String _avatarInitials(String name) {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.length >= 2) return '${parts[0][0]}${parts[1][0]}';
    if (name.length >= 2) return name.substring(0, 2);
    return name.isNotEmpty ? name[0] : '?';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final streamsAsync = ref.watch(recurringStreamsProvider);
    final categoryNames = ref.watch(categoryNamesProvider);

    return streamsAsync.when(
      loading: () => const _RecurringSkeleton(),
      error: (e, _) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text(
            'Could not load recurring data.',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 14,
              color: NafiaColors.textMuted,
            ),
          ),
        ),
      ),
      data: (dto) {
        final active = dto.outflowStreams
            .where((s) => s.isActive && s.status != 'TOMBSTONED')
            .toList()
          ..sort((a, b) => b.lastAmount.compareTo(a.lastAmount));

        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 32),
          children: [
            _SummaryCard(totalMonthlyOutflow: dto.totalMonthlyOutflow),
            const SizedBox(height: 20),
            if (active.isEmpty)
              _EmptySubscriptions()
            else ...[
              _SectionLabel('Active Subscriptions'),
              const SizedBox(height: 10),
              ...active.map(
                (s) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _SubscriptionTile(
                    stream: s,
                    avatarColor: _avatarColor(s.merchantName),
                    initials: _avatarInitials(s.merchantName),
                    categoryLabel: s.category != null
                        ? (categoryNames[s.category] ?? s.frequencyLabel)
                        : s.frequencyLabel,
                  ),
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

// ── Recurring skeleton ────────────────────────────────────────────────────────

class _RecurringSkeleton extends StatefulWidget {
  const _RecurringSkeleton();

  @override
  State<_RecurringSkeleton> createState() => _RecurringSkeletonState();
}

class _RecurringSkeletonState extends State<_RecurringSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _opacity;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);
    _opacity = Tween<double>(begin: 0.3, end: 0.7).animate(
      CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Widget _box(double w, double h, {double radius = 8}) => Container(
        width: w,
        height: h,
        decoration: BoxDecoration(
          color: NafiaColors.borderLight,
          borderRadius: BorderRadius.circular(radius),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _opacity,
      builder: (_, __) => Opacity(
        opacity: _opacity.value,
        child: ListView(
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 32),
          children: [
            // Summary card skeleton
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
              decoration: BoxDecoration(
                color: NafiaColors.brandLight,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _box(130, 12),
                        const SizedBox(height: 8),
                        _box(90, 22, radius: 6),
                      ],
                    ),
                  ),
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: NafiaColors.brand.withValues(alpha: 0.3),
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            // Section label skeleton
            _box(120, 11),
            const SizedBox(height: 12),
            // Subscription tile skeletons
            for (int i = 0; i < 5; i++) ...[
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                decoration: BoxDecoration(
                  color: NafiaColors.surface,
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: NafiaShadows.card,
                ),
                child: Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: NafiaColors.borderLight,
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _box(i.isEven ? 100.0 : 80.0, 13),
                          const SizedBox(height: 6),
                          _box(60, 10),
                        ],
                      ),
                    ),
                    _box(50, 13),
                  ],
                ),
              ),
              const SizedBox(height: 8),
            ],
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.totalMonthlyOutflow});

  final double totalMonthlyOutflow;

  @override
  Widget build(BuildContext context) {
    final fmt = NumberFormat.currency(
        locale: 'en_US', symbol: r'$', decimalDigits: 2);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
      decoration: BoxDecoration(
        color: NafiaColors.brandLight,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Monthly Subscriptions',
                  style: const TextStyle(
                    fontSize: 13,
                    color: NafiaColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 4),
                RichText(
                  text: TextSpan(
                    children: [
                      TextSpan(
                        text: fmt.format(totalMonthlyOutflow),
                        style: GoogleFonts.dmMono(
                          fontSize: 22,
                          fontWeight: FontWeight.w600,
                          color: NafiaColors.brand,
                        ),
                      ),
                      TextSpan(
                        text: '/mo',
                        style: const TextStyle(
                          fontSize: 14,
                          color: NafiaColors.textSecondary,
                          fontWeight: FontWeight.w400,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: NafiaColors.brand,
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Icon(Icons.repeat_rounded,
                color: Colors.white, size: 20),
          ),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    return Text(
      label.toUpperCase(),
      style: const TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w600,
        color: NafiaColors.textSecondary,
        letterSpacing: 0.8,
      ),
    );
  }
}

class _SubscriptionTile extends StatelessWidget {
  const _SubscriptionTile({
    required this.stream,
    required this.avatarColor,
    required this.initials,
    required this.categoryLabel,
  });

  final RecurringStream stream;
  final Color avatarColor;
  final String initials;
  final String categoryLabel;

  @override
  Widget build(BuildContext context) {
    final amtFmt = NumberFormat.currency(
        locale: 'en_US', symbol: r'$', decimalDigits: 2);
    final nextDate = DateFormat('MMM d').format(stream.nextExpectedDate);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      decoration: BoxDecoration(
        color: NafiaColors.surface,
        borderRadius: BorderRadius.circular(16),
        boxShadow: NafiaShadows.card,
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: avatarColor,
              borderRadius: BorderRadius.circular(12),
            ),
            alignment: Alignment.center,
            child: Text(
              initials,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  stream.merchantName,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: NafiaColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '$categoryLabel · Next: $nextDate',
                  style: const TextStyle(
                    fontSize: 11,
                    color: NafiaColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          Text(
            amtFmt.format(stream.lastAmount),
            style: GoogleFonts.dmMono(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: NafiaColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptySubscriptions extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: 48),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.repeat_rounded, size: 48, color: NafiaColors.textMuted),
            SizedBox(height: 14),
            Text(
              'No recurring subscriptions detected',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: NafiaColors.textPrimary,
              ),
            ),
            SizedBox(height: 6),
            Text(
              'Connect more accounts or wait for\ntransaction history to accumulate.',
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
    );
  }
}

// ── Budget tab ────────────────────────────────────────────────────────────────

class _BudgetTab extends ConsumerWidget {
  const _BudgetTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selectedMonth = ref.watch(selectedBudgetMonthProvider);

    // Re-fetch whenever the selected month changes.
    ref.listen(selectedBudgetMonthProvider, (prev, next) {
      if (prev == null || prev.year != next.year || prev.month != next.month) {
        ref.read(budgetsProvider.notifier).fetch(year: next.year, month: next.month);
      }
    });

    // Show backend error messages as a snackbar.
    ref.listen<BudgetsState>(budgetsProvider, (prev, next) {
      if (next.error != null && next.error != prev?.error) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(next.error!),
          behavior: SnackBarBehavior.floating,
          backgroundColor: Colors.red.shade700,
        ));
      }
    });

    final budgetsState = ref.watch(budgetsProvider);
    final monthLabel   = DateFormat('MMMM yyyy').format(selectedMonth);

    if (budgetsState.isLoading) {
      return const Center(
        child: CircularProgressIndicator(
          color: NafiaColors.brand,
          strokeWidth: 2,
        ),
      );
    }

    final overview = budgetsState.overview;
    final totalBudgeted = overview.totalBudgeted;
    final totalSpent = overview.totalSpent;
    final overBudget = totalBudgeted > 0 && totalSpent > totalBudgeted;

    // Convert BudgetWithSpending → SpendingBudgetItem for the shared card widget.
    final budgetedItems = (overview.budgets.toList()
      ..sort((a, b) => a.categoryName.compareTo(b.categoryName)))
      .map((b) => SpendingBudgetItem(
      categoryId: b.categoryId,
      categoryName: b.categoryName,
      totalSpent: b.spent,
      budget: Budget(
        id: b.id,
        categoryId: b.categoryId,
        categoryName: b.categoryName,
        monthlyLimit: b.monthlyLimit,
      ),
    )).toList();

    return RefreshIndicator(
      color: NafiaColors.brand,
      onRefresh: () async {
        await ref.read(budgetsProvider.notifier).fetch(
          year: selectedMonth.year, month: selectedMonth.month,
        );
      },
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 110),
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          // ── Month selector ───────────────────────────────────────────────
          Center(
            child: GestureDetector(
              onTap: () => _showMonthPicker(context, ref, selectedMonth,
                  provider: selectedBudgetMonthProvider),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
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
                    const Icon(Icons.keyboard_arrow_down_rounded,
                        size: 20, color: NafiaColors.textSecondary),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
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
          const SizedBox(height: 28),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              const Text(
                'Budget Categories',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: NafiaColors.textPrimary,
                  letterSpacing: -0.5,
                ),
              ),
              GestureDetector(
                onTap: () => _showCategoryPicker(context, ref),
                child: Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: NafiaColors.brand,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.add, color: Colors.white, size: 20),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (budgetedItems.isNotEmpty)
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
                      onTap: () => _showBudgetActions(context, ref, budgetedItems[i]),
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
            )
          else
            GestureDetector(
              onTap: () => _showCategoryPicker(context, ref),
              child: Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: NafiaColors.surface,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: NafiaShadows.card,
                ),
                child: Column(
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: NafiaColors.brand.withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Icon(
                        Icons.add_rounded,
                        size: 26,
                        color: NafiaColors.brand,
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Add your first budget',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: NafiaColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Tap here to create a budget\nand start tracking your spending.',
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

