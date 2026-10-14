import '../models/insights_query.dart';
import '../utils/currency_format.dart';
import 'package:flutter/material.dart';
import '../widgets/goals/set_aside_cards.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../config/theme.dart';
import '../models/budget.dart';
import '../providers/auth_provider.dart';
import '../providers/subscription_provider.dart';
import '../providers/budget_board_provider.dart';
import '../providers/budgets_provider.dart';
import '../providers/categories_provider.dart';
import '../providers/insights_provider.dart';
import '../screens/category_detail_screen.dart';
import '../widgets/budgets/budget_amount_sheet.dart';
import '../widgets/budgets/budget_summary_card.dart';
import '../providers/goal_plan_provider.dart';
import '../widgets/budgets/budget_row.dart';
import '../widgets/budgets/budget_screen_skeleton.dart';
import '../widgets/categories/category_picker_sheet.dart';
import '../utils/category_color.dart';
import '../widgets/app_empty_state.dart';
import '../widgets/dismissible_info_banner.dart';
import '../widgets/fetch_error.dart';
import '../widgets/floating_add_button.dart';
import '../widgets/insights/month_picker.dart';
import '../widgets/navigation/back_title_header.dart';
import '../widgets/reports/month_pill.dart';
import '../widgets/top_toast.dart';

import '../widgets/glass_card.dart';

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
        if (mounted) _showBudgetPicker(context, ref);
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

    return Scaffold(
      backgroundColor: context.nc.scaffold,
      body: Column(
        children: [
          const BackTitleHeader(title: 'Budgets'),
          Expanded(
            // Skeleton on a month's first load only. A refresh keeps the body —
            // even the empty state — so the pull indicator stays until the
            // fetch is done.
            child:
                budgetsState.isLoading &&
                    budgetsState.overview.budgets.isEmpty &&
                    !budgetsState.loaded
                ? const BudgetScreenSkeleton()
                : budgetsState.error != null &&
                      budgetsState.overview.budgets.isEmpty
                ? Center(
                    child: FetchErrorState(
                      onRetry: () => ref
                          .read(budgetsProvider.notifier)
                          .fetch(
                            year: selectedMonth.year,
                            month: selectedMonth.month,
                          ),
                    ),
                  )
                : _BudgetBody(selectedMonth: selectedMonth, board: board),
          ),
        ],
      ),
    );
  }
}

// ── Body ─────────────────────────────────────────────────────────────────────

class _BudgetBody extends ConsumerWidget {
  final DateTime selectedMonth;
  final BudgetBoard board;

  const _BudgetBody({required this.selectedMonth, required this.board});

