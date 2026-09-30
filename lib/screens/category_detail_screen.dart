import '../utils/currency_format.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../utils/calendar_date.dart';
import '../config/theme.dart';
import '../models/budget.dart';
import '../models/spending_series.dart';
import '../models/transaction.dart';
import '../providers/auth_provider.dart';
import '../providers/budgets_provider.dart';
import '../providers/categories_provider.dart';
import '../providers/category_transactions_provider.dart';
import '../providers/insights_provider.dart';
import '../utils/category_color.dart';
import '../utils/category_icons.dart';
import '../utils/category_lookup.dart';
import '../widgets/budgets/budget_amount_sheet.dart';
import '../widgets/budgets/budget_history_chart.dart';
import '../widgets/budgets/budget_options_sheet.dart';
import '../widgets/confirmation_sheet.dart';
import '../widgets/empty_state_placeholder.dart';
import '../widgets/top_toast.dart';
import '../widgets/transaction_detail_sheet.dart';
import '../widgets/transaction_skeletons.dart';
import '../widgets/wallet_transaction_card.dart';
import '../widgets/category_detail/category_detail_widgets.dart';

import '../widgets/glass_card.dart';

class CategoryDetailScreen extends ConsumerStatefulWidget {
  final SpendingBudgetItem item;

  const CategoryDetailScreen({super.key, required this.item});

  @override
  ConsumerState<CategoryDetailScreen> createState() =>
      _CategoryDetailScreenState();
}

class _CategoryDetailScreenState extends ConsumerState<CategoryDetailScreen> {
  static String _dateLabel(DateTime date) => relativeDayLabel(date, (d) {
    final pattern = d.year == DateTime.now().year
        ? 'EEEE, MMMM d'
        : 'EEEE, MMMM d, yyyy';
    return DateFormat(pattern).format(d);
  });

  /// Builds the flat list of items (date-header strings + transactions) for the sliver.
  List<Object> _buildItems(List<Transaction> transactions, bool isLoadingMore) {
    final items = <Object>[];
    String? lastLabel;
    for (final tx in transactions) {
      final label = _dateLabel(tx.date);
      if (label != lastLabel) {
        items.add(label);
        lastLabel = label;
      }
      items.add(tx);
    }
    if (isLoadingMore) {
      for (var i = 0; i < 3; i++) items.add(_SkeletonSentinel(i));
    }
    return items;
  }

