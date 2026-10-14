import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../config/theme.dart';
import '../../models/transaction.dart';
import '../../providers/accounts_provider.dart';
import '../../providers/auth_provider.dart' show categoryNamesProvider;
import '../../providers/categories_provider.dart';
import '../../utils/category_color.dart';
import '../../utils/category_icons.dart';
import '../../utils/currency_format.dart';
import '../../utils/transaction_display.dart';
import '../transaction_detail_sheet.dart';
import '../animated_sliver_list.dart' show kListItemMotion;
import '../category_glyph.dart';
import '../top_toast.dart';
import '../transaction_kind_sheet.dart';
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
        : transaction.isRefund
        ? Icons.assignment_return_outlined
        : transaction.isSplitPayment
        ? Icons.group_outlined
        : transaction.isIgnored
        ? Icons.visibility_off_outlined
        : isIncome
        ? Icons.account_balance_outlined
        : resolvedCategory != null
        ? iconForSlug(resolvedCategory.icon)
        : TransactionListItem.categoryIcon(displayCategory);
    final iconUrl = isTransfer
        ? null
        : merchantLogoUrl(transaction.categoryIconUrl);
    // The subcategory's own icon stands in for a missing merchant logo — but only
    // on an ordinary row; a transfer, refund, split or ignored one keeps the
    // glyph above that says what it *is*.
    final glyphSubcategory =
        isTransfer ||
            transaction.isRefund ||
            transaction.isSplitPayment ||
            transaction.isIgnored
        ? null
        : transaction.subcategoryId;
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
        onTap: () =>
            showTransactionDetail(context, transaction, markSeenOnOpen: false),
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
              // The hero is centred in the space above the chips and the kind
              // banner floats over the bottom of that same space instead of
              // sitting in the column: a banner in the flow pushed the hero up
              // by half its own height, so the same card sat at a different
              // level depending on whether it happened to be a refund. A
              // transfer, refund or ignored card says what it is paired with
              // and offers the one-tap way to say it isn't — the question the
              // deck exists to ask about it. A normal card has nothing here.
              Expanded(
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: Center(
                        child: _Hero(
                          icon: icon,
                          subcategoryId: glyphSubcategory,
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
                                      // A split counts at the user's share.
                                      : -transaction.countedAmount.abs(),
                                  transaction.isoCurrencyCode,
                                ),
                          pending: transaction.pending,
                        ),
                      ),
                    ),
                    Positioned(
                      left: 20,
                      right: 20,
                      bottom: 12,
                      // Turning the card Normal (or Undo) fades the banner
                      // out and drops it a little rather than cutting it —
                      // keyed by kind, so the outgoing one keeps showing what
                      // it said while it leaves.
                      child: AnimatedSwitcher(
                        duration: kListItemMotion,
                        switchInCurve: Curves.easeOutCubic,
                        switchOutCurve: Curves.easeInCubic,
                        transitionBuilder: (child, animation) => FadeTransition(
                          opacity: animation,
                          child: SlideTransition(
                            position: Tween<Offset>(
                              begin: const Offset(0, 0.25),
                              end: Offset.zero,
                            ).animate(animation),
                            child: child,
                          ),
                        ),
                        layoutBuilder: (current, previous) => Stack(
                          alignment: Alignment.bottomCenter,
                          children: [...previous, ?current],
                        ),
                        child: !_showsKindBanner(transaction)
                            ? const SizedBox.shrink(key: ValueKey('kind-none'))
                            : _KindBanner(
                                key: ValueKey(_kindBannerKey(transaction)),
                                transaction: transaction,
                                onEdit: onEdit,
                                hostContext: context,
                              ),
                      ),
                    ),
                  ],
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
                    TransactionKindRow(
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
  final String? subcategoryId;
  final String? iconUrl;
  final String merchant;
  final String subtitle;
  final String amount;
  final bool pending;

  const _Hero({
    required this.icon,
    required this.subcategoryId,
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
    child: subcategoryId == null
        ? Icon(icon, color: Colors.white, size: 28)
        : CategoryGlyph(
            subcategoryId: subcategoryId,
            color: Colors.white,
            fallback: icon,
            size: 32,
          ),
  );
}

/// Whether a card says how it is linked: it is a transfer, a refund or ignored —
/// or a purchase somebody has refunded, so the link reads from *both* ends.
bool _showsKindBanner(Transaction t) =>
    t.kind != TransactionKind.normal || t.isRefunded;

/// Which banner a card shows — a different one animates, rather than morphing.
String _kindBannerKey(Transaction t) => '${t.kind.name}:${t.isRefunded}';

/// What a transfer, refund or ignored card is — "Refund of Uniqlo · Aug 3",
/// "Transfer with Savings ••4821", "Left out of income and spending" — and the
/// one-tap "Not a refund" / "Not a transfer" / "Count it" that undoes it: the
/// purchase goes back to being spending and the credit to being income. Changing it to something else, or to a different pairing, is
/// the Type chip below.
class _KindBanner extends ConsumerStatefulWidget {
  final Transaction transaction;
  final TxEdit onEdit;

  /// The card's own context. The banner disappears the moment the card turns
  /// Normal, so the Undo toast is shown from this instead — it stays mounted
  /// for as long as the card does, and sits under the root overlay.
  final BuildContext hostContext;

  const _KindBanner({
    super.key,
    required this.transaction,
    required this.onEdit,
    required this.hostContext,
  });

  @override
  ConsumerState<_KindBanner> createState() => _KindBannerState();
}

class _KindBannerState extends ConsumerState<_KindBanner> {
  bool _busy = false;

  /// The row the banner's button reclassifies. A refund or transfer card's own
  /// row; for a refunded *purchase*, the one refund that gave it back (the
  /// button only exists when there is exactly one — with several, which one
  /// would "not refunded" mean?).
  Transaction? get _subject {
    final tx = widget.transaction;
    // A split payment is made, and so unmade, through its purchase: there is
    // no one-tap here for it (the Type chip still changes it).
    if (tx.isSplitPayment) return null;
    if (tx.kind != TransactionKind.normal) return tx;
    return tx.refunds.length == 1 ? tx.refunds.single : null;
  }

  /// What "Undo" puts back for [subject]: its kind and pairing — and, for a
  /// split, the payments or the share it had.
  static KindChoice _restore(Transaction subject, Transaction? counterpart) =>
      subject.isSplit
      ? KindChoice.split(
          splitShare: subject.splitShare ?? subject.displayAmount,
          splitPayments: subject.splitPayments,
        )
      : KindChoice(subject.kind, counterpart);

  Future<void> _separate() async {
    final subject = _subject;
    if (_busy || subject == null) return;
    setState(() => _busy = true);
    final purchase = widget.transaction;
    final fromPurchase = purchase.kind == TransactionKind.normal;
    final host = widget.hostContext;
    final ok = await applyTransactionKind(
      host,
      subject,
      const KindChoice(TransactionKind.normal),
    );
    // On success the banner is on its way out (and stays inert while it goes);
    // only a failure hands the button back.
    if (!ok && mounted) setState(() => _busy = false);
    if (!ok || !host.mounted) return;
    showTopToast(
      host,
      message: fromPurchase
          ? 'Marked as not refunded'
          : switch (subject.kind) {
              TransactionKind.refund => 'Marked as not a refund',
              TransactionKind.transfer => 'Marked as not a transfer',
              TransactionKind.split => 'No longer split',
              _ => 'Now counted again',
            },
      actionLabel: 'Undo',
      duration: const Duration(seconds: 6),
      // Puts back what it was, pairing included. It is now the person's own
      // answer rather than the matcher's guess — undo restores the kind, not
      // the "detected" label.
      onAction: () => applyTransactionKind(
        host,
        subject,
        _restore(subject, fromPurchase ? purchase : subject.counterpart),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tx = widget.transaction;
    final accounts = ref.watch(accountsProvider.select((s) => s.accounts));
    final refunded = tx.kind == TransactionKind.normal;
    final p = kindPresentation(refunded ? TransactionKind.refund : tx.kind);
    // A pair is detected by the matcher; Ignored comes from a rule or category.
    // A refunded purchase says what came back and who gave it.
    final String title;
    final String? pairing;
    if (refunded) {
      title = tx.isFullyRefunded
          ? 'Refunded'
          : '${formatAmount(tx.refundedAmount, tx.isoCurrencyCode)} refunded';
      final refunds = tx.refunds;
      pairing = refunds.length == 1
          ? 'By ${refunds.single.merchantName ?? refunds.single.title} · '
                '${DateFormat('MMM d').format(refunds.single.date)}'
          : 'By ${refunds.length} refunds';
    } else {
      pairing = describeKindPairing(tx, accounts);
      title = tx.kindManual
          ? p.label
          : tx.isIgnored
          ? 'Ignored automatically'
          : '${p.label} detected';
    }
    final canSeparate = _subject != null;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 8, 6, 8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.32)),
      ),
      child: Row(
        children: [
          Icon(p.icon, size: 18, color: Colors.white),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
                if (pairing != null)
                  Text(
                    pairing,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.white.withValues(alpha: 0.85),
                    ),
                  ),
              ],
            ),
          ),
          if (canSeparate) ...[
            const SizedBox(width: 6),
            TextButton(
              onPressed: _busy ? null : _separate,
              style: TextButton.styleFrom(
                foregroundColor: Colors.white,
                minimumSize: const Size(48, 40),
                padding: const EdgeInsets.symmetric(horizontal: 10),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: Text(
                refunded
                    ? 'Not refunded'
                    : switch (tx.kind) {
                        TransactionKind.refund => 'Not a refund',
                        TransactionKind.transfer => 'Not a transfer',
                        TransactionKind.split => 'Not split',
                        _ => 'Count it',
                      },
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
