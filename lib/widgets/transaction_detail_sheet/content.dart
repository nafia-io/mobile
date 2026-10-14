part of '../transaction_detail_sheet.dart';

// ── Content ───────────────────────────────────────────────────────────────────

/// Applies a successful edit to the owner's copy of the transaction.
typedef TxEdit = void Function(Transaction Function(Transaction current) edit);

/// Everything the detail sheet shows and lets you do — public so the review
/// deck's cards are the very same rows rather than a second copy of them. The
/// owner holds the [Transaction] and folds successful edits back in through
/// [onEdit].
///
/// There is no manual seen/unseen switch here — opening this sheet at all
/// already marks the transaction seen (see `_markSeenOnOpen`), and there is no
/// way to mark one *unseen* again from the UI. Seen is not a setting; it is
/// simply whether you have looked, and the tap-and-hold in the Wallet list is
/// the only other place it can be set.
class TransactionDetailContent extends ConsumerWidget {
  final Transaction transaction;
  final TxEdit onEdit;

  const TransactionDetailContent({
    super.key,
    required this.transaction,
    required this.onEdit,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final categories = ref.watch(categoriesConfigProvider).categories;
    final codeNames = ref.watch(categoryNamesProvider);
    final isIncome = transaction.type == TransactionType.income;
    final isTransfer = transaction.type == TransactionType.transfer;
    // The resolved Category (same lookup CategoryRow does for its own
    // icon) gives the hero the transaction's *actual* category color/icon
    // — the ones the user themselves picked or customized — rather than
    // the generic hash-derived color TransactionListItem falls back to
    // for the plain list row. Only unresolved rows (no categoryId yet, or
    // a deleted category) fall back to that same heuristic.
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
    // No merchant logo: the subcategory's own icon (see CategoryGlyph). Only for
    // an ordinary row — a transfer, refund, split or ignored one is *about* that
    // fact, and its own glyph above says so better than its category could.
    final Widget fallbackGlyph =
        transaction.subcategoryId == null ||
            isTransfer ||
            transaction.isRefund ||
            transaction.isSplitPayment ||
            transaction.isIgnored
        ? Icon(icon, color: color, size: 28)
        // On the same tinted plate the Wallet row holds it on, so the sheet's
        // icon reads as that row's icon, enlarged — not a bare glyph.
        : Container(
            width: 64,
            height: 64,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(18),
            ),
            child: CategoryGlyph(
              subcategoryId: transaction.subcategoryId,
              color: color,
              fallback: icon,
              size: 32,
            ),
          );

    // Abbreviated ("Mon, Sep 7, 2026") rather than the full
    // "Monday, September 7, 2026" — the long form is ~200px and forced the
    // Date value onto two lines in the compact metadata strip.
    final dateFmt = DateFormat('EEE, MMM d, yyyy');
    final timeFmt = DateFormat('h:mm a');

    final effectiveDatetime = transaction.datetime?.toLocal();

    final displayMerchant = transaction.merchantName ?? transaction.title;
    final description = transaction.description?.trim();
    final showDescription = shouldShowDescription(
      displayMerchant,
      transaction.description,
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Hero — icon, merchant, amount, sitting directly on the sheet's own
        // plain background rather than inside a colored panel. A wash of the
        // category's accent color behind the whole block read as clutter
        // competing with the cards below it for attention; a lifted icon
        // badge is enough of a focal point on its own, and lets the
        // typography do the rest of the work.
        //
        // The status pill floats top-right via `Positioned` rather than
        // sitting in the centered column below the amount — it no longer
        // costs the flow a row of its own (a whole gap-plus-pill of vertical
        // space back for content that actually needs it), and "settled or
        // pending" reads more like metadata about the transaction than
        // something that belongs stacked underneath the headline number.
        // `SizedBox(width: double.infinity)` is what makes `right: 0` land on
        // the sheet's own padded edge rather than the (narrower) centered
        // content's edge — a bare `Stack` here sizes to its widest
        // non-positioned child, not to the available width.
        SizedBox(
          width: double.infinity,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Center(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    SizedBox(
                      width: 64,
                      height: 64,
                      child: iconUrl != null
                          ? ClipRRect(
                              borderRadius: BorderRadius.circular(18),
                              child: CachedNetworkImage(
                                imageUrl: iconUrl,
                                width: 64,
                                height: 64,
                                fit: BoxFit.cover,
                                errorWidget: (_, __, ___) => fallbackGlyph,
                              ),
                            )
                          : fallbackGlyph,
                    ),
                    const SizedBox(height: 16),

                    // Merchant name — description renders beneath only when it
                    // adds information beyond the merchant (e.g. "SQ
                    // *STARBUCKS 4412 LONDON" under "Starbucks"), never
                    // duplicated when they're effectively the same. Each is a
                    // CopyableLine so the text itself — not the text-plus-icon
                    // pair — sits centered under the avatar above, at any
                    // length.
                    CopyableLine(
                      text: displayMerchant,
                      copyValue: displayMerchant,
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: context.nc.textPrimary,
                        letterSpacing: -0.5,
                      ),
                      maxLines: 2,
                    ),
                    if (showDescription) ...[
                      const SizedBox(height: 4),
                      CopyableLine(
                        text: description!,
                        copyValue: description,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: context.nc.textMuted,
                        ),
                        maxLines: 1,
                      ),
                    ],
                    // What the amount below means for the totals, when it is
                    // not the obvious thing its sign says.
                    if (isTransfer ||
                        transaction.isRefund ||
                        transaction.isRefunded ||
                        transaction.isSplit ||
                        transaction.isSplitPayment) ...[
                      const SizedBox(height: 4),
                      Text(
                        isTransfer
                            ? 'Transfer between your accounts'
                            : transaction.isRefund
                            ? 'Refund · comes off your spending'
                            : transaction.isSplitPayment
                            ? 'Split payment · not counted as income'
                            : transaction.isSplit
                            ? _splitCaption(transaction)
                            : transaction.isFullyRefunded
                            ? 'Refunded in full'
                            : '${formatAmount(transaction.refundedAmount, transaction.isoCurrencyCode)} '
                                  'of ${formatAmount(transaction.displayAmount, transaction.isoCurrencyCode)} refunded',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: context.nc.textMuted,
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),

                    // The approximation sits *beside* the amount, baseline-
                    // aligned, rather than on its own line beneath it, so it
                    // never changes this block's height. It also must not
                    // shift the *amount's own position* by growing the row
                    // it's centered in — a mirrored, invisible clone on the
                    // amount's other side (the same trick `CopyableLine`
                    // uses for its copy icon) keeps both flanks equal width,
                    // so the amount sits exactly on the hero's centerline
                    // whether or not there's anything to approximate, and
                    // the real approximation only ever extends the row to
                    // the right.
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        IgnorePointer(
                          child: ExcludeSemantics(
                            child: Opacity(
                              opacity: 0,
                              child: _ApproxReportingAmount(
                                transaction: transaction,
                              ),
                            ),
                          ),
                        ),
                        Text(
                          isTransfer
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
                          style: TextStyle(
                            fontSize: 30,
                            fontWeight: FontWeight.w800,
                            // Muted for anything that isn't counted: a transfer
                            // between the user's own accounts, or a transaction
                            // typed Ignored.
                            color: transaction.kind.leavesTotals
                                ? context.nc.textMuted
                                : isIncome
                                ? context.nc.positive
                                : context.nc.textPrimary,
                            letterSpacing: -1.0,
                          ),
                        ),
                        _ApproxReportingAmount(transaction: transaction),
                      ],
                    ),
                  ],
                ),
              ),
              Positioned(
                top: 0,
                right: 0,
                child: _StatusBadge(pending: transaction.pending),
              ),
              // Mirrors the status pill across the hero. A fade rather than an
              // in-flow row, for the same reason the status pill floats: it is
              // metadata about the transaction, and it must not move the amount.
              Positioned(
                top: 0,
                left: 0,
                child: _IgnoredBadge(ignored: transaction.isIgnored),
              ),
            ],
          ),
        ),

        const SizedBox(height: 24),

        // Where and when — read-only, so it is one quiet strip rather than
        // three full-height rows competing with the things you can act on.
        _MetaStrip(
          account: transaction.account.isNotEmpty
              ? transaction.account
              : '••••',
          date: dateFmt.format(effectiveDatetime ?? transaction.date),
          time: effectiveDatetime != null
              ? timeFmt.format(effectiveDatetime)
              : null,
        ),

        const SizedBox(height: 20),

        // What it is and where it counts: category (where the money counted) and
        // subcategory (a finer label, chosen on its own), tags (how you file it
        // away) and type (normal, a transfer, a refund, sadaqah or ignored). What it
        // is paired with is not a row here, so a paired transaction's sheet is
        // exactly as tall as any other. No group titles: the rows say what they are.
        _RowCard(
          children: [
            CategoryRow(transaction: transaction, onEdit: onEdit),
            SubcategoryRow(transaction: transaction, onEdit: onEdit),
            TagsRow(transaction: transaction, onEdit: onEdit),
            TransactionKindRow(transaction: transaction, onEdit: onEdit),
          ],
        ),

        const SizedBox(height: 12),

        // What you attach to it.
        _RowCard(
          children: [
            // Linking only makes sense for money leaving the account — the
            // backend rejects linking an income transaction to a goal, and a
            // card payment (a transfer) is neither income nor real spending.
            if (!isIncome && !isTransfer)
              _GoalLinkRow(transaction: transaction, onEdit: onEdit),
            _NoteRow(transaction: transaction, onEdit: onEdit),
          ],
        ),
      ],
    );
  }
}
