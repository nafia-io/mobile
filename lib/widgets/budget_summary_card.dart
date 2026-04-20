import 'package:flutter/material.dart';
import '../config/theme.dart';

class BudgetSummaryCard extends StatelessWidget {
  final double spent;
  final double total;
  final double left;
  final bool isEmpty;

  const BudgetSummaryCard({
    super.key,
    required this.spent,
    required this.total,
    required this.left,
    this.isEmpty = false,
  });

  @override
  Widget build(BuildContext context) {
    final overBudget = !isEmpty && left < 0;
    final progress = (!isEmpty && total > 0)
        ? (spent / total).clamp(0.0, 1.0)
        : 0.0;

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        gradient: NafiaGradients.brand,
        borderRadius: BorderRadius.circular(22),
        boxShadow: NafiaShadows.brandGlow(),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: Stack(
          children: [
            Positioned(
              top: -20,
              right: -20,
              child: Container(
                width: 110,
                height: 110,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(alpha: 0.07),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    overBudget
                        ? 'OVER BUDGET'
                        : isEmpty
                        ? 'MONTHLY OVERVIEW'
                        : 'LEFT TO SPEND',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: Colors.white.withValues(alpha: 0.65),
                      letterSpacing: 1.2,
                    ),
                  ),
                  const SizedBox(height: 6),
                  if (isEmpty) ...[
                    Text(
                      'Set limits on categories\nbelow to track your spending',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.80),
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                        height: 1.4,
                      ),
                    ),
                  ] else ...[
                    Text(
                      '\$${left.abs().toStringAsFixed(2)}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 36,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -1.5,
                      ),
                    ),
                    const SizedBox(height: 18),

                    // Overall progress bar
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: Stack(
                        children: [
                          Container(
                            height: 5,
                            width: double.infinity,
                            color: Colors.white.withValues(alpha: 0.20),
                          ),
                          FractionallySizedBox(
                            widthFactor: progress,
                            child: Container(
                              height: 5,
                              color: overBudget
                                  ? const Color(0xFFFCA5A5)
                                  : const Color(0xFF6EE7B7),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),

                    Row(
                      children: [
                        _Stat(
                          label: 'Budgeted',
                          amount: '\$${total.toStringAsFixed(0)}',
                        ),
                        const SizedBox(width: 28),
                        _Stat(
                          label: 'Spent',
                          amount: '\$${spent.toStringAsFixed(0)}',
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  final String label;
  final String amount;

  const _Stat({required this.label, required this.amount});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.65),
            fontSize: 12,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          amount,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 16,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.3,
          ),
        ),
      ],
    );
  }
}
