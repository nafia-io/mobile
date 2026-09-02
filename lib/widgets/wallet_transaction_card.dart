import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../utils/currency_format.dart';
import '../config/theme.dart';
import '../models/transaction.dart';
import '../providers/categories_provider.dart';
import '../utils/transaction_display.dart';

/// Transaction card displayed in the wallet-style: each transaction is an
/// individual floating card with icon, title, subtitle, and amount.
///
/// [showCategory] controls whether the category name appears in the subtitle.
/// Set to false on the budget detail screen where the category is already the context.
///
/// [subtitleOverride], when provided, replaces the category/time subtitle
/// entirely (e.g. showing the transaction date on the Sadaqah tab).
class WalletTransactionCard extends ConsumerWidget {
  final Transaction tx;
  final bool showCategory;
  final String? subtitleOverride;
  final VoidCallback? onTap;

  const WalletTransactionCard({
    super.key,
    required this.tx,
    this.showCategory = true,
    this.subtitleOverride,
    this.onTap,
  });

  static Color categoryColor(String category) {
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

  static IconData categoryIcon(String category) {
    final l = category.toLowerCase();
    if (l.contains('food') ||
        l.contains('grocer') ||
        l.contains('restaurant')) {
      return Icons.shopping_cart_outlined;
    }
    if (l.contains('transport') || l.contains('uber') || l.contains('lyft')) {
      return Icons.directions_car_outlined;
    }
    if (l.contains('entertain') ||
        l.contains('netflix') ||
        l.contains('spotify')) {
      return Icons.play_circle_outline_rounded;
    }
    if (l.contains('shop') || l.contains('amazon'))
      return Icons.shopping_bag_outlined;
    if (l.contains('health') || l.contains('medical'))
      return Icons.fitness_center_rounded;
    if (l.contains('charit') || l.contains('donat'))
      return Icons.volunteer_activism_outlined;
    if (l.contains('income') || l.contains('salary') || l.contains('deposit')) {
      return Icons.credit_card_outlined;
    }
    return Icons.receipt_outlined;
  }

  /// Hoisted out of [build]: this widget is rebuilt for every row scrolling
  /// into view, and constructing an intl formatter (pattern parse + symbol
  /// table) or resolving a Google font per row is pure per-frame waste.
  static final DateFormat _time = DateFormat.jm();
  static final TextStyle _amountStyle = GoogleFonts.dmMono(
    fontSize: 13,
    fontWeight: FontWeight.w600,
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final categories = ref.watch(categoriesConfigProvider).categories;
    final isIncome = tx.type == TransactionType.income;
    final category = resolveCategoryDisplayName(categories, tx);
    final color = isIncome ? NafiaColors.brand : categoryColor(category);
    final icon = isIncome ? Icons.credit_card_outlined : categoryIcon(category);
    final iconUrl = tx.categoryIconUrl;
    // .toLocal(): tx.datetime is parsed as a UTC instant (_instantFromJsonNullable),
    // so formatting it directly printed the wrong wall-clock time for any non-UTC
    // user — the transaction detail sheet already localizes the same field.
    final localDatetime = tx.datetime?.toLocal();
    final timeStr = localDatetime != null ? _time.format(localDatetime) : null;

    final String? subtitle;
    if (subtitleOverride != null) {
      subtitle = subtitleOverride;
    } else if (showCategory) {
      subtitle = timeStr != null ? '$category · $timeStr' : category;
    } else {
      subtitle = timeStr;
    }

    final amountDisplay =
        formatSignedAmount(isIncome ? tx.displayAmount : -tx.displayAmount, tx.isoCurrencyCode);

    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        decoration: BoxDecoration(
          color: context.nc.surface,
          borderRadius: BorderRadius.circular(16),
          boxShadow: NafiaShadows.card,
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(12),
              ),
              child: iconUrl != null
                  ? ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: CachedNetworkImage(
                        imageUrl: iconUrl,
                        width: 40,
                        height: 40,
                        fit: BoxFit.cover,
                        errorWidget: (_, __, ___) =>
                            Icon(icon, color: color, size: 18),
                      ),
                    )
                  : Icon(icon, color: color, size: 18),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tx.title,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: context.nc.textPrimary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 11,
                        color: context.nc.textMuted,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 12),
            Text(
              amountDisplay,
              style: _amountStyle.copyWith(
                color: isIncome ? NafiaColors.brand : context.nc.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