  @override
  Widget build(BuildContext context) {
    final category = resolveBudgetCategory(
      ref.watch(categoriesProvider),
      widget.item.categoryId,
      widget.item.categoryName,
    );
    final color = parseCategoryColor(category.color, NafiaColors.brand);
    final icon = iconForSlug(category.icon);

    // Re-derive the live spent figure rather than trusting the snapshot handed
    // to the constructor: a category change from a transaction's detail sheet
    // moves money in or out of this bucket while this screen is still open.
    // `budgetsProvider` is already scoped to the current month
    // (`BudgetRepository.spendingByCategoryPerCurrency`) — reach for that, never
    // the old all-time `GET /api/spending` endpoint (since removed), which summed every
    // transaction ever synced for the category regardless of month and would
    // render as a lifetime total mislabelled as "this month". A category absent
    // from a loaded budgets response means nothing was spent in it this month
    // (the last transaction was moved away) — fall back to the snapshot only
    // while budgets are still loading / errored.
    final budgetsState = ref.watch(budgetsProvider);
    final budgetWithSpending = budgetsState.overview.budgets
        .where((b) => b.categoryId == widget.item.categoryId)
        .firstOrNull;
    final spent = budgetWithSpending != null
        ? budgetWithSpending.spent
        : (budgetsState.isLoading || budgetsState.error != null
              ? widget.item.totalSpent
              : 0.0);
    // Spend is converted into the reporting currency server-side; the limit is
    // entered in it — format both with it, not the USD default.
    final currencyCode = ref.watch(primaryCurrencyProvider);
    final currFmt = currencyFormatFor(currencyCode, decimalDigits: 0);
    final txState = ref.watch(
      categoryTransactionsProvider(widget.item.categoryId),
    );
    final selectedMonth = ref.watch(selectedBudgetMonthProvider);
    final seriesAsync = ref.watch(spendingSeriesProvider(selectedMonth));

    ref.listen<BudgetsState>(budgetsProvider, (prev, next) {
      if (next.error != null && next.error != prev?.error) {
        showTopToast(context, message: next.error!);
      }
      // When budgets refresh (e.g. `refreshAfterDataChange` after a category
      // change from a transaction's detail sheet), the set of transactions in
      // this category may have changed too — reload the list in place. The
      // header and budget figures above already re-derive from `budgetsProvider`.
      if (prev != null && !next.isLoading && next.error == null) {
        ref
            .read(categoryTransactionsProvider(widget.item.categoryId).notifier)
            .refresh();
      }
    });

    final currentBudget = budgetWithSpending?.toBudget();

    final hasBudget = currentBudget != null;
    final total = currentBudget?.monthlyLimit ?? 0.0;
    final progress = hasBudget && total > 0
        ? (spent / total).clamp(0.0, 1.0)
        : 0.0;
    final overBudget = hasBudget && spent > total;

    final series = seriesAsync.maybeWhen(
      data: (s) => s.forCategory(widget.item.categoryId),
      orElse: () => null,
    );
    final history = seriesAsync.maybeWhen(
      data: (s) => s.months,
      orElse: () => const <MonthKey>[],
    );

    final lightColor = HSLColor.fromColor(color)
        .withLightness(
          (HSLColor.fromColor(color).lightness + 0.1).clamp(0.0, 1.0),
        )
        .toColor();

    final items = txState.isLoading
        ? <Object>[]
        : _buildItems(txState.transactions, txState.isLoadingMore);

    void openAmountSheet({Budget? existing}) {
      showBudgetAmountSheet(
        context,
        category: category,
        existing: existing,
        series: series,
        currencyCode: currencyCode,
        onSubmit: (amount) {
          if (existing != null) {
            ref
                .read(budgetsProvider.notifier)
                .update(existing.categoryId, amount);
          } else {
            ref
                .read(budgetsProvider.notifier)
                .create(
                  widget.item.categoryId,
                  widget.item.categoryName,
                  amount,
                );
          }
        },
        // No onRemove here — this screen's "..." menu (showBudgetOptionsSheet)
        // already has its own Remove Budget action, so the sheet's built-in
        // one would just be a second, redundant way to do the same thing.
      );
    }

    Future<void> openBudgetOptions(Budget existing) async {
      final action = await showBudgetOptionsSheet(context);
      if (!context.mounted || action == null) return;
      switch (action) {
        case BudgetMenuAction.edit:
          openAmountSheet(existing: existing);
        case BudgetMenuAction.delete:
          final confirmed = await showConfirmationSheet(
            context,
            title: 'Remove Budget',
            body: 'This will remove the budget from this month onwards.',
            confirmLabel: 'Remove',
            destructive: true,
          );
          if (confirmed == true) {
            ref.read(budgetsProvider.notifier).delete(existing.categoryId);
          }
      }
    }

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: context.nc.scaffold,
        body: NotificationListener<ScrollNotification>(
          onNotification: (n) {
            if (n is ScrollEndNotification &&
                n.metrics.pixels >= n.metrics.maxScrollExtent - 200) {
              ref
                  .read(
                    categoryTransactionsProvider(
                      widget.item.categoryId,
                    ).notifier,
                  )
                  .loadMore();
            }
            return false;
          },
          child: CustomScrollView(
            slivers: [
              // ── Collapsible header ──────────────────────────────────────
              SliverAppBar(
                expandedHeight: 220,
                pinned: true,
                stretch: true,
                backgroundColor: color,
                surfaceTintColor: Colors.transparent,
                elevation: 0,
                leading: Padding(
                  padding: const EdgeInsets.only(left: 4),
                  child: IconButton(
                    icon: const Icon(
                      Icons.arrow_back_ios_new_rounded,
                      size: 18,
                      color: Colors.white,
                    ),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ),
                actions: [
                  if (hasBudget)
                    Padding(
                      padding: const EdgeInsets.only(right: 4),
                      child: IconButton(
                        icon: const Icon(
                          Icons.more_vert_rounded,
                          color: Colors.white,
                        ),
                        onPressed: () => openBudgetOptions(currentBudget),
                      ),
                    ),
                ],
                title: Text(
                  category.name,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.3,
                  ),
                ),
                flexibleSpace: FlexibleSpaceBar(
                  background: Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [lightColor, color],
                      ),
                    ),
                    child: SafeArea(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const SizedBox(height: 32),
                          Container(
                            width: 68,
                            height: 68,
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.18),
                              borderRadius: BorderRadius.circular(22),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.25),
                                width: 1.5,
                              ),
                            ),
                            child: Icon(icon, color: Colors.white, size: 32),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            currFmt.format(spent),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 28,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -1.0,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'spent this month',
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.72),
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),

