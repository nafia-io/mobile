import 'package:flutter/material.dart';
import '../../config/theme.dart';
import '../../models/budget.dart';
import '../../models/transaction.dart';

// ── Budget card widget ────────────────────────────────────────────────────────

class BudgetCard extends StatelessWidget {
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

  const BudgetCard({
    super.key,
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

class CategoryTransactionRow extends StatelessWidget {
  final Transaction tx;

  const CategoryTransactionRow({super.key, required this.tx});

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

class CategoryEmptyBox extends StatelessWidget {
  final IconData icon;
  final String message;

  const CategoryEmptyBox({super.key, required this.icon, required this.message});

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
