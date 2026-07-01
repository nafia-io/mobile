import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import '../config/theme.dart';
import '../models/budget.dart';
import '../providers/budgets_provider.dart';
import '../providers/spending_provider.dart';
import '../screens/category_detail_screen.dart';
import '../widgets/budget_summary_card.dart';
import '../widgets/budget_card.dart';

class BudgetScreen extends ConsumerWidget {
  const BudgetScreen({super.key});

  // ── Budget amount bottom sheet ────────────────────────────────────────────

  static const _monthNote = TextStyle(
    fontSize: 12,
    color: NafiaColors.textMuted,
    fontWeight: FontWeight.w500,
    height: 1.4,
  );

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
        // Push the sheet up when the keyboard appears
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
                // Drag handle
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

                // Category identity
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
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: NafiaColors.textMuted,
                            letterSpacing: 0.8,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          categoryName,
                          style: GoogleFonts.fraunces(
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                            color: NafiaColors.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 28),

                // Amount label
                const Text(
                  'Monthly limit',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: NafiaColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 10),

                // Amount field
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

                // Submit button
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () {
                      // Re-read the field value in case onChanged wasn't called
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
                if (isEdit) ...[
                  const SizedBox(height: 12),
                  const Text(
                    'Changes apply from this month onwards. Previous months are unaffected.',
                    textAlign: TextAlign.center,
                    style: _monthNote,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ── Category picker bottom sheet ─────────────────────────────────────────

  void _showCategoryPicker(BuildContext context, WidgetRef ref) {
    final overview = ref.read(spendingOverviewProvider);
    final unbugeted = overview.where((i) => !i.hasBudget).toList();

    if (unbugeted.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('All spending categories already have a budget.'),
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
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: NafiaColors.border,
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
                  style: GoogleFonts.fraunces(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    color: NafiaColors.textPrimary,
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
                itemCount: unbugeted.length,
                itemBuilder: (_, index) {
                  final item = unbugeted[index];
                  final color = budgetCategoryColor(item.categoryId);
                  final icon = budgetCategoryIcon(item.categoryId);
                  return ListTile(
                    onTap: () {
                      Navigator.pop(sheetCtx);
                      _showBudgetSheet(
                        context,
                        ref,
                        categoryId: item.categoryId,
                        categoryName: item.categoryName,
                      );
                    },
                    leading: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(icon, color: color, size: 18),
                    ),
                    title: Text(
                      item.categoryName,
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 15,
                        color: NafiaColors.textPrimary,
                      ),
                    ),
                    subtitle: Text(
                      '\$${item.totalSpent.toStringAsFixed(0)} spent',
                      style: const TextStyle(
                        fontSize: 12,
                        color: NafiaColors.textMuted,
                      ),
                    ),
                    trailing: Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        gradient: NafiaGradients.brand,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(
                        Icons.add_rounded,
                        color: Colors.white,
                        size: 18,
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }

  // ── Tap/long-press action sheet for budgeted cards ───────────────────────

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
              // Drag handle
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

              // Category identity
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

              // Edit action
              _ActionTile(
                icon: Icons.edit_outlined,
                label: 'Adjust Budget',
                subtitle: 'Changes apply from this month onwards',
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

              // View transactions
              _ActionTile(
                icon: Icons.receipt_long_outlined,
                label: 'View Transactions',
                onTap: () {
                  Navigator.pop(sheetCtx);
                  Navigator.of(context, rootNavigator: true).push(
                    MaterialPageRoute<void>(
                      builder: (_) => CategoryDetailScreen(item: item),
                    ),
                  );
                },
              ),

              // Delete action
              _ActionTile(
                icon: Icons.delete_outline_rounded,
                label: 'Remove Budget',
                subtitle: 'Removes budget from this month onwards',
                color: NafiaColors.negative,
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

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final spendingState = ref.watch(spendingProvider);
    final budgetsState = ref.watch(budgetsProvider);
    final overview = ref.watch(spendingOverviewProvider);

    ref.listen<BudgetsState>(budgetsProvider, (prev, next) {
      if (next.error != null && next.error != prev?.error) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(next.error!),
          behavior: SnackBarBehavior.floating,
          backgroundColor: Colors.red.shade700,
        ));
      }
    });

    final isLoading = spendingState.isLoading || budgetsState.isLoading;

    // Summary card data: only count spending that has a corresponding budget
    final budgetedItems = overview.where((i) => i.hasBudget).toList();
    final totalBudgeted = budgetedItems.fold(
      0.0,
      (s, i) => s + i.budget!.monthlyLimit,
    );
    final totalSpentOnBudgets = budgetedItems.fold(
      0.0,
      (s, i) => s + i.totalSpent,
    );
    final hasBudgets = budgetedItems.isNotEmpty;

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: () async {
            await ref.read(spendingProvider.notifier).fetch();
            await ref.read(budgetsProvider.notifier).fetch();
          },
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              // ── Header ─────────────────────────────────────────────────
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 4),
                  child: Row(
                    children: [
                      Text(
                        'Budgets',
                        style: GoogleFonts.fraunces(
                          fontSize: 26,
                          fontWeight: FontWeight.w600,
                          color: NafiaColors.textPrimary,
                        ),
                      ),
                      const Spacer(),
                      GestureDetector(
                        onTap: () => _showCategoryPicker(context, ref),
                        child: Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            gradient: NafiaGradients.brand,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(
                            Icons.add_rounded,
                            color: Colors.white,
                            size: 20,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // ── Loading ────────────────────────────────────────────────
              if (isLoading)
                const SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.only(top: 60),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                )
              else ...[
                // ── Summary card (always shown) ──────────────────────
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                    child: BudgetSummaryCard(
                      spent: totalSpentOnBudgets,
                      total: totalBudgeted,
                      left: totalBudgeted - totalSpentOnBudgets,
                      isEmpty: !hasBudgets,
                    ),
                  ),
                ),

                // ── Empty state ────────────────────────────────────────
                if (overview.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            width: 64,
                            height: 64,
                            decoration: BoxDecoration(
                              color: NafiaColors.brandLight,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: const Icon(
                              Icons.account_balance_wallet_outlined,
                              color: NafiaColors.brand,
                              size: 30,
                            ),
                          ),
                          const SizedBox(height: 16),
                          const Text(
                            'No spending data yet',
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                              color: NafiaColors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 8),
                          const Text(
                            'Link a bank account and your spending\nwill appear here automatically.',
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
                  )
                else ...[
                  // ── Section label ──────────────────────────────────
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        20,
                        hasBudgets ? 24 : 20,
                        20,
                        10,
                      ),
                      child: const Text(
                        'SPENDING CATEGORIES',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: NafiaColors.textMuted,
                          letterSpacing: 1.1,
                        ),
                      ),
                    ),
                  ),

                  // ── Grouped category list ──────────────────────────
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 110),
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
                              for (int i = 0; i < overview.length; i++) ...[
                                SpendingItemCard(
                                  item: overview[i],
                                  onTap: overview[i].hasBudget
                                      ? () => _showBudgetActions(
                                          context,
                                          ref,
                                          overview[i],
                                        )
                                      : () {
                                          Navigator.of(
                                            context,
                                            rootNavigator: true,
                                          ).push(
                                            MaterialPageRoute<void>(
                                              builder: (_) =>
                                                  CategoryDetailScreen(
                                                item: overview[i],
                                              ),
                                            ),
                                          );
                                        },
                                ),
                                if (i < overview.length - 1)
                                  const Divider(
                                    height: 1,
                                    thickness: 1,
                                    indent: 64,
                                    endIndent: 0,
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
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// ── Action tile helper ────────────────────────────────────────────────────────

class _ActionTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String? subtitle;
  final Color color;
  final VoidCallback onTap;

  const _ActionTile({
    required this.icon,
    required this.label,
    required this.onTap,
    this.subtitle,
    this.color = NafiaColors.textPrimary,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      onTap: onTap,
      contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      leading: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(11),
        ),
        child: Icon(icon, color: color, size: 20),
      ),
      title: Text(
        label,
        style: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
      subtitle: subtitle != null
          ? Text(
              subtitle!,
              style: const TextStyle(
                fontSize: 12,
                color: NafiaColors.textMuted,
                fontWeight: FontWeight.w400,
              ),
            )
          : null,
    );
  }
}
