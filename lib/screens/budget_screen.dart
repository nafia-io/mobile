import '../utils/currency_format.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../config/theme.dart';
import '../models/budget.dart';
import '../providers/auth_provider.dart';
import '../providers/budget_board_provider.dart';
import '../providers/budgets_provider.dart';
import '../providers/categories_provider.dart';
import '../providers/insights_provider.dart';
import '../screens/category_detail_screen.dart';
import '../widgets/budgets/budget_amount_sheet.dart';
import '../widgets/budgets/budget_month_header.dart';
import '../widgets/budgets/budget_row.dart';
import '../widgets/budgets/budget_screen_skeleton.dart';
import '../widgets/categories/category_chip.dart';
import '../widgets/dismissible_info_banner.dart';
import '../widgets/fetch_error.dart';
import '../widgets/floating_add_button.dart';
import '../widgets/insights/month_picker.dart';
import '../widgets/top_toast.dart';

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
        showTopToast(context, message: next.error!);
      }
    });

    final budgetsState = ref.watch(budgetsProvider);
    final board = ref.watch(budgetBoardProvider);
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
          ? const BudgetScreenSkeleton()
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
              board: board,
            ),
    );
  }
}

// ── Body ─────────────────────────────────────────────────────────────────────

class _BudgetBody extends ConsumerWidget {
  final DateTime selectedMonth;
  final String monthLabel;
  final BudgetBoard board;

  const _BudgetBody({
    required this.selectedMonth,
    required this.monthLabel,
    required this.board,
  });

  Future<void> _refresh(WidgetRef ref) async {
    await ref
        .read(budgetsProvider.notifier)
        .fetch(year: selectedMonth.year, month: selectedMonth.month);
    ref.invalidate(spendingBreakdownProvider(selectedMonth));
    ref.invalidate(spendingSeriesProvider(selectedMonth));
    ref.invalidate(dailySpendingProvider(selectedMonth));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Every money figure on this screen is reported by the API in the user's
    // reporting currency (spend is converted server-side; the limit is entered
    // in it) — format with that, not the USD default.
    final currencyCode = ref.watch(primaryCurrencyProvider);
    final dailyAsync = ref.watch(dailySpendingProvider(selectedMonth));
    final cumulativeSpend = dailyAsync.maybeWhen(
      data: (d) => d.cumulativeByDay(board.pace.daysInMonth),
      orElse: () => null,
    );

    final isEmpty = board.attention.isEmpty && board.onTrack.isEmpty;

    return Stack(
      children: [
        RefreshIndicator(
          color: NafiaColors.brand,
          onRefresh: () => _refresh(ref),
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
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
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
              BudgetMonthHeader(
                totalBudgeted: board.totalBudgeted,
                totalSpent: board.totalSpent,
                pace: board.pace,
                cumulativeSpend: cumulativeSpend,
                currencyCode: currencyCode,
                spentIncomplete: board.incomplete,
              ),
              const SizedBox(height: 16),
              const DismissibleInfoBanner(
                storageKey: 'budgets_recurring_explainer',
                message:
                    'Budgets follow the calendar month and carry forward until you change them.',
                // The ListView already applies 16px horizontal padding to
                // every card in this list — DismissibleInfoBanner's own
                // default margin (20px) is sized for screens like Goals
                // that give it zero outer padding, so left as default here
                // it would compound to 36px, visibly wider gutters than
                // every other card on this screen.
                margin: EdgeInsets.only(bottom: 16),
              ),
              if (board.attention.isNotEmpty) ...[
                _SectionLabel('NEEDS ATTENTION (${board.attention.length})'),
                const SizedBox(height: 10),
                _RowGroupCard(
                  children: [
                    for (final entry in board.attention)
                      BudgetRow(
                        category: entry.category,
                        spent: entry.spent,
                        limit: entry.limit,
                        status: entry.status,
                        pace: board.pace,
                        series: entry.series,
                        currencyCode: currencyCode,
                        spentIncomplete: entry.spentIncomplete,
                        onTap: () => _openDetail(context, entry),
                        onLongPress: () => _openEditSheet(context, ref, entry),
                      ),
                  ],
                ),
                const SizedBox(height: 20),
              ],
              if (board.onTrack.isNotEmpty) ...[
                _SectionLabel('ON TRACK (${board.onTrack.length})'),
                const SizedBox(height: 10),
                _RowGroupCard(
                  children: [
                    for (final entry in board.onTrack)
                      BudgetRow(
                        category: entry.category,
                        spent: entry.spent,
                        limit: entry.limit,
                        status: entry.status,
                        pace: board.pace,
                        series: entry.series,
                        currencyCode: currencyCode,
                        spentIncomplete: entry.spentIncomplete,
                        onTap: () => _openDetail(context, entry),
                        onLongPress: () => _openEditSheet(context, ref, entry),
                      ),
                  ],
                ),
              ],
              if (isEmpty) _EmptyState(onTap: () => _showCategoryPicker(context, ref)),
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

  void _openDetail(BuildContext context, BudgetBoardEntry entry) {
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(
        builder: (_) => CategoryDetailScreen(
          item: SpendingBudgetItem(
            categoryId: entry.category.id,
            categoryName: entry.category.name,
            totalSpent: entry.spent,
            budget: Budget(
              id: entry.budgetId,
              categoryId: entry.category.id,
              categoryName: entry.category.name,
              monthlyLimit: entry.limit,
            ),
          ),
        ),
      ),
    );
  }

  void _openEditSheet(BuildContext context, WidgetRef ref, BudgetBoardEntry entry) {
    final series = board.seriesByCategory[entry.category.id] ?? entry.series;
    showBudgetAmountSheet(
      context,
      category: entry.category,
      existing: Budget(
        id: entry.budgetId,
        categoryId: entry.category.id,
        categoryName: entry.category.name,
        monthlyLimit: entry.limit,
      ),
      series: series,
      currencyCode: ref.read(primaryCurrencyProvider),
      onSubmit: (amount) =>
          ref.read(budgetsProvider.notifier).update(entry.category.id, amount),
      onRemove: () => ref.read(budgetsProvider.notifier).delete(entry.category.id),
    );
  }
}

// ── Section label & grouped card ─────────────────────────────────────────────

class _SectionLabel extends StatelessWidget {
  final String text;

  const _SectionLabel(this.text);

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: TextStyle(
      fontSize: 11,
      fontWeight: FontWeight.w700,
      color: context.nc.textMuted,
      letterSpacing: 1.0,
    ),
  );
}

/// One continuous rounded card with hairline dividers between rows, matching
/// the Settings/Categories/Goals grouped-list treatment.
class _RowGroupCard extends StatelessWidget {
  final List<Widget> children;

  const _RowGroupCard({required this.children});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: context.nc.surface,
        borderRadius: BorderRadius.circular(20),
        boxShadow: NafiaShadows.card,
      ),
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            children[i],
            if (i < children.length - 1)
              Divider(height: 1, indent: 68, endIndent: 16, color: context.nc.borderLight),
          ],
        ],
      ),
    );
  }
}

