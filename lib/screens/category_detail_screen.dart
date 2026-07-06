import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../config/theme.dart';
import '../models/budget.dart';
import '../models/transaction.dart';
import '../providers/budgets_provider.dart';
import '../services/api_service.dart';
import '../widgets/budget_card.dart';
import '../widgets/category_detail/category_detail_widgets.dart';
import '../widgets/confirmation_sheet.dart';

class CategoryDetailScreen extends ConsumerStatefulWidget {
  final SpendingBudgetItem item;

  const CategoryDetailScreen({super.key, required this.item});

  @override
  ConsumerState<CategoryDetailScreen> createState() =>
      _CategoryDetailScreenState();
}

class _CategoryDetailScreenState extends ConsumerState<CategoryDetailScreen> {
  List<Transaction>? _transactions;
  bool _loadingTxs = true;
  String? _txError;

  @override
  void initState() {
    super.initState();
    _loadTransactions();
  }

  Future<void> _loadTransactions() async {
    try {
      final txs = await ApiService.fetchCategoryTransactions(
        widget.item.categoryId,
      );
      if (mounted) {
        setState(() {
          _transactions = txs;
          _loadingTxs = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _txError = e.toString();
          _loadingTxs = false;
        });
      }
    }
  }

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
      backgroundColor: NafiaColors.surface,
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
                      color: NafiaColors.border,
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
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: NafiaColors.textMuted,
                            letterSpacing: 0.8,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          widget.item.categoryName,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: NafiaColors.textPrimary,
                            letterSpacing: -0.5,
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
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: NafiaColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: controller,
                  autofocus: true,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: NafiaColors.textPrimary,
                    letterSpacing: -0.3,
                  ),
                  decoration: InputDecoration(
                    hintText: '0',
                    prefixText: '\$ ',
                    prefixStyle: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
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

  @override
  Widget build(BuildContext context) {
    final color = budgetCategoryColor(widget.item.categoryId);
    final icon = budgetCategoryIcon(widget.item.categoryId);
    final spent = widget.item.totalSpent;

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

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: NafiaColors.scaffold,
        body: CustomScrollView(
          slivers: [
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
                  onRemoveBudget: () {
                    showConfirmationSheet(
                      context,
                      title: 'Remove Budget',
                      body:
                          'This will remove the budget from this month onwards.',
                      confirmLabel: 'Remove',
                      destructive: true,
                    ).then((confirmed) {
                      if (confirmed == true && currentBudget != null) {
                        ref
                            .read(budgetsProvider.notifier)
                            .delete(currentBudget.categoryId);
                      }
                    });
                  },
                ),
              ),
            ),

            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 28, 20, 10),
                child: Row(
                  children: [
                    const Text(
                      'TRANSACTIONS',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: NafiaColors.textMuted,
                        letterSpacing: 1.1,
                      ),
                    ),
                    if (_transactions != null && _transactions!.isNotEmpty) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: NafiaColors.surfaceElevated,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          '${_transactions!.length}',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: NafiaColors.textMuted,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),

            if (_loadingTxs)
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.symmetric(vertical: 40),
                  child: Center(child: CircularProgressIndicator()),
                ),
              )
            else if (_txError != null)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 40),
                  child: CategoryEmptyBox(
                    icon: Icons.wifi_off_rounded,
                    message: 'Could not load transactions',
                  ),
                ),
              )
            else if (_transactions!.isEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 40),
                  child: CategoryEmptyBox(
                    icon: Icons.receipt_long_outlined,
                    message: 'No transactions yet',
                  ),
                ),
              )
            else
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 120),
                  child: Container(
                    decoration: BoxDecoration(
                      color: NafiaColors.surface,
                      borderRadius: BorderRadius.circular(18),
                      boxShadow: NafiaShadows.card,
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(18),
                      child: Column(
                        children: [
                          for (int i = 0; i < _transactions!.length; i++) ...[
                            CategoryTransactionRow(tx: _transactions![i]),
                            if (i < _transactions!.length - 1)
                              const Divider(
                                height: 1,
                                thickness: 1,
                                indent: 64,
                                color: NafiaColors.borderLight,
                              ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
