import 'package:flutter/material.dart';
import '../config/theme.dart';
import '../models/budget.dart';

/// Deterministic color from the category id string — matches TransactionListItem.
Color budgetCategoryColor(String categoryId) {
  const palette = [
    Color(0xFF4F46E5),
    Color(0xFF059669),
    Color(0xFF3B82F6),
    Color(0xFFF59E0B),
    Color(0xFF7C3AED),
    Color(0xFFEC4899),
    Color(0xFF0891B2),
    Color(0xFF65A30D),
  ];
  return palette[categoryId.hashCode.abs() % palette.length];
}

IconData budgetCategoryIcon(String categoryId) {
  final lower = categoryId.toLowerCase();
  if (lower.contains('food') ||
      lower.contains('grocer') ||
      lower.contains('restaurant') ||
      lower.contains('dining')) {
    return Icons.restaurant_outlined;
  } else if (lower.contains('transport') ||
      lower.contains('uber') ||
      lower.contains('lyft') ||
      lower.contains('gas')) {
    return Icons.directions_car_outlined;
  } else if (lower.contains('entertain') ||
      lower.contains('netflix') ||
      lower.contains('spotify') ||
      lower.contains('streaming')) {
    return Icons.play_circle_outline_rounded;
  } else if (lower.contains('shop') || lower.contains('amazon')) {
    return Icons.shopping_bag_outlined;
  } else if (lower.contains('health') || lower.contains('medical')) {
    return Icons.favorite_border_rounded;
  } else if (lower.contains('travel') || lower.contains('hotel')) {
    return Icons.flight_outlined;
  } else if (lower.contains('util') || lower.contains('bill')) {
    return Icons.bolt_outlined;
  } else if (lower.contains('personal') || lower.contains('care')) {
    return Icons.spa_outlined;
  }
  return Icons.receipt_outlined;
}

/// A single row in the grouped spending list.
/// Renders compactly — the parent container provides the card chrome.
class SpendingItemCard extends StatelessWidget {
  final SpendingBudgetItem item;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  const SpendingItemCard({
    super.key,
    required this.item,
    required this.onTap,
    this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final color = budgetCategoryColor(item.categoryId);
    final icon = budgetCategoryIcon(item.categoryId);
    final hasBudget = item.hasBudget;
    final budget = item.budget;
    final spent = item.totalSpent;
    final total = budget?.monthlyLimit ?? 0.0;
    final overBudget = hasBudget && spent > total;
    final progress = hasBudget && total > 0
        ? (spent / total).clamp(0.0, 1.0)
        : 0.0;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  // Icon
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(icon, color: color, size: 17),
                  ),
                  const SizedBox(width: 12),

                  // Name + subtitle
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.categoryName,
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 14,
                            color: NafiaColors.textPrimary,
                            letterSpacing: -0.1,
                          ),
                        ),
                        if (hasBudget) ...[
                          const SizedBox(height: 2),
                          Text(
                            overBudget
                                ? 'Over by \$${(spent - total).toStringAsFixed(0)}'
                                : '\$${(total - spent).toStringAsFixed(0)} remaining',
                            style: TextStyle(
                              fontSize: 11,
                              color: overBudget
                                  ? NafiaColors.negative
                                  : NafiaColors.textMuted,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),

                  const SizedBox(width: 12),

                  // Amount
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        '\$${spent.toStringAsFixed(0)}',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                          color: overBudget
                              ? NafiaColors.negative
                              : hasBudget
                              ? NafiaColors.textPrimary
                              : NafiaColors.textSecondary,
                          letterSpacing: -0.3,
                        ),
                      ),
                      if (hasBudget)
                        Text(
                          'of \$${total.toStringAsFixed(0)}',
                          style: const TextStyle(
                            color: NafiaColors.textMuted,
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                    ],
                  ),
                ],
              ),

              // Thin progress bar (budgeted rows only)
              if (hasBudget) ...[
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: Stack(
                    children: [
                      Container(
                        height: 3,
                        width: double.infinity,
                        color: NafiaColors.surfaceElevated,
                      ),
                      FractionallySizedBox(
                        widthFactor: progress,
                        child: Container(
                          height: 3,
                          decoration: BoxDecoration(
                            gradient: overBudget
                                ? NafiaGradients.negativeGrad
                                : LinearGradient(
                                    colors: [
                                      color,
                                      color.withValues(alpha: 0.6),
                                    ],
                                  ),
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
