import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../utils/currency_format.dart';
import '../config/theme.dart';
import '../models/transaction.dart';
import '../providers/auth_provider.dart';
import '../providers/categories_provider.dart';
import '../utils/transaction_display.dart';
import 'category_glyph.dart';
import 'tags/tag_dots.dart';

class TransactionListItem extends ConsumerWidget {
  final Transaction transaction;

  const TransactionListItem({super.key, required this.transaction});

  static Color categoryColor(String category) => _categoryColor(category);
  static IconData categoryIcon(String category) => _categoryIcon(category);

  // Deterministic color from category string
  static Color _categoryColor(String category) {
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
    return palette[category.hashCode.abs() % palette.length];
  }

  static IconData _categoryIcon(String category) {
    final lower = category.toLowerCase();
    if (lower.contains('food') ||
        lower.contains('grocer') ||
        lower.contains('restaurant')) {
      return Icons.restaurant_outlined;
    } else if (lower.contains('transport') ||
        lower.contains('uber') ||
        lower.contains('lyft')) {
      return Icons.directions_car_outlined;
    } else if (lower.contains('entertain') ||
        lower.contains('netflix') ||
        lower.contains('spotify')) {
      return Icons.play_circle_outline_rounded;
    } else if (lower.contains('shop') || lower.contains('amazon')) {
      return Icons.shopping_bag_outlined;
    } else if (lower.contains('health') || lower.contains('medical')) {
      return Icons.favorite_border_rounded;
    } else if (lower.contains('travel') || lower.contains('hotel')) {
      return Icons.flight_outlined;
    } else if (lower.contains('income') ||
        lower.contains('salary') ||
        lower.contains('deposit')) {
      return Icons.account_balance_outlined;
    }
    return Icons.receipt_outlined;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final categories = ref.watch(categoriesConfigProvider).categories;
    final isIncome = transaction.type == TransactionType.income;
    final isTransfer = transaction.type == TransactionType.transfer;
    final displayCategory = resolveCategoryDisplayName(
      categories,
      transaction,
      codeNames: ref.watch(categoryNamesProvider),
    );
    final color = isTransfer
        ? context.nc.textMuted
        : (isIncome ? context.nc.positive : _categoryColor(displayCategory));
    final icon = isTransfer
        ? Icons.swap_horiz_rounded
        : (isIncome
              ? Icons.account_balance_outlined
              : _categoryIcon(displayCategory));
    final iconUrl = isTransfer
        ? null
        : merchantLogoUrl(transaction.categoryIconUrl);
    // No merchant logo: the subcategory's own icon (see CategoryGlyph), or the
    // Material glyph above when there isn't one. A transfer keeps its arrows.
    final Widget fallbackGlyph = isTransfer || transaction.subcategoryId == null
        ? Icon(icon, color: color, size: 19)
        : CategoryGlyph(
            subcategoryId: transaction.subcategoryId,
            color: color,
            fallback: icon,
            size: 24,
          );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          // Icon
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(12),
            ),
            child: iconUrl != null
                ? ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: CachedNetworkImage(
                      imageUrl: iconUrl,
                      width: 42,
                      height: 42,
                      fit: BoxFit.cover,
                      errorWidget: (_, __, ___) => fallbackGlyph,
                    ),
                  )
                : fallbackGlyph,
          ),
          const SizedBox(width: 12),

          // Title + meta
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  transaction.title,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: context.nc.textPrimary,
                    letterSpacing: -0.2,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        displayCategory,
                        style: TextStyle(
                          fontSize: 12,
                          color: context.nc.textMuted,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    // Same treatment as WalletTransactionCard — one list
                    // showing tags while the other doesn't would read as a bug.
                    if (transaction.tagIds.isNotEmpty) ...[
                      const SizedBox(width: 6),
                      TagDots(
                        tagIds: transaction.tagIds,
                        allTags: ref.watch(cachedTagsProvider),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),

          // Amount — a transfer carries no +/- sign, matching WalletTransactionCard.
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                isTransfer
                    ? formatAmount(
                        transaction.displayAmount,
                        transaction.isoCurrencyCode,
                      )
                    : formatSignedAmount(
                        isIncome
                            ? transaction.displayAmount
                            // A split purchase counts at the user's share.
                            : -transaction.countedAmount.abs(),
                        transaction.isoCurrencyCode,
                      ),
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  // A transfer or a split payment is not income or spending.
                  color: isTransfer || transaction.isSplitPayment
                      ? context.nc.textMuted
                      : (isIncome
                            ? context.nc.positive
                            : context.nc.textPrimary),
                  letterSpacing: -0.3,
                ),
              ),
              // "$" alone doesn't say whether this is a USD or CAD row — only
              // worth spelling out when it isn't the currency everything else
              // on screen already is. See currency_format.dart's currencyCodeLabel.
              if (currencyCodeLabel(
                    transaction.isoCurrencyCode,
                    ref.watch(primaryCurrencyProvider),
                  )
                  case final code?) ...[
                const SizedBox(height: 2),
                Text(
                  code,
                  style: TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.2,
                    color: context.nc.textMuted,
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
