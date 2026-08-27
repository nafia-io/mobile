import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../config/theme.dart';
import '../models/budget.dart';
import '../providers/budgets_provider.dart';
import '../providers/categories_provider.dart';
import '../screens/category_detail_screen.dart';
import '../widgets/budget_card.dart';
import '../widgets/fetch_error.dart';
import '../widgets/floating_add_button.dart';
import '../widgets/insights/month_picker.dart';

class BudgetScreen extends ConsumerStatefulWidget {
  /// Opens the create-budget category picker automatically once this screen
  /// has loaded — used when navigating here specifically to set a budget
  /// (e.g. the home screen's "Set Budget" quick action) rather than just to
  /// browse the list.
  final bool autoOpenAddSheet;

  const BudgetScreen({super.key, this.autoOpenAddSheet = false});

  @override
  ConsumerState<BudgetScreen> createState() => _BudgetScreenState();
}

class _BudgetScreenState extends ConsumerState<BudgetScreen> {
  @override
  void initState() {
    super.initState();
    if (widget.autoOpenAddSheet) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _showCategoryPicker(context, ref);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final selectedMonth = ref.watch(selectedBudgetMonthProvider);

    ref.listen(selectedBudgetMonthProvider, (prev, next) {
      if (prev == null || prev.year != next.year || prev.month != next.month) {
        ref
            .read(budgetsProvider.notifier)
            .fetch(year: next.year, month: next.month);
      }
    });

    ref.listen<BudgetsState>(budgetsProvider, (prev, next) {
      if (next.error != null && next.error != prev?.error) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(next.error!),
            behavior: SnackBarBehavior.floating,
            backgroundColor: Colors.red.shade700,
          ),
        );
      }
    });

    final budgetsState = ref.watch(budgetsProvider);
    final monthLabel = DateFormat('MMMM yyyy').format(selectedMonth);

    return Scaffold(
      backgroundColor: context.nc.scaffold,
      appBar: AppBar(
        backgroundColor: context.nc.scaffold,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: Icon(
            Icons.arrow_back_ios_new_rounded,
            size: 18,
            color: context.nc.textPrimary,
          ),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          'Budgets',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: context.nc.textPrimary,
            letterSpacing: -0.5,
          ),
        ),
        centerTitle: false,
      ),
      body: budgetsState.isLoading && budgetsState.overview.budgets.isEmpty
          ? const _BudgetScreenSkeleton()
          : budgetsState.error != null && budgetsState.overview.budgets.isEmpty
          ? Center(
              child: FetchErrorState(
                onRetry: () => ref
                    .read(budgetsProvider.notifier)
                    .fetch(year: selectedMonth.year, month: selectedMonth.month),
              ),
            )
          : _BudgetBody(
              selectedMonth: selectedMonth,
              monthLabel: monthLabel,
              budgetsState: budgetsState,
            ),
    );
  }
}

// ── Skeleton ──────────────────────────────────────────────────────────────────

class _BudgetScreenSkeleton extends StatefulWidget {
  const _BudgetScreenSkeleton();

  @override
  State<_BudgetScreenSkeleton> createState() => _BudgetScreenSkeletonState();
}