// ── Empty state ────────────────────────────────────────────────────────────

class _EmptyState extends StatelessWidget {
  final VoidCallback onTap;

  const _EmptyState({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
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
              child: const Icon(Icons.add_rounded, size: 26, color: NafiaColors.brand),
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
              style: TextStyle(fontSize: 13, color: context.nc.textMuted, height: 1.5),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Category picker (FAB / auto-open) ────────────────────────────────────────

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
  final board = ref.read(budgetBoardProvider);
  // Spend for every category that has some but no budget yet — the same
  // data an earlier "Unbudgeted spending" section on the screen itself
  // used to show. Surfacing it here instead means the one place you'd act
  // on it (setting a budget) is also the one place you see it.
  final spentById = {for (final e in board.unbudgeted) e.category.id: e.spent};
  final currFmt =
      currencyFormatFor(ref.read(primaryCurrencyProvider), decimalDigits: 0);
  final available =
      allCategories.where((c) => !budgetedIds.contains(c.id)).toList()..sort((a, b) {
        final bySpend = (spentById[b.id] ?? 0).compareTo(spentById[a.id] ?? 0);
        return bySpend != 0 ? bySpend : a.name.compareTo(b.name);
      });

  if (available.isEmpty) {
    if (!context.mounted) return;
    showTopToast(context, message: 'All categories already have a budget.');
    return;
  }

  if (!context.mounted) return;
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
            padding: const EdgeInsets.symmetric(horizontal: 24),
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
                final spent = spentById[cat.id];
                return ListTile(
                  onTap: () {
                    Navigator.pop(sheetCtx);
                    showBudgetAmountSheet(
                      context,
                      category: cat,
                      series: board.seriesByCategory[cat.id],
                      currencyCode: ref.read(primaryCurrencyProvider),
                      onSubmit: (amount) => ref
                          .read(budgetsProvider.notifier)
                          .create(cat.id, cat.name, amount),
                    );
                  },
                  leading: CategoryIconAvatar(category: cat, size: 40),
                  title: Text(
                    cat.name,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: context.nc.textPrimary,
                    ),
                  ),
                  trailing: spent == null
                      ? null
                      : Text(
                          '${currFmt.format(spent)} spent',
                          style: GoogleFonts.dmMono(
                            fontSize: 12,
                            color: context.nc.textSecondary,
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