  Future<void> _refresh(WidgetRef ref) async {
    await ref
        .read(budgetsProvider.notifier)
        .fetch(year: selectedMonth.year, month: selectedMonth.month);
    ref.invalidate(
      spendingBreakdownProvider(InsightsQuery(month: selectedMonth)),
    );
    ref.invalidate(spendingSeriesProvider(selectedMonth));
    ref.invalidate(dailySpendingProvider(selectedMonth));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Every money figure on this screen is reported by the API in the user's
    // reporting currency (spend is converted server-side; the limit is entered
    // in it) — format with that, not the USD default.
    final currencyCode = ref.watch(primaryCurrencyProvider);
    final setAside = ref
        .watch(setAsideProvider(SetAsideMonth.of(selectedMonth)))
        .value;

    final isEmpty = board.attention.isEmpty && board.onTrack.isEmpty;

    return Stack(
      children: [
        RefreshIndicator(
          color: NafiaColors.brand,
          onRefresh: () => _refresh(ref),
          // A CustomScrollView rather than a ListView so the empty state can
          // be centred in whatever space the cards above it leave.
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(
                  16,
                  BackTitleHeader.bodyGap,
                  16,
                  0,
                ),
                sliver: SliverList(
                  delegate: SliverChildListDelegate([
                    Align(
                      alignment: Alignment.centerLeft,
                      child: MonthPill(
                        month: selectedMonth,
                        onTap: () => showMonthPicker(
                          context,
                          ref,
                          selectedMonth,
                          provider: selectedBudgetMonthProvider,
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    if (isEmpty)
                      // No budgets yet: still say what is safe to spend once goals and
                      // debts have what they are due this month.
                      SetAsideSection(
                        month: selectedMonth,
                        builder: (s) => s.planned <= 0
                            ? const SizedBox.shrink()
                            : Padding(
                                padding: const EdgeInsets.only(bottom: 16),
                                child: SafeToSpendCard(setAside: s),
                              ),
                      )
                    else ...[
                      BudgetSummaryCard(
                        month: selectedMonth,
                        totalBudgeted: board.totalBudgeted,
                        totalSpent: board.totalSpent,
                        pace: board.pace,
                        currencyCode: currencyCode,
                        spentIncomplete: board.incomplete,
                        setAside: setAside,
                      ),
                      const SizedBox(height: 20),
                    ],
                    const DismissibleInfoBanner(
                      storageKey: 'budgets_recurring_explainer',
                      message:
                          'Budgets follow the calendar month and carry forward until you change them.',
                      // The list already applies 16px horizontal padding to
                      // every card in this list — DismissibleInfoBanner's own
                      // default margin (20px) is sized for screens like Goals
                      // that give it zero outer padding, so left as default here
                      // it would compound to 36px, visibly wider gutters than
                      // every other card on this screen.
                      margin: EdgeInsets.only(bottom: 16),
                    ),
                    if (board.attention.isNotEmpty) ...[
                      _SectionLabel(
                        'NEEDS ATTENTION (${board.attention.length})',
                      ),
                      const SizedBox(height: 10),
                      _RowGroupCard(
                        children: [
                          for (final entry in board.attention)
                            _entryRow(context, ref, entry, currencyCode),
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
                            _entryRow(context, ref, entry, currencyCode),
                        ],
                      ),
                    ],
                  ]),
                ),
              ),
              // The app's standard AppEmptyState, no CTA button — the floating
              // "+" below already opens the budget picker. Centred in the
              // remaining space, clear of the "+".
              if (isEmpty)
                const SliverFillRemaining(
                  hasScrollBody: false,
                  child: Padding(
                    padding: EdgeInsets.only(bottom: 110),
                    child: Center(
                      child: AppEmptyState(
                        icon: Icons.pie_chart_outline_rounded,
                        title: 'No budgets yet',
                        message:
                            'Tap + to set a monthly limit for a category\nand keep an eye on your spending.',
                      ),
                    ),
                  ),
                )
              else
                const SliverToBoxAdapter(child: SizedBox(height: 110)),
            ],
          ),
        ),
        Positioned(
          bottom: MediaQuery.paddingOf(context).bottom + 16,
          right: 16,
          child: FloatingAddButton(
            enabled: !ref.watch(isReadOnlyProvider),
            onTap: () => _showBudgetPicker(context, ref),
          ),
        ),
      ],
    );
  }

  /// One budget row: a category with its subcategory budgets inside it, or a
  /// subcategory budget standing on its own (its category has none).
  Widget _entryRow(
    BuildContext context,
    WidgetRef ref,
    BudgetBoardEntry entry,
    String currencyCode,
  ) {
    final readOnly = ref.watch(isReadOnlyProvider);
    if (entry.isSubcategory) {
      return BudgetRow(
        key: ValueKey('budget-sub-${entry.subcategoryId}'),
        category: entry.category,
        title: entry.title,
        subtitle: 'Subcategory · in ${entry.category.name}',
        spent: entry.spent,
        limit: entry.limit,
        status: entry.status,
        pace: board.pace,
        currencyCode: currencyCode,
        spentIncomplete: entry.spentIncomplete,
        onTap: () => _openSubcategoryEditSheet(context, ref, entry),
        onLongPress: () => _openSubcategoryEditSheet(context, ref, entry),
      );
    }
    final color = parseCategoryColor(entry.category.color, NafiaColors.brand);
    final budgetedSubs = entry.children.map((c) => c.subcategoryId).toSet();
    final canAddSub =
        !readOnly &&
        ref
            .watch(categoriesConfigProvider)
            .subcategoriesIn(entry.category.id)
            .any((s) => !budgetedSubs.contains(s.id));
    return BudgetRow(
      key: ValueKey('budget-${entry.category.id}'),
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
      onAddSubcategory: canAddSub
          ? () => _showBudgetPicker(
              context,
              ref,
              expandCategoryId: entry.category.id,
            )
          : null,
      children: [
        for (final child in entry.children)
          BudgetSubRow(
            key: ValueKey('budget-sub-${child.subcategoryId}'),
            name: child.title,
            color: color,
            spent: child.spent,
            limit: child.limit,
            status: child.status,
            currencyCode: currencyCode,
            spentIncomplete: child.spentIncomplete,
            onTap: () => _openSubcategoryEditSheet(context, ref, child),
          ),
      ],
    );
  }

