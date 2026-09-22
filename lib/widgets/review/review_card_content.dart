import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../config/theme.dart';
import '../../models/transaction.dart';
import '../../providers/auth_provider.dart' show categoryNamesProvider;
import '../../providers/categories_provider.dart';
import '../../utils/category_color.dart';
import '../../utils/category_icons.dart';
import '../../utils/currency_format.dart';
import '../../utils/transaction_display.dart';
import '../transaction_detail_sheet.dart';
import '../transaction_list_item.dart';

/// One review card's content: a compact summary plus the two or three things
/// worth fixing at a glance (category, tags, and — for an expense — sadaqah /
/// exclude). Everything else (goal, note, the full history) is one tap away
/// via "More details", never hidden behind an accordion here.
///
/// Deliberately **not** the transaction detail sheet's own layout. That one is
/// built to be opened for a single transaction you already chose to inspect —
/// a big centered hero, badges, a collapsed "More options" drawer. A card
/// you're about to swipe away wants the opposite: everything worth acting on
/// visible immediately, nothing to unfold first. It still reuses the sheet's
/// individual editing rows ([CategoryRow], [TagsRow], [SadaqahToggleRow],
/// [ExcludeToggleRow]) rather than re-implementing their network calls and
/// optimistic state — only the *composition* around them is new.
class ReviewCardContent extends ConsumerWidget {
  final Transaction transaction;
  final TxEdit onEdit;

  const ReviewCardContent({super.key, required this.transaction, required this.onEdit});

  static final DateFormat _dateFmt = DateFormat('MMM d');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final categories = ref.watch(categoriesConfigProvider).categories;
    final codeNames = ref.watch(categoryNamesProvider);
    final isIncome = transaction.type == TransactionType.income;
    final isTransfer = transaction.type == TransactionType.transfer;

    final resolvedCategory = transaction.categoryId == null
        ? null
        : categories.where((c) => c.id == transaction.categoryId).firstOrNull;
    final displayCategory = resolveCategoryDisplayName(categories, transaction, codeNames: codeNames);
    final color = isTransfer
        ? context.nc.textMuted
        : isIncome
            ? context.nc.positive
            : resolvedCategory != null
                ? parseCategoryColor(resolvedCategory.color, NafiaColors.brand)
                : TransactionListItem.categoryColor(displayCategory);
    final icon = isTransfer
        ? Icons.swap_horiz_rounded
        : isIncome
            ? Icons.account_balance_outlined
            : resolvedCategory != null
                ? iconForSlug(resolvedCategory.icon)
                : TransactionListItem.categoryIcon(displayCategory);
    final iconUrl = isTransfer ? null : transaction.categoryIconUrl;
    final displayMerchant = transaction.merchantName ?? transaction.title;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Hero(
          icon: icon,
          iconUrl: iconUrl,
          color: color,
          merchant: displayMerchant,
          subtitle: _subtitle(),
          amount: isTransfer
              ? formatAmount(transaction.displayAmount, transaction.isoCurrencyCode)
              : formatSignedAmount(
                  isIncome ? transaction.displayAmount : -transaction.displayAmount,
                  transaction.isoCurrencyCode,
                ),
          amountColor: isTransfer
              ? context.nc.textMuted
              : isIncome
                  ? context.nc.positive
                  : context.nc.textPrimary,
          pending: transaction.pending,
        ),
        const SizedBox(height: 18),
        _Group(children: [
          CategoryRow(transaction: transaction),
          TagsRow(transaction: transaction),
        ]),
        if (!isTransfer) ...[
          const SizedBox(height: 10),
          _Group(children: [
            if (!isIncome) SadaqahToggleRow(transaction: transaction, onEdit: onEdit),
            ExcludeToggleRow(transaction: transaction, onEdit: onEdit),
          ]),
        ],
        const SizedBox(height: 14),
        Center(
          child: TextButton.icon(
            onPressed: () => showTransactionDetail(context, transaction),
            icon: Icon(Icons.tune_rounded, size: 15, color: context.nc.textMuted),
            label: Text(
              'More details',
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: context.nc.textMuted),
            ),
            style: TextButton.styleFrom(
              minimumSize: const Size(0, 36),
              padding: const EdgeInsets.symmetric(horizontal: 8),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
          ),
        ),
      ],
    );
  }

  String _subtitle() {
    final account = transaction.account.isNotEmpty ? transaction.account : null;
    final date = _dateFmt.format(transaction.date);
    return account != null ? '$date · $account' : date;
  }
}

class _Hero extends StatelessWidget {
  final IconData icon;
  final String? iconUrl;
  final Color color;
  final String merchant;
  final String subtitle;
  final String amount;
  final Color amountColor;
  final bool pending;

  const _Hero({
    required this.icon,
    required this.iconUrl,
    required this.color,
    required this.merchant,
    required this.subtitle,
    required this.amount,
    required this.amountColor,
    required this.pending,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        SizedBox(
          width: 52,
          height: 52,
          child: iconUrl != null
              ? ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: CachedNetworkImage(
                    imageUrl: iconUrl!,
                    width: 52,
                    height: 52,
                    fit: BoxFit.cover,
                    errorWidget: (_, __, ___) => _plate(context),
                  ),
                )
              : _plate(context),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                merchant,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.2,
                  color: context.nc.textPrimary,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12.5, color: context.nc.textMuted),
              ),
            ],
          ),
        ),
        const SizedBox(width: 10),
        Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              amount,
              style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, letterSpacing: -0.4, color: amountColor),
            ),
            if (pending) ...[
              const SizedBox(height: 3),
              Text(
                'Pending',
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: context.nc.warning),
              ),
            ],
          ],
        ),
      ],
    );
  }

  Widget _plate(BuildContext context) => Container(
        decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(16)),
        child: Icon(icon, color: color, size: 24),
      );
}

/// A small grouped container — background + rounded corners + hairline
/// dividers between rows — for the card's quick-edit rows. A lighter, local
/// cousin of the sheet's own row grouping, not a shared widget: the point of
/// this file is that the card's *composition* is independent of the sheet's.
class _Group extends StatelessWidget {
  final List<Widget> children;

  const _Group({required this.children});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(color: context.nc.surfaceAlt, borderRadius: BorderRadius.circular(16)),
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            children[i],
            if (i < children.length - 1)
              Divider(height: 1, indent: 16, endIndent: 16, color: context.nc.border),
          ],
        ],
      ),
    );
  }
}
