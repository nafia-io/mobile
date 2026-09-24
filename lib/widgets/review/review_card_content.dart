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

/// One review card's content, filling the whole card top to bottom — the
/// deck already hands each slot the full available screen
/// (`Positioned.fill` in [ReviewCardDeck]), so this is where that space
/// actually gets used rather than sitting blank under a small summary.
///
/// One continuous surface, not the sheet's small hero over a separate boxed
/// list: a single colour wash (the same gradient idiom `CategoryDetailScreen`
/// header already uses — `lightColor` → `color`, diagonal) covers the whole
/// card, carrying the amount as the biggest thing on screen, with category
/// and tags as pills sitting directly on that same wash near the bottom —
/// not a separate white panel that reads as a second surface nested inside
/// the first. Sadaqah and exclude live only in the full sheet for now; a
/// swiped-through card only needs the two quickest, most common edits in
/// reach. Everything else — sadaqah, exclude, goal, note, the full history —
/// is a tap away: the whole card opens the real detail sheet, not just the
/// two chips.
///
/// The editing behaviour is still exactly the sheet's own: [CategoryRow] and
/// [TagsRow], built with `compact: true` so they render as pills instead of
/// list rows. That flag only switches which widget their `build()` returns —
/// the state, the `ApiService` calls, the optimistic updates and rollback
/// are the exact same code the sheet runs, so this card can never drift out
/// of sync with it on what a save actually does. [onEdit] is threaded to
/// both, and to the sheet opened on a card tap, for the same reason: a
/// change made from *either* surface has to be reflected in the other, and
/// `onEdit` — the sheet's own mechanism for folding a successful row edit
/// back into whoever holds this transaction — is what makes that one path
/// rather than two.
class ReviewCardContent extends ConsumerWidget {
  final Transaction transaction;
  final TxEdit onEdit;

  const ReviewCardContent({
    super.key,
    required this.transaction,
    required this.onEdit,
  });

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
    final displayCategory = resolveCategoryDisplayName(
      categories,
      transaction,
      codeNames: codeNames,
    );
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

    final hsl = HSLColor.fromColor(color);
    final lightColor = hsl
        .withLightness((hsl.lightness + 0.12).clamp(0.0, 1.0))
        .toColor();

    // Material + InkWell wrapping an Ink (not a Container) decoration: a
    // Container's BoxDecoration paints as an ordinary opaque widget, above
    // the ink-splash layer, so a tap here would show no visible feedback at
    // all against the gradient. Ink registers the same gradient at the
    // Material's own ink layer instead, which is exactly where the tap
    // splash paints too — so the ripple actually shows, and the category/tags
    // chips (each wrapped in their own Material/InkWell) still resolve the
    // gesture themselves rather than also opening the sheet underneath them.
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => showTransactionDetail(
          context,
          transaction,
          onChanged: onEdit,
          markSeenOnOpen: false,
        ),
        child: Ink(
          width: double.infinity,
          height: double.infinity,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [lightColor, color],
            ),
          ),
          child: Column(
            children: [
              Expanded(
                child: Center(
                  child: _Hero(
                    icon: icon,
                    iconUrl: iconUrl,
                    merchant: displayMerchant,
                    subtitle: _subtitle(),
                    amount: isTransfer
                        ? formatAmount(
                            transaction.displayAmount,
                            transaction.isoCurrencyCode,
                          )
                        : formatSignedAmount(
                            isIncome
                                ? transaction.displayAmount
                                : -transaction.displayAmount,
                            transaction.isoCurrencyCode,
                          ),
                    pending: transaction.pending,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 18),
                child: Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    CategoryRow(
                      transaction: transaction,
                      onEdit: onEdit,
                      compact: true,
                    ),
                    TagsRow(
                      transaction: transaction,
                      onEdit: onEdit,
                      compact: true,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _subtitle() {
    final account = transaction.account.isNotEmpty ? transaction.account : null;
    final date = _dateFmt.format(transaction.date);
    return account != null ? '$date · $account' : date;
  }
}

/// The centred hero: icon, merchant, and — the biggest thing on the card —
/// the amount. Sits directly on [ReviewCardContent]'s own gradient rather
/// than painting one of its own, so there is exactly one colour surface for
/// the whole card, not a banner stacked on a second background.
class _Hero extends StatelessWidget {
  final IconData icon;
  final String? iconUrl;
  final String merchant;
  final String subtitle;
  final String amount;
  final bool pending;

  const _Hero({
    required this.icon,
    required this.iconUrl,
    required this.merchant,
    required this.subtitle,
    required this.amount,
    required this.pending,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 60,
            height: 60,
            child: iconUrl != null
                ? ClipRRect(
                    borderRadius: BorderRadius.circular(18),
                    child: CachedNetworkImage(
                      imageUrl: iconUrl!,
                      width: 60,
                      height: 60,
                      fit: BoxFit.cover,
                      errorWidget: (_, _, _) => _plate(),
                    ),
                  )
                : _plate(),
          ),
          const SizedBox(height: 14),
          Text(
            merchant,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.1,
              color: Colors.white.withValues(alpha: 0.9),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            amount,
            maxLines: 1,
            style: const TextStyle(
              fontSize: 40,
              fontWeight: FontWeight.w800,
              letterSpacing: -1.1,
              color: Colors.white,
              height: 1.1,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12.5,
              color: Colors.white.withValues(alpha: 0.78),
            ),
          ),
          if (pending) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.22),
                borderRadius: BorderRadius.circular(20),
              ),
              child: const Text(
                'Pending',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.2,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _plate() => Container(
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: 0.22),
      borderRadius: BorderRadius.circular(18),
      border: Border.all(
        color: Colors.white.withValues(alpha: 0.32),
        width: 1.2,
      ),
    ),
    child: Icon(icon, color: Colors.white, size: 28),
  );
}
