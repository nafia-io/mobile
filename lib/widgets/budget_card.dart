import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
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
  final VoidCallback? onEdit;
  final VoidCallback? onAddBudget;

  const SpendingItemCard({
    super.key,
    required this.item,
    required this.onTap,
    this.onLongPress,
    this.onEdit,
    this.onAddBudget,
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
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  // Category icon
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

                  // Category name
                  Expanded(
                    child: Text(
                      item.categoryName,
                      style: TextStyle(
                        fontWeight: FontWeight.w500,
                        fontSize: 14,
                        color: context.nc.textPrimary,
                      ),
                    ),
                  ),

                  // Amount: $spent / $budgeted  (or just spent if no budget)
                  if (hasBudget) ...[
                    RichText(
                      text: TextSpan(
                        style: GoogleFonts.dmMono(
                          fontSize: 12,
                          color: context.nc.textSecondary,
                        ),
                        children: [
                          TextSpan(
                            text: '\$${spent.toStringAsFixed(0)}',
                          ),
                          TextSpan(
                            text: ' / \$${total.toStringAsFixed(0)}',
                            style: GoogleFonts.dmMono(
                              fontSize: 12,
                              color: context.nc.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (onEdit != null) ...[
                      const SizedBox(width: 8),
                      GestureDetector(
                        onTap: onEdit,
                        behavior: HitTestBehavior.opaque,
                        child: Padding(
                          padding: EdgeInsets.all(4),
                          child: Icon(
                            Icons.edit_rounded,
                            size: 13,
                            color: context.nc.textMuted,
                          ),
                        ),
                      ),
                    ],
                  ] else ...[
                    Text(
                      '\$${spent.toStringAsFixed(0)}',
                      style: GoogleFonts.dmMono(
                        fontSize: 12,
                        color: context.nc.textSecondary,
                      ),
                    ),
                    if (onAddBudget != null) ...[
                      const SizedBox(width: 8),
                      GestureDetector(
                        onTap: onAddBudget,
                        behavior: HitTestBehavior.opaque,
                        child: const Padding(
                          padding: EdgeInsets.all(4),
                          child: Icon(
                            Icons.add_rounded,
                            size: 15,
                            color: NafiaColors.brand,
                          ),
                        ),
                      ),
                    ],
                  ],
                ],
              ),

              // Progress bar (budgeted rows only) — indented past the icon
              // so it lines up under the category name above.
              if (hasBudget) ...[
                const SizedBox(height: 10),
                Row(
                  children: [
                    const SizedBox(width: 48),
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: Stack(
                          children: [
                            Container(
                              height: 6,
                              width: double.infinity,
                              color: context.nc.muted,
                            ),
                            FractionallySizedBox(
                              widthFactor: progress,
                              child: Container(
                                height: 6,
                                color: overBudget ? NafiaColors.negative : color,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
