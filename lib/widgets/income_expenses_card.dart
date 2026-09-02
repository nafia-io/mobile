import '../utils/currency_format.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../config/theme.dart';
import '../providers/auth_provider.dart';
import '../providers/monthly_summary_provider.dart';

class IncomeExpensesCard extends ConsumerStatefulWidget {
  const IncomeExpensesCard({super.key});

  @override
  ConsumerState<IncomeExpensesCard> createState() => _IncomeExpensesCardState();
}

class _IncomeExpensesCardState extends ConsumerState<IncomeExpensesCard> {
  bool _isPressed = false;

  @override
  Widget build(BuildContext context) {
    final summary = ref.watch(currentMonthlyApiSummaryProvider);
    // Totals are server-converted into the reporting currency; format with it, and
    // show "—" when a conversion the month needed failed (understated figure).
    final fmt = currencyFormatFor(ref.watch(primaryCurrencyProvider));
    String money(double v) => summary.incomplete ? '—' : fmt.format(v);

    return GestureDetector(
      onTapDown: (_) => setState(() => _isPressed = true),
      onTapUp: (_) {
        setState(() => _isPressed = false);
        context.go('/home/income-expenses');
      },
      onTapCancel: () => setState(() => _isPressed = false),
      child: AnimatedScale(
        scale: _isPressed ? 0.97 : 1.0,
        duration: const Duration(milliseconds: 140),
        curve: Curves.easeOutCubic,
        child: Hero(
          tag: 'income_expenses_card',
          child: Container(
            width: double.infinity,
            decoration: BoxDecoration(
              gradient: NafiaGradients.brand,
              borderRadius: BorderRadius.circular(24),
              boxShadow: NafiaShadows.brandGlow(),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: Stack(
                children: [
                  // Decorative orb top-right
                  Positioned(
                    top: -30,
                    right: -20,
                    child: Container(
                      width: 130,
                      height: 130,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white.withValues(alpha: 0.08),
                      ),
                    ),
                  ),
                  // Decorative orb bottom-left
                  Positioned(
                    bottom: -40,
                    left: -10,
                    child: Container(
                      width: 100,
                      height: 100,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white.withValues(alpha: 0.06),
                      ),
                    ),
                  ),
                  // Content
                  Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Top row: label + arrow
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'THIS MONTH',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: Colors.white.withValues(alpha: 0.70),
                                letterSpacing: 1.2,
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Icon(
                                Icons.arrow_forward_rounded,
                                color: Colors.white.withValues(alpha: 0.90),
                                size: 14,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),

                        // Net flow
                        Text(
                          money(summary.netFlow),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 38,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -1.5,
                          ),
                        ),
                        const SizedBox(height: 24),

                        // Divider
                        Container(
                          height: 1,
                          color: Colors.white.withValues(alpha: 0.15),
                        ),
                        const SizedBox(height: 16),

                        // Income + Expenses breakdown
                        Row(
                          children: [
                            _IncomeExpenseStat(
                              label: 'Income',
                              amount: money(summary.totalIncome),
                              dotColor: const Color(0xFF6EE7B7),
                            ),
                            const SizedBox(width: 32),
                            _IncomeExpenseStat(
                              label: 'Expenses',
                              amount: money(summary.totalExpenses),
                              dotColor: const Color(0xFFFCA5A5),
                            ),
                          ],
                        ),
                      ],
                    ),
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

class _IncomeExpenseStat extends StatelessWidget {
  final String label;
  final String amount;
  final Color dotColor;

  const _IncomeExpenseStat({
    required this.label,
    required this.amount,
    required this.dotColor,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  color: dotColor,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.white.withValues(alpha: 0.70),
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
              fontSize: 20,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.5,
            ),
          ),
        ],
      ),
    );
  }
}
