import '../utils/currency_format.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../config/theme.dart';
import '../providers/auth_provider.dart';
import '../providers/monthly_summary_provider.dart';

class IncomeExpensesDetailScreen extends ConsumerWidget {
  const IncomeExpensesDetailScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selectedMonth = ref.watch(selectedMonthProvider);
    final summary = ref.watch(currentMonthlyApiSummaryProvider);
    // Summary totals are server-converted into the reporting currency; format with
    // it and blank to "—" when a needed conversion failed (understated figure).
    final fmt = currencyFormatFor(ref.watch(primaryCurrencyProvider));
    String money(double v) => summary.incomplete ? '—' : fmt.format(v);
    final monthFormatter = DateFormat('MMMM yyyy');

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Hero(
        tag: 'income_expenses_card',
        child: Material(
          color: NafiaColors.brand,
          child: Container(
            decoration: const BoxDecoration(gradient: NafiaGradients.brand),
            child: Scaffold(
              backgroundColor: Colors.transparent,
              appBar: AppBar(
                backgroundColor: Colors.transparent,
                scrolledUnderElevation: 0,
                elevation: 0,
                systemOverlayStyle: SystemUiOverlayStyle.light,
                leading: const SizedBox.shrink(),
                title: Text(
                  'Income & Expenses',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.90),
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                actions: [
                  Padding(
                    padding: const EdgeInsets.only(right: 16),
                    child: GestureDetector(
                      onTap: () => context.pop(),
                      child: Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.15),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.close_rounded,
                          color: Colors.white,
                          size: 16,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              body: Stack(
                children: [
                  // Decorative orbs
                  Positioned(
                    top: 20,
                    right: -40,
                    child: Container(
                      width: 180,
                      height: 180,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white.withValues(alpha: 0.06),
                      ),
                    ),
                  ),
                  Positioned(
                    bottom: 200,
                    left: -60,
                    child: Container(
                      width: 220,
                      height: 220,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white.withValues(alpha: 0.05),
                      ),
                    ),
                  ),
                  // Content
                  CustomScrollView(
                    slivers: [
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // Month selector
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  GestureDetector(
                                    onTap: () {
                                      ref
                                          .read(selectedMonthProvider.notifier)
                                          .previousMonth();
                                    },
                                    child: Container(
                                      padding: const EdgeInsets.all(8),
                                      child: Icon(
                                        Icons.chevron_left_rounded,
                                        size: 24,
                                        color: Colors.white.withValues(
                                          alpha: 0.80,
                                        ),
                                      ),
                                    ),
                                  ),
                                  Text(
                                    monthFormatter.format(selectedMonth),
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                      color: Colors.white.withValues(
                                        alpha: 0.90,
                                      ),
                                    ),
                                  ),
                                  GestureDetector(
                                    onTap: () {
                                      ref
                                          .read(selectedMonthProvider.notifier)
                                          .nextMonth();
                                    },
                                    child: Container(
                                      padding: const EdgeInsets.all(8),
                                      child: Icon(
                                        Icons.chevron_right_rounded,
                                        size: 24,
                                        color: Colors.white.withValues(
                                          alpha: 0.80,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 16),
                              Text(
                                'NET FLOW',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white.withValues(alpha: 0.65),
                                  letterSpacing: 1.4,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                money(summary.netFlow),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 44,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -2.0,
                                ),
                              ),
                              const SizedBox(height: 24),
                              Row(
                                children: [
                                  _SummaryChip(
                                    label: 'Income',
                                    amount: money(summary.totalIncome),
                                    dotColor: const Color(0xFF6EE7B7),
                                  ),
                                  const SizedBox(width: 20),
                                  _SummaryChip(
                                    label: 'Expenses',
                                    amount: money(summary.totalExpenses),
                                    dotColor: const Color(0xFFFCA5A5),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 32),
                            ],
                          ),
                        ),
                      ),
                      // Stats card
                      SliverToBoxAdapter(
                        child: Container(
                          margin: const EdgeInsets.symmetric(horizontal: 24),
                          padding: const EdgeInsets.all(20),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.15),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Summary',
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.70),
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: 0.3,
                                ),
                              ),
                              const SizedBox(height: 16),
                              _SummaryItem(
                                label: 'Total Income',
                                amount: money(summary.totalIncome),
                                icon: Icons.trending_up_rounded,
                                iconColor: const Color(0xFF6EE7B7),
                              ),
                              Container(
                                height: 1,
                                margin: const EdgeInsets.symmetric(
                                  vertical: 12,
                                ),
                                color: Colors.white.withValues(alpha: 0.10),
                              ),
                              _SummaryItem(
                                label: 'Total Expenses',
                                amount: money(summary.totalExpenses),
                                icon: Icons.trending_down_rounded,
                                iconColor: const Color(0xFFFCA5A5),
                              ),
                              Container(
                                height: 1,
                                margin: const EdgeInsets.symmetric(
                                  vertical: 12,
                                ),
                                color: Colors.white.withValues(alpha: 0.10),
                              ),
                              _SummaryItem(
                                label: 'Net Flow',
                                amount: money(summary.netFlow),
                                icon: Icons.show_chart_rounded,
                                iconColor: Colors.white.withValues(alpha: 0.80),
                                isBold: true,
                              ),
                              Container(
                                height: 1,
                                margin: const EdgeInsets.symmetric(
                                  vertical: 12,
                                ),
                                color: Colors.white.withValues(alpha: 0.10),
                              ),
                              _SummaryItem(
                                label: 'Transactions',
                                amount: summary.transactionCount.toString(),
                                icon: Icons.receipt_long_rounded,
                                iconColor: Colors.white.withValues(alpha: 0.60),
                              ),
                            ],
                          ),
                        ),
                      ),
                      // Spending by category card
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'SPENDING BY CATEGORY',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white.withValues(alpha: 0.65),
                                  letterSpacing: 1.4,
                                ),
                              ),
                              const SizedBox(height: 16),
                              _SpendingByCategoryCard(
                                month: selectedMonth,
                                fmt: fmt,
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SliverToBoxAdapter(child: SizedBox(height: 40)),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SummaryChip extends StatelessWidget {
  final String label;
  final String amount;
  final Color dotColor;

  const _SummaryChip({
    required this.label,
    required this.amount,
    required this.dotColor,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.white.withValues(alpha: 0.15)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: dotColor,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  label,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.70),
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              amount,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SummaryItem extends StatelessWidget {
  final String label;
  final String amount;
  final IconData icon;
  final Color iconColor;
  final bool isBold;

  const _SummaryItem({
    required this.label,
    required this.amount,
    required this.icon,
    required this.iconColor,
    this.isBold = false,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Row(
          children: [
            Icon(icon, size: 18, color: iconColor),
            const SizedBox(width: 12),
            Text(
              label,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.70),
                fontSize: 13,
                fontWeight: isBold ? FontWeight.w600 : FontWeight.w500,
              ),
            ),
          ],
        ),
        Text(
          amount,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.90),
            fontSize: 13,
            fontWeight: isBold ? FontWeight.w700 : FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _SpendingByCategoryCard extends ConsumerWidget {
  final DateTime month;
  final NumberFormat fmt;

  const _SpendingByCategoryCard({required this.month, required this.fmt});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final categories = ref.watch(spendingByCategoryProvider(month));

    if (categories.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.white.withValues(alpha: 0.15)),
        ),
        child: Text(
          'No expenses this month',
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.60),
            fontSize: 13,
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withValues(alpha: 0.15)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ...categories.asMap().entries.map((entry) {
            final i = entry.key;
            final category = entry.value;

            return Column(
              children: [
                if (i > 0)
                  Container(
                    height: 1,
                    margin: const EdgeInsets.symmetric(vertical: 12),
                    color: Colors.white.withValues(alpha: 0.10),
                  ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        category.categoryName ?? category.category,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.90),
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Text(
                      fmt.format(category.amount),
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.90),
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ],
            );
          }),
        ],
      ),
    );
  }
}