              // ── Budget card ─────────────────────────────────────────────
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
                  child: BudgetCard(
                    hasBudget: hasBudget,
                    budget: currentBudget,
                    spent: spent,
                    total: total,
                    progress: progress,
                    overBudget: overBudget,
                    color: color,
                    currencyCode: currencyCode,
                    onSetBudget: () => openAmountSheet(),
                    onEditBudget: () =>
                        openAmountSheet(existing: currentBudget),
                  ),
                ),
              ),

              // ── Multi-month history chart ────────────────────────────────
              if (series != null && series.byMonth.length > 1)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
                    child: Container(
                      padding: const EdgeInsets.all(16),
                      decoration: glassSurfaceDecoration(context, radius: 18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'SPEND HISTORY',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: context.nc.textMuted,
                              letterSpacing: 1.0,
                            ),
                          ),
                          const SizedBox(height: 12),
                          BudgetHistoryChart(
                            byMonth: series.byMonth,
                            months: history,
                            limit: total,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

              // ── Transactions section header ──────────────────────────────
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 28, 20, 10),
                  child: Row(
                    children: [
                      Text(
                        'TRANSACTIONS',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: context.nc.textMuted,
                          letterSpacing: 1.1,
                        ),
                      ),
                      if (!txState.isLoading &&
                          txState.transactions.isNotEmpty) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: context.nc.muted,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            '${txState.transactions.length}${txState.hasMore ? '+' : ''}',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: context.nc.textMuted,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),

              // ── Initial skeleton ────────────────────────────────────────
              if (txState.isLoading)
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 0),
                  sliver: SliverList(
                    delegate: SliverChildBuilderDelegate(
                      (_, i) => Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: i % 4 == 0
                            ? SkeletonDateHeader(wide: i == 0)
                            : const TransactionSkeleton(),
                      ),
                      childCount: 8,
                    ),
                  ),
                )
              // ── Error ────────────────────────────────────────────────────
              // SliverFillRemaining + Center rather than a boxed-in
              // SliverToBoxAdapter — that left the empty/error card pinned
              // right under the TRANSACTIONS label instead of centered in
              // whatever space is actually left below it.
              else if (txState.error != null)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 40),
                    child: Center(
                      child: CategoryEmptyBox(
                        icon: Icons.wifi_off_rounded,
                        message: 'Could not load transactions',
                      ),
                    ),
                  ),
                )
              // ── Empty ────────────────────────────────────────────────────
              // The app's shared standard placeholder (icon circle + title +
              // subtitle — see EmptyStatePlaceholder), not CategoryEmptyBox's
              // bordered card, matching the same shape used for e.g. the
              // Accounts screen's "no accounts connected" state.
              else if (txState.transactions.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 40),
                    child: const Center(
                      child: EmptyStatePlaceholder(
                        icon: Icons.receipt_long_outlined,
                        title: 'No transactions yet',
                        subtitle:
                            'Transactions in this category will show up here.',
                      ),
                    ),
                  ),
                )
              // ── Transaction list ─────────────────────────────────────────
              else
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(
                    20,
                    0,
                    20,
                    MediaQuery.of(context).padding.bottom + 120,
                  ),
                  sliver: SliverList(
                    delegate: SliverChildBuilderDelegate((_, i) {
                      final item = items[i];

                      if (item is String) {
                        return Padding(
                          padding: EdgeInsets.only(
                            top: i == 0 ? 4 : 20,
                            bottom: 10,
                          ),
                          child: Text(
                            item,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: context.nc.textSecondary,
                              letterSpacing: 0.2,
                            ),
                          ),
                        );
                      }

                      if (item is _SkeletonSentinel) {
                        return const Padding(
                          padding: EdgeInsets.only(bottom: 10),
                          child: TransactionSkeleton(),
                        );
                      }

                      final tx = item as Transaction;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: WalletTransactionCard(
                          tx: tx,
                          showCategory: false,
                          // This list includes rows the category's own spent
                          // figure above leaves out — say so on the row.
                          showKind: true,
                          onTap: () => showTransactionDetail(context, tx),
                        ),
                      );
                    }, childCount: items.length),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SkeletonSentinel {
  final int index;
  const _SkeletonSentinel(this.index);
}