  void _openSubcategoryEditSheet(
    BuildContext context,
    WidgetRef ref,
    BudgetBoardEntry entry,
  ) {
    final subId = entry.subcategoryId!;
    showBudgetAmountSheet(
      context,
      category: entry.category,
      subcategoryName: entry.title,
      existing: Budget(
        id: entry.budgetId,
        categoryId: entry.category.id,
        categoryName: entry.category.name,
        monthlyLimit: entry.limit,
      ),
      currencyCode: ref.read(primaryCurrencyProvider),
      onSubmit: (amount) =>
          ref.read(budgetsProvider.notifier).updateSubcategory(subId, amount),
      onRemove: () =>
          ref.read(budgetsProvider.notifier).deleteSubcategory(subId),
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

  void _openEditSheet(
    BuildContext context,
    WidgetRef ref,
    BudgetBoardEntry entry,
  ) {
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
      onRemove: () =>
          ref.read(budgetsProvider.notifier).delete(entry.category.id),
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
      decoration: glassSurfaceDecoration(context, radius: 20),
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            children[i],
            if (i < children.length - 1)
              Divider(
                height: 1,
                indent: 68,
                endIndent: 16,
                color: context.nc.borderLight,
              ),
          ],
        ],
      ),
    );
  }
}

// ── Budget picker (FAB / auto-open / "Budget a subcategory") ─────────────────

/// "What do you want to budget?" — a whole category, or one subcategory
/// inside it (open a category to see them). What already has a budget is
/// greyed out; unbudgeted spend is shown, most spent first.
Future<void> _showBudgetPicker(
  BuildContext context,
  WidgetRef ref, {
  String? expandCategoryId,
}) async {
  // Racing app startup: categoriesConfigProvider's initial load (cache read,
  // falling back to a network fetch when there's no cache yet) is still
  // async on the very first tap here, and an empty-because-not-loaded-yet
  // list looks identical to a genuinely-empty one. Awaiting is a no-op once
  // the load has already settled.
  if (ref.read(categoriesConfigProvider).isLoading) {
    await ref.read(categoriesConfigProvider.notifier).ensureLoaded();
    if (!context.mounted) return;
  }

  final overview = ref.read(budgetsProvider).overview;
  final budgetedCategories = {
    for (final b in overview.budgets) b.categoryId: b.monthlyLimit,
  };
  final budgetedSubs = {
    for (final s in overview.subcategoryBudgets)
      if (s.subcategoryId != null) s.subcategoryId!: s.monthlyLimit,
  };
  final board = ref.read(budgetBoardProvider);
  // Spend for every category that has some but no budget yet — surfaced
  // where you would act on it.
  final spentById = {for (final e in board.unbudgeted) e.category.id: e.spent};
  final currFmt = currencyFormatFor(
    ref.read(primaryCurrencyProvider),
    decimalDigits: 0,
  );
  final order = spentById.keys.toList()
    ..sort((a, b) => spentById[b]!.compareTo(spentById[a]!));

  final config = ref.read(categoriesConfigProvider);
  final everythingBudgeted =
      config.categories.every((c) => budgetedCategories.containsKey(c.id)) &&
      config.subcategories.every((s) => budgetedSubs.containsKey(s.id));
  if (everythingBudgeted) {
    showTopToast(context, message: 'All categories already have a budget.');
    return;
  }

  final choice = await showFilingPickerSheet(
    context,
    title: 'What do you want to budget?',
    subtitle: 'A category, or open one to budget a subcategory.',
    allowCreate: false,
    categoryOrder: order,
    initiallyExpanded: expandCategoryId,
    isDisabled: (categoryId, subId) => subId == null
        ? budgetedCategories.containsKey(categoryId)
        : budgetedSubs.containsKey(subId),
    noteFor: (categoryId, subId) {
      if (subId != null) {
        final limit = budgetedSubs[subId];
        return limit == null
            ? null
            : 'Budgeted \u00b7 ${currFmt.format(limit)}';
      }
      final limit = budgetedCategories[categoryId];
      if (limit != null) return 'Budgeted \u00b7 ${currFmt.format(limit)}';
      final spent = spentById[categoryId];
      return spent == null ? null : '${currFmt.format(spent)} spent this month';
    },
  );
  if (choice == null || !context.mounted) return;

  final cat = choice.category;
  final sub = choice.subcategory;
  if (sub == null) {
    showBudgetAmountSheet(
      context,
      category: cat,
      series: board.seriesByCategory[cat.id],
      currencyCode: ref.read(primaryCurrencyProvider),
      onSubmit: (amount) =>
          ref.read(budgetsProvider.notifier).create(cat.id, cat.name, amount),
    );
  } else {
    showBudgetAmountSheet(
      context,
      category: cat,
      subcategoryName: sub.name,
      currencyCode: ref.read(primaryCurrencyProvider),
      onSubmit: (amount) =>
          ref.read(budgetsProvider.notifier).createSubcategory(sub.id, amount),
    );
  }
}