class _BudgetScreenSkeletonState extends State<_BudgetScreenSkeleton>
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
          color: context.nc.borderLight,
          borderRadius: BorderRadius.circular(radius),
        ),
      );

  Widget _summaryTileSkeleton() => Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
          decoration: BoxDecoration(
            color: context.nc.surface,
            borderRadius: BorderRadius.circular(16),
            boxShadow: NafiaShadows.card,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _box(60, 11),
              const SizedBox(height: 8),
              _box(80, 18, radius: 6),
            ],
          ),
        ),
      );

  Widget _categoryRowSkeleton({bool last = false}) => Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Column(
              children: [
                Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: context.nc.borderLight,
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(child: _box(double.infinity, 13)),
                    const SizedBox(width: 12),
                    _box(64, 11),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    const SizedBox(width: 48),
                    Expanded(child: _box(double.infinity, 6, radius: 4)),
                  ],
                ),
              ],
            ),
          ),
          if (!last)
            Divider(height: 1, indent: 64, endIndent: 16, color: context.nc.borderLight),
        ],
      );

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _opacity,
        builder: (_, __) => Opacity(
          opacity: _opacity.value,
          child: ListView(
            physics: const NeverScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 110),
            children: [
              Center(child: _box(150, 40, radius: 20)),
              const SizedBox(height: 16),
              Row(
                children: [
                  _summaryTileSkeleton(),
                  const SizedBox(width: 12),
                  _summaryTileSkeleton(),
                ],
              ),
              const SizedBox(height: 28),
              _box(160, 18, radius: 6),
              const SizedBox(height: 12),
              Container(
                decoration: BoxDecoration(
                  color: context.nc.surface,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: NafiaShadows.card,
                ),
                child: Column(
                  children: [
                    for (int i = 0; i < 4; i++)
                      _categoryRowSkeleton(last: i == 3),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BudgetBody extends ConsumerWidget {
  final DateTime selectedMonth;
  final String monthLabel;
  final BudgetsState budgetsState;

  const _BudgetBody({
    required this.selectedMonth,
    required this.monthLabel,
    required this.budgetsState,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final overview = budgetsState.overview;
    final totalBudgeted = overview.totalBudgeted;
    final totalSpent = overview.totalSpent;
    final overBudget = totalBudgeted > 0 && totalSpent > totalBudgeted;

    final budgetedItems =
        (overview.budgets.toList()
              ..sort((a, b) => a.categoryName.compareTo(b.categoryName)))
            .map(
              (b) => SpendingBudgetItem(
                categoryId: b.categoryId,
                categoryName: b.categoryName,
                totalSpent: b.spent,
                budget: Budget(
                  id: b.id,
                  categoryId: b.categoryId,
                  categoryName: b.categoryName,
                  monthlyLimit: b.monthlyLimit,
                ),
              ),
            )
            .toList();

    return Stack(
      children: [
        RefreshIndicator(
          color: NafiaColors.brand,
          onRefresh: () async {
            await ref
                .read(budgetsProvider.notifier)
                .fetch(year: selectedMonth.year, month: selectedMonth.month);
          },
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 110),
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              Center(
                child: GestureDetector(
                  onTap: () => showMonthPicker(
                    context,
                    ref,
                    selectedMonth,
                    provider: selectedBudgetMonthProvider,
                  ),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: context.nc.surface,
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: NafiaShadows.card,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          monthLabel,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: context.nc.textPrimary,
                            letterSpacing: -0.2,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Icon(
                          Icons.keyboard_arrow_down_rounded,
                          size: 20,
                          color: context.nc.textSecondary,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: _SummaryTile(
                      label: 'Budgeted',
                      value: '\$${totalBudgeted.toStringAsFixed(2)}',
                      valueColor: context.nc.textPrimary,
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
              const SizedBox(height: 28),
              Text(
                'Budget Categories',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: context.nc.textPrimary,
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(height: 12),
              if (budgetedItems.isNotEmpty)
                Container(
                  decoration: BoxDecoration(
                    color: context.nc.surface,
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: NafiaShadows.card,
                  ),
                  child: Column(
                    children: [
                      for (int i = 0; i < budgetedItems.length; i++) ...[
                        SpendingItemCard(
                          item: budgetedItems[i],
                          onTap: () =>
                              Navigator.of(context, rootNavigator: true).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => CategoryDetailScreen(
                                    item: budgetedItems[i],
                                  ),
                                ),
                              ),
                        ),
                        if (i < budgetedItems.length - 1)
                          Divider(
                            height: 1,
                            indent: 64,
                            endIndent: 16,
                            color: context.nc.borderLight,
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
                      color: context.nc.surface,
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
                        Text(
                          'Add your first budget',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: context.nc.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Tap here to create a budget\nand start tracking your spending.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13,
                            color: context.nc.textMuted,
                            height: 1.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
        Positioned(
          bottom: MediaQuery.paddingOf(context).bottom + 16,
          right: 16,
          child: FloatingAddButton(
            onTap: () => _showCategoryPicker(context, ref),
          ),
        ),
      ],
    );
  }
}

// ── Budget sheet helpers ──────────────────────────────────────────────────────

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
    backgroundColor: context.nc.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetCtx) => Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(sheetCtx).viewInsets.bottom,
      ),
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
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: context.nc.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 22),
              Row(
                children: [
                  Container(
                    width: 46,
                    height: 46,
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
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: context.nc.textMuted,
                          letterSpacing: 0.8,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        categoryName,
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: context.nc.textPrimary,
                          letterSpacing: -0.5,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 28),
              Text(
                'Monthly limit',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: context.nc.textSecondary,
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: controller,
                autofocus: true,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: context.nc.textPrimary,
                  letterSpacing: -0.3,
                ),
                decoration: InputDecoration(
                  hintText: '0',
                  prefixText: '\$ ',
                  prefixStyle: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: context.nc.textMuted,
                  ),
                  filled: true,
                  fillColor: context.nc.muted,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide(color: color, width: 1.5),
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 16,
                  ),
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
                        ref
                            .read(budgetsProvider.notifier)
                            .update(existing.categoryId, amount);
                      } else {
                        ref
                            .read(budgetsProvider.notifier)
                            .create(categoryId, categoryName, amount);
                      }
                      Navigator.pop(sheetCtx);
                    }
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: NafiaColors.brand,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    elevation: 0,
                  ),
                  child: Text(
                    isEdit ? 'Save Changes' : 'Set Budget',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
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

Future<void> _showCategoryPicker(BuildContext context, WidgetRef ref) async {
  // Racing app startup: categoriesConfigProvider's initial load (cache read,
  // falling back to a network fetch when there's no cache yet) is still
  // async on the very first tap here, and an empty-because-not-loaded-yet
  // list looks identical to a genuinely-empty one below — without this,
  // that read the "every category already has a budget" message when
  // really nothing has loaded at all. Awaiting is a no-op once the load has
  // already settled, so this costs nothing on every subsequent open.
  if (ref.read(categoriesConfigProvider).isLoading) {
    await ref.read(categoriesConfigProvider.notifier).ensureLoaded();
    if (!context.mounted) return;
  }

  final allCategories = ref.read(categoriesProvider);
  final budgetedIds = ref
      .read(budgetsProvider)
      .overview
      .budgets
      .map((b) => b.categoryId)
      .toSet();
  final available =
      allCategories.where((c) => !budgetedIds.contains(c.id)).toList()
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
    backgroundColor: context.nc.surface,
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
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: context.nc.border,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 20),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 24),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Choose a category',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: context.nc.textPrimary,
                  letterSpacing: -0.5,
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
                    _showBudgetSheet(
                      context,
                      ref,
                      categoryId: cat.id,
                      categoryName: cat.name,
                    );
                  },
                  leading: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(icon, color: color, size: 18),
                  ),
                  title: Text(
                    cat.name,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: context.nc.textPrimary,
                    ),
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    ),
  );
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
        color: context.nc.surface,
        borderRadius: BorderRadius.circular(16),
        boxShadow: NafiaShadows.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: context.nc.textMuted,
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
