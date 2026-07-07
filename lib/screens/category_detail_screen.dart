import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../config/theme.dart';
import '../models/budget.dart';
import '../models/transaction.dart';
import '../providers/budgets_provider.dart';
import '../providers/category_transactions_provider.dart';
import '../widgets/budget_card.dart';
import '../widgets/confirmation_sheet.dart';
import '../widgets/transaction_detail_sheet.dart';
import '../widgets/transaction_skeletons.dart';
import '../widgets/wallet_transaction_card.dart';
import '../widgets/category_detail/category_detail_widgets.dart';

class CategoryDetailScreen extends ConsumerStatefulWidget {
  final SpendingBudgetItem item;

  const CategoryDetailScreen({super.key, required this.item});

  @override
  ConsumerState<CategoryDetailScreen> createState() =>
      _CategoryDetailScreenState();
}

class _CategoryDetailScreenState extends ConsumerState<CategoryDetailScreen> {
  void _showBudgetSheet(BuildContext context, {Budget? existing}) {
    final color = budgetCategoryColor(widget.item.categoryId);
    final icon = budgetCategoryIcon(widget.item.categoryId);
    final isEdit = existing != null;
    final controller = TextEditingController(
      text: isEdit ? existing.monthlyLimit.toStringAsFixed(0) : '',
    );
    double amount = existing?.monthlyLimit ?? 0.0;

    showModalBottomSheet<void>(
      context: context,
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
                          isEdit ? 'EDIT BUDGET' : 'SET BUDGET',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: context.nc.textMuted,
                            letterSpacing: 0.8,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          widget.item.categoryName,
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
                              .create(
                                widget.item.categoryId,
                                widget.item.categoryName,
                                amount,
                              );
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

  static String _dateLabel(DateTime date) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final d = DateTime(date.year, date.month, date.day);
    final diff = today.difference(d).inDays;
    if (diff == 0) return 'Today';
    if (diff == 1) return 'Yesterday';
    if (date.year == now.year) return DateFormat('EEEE, MMMM d').format(date);
    return DateFormat('EEEE, MMMM d, yyyy').format(date);
  }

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
    final color = budgetCategoryColor(widget.item.categoryId);
    final icon = budgetCategoryIcon(widget.item.categoryId);
    final spent = widget.item.totalSpent;
    final txState =
        ref.watch(categoryTransactionsProvider(widget.item.categoryId));

    ref.listen<BudgetsState>(budgetsProvider, (prev, next) {
      if (next.error != null && next.error != prev?.error) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(next.error!),
          behavior: SnackBarBehavior.floating,
          backgroundColor: Colors.red.shade700,
        ));
      }
    });

    final currentBudget = ref
        .watch(budgetsProvider)
        .budgets
        .where((b) => b.categoryId == widget.item.categoryId)
        .firstOrNull;

    final hasBudget = currentBudget != null;
    final total = currentBudget?.monthlyLimit ?? 0.0;
    final progress = hasBudget && total > 0
        ? (spent / total).clamp(0.0, 1.0)
        : 0.0;
    final overBudget = hasBudget && spent > total;

    final lightColor = HSLColor.fromColor(color)
        .withLightness(
          (HSLColor.fromColor(color).lightness + 0.1).clamp(0.0, 1.0),
        )
        .toColor();

    final items = txState.isLoading
        ? <Object>[]
        : _buildItems(txState.transactions, txState.isLoadingMore);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: context.nc.scaffold,
        body: NotificationListener<ScrollNotification>(
          onNotification: (n) {
            if (n is ScrollEndNotification &&
                n.metrics.pixels >= n.metrics.maxScrollExtent - 200) {
              ref
                  .read(categoryTransactionsProvider(widget.item.categoryId)
                      .notifier)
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
                      padding: const EdgeInsets.only(right: 8),
                      child: IconButton(
                        icon: const Icon(
                          Icons.delete_outline_rounded,
                          color: Colors.white,
                          size: 20,
                        ),
                        onPressed: () {
                          showConfirmationSheet(
                            context,
                            title: 'Remove Budget',
                            body:
                                'This will remove the budget from this month onwards.',
                            confirmLabel: 'Remove',
                            destructive: true,
                          ).then((confirmed) {
                            if (confirmed == true) {
                              ref
                                  .read(budgetsProvider.notifier)
                                  .delete(currentBudget.categoryId);
                            }
                          });
                        },
                      ),
                    ),
                ],
                title: Text(
                  widget.item.categoryName,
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
                            '\$${spent.toStringAsFixed(0)}',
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
                    onSetBudget: () => _showBudgetSheet(context),
                    onEditBudget: () =>
                        _showBudgetSheet(context, existing: currentBudget),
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
              else if (txState.error != null)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 40),
                    child: CategoryEmptyBox(
                      icon: Icons.wifi_off_rounded,
                      message: 'Could not load transactions',
                    ),
                  ),
                )

              // ── Empty ────────────────────────────────────────────────────
              else if (txState.transactions.isEmpty)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 40),
                    child: CategoryEmptyBox(
                      icon: Icons.receipt_long_outlined,
                      message: 'No transactions yet',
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
                    delegate: SliverChildBuilderDelegate(
                      (_, i) {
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
                            onTap: () => showTransactionDetail(context, tx),
                          ),
                        );
                      },
                      childCount: items.length,
                    ),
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
