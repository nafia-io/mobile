import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../config/theme.dart';
import '../models/budget.dart';
import '../models/transaction.dart';
import '../providers/budgets_provider.dart';
import '../services/api_service.dart';
import '../widgets/budget_card.dart';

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

  // ── Budget bottom sheet ───────────────────────────────────────────────────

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

  // ── Build ─────────────────────────────────────────────────────────────────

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

    // Reactively track budget from provider so edits in this screen reflect live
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

    // Slightly lighter shade for gradient top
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
            // ── Collapsible category header ───────────────────────────────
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
                        // Extra breathing room below the system back button row
                        const SizedBox(height: 32),
                        // Category icon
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
                        // Spent this month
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

            // ── Budget card ───────────────────────────────────────────────
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
                child: _BudgetCard(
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
                    if (currentBudget != null) {
                      ref
                          .read(budgetsProvider.notifier)
                          .delete(currentBudget.categoryId);
                    }
                  },
                ),
              ),
            ),

            // ── Transactions section label ─────────────────────────────────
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

            // ── Transactions ──────────────────────────────────────────────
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
                  child: _EmptyBox(
                    icon: Icons.wifi_off_rounded,
                    message: 'Could not load transactions',
                  ),
                ),
              )
            else if (_transactions!.isEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 40),
                  child: _EmptyBox(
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
                            _TransactionRow(tx: _transactions![i]),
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

// ── Budget card widget ────────────────────────────────────────────────────────

class _BudgetCard extends StatelessWidget {
  final bool hasBudget;
  final Budget? budget;
  final double spent;
  final double total;
  final double progress;
  final bool overBudget;
  final Color color;
  final VoidCallback onSetBudget;
  final VoidCallback onEditBudget;
  final VoidCallback onRemoveBudget;

  const _BudgetCard({
    required this.hasBudget,
    required this.budget,
    required this.spent,
    required this.total,
    required this.progress,
    required this.overBudget,
    required this.color,
    required this.onSetBudget,
    required this.onEditBudget,
    required this.onRemoveBudget,
  });

  @override
  Widget build(BuildContext context) {
    if (!hasBudget) {
      return Container(
        decoration: BoxDecoration(
          color: NafiaColors.surface,
          borderRadius: BorderRadius.circular(18),
          boxShadow: NafiaShadows.card,
        ),
        padding: const EdgeInsets.all(20),
        child: Row(
          children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                color: NafiaColors.brandLight,
                borderRadius: BorderRadius.circular(13),
              ),
              child: const Icon(
                Icons.savings_outlined,
                color: NafiaColors.brand,
                size: 22,
              ),
            ),
            const SizedBox(width: 14),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'No budget set',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: NafiaColors.textPrimary,
                    ),
                  ),
                  SizedBox(height: 2),
                  Text(
                    'Set a monthly limit to track spending',
                    style: TextStyle(
                      fontSize: 12,
                      color: NafiaColors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            GestureDetector(
              onTap: onSetBudget,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  gradient: NafiaGradients.brand,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Text(
                  'Set Budget',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    final pct = (progress * 100).round();
    final remaining = total - spent;

    return Container(
      decoration: BoxDecoration(
        color: NafiaColors.surface,
        borderRadius: BorderRadius.circular(18),
        boxShadow: NafiaShadows.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header row
                Row(
                  children: [
                    const Text(
                      'MONTHLY BUDGET',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: NafiaColors.textMuted,
                        letterSpacing: 1.0,
                      ),
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: overBudget
                            ? NafiaColors.negativeSurface
                            : NafiaColors.surfaceElevated,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        overBudget ? 'Over budget' : '$pct% used',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: overBudget
                              ? NafiaColors.negative
                              : NafiaColors.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),

                // Spent / limit
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(
                      '\$${spent.toStringAsFixed(0)}',
                      style: TextStyle(
                        fontSize: 34,
                        fontWeight: FontWeight.w800,
                        color: overBudget
                            ? NafiaColors.negative
                            : NafiaColors.textPrimary,
                        letterSpacing: -1.2,
                      ),
                    ),
                    Text(
                      ' / \$${total.toStringAsFixed(0)}',
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w500,
                        color: NafiaColors.textMuted,
                        letterSpacing: -0.3,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // Progress bar
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: Stack(
                    children: [
                      Container(
                        height: 8,
                        width: double.infinity,
                        color: NafiaColors.surfaceElevated,
                      ),
                      FractionallySizedBox(
                        widthFactor: progress,
                        child: Container(
                          height: 8,
                          decoration: BoxDecoration(
                            gradient: overBudget
                                ? NafiaGradients.negativeGrad
                                : LinearGradient(
                                    colors: [
                                      HSLColor.fromColor(color)
                                          .withLightness(
                                            (HSLColor.fromColor(
                                                      color,
                                                    ).lightness +
                                                    0.1)
                                                .clamp(0.0, 1.0),
                                          )
                                          .toColor(),
                                      color,
                                    ],
                                  ),
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // Stat chips
                Row(
                  children: [
                    _StatChip(
                      label: 'Remaining',
                      value: remaining >= 0
                          ? '\$${remaining.toStringAsFixed(0)}'
                          : '-\$${(-remaining).toStringAsFixed(0)}',
                      valueColor: overBudget
                          ? NafiaColors.negative
                          : NafiaColors.positive,
                    ),
                    const SizedBox(width: 8),
                    _StatChip(
                      label: 'Budget',
                      value: '\$${total.toStringAsFixed(0)}',
                      valueColor: NafiaColors.textSecondary,
                    ),
                    const SizedBox(width: 8),
                    _StatChip(
                      label: 'Used',
                      value: '$pct%',
                      valueColor: overBudget ? NafiaColors.negative : color,
                    ),
                  ],
                ),
                const SizedBox(height: 16),
              ],
            ),
          ),

          // Action row
          const Divider(
            height: 1,
            thickness: 1,
            color: NafiaColors.borderLight,
          ),
          IntrinsicHeight(
            child: Row(
              children: [
                Expanded(
                  child: _CardAction(
                    icon: Icons.edit_outlined,
                    label: 'Edit Budget',
                    color: NafiaColors.brand,
                    onTap: onEditBudget,
                  ),
                ),
                const VerticalDivider(
                  width: 1,
                  thickness: 1,
                  color: NafiaColors.borderLight,
                ),
                Expanded(
                  child: _CardAction(
                    icon: Icons.delete_outline_rounded,
                    label: 'Remove',
                    color: NafiaColors.negative,
                    onTap: onRemoveBudget,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ── Stat chip ─────────────────────────────────────────────────────────────────

class _StatChip extends StatelessWidget {
  final String label;
  final String value;
  final Color valueColor;

  const _StatChip({
    required this.label,
    required this.value,
    required this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: NafiaColors.surfaceElevated,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          children: [
            Text(
              value,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: valueColor,
                letterSpacing: -0.3,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: const TextStyle(
                fontSize: 11,
                color: NafiaColors.textMuted,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Card action button ────────────────────────────────────────────────────────

class _CardAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _CardAction({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: color, size: 16),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Transaction row ───────────────────────────────────────────────────────────

class _TransactionRow extends StatelessWidget {
  final Transaction tx;

  const _TransactionRow({required this.tx});

  static const _avatarColors = [
    Color(0xFF4F46E5),
    Color(0xFF059669),
    Color(0xFF3B82F6),
    Color(0xFFF59E0B),
    Color(0xFF7C3AED),
    Color(0xFFEC4899),
    Color(0xFF0891B2),
    Color(0xFF65A30D),
  ];

  @override
  Widget build(BuildContext context) {
    final avatarColor =
        _avatarColors[tx.title.hashCode.abs() % _avatarColors.length];
    final initials = tx.title.trim().isNotEmpty
        ? tx.title.trim()[0].toUpperCase()
        : '?';

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          // Merchant avatar
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: avatarColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Center(
              child: Text(
                initials,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: avatarColor,
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),

          // Name + date
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tx.title,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: NafiaColors.textPrimary,
                    letterSpacing: -0.1,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 1),
                Text(
                  _formatDate(tx.date),
                  style: const TextStyle(
                    fontSize: 11,
                    color: NafiaColors.textMuted,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),

          // Amount
          Text(
            '\$${tx.amount.toStringAsFixed(2)}',
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: NafiaColors.textPrimary,
              letterSpacing: -0.3,
            ),
          ),
        ],
      ),
    );
  }

  String _formatDate(DateTime date) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));
    final d = DateTime(date.year, date.month, date.day);

    if (d == today) return 'Today';
    if (d == yesterday) return 'Yesterday';

    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${months[date.month - 1]} ${date.day}';
  }
}

// ── Empty box ─────────────────────────────────────────────────────────────────

class _EmptyBox extends StatelessWidget {
  final IconData icon;
  final String message;

  const _EmptyBox({required this.icon, required this.message});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: NafiaColors.surface,
        borderRadius: BorderRadius.circular(18),
        boxShadow: NafiaShadows.card,
      ),
      padding: const EdgeInsets.symmetric(vertical: 36),
      child: Center(
        child: Column(
          children: [
            Icon(icon, color: NafiaColors.textMuted, size: 28),
            const SizedBox(height: 10),
            Text(
              message,
              style: const TextStyle(
                color: NafiaColors.textMuted,
                fontSize: 14,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
