import 'dart:async';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../utils/currency_format.dart';
import '../config/theme.dart';
import 'animated_sliver_list.dart' show kListItemMotion;
import '../models/account.dart';
import '../models/category.dart';
import '../models/goal.dart';
import '../models/tag.dart';
import '../providers/tags_provider.dart';
import '../providers/transaction_edits.dart';
import 'tags/tag_chip.dart';
import 'tags/tag_picker_sheet.dart';
import '../models/transaction.dart';
import '../providers/accounts_provider.dart';
import '../providers/auth_provider.dart';
import '../providers/categories_provider.dart';
import '../providers/data_refresh.dart';
import '../providers/goal_history_provider.dart';
import '../providers/goals_provider.dart';
import '../providers/review_provider.dart';
import '../providers/sadaqah_provider.dart';
import '../providers/transactions_provider.dart';
import '../router/app_router.dart' show goRouter;
import '../services/api_service.dart';
import '../services/root_container.dart';
import '../utils/category_color.dart';
import '../utils/category_icons.dart';
import '../utils/transaction_display.dart';
import 'categories/category_picker_sheet.dart';
import 'categories/subcategory_choice_sheet.dart';
import 'category_glyph.dart';
import 'copyable_line.dart';
import 'goal_icon.dart';
import 'top_toast.dart';
import 'transaction_kind_sheet.dart';
import 'transaction_list_item.dart';

/// Opens a bottom sheet with full transaction details.
///
/// [seed] — the row the caller just tapped — is not a placeholder to be
/// discarded once "real" data arrives; it **is** real data, fetched at most a
/// page-load ago, and by this point in the app it already carries everything
/// the sheet renders (merchant, amount, category, tags, sadaqah, goal link,
/// note — see mobile/CLAUDE.md's "The transaction list carries tag ids" and
/// the currency-conversion work alongside it). So the sheet shows it
/// immediately, full detail, on the very first frame — no skeleton, because
/// there is nothing here actually unknown. See [_TransactionDetailSheetState]
/// for the one thing that *is* fetched in the background.
/// An edit made inside the sheet is published on the shared channel (see
/// `providers/transaction_edits.dart`), not handed to a callback: the review
/// deck, the Wallet list and this sheet's own copy all hear it from there, so
/// a caller holding the same transaction elsewhere needs nothing wired.
///
/// [markSeenOnOpen] defaults to true — opening a transaction from the Wallet
/// list is seeing it (see [_TransactionDetailSheetState._markSeenOnOpen]).
/// The review deck passes false: a card it merely opens for a closer look
/// has not been swiped, dismissed, or bulk-acknowledged yet, and none of
/// those happened just because the sheet was opened over it.
Future<void> showTransactionDetail(
  BuildContext context,
  Transaction seed, {
  bool markSeenOnOpen = true,
}) {
  // Let go of whatever field holds focus (the Wallet search box, typically)
  // *before* the route is pushed. Flutter restores a popped route's previously
  // focused node, so a field left focused here would be handed focus back the
  // moment the sheet closes and Android would raise the keyboard over a screen
  // the user only wanted to return to.
  FocusManager.instance.primaryFocus?.unfocus();
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    backgroundColor: context.nc.surface,
    isScrollControlled: true,
    // Bounds the sheet by the top safe area (status bar / notch): without it a
    // scroll-controlled sheet may extend under them. Together with the scroll
    // view inside, a sheet taller than the screen scrolls instead of clipping.
    useSafeArea: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetCtx) =>
        _TransactionDetailSheet(seed: seed, markSeenOnOpen: markSeenOnOpen),
  );
}

// ── Sheet ─────────────────────────────────────────────────────────────────────

class _TransactionDetailSheet extends ConsumerStatefulWidget {
  final Transaction seed;
  final bool markSeenOnOpen;

  const _TransactionDetailSheet({
    required this.seed,
    this.markSeenOnOpen = true,
  });

  @override
  ConsumerState<_TransactionDetailSheet> createState() =>
      _TransactionDetailSheetState();
}

class _TransactionDetailSheetState
    extends ConsumerState<_TransactionDetailSheet> {
  /// Starts as the seed and is replaced wholesale by [_refresh] on success —
  /// never gated behind a loading/error branch, because the seed alone is
  /// already a complete, correct, fully-interactive sheet. This is what
  /// makes every field's layout fixed from the first frame: nothing here
  /// ever transitions from "unknown" to "known", only (rarely, silently)
  /// from "known" to "freshly confirmed known".
  late Transaction _tx = widget.seed;

  @override
  void initState() {
    super.initState();
    // This sheet's own copy takes every edit published for its transaction —
    // its own rows', the review deck's, the Wallet list's — from the shared
    // channel, so it never has to be told about them one surface at a time.
    _editsSub = ref.read(transactionEditsProvider).stream.listen((e) {
      if (e.id == widget.seed.id && mounted) setState(() => _tx = e.edit(_tx));
    });
    _markSeenOnOpen();
    _refresh();
  }

  StreamSubscription<TransactionEditEvent>? _editsSub;

  @override
  void dispose() {
    _editsSub?.cancel();
    super.dispose();
  }

  /// Opening a transaction is seeing it. Only while review is on (otherwise
  /// seen/unseen is invisible and there is nothing to record). No API call of
  /// its own: `_refresh` below fires the transaction detail GET regardless,
  /// and the server now marks a row seen as a side effect of that same GET
  /// (see api/CLAUDE.md) — so this only has to reflect it locally, at once,
  /// in the sheet and in the Wallet list, rather than wait on a round trip.
  ///
  /// The Wallet-list patch is deferred with `Future.microtask` — **not**
  /// merely routed through `rootContainer` instead of `ref`, which was tried
  /// first and does not work: `rootContainer` (`services/root_container.dart`)
  /// is handed to the app via `UncontrolledProviderScope`, so it *is* the
  /// same container the widget tree builds against, and Riverpod's "tried to
  /// modify a provider while the widget tree was building" assertion is keyed
  /// off the container's build phase, not off which reference reached it.
  /// The only real fix — the one the assertion's own message recommends — is
  /// to run the mutation after this frame finishes, which a microtask does.
  /// `rootContainer`, not `ref`, is still right for *that* deferred call: by
  /// the time it runs the sheet may already be closed and disposed, and
  /// `ref.read` on a disposed `ConsumerState` throws `StateError` where
  /// `rootContainer.read` does not (see [applyTransactionKind]).
  /// `_tx` itself is plain local state, so setting it directly is fine.
  void _markSeenOnOpen() {
    if (!widget.markSeenOnOpen ||
        widget.seed.seen ||
        !ref.read(reviewModeProvider).isOn)
      return;
    _tx = _tx.withSeen(true);
    Future.microtask(() {
      rootContainer
          .read(transactionsProvider.notifier)
          .onTransactionSeenChanged(widget.seed.id, true);
    });
  }

  /// A row's successful edit, said once to the whole app — the Wallet list, the
  /// review deck, and this sheet's own [_tx] all take it from the shared channel
  /// (see transaction_edits.dart), so this sheet neither patches any of them nor
  /// needs to be open for the rest to hear it: the write already succeeded
  /// server-side by the time a row calls this.
  void _applyEdit(Transaction Function(Transaction current) edit) {
    transactionEditsFor(context).publish(widget.seed.id, edit);
  }

  /// A **silent** background refresh, not a loading gate. It exists for
  /// exactly two things the seed can never carry: the reporting-currency
  /// approximation (server-computed, see `_ApproxReportingAmount`) and the
  /// rare case where this row changed elsewhere since the list was last
  /// fetched. Both are genuinely optional — the sheet is already fully
  /// correct and fully usable without either — so a failure here is
  /// swallowed rather than surfaced: replacing a working, fully-interactive
  /// sheet with `FetchErrorState` because a *bonus* figure couldn't be
  /// confirmed would take away something that already works in order to
  /// complain about something that was never required.
  Future<void> _refresh() async {
    try {
      final fresh = await TransactionsApi.fetchTransaction(
        widget.seed.id,
        markSeen: widget.markSeenOnOpen,
      );
      // Seen is edited on this sheet (and set by opening it), so the local value
      // wins over a fetch that may have been answered before that write landed.
      if (mounted) setState(() => _tx = fresh.withSeen(_tx.seen));
    } catch (_) {
      // Nothing to do — see doc comment above. The seed keeps showing.
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: context.nc.border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 16),
            // Flexible + a scroll view: bounded by the safe area (see
            // `showTransactionDetail`), so a sheet taller than the screen —
            // small phone, large text, a long list of refunds — scrolls inside
            // instead of running under the status bar.
            Flexible(
              child: SingleChildScrollView(
                child: TransactionDetailContent(
                  transaction: _tx,
                  onEdit: _applyEdit,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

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
    final iconUrl = isTransfer ? null : transaction.categoryIconUrl;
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

// ── Row card ─────────────────────────────────────────────────────────────────

/// One shared grouped-list card — a surfaceAlt container with dividers
/// auto-inserted between rows, so a section reads as one continuous card
/// rather than a stack of individually-bordered rows.
class _RowCard extends StatelessWidget {
  final List<Widget> children;

  const _RowCard({required this.children});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: context.nc.surfaceAlt,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            children[i],
            if (i < children.length - 1)
              Divider(
                height: 1,
                indent: 16,
                endIndent: 16,
                color: context.nc.border,
              ),
          ],
        ],
      ),
    );
  }
}

/// Shared row shell for the actions card: icon, title (+ optional subtitle),
/// trailing control. Padding is fixed regardless of content so a row never
/// changes size when its state changes (e.g. goal linked vs. not).
class _ActionRow extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String title;
  final String? subtitle;
  final Widget trailing;
  final VoidCallback? onTap;
  final bool busy;

  /// Replaces the round icon plate, for a row that has a picture of its own to show (a linked
  /// goal's badge). It is the same 34pt as the plate, so the rows still line up.
  final Widget? leading;

  const _ActionRow({
    required this.icon,
    required this.iconColor,
    required this.title,
    this.subtitle,
    required this.trailing,
    required this.onTap,
    this.busy = false,
    this.leading,
  });

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: busy ? 0.6 : 1.0,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: busy ? null : onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                leading ??
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: iconColor.withValues(alpha: 0.12),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(icon, size: 16, color: iconColor),
                    ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: context.nc.textPrimary,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (subtitle != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          subtitle!,
                          style: TextStyle(
                            fontSize: 12,
                            color: context.nc.textMuted,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                trailing,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The trailing "opens something" chevron, shared by every tappable row so
/// they can't drift to different sizes (they had: 18 here, 20 there). One
/// size, one colour. Its box height is close enough to the rows' value-text
/// line box that the outer [_ActionRow] Row's centre alignment lands it on
/// the text's optical centre without a magic pixel nudge.
class _RowChevron extends StatelessWidget {
  const _RowChevron();

  @override
  Widget build(BuildContext context) {
    return Icon(
      Icons.chevron_right_rounded,
      size: 18,
      color: context.nc.textMuted,
    );
  }
}

/// The compact pill presentation [CategoryRow], [TagsRow], [SadaqahToggleRow]
/// and [TransactionKindRow] switch to when built with `compact: true` — used
/// by the review deck, which sits its editing controls directly on a
/// colour-washed card rather than a boxed white list the way the sheet does.
/// Only the *rendering* differs: every one of those widgets keeps its own
/// state and network calls untouched, so this is never a second
/// implementation of "save a category" or "toggle sadaqah" to drift out of
/// sync with the sheet's — it's the same `State`, a different `build()`
/// branch. `active` means "filled, in `color`" — the toggle rows pass their
/// current on/off value; `Category`/`Tags`, which always show *something*
/// rather than being a switch, always pass `true`.
class _ChipControl extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String label;
  final bool active;
  final VoidCallback? onTap;
  final bool busy;

  const _ChipControl({
    required this.icon,
    required this.color,
    required this.label,
    required this.active,
    required this.onTap,
    this.busy = false,
  });

  @override
  Widget build(BuildContext context) {
    final fg = active ? color : Colors.white;
    return Opacity(
      opacity: busy ? 0.6 : 1,
      // A tap here can change `label` (a picked category, a tag count) to
      // something a different width — the whole point of quick-action chips
      // is that they're tapped in place, repeatedly, without the layout
      // around them jumping. AnimatedSize eases the pill's own size across
      // that change instead of snapping to it, and — since it's a plain
      // relayout, not a transform — every sibling in the same Wrap/Row
      // reflows smoothly alongside it for free.
      child: AnimatedSize(
        duration: kListItemMotion,
        curve: Curves.easeOutCubic,
        alignment: Alignment.center,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(100),
            onTap: busy ? null : onTap,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: active
                    ? Colors.white
                    : Colors.white.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(100),
                border: active
                    ? null
                    : Border.all(color: Colors.white.withValues(alpha: 0.4)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 15, color: fg),
                  const SizedBox(width: 6),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 120),
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: fg,
                      ),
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

// ── Category and subcategory ─────────────────────────────────────────────────

class CategoryRow extends ConsumerStatefulWidget {
  final Transaction transaction;
  final TxEdit onEdit;
  final bool compact;

  const CategoryRow({
    required this.transaction,
    required this.onEdit,
    this.compact = false,
  });

  @override
  ConsumerState<CategoryRow> createState() => CategoryRowState();
}

class CategoryRowState extends ConsumerState<CategoryRow> {
  late String? _categoryId = widget.transaction.categoryId;
  bool _busy = false;
  bool _editedLocally = false;

  @override
  void didUpdateWidget(covariant CategoryRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    // The sheet's silent background refresh (`_TransactionDetailSheetState._refresh`)
    // replaces `_tx` wholesale once the real fetch lands, which is what's supposed
    // to correct a stale seed (e.g. reopening this sheet from a list — like Deen >
    // Sadaqah's own cached feed — that wasn't patched after an earlier edit made
    // elsewhere). Without this, `_categoryId` stays locked to whatever it was
    // seeded with at construction and never picks up the correction. Skipped while
    // a local edit is in flight or already committed, so it can't clobber the very
    // change the user just made in this same sheet — unless the category itself
    // moved since.
    final moved =
        oldWidget.transaction.categoryId != widget.transaction.categoryId;
    if (!_busy &&
        (!_editedLocally || moved) &&
        !identical(oldWidget.transaction, widget.transaction)) {
      _categoryId = widget.transaction.categoryId;
    }
  }

  Future<void> _pick() async {
    if (_busy) return;
    final previous = _categoryId;
    await pickCategoryFor(
      context,
      widget.transaction,
      widget.onEdit,
      categoryId: _categoryId,
      onStart: (chosen) => setState(() {
        _categoryId = chosen.id;
        _busy = true;
        _editedLocally = true;
      }),
      onSaved: (result) {
        if (!mounted) return;
        setState(() => _categoryId = result.categoryId);
      },
      onFailed: () {
        if (!mounted) return;
        setState(() {
          _categoryId = previous;
          _editedLocally = false;
        });
      },
    );
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final categories = ref.watch(categoriesConfigProvider).categories;
    final codeNames = ref.watch(categoryNamesProvider);
    final current = _categoryId == null
        ? null
        : categories.where((c) => c.id == _categoryId).firstOrNull;

    // Never `?? widget.transaction.categoryName` bare — that's the raw,
    // never-overwritten Plaid detailed code (`bank_transactions.category`,
    // e.g. "TRANSFER_OUT_TRANSFER_OUT_FROM_APPS"), which must not reach the
    // UI. When the resolved id misses, fall through the server's raw-code →
    // display-name map first; only a genuine cold start (no `/auth/me` yet)
    // or a code this binary doesn't know still shows the raw string.
    final raw = widget.transaction.category;
    final label =
        current?.name ??
        (raw != null ? codeNames[raw] : null) ??
        widget.transaction.categoryName;

    if (widget.compact) {
      return _ChipControl(
        icon: current != null
            ? iconForSlug(current.icon)
            : Icons.category_outlined,
        color: current != null
            ? parseCategoryColor(current.color, NafiaColors.brand)
            : NafiaColors.brand,
        label: label,
        active: true,
        onTap: _pick,
        busy: _busy,
      );
    }

    return _ActionRow(
      icon: current != null
          ? iconForSlug(current.icon)
          : Icons.category_outlined,
      iconColor: current != null
          ? parseCategoryColor(current.color, NafiaColors.brand)
          : context.nc.textMuted,
      title: 'Category',
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Bounded + ellipsized — the trailing slot
          // sits after an `Expanded` title with no width of its own, so an
          // unconstrained long value (a raw code, or just a long custom
          // category name) pushed the row past its edge ("RIGHT OVERFLOWED").
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 180),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: context.nc.textSecondary,
                height: 1.2,
              ),
              textAlign: TextAlign.end,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 4),
          const _RowChevron(),
        ],
      ),
      onTap: _pick,
      busy: _busy,
    );
  }
}

/// The transaction's subcategory — chosen on its own, so it need not be one of
/// the category's usual ones. When it is from another category the row says so
/// ("Usually in Travel"); one a person chose says that too, and the picker can
/// hand it back to the bank.
class SubcategoryRow extends ConsumerStatefulWidget {
  final Transaction transaction;
  final TxEdit onEdit;

  const SubcategoryRow({
    super.key,
    required this.transaction,
    required this.onEdit,
  });

  @override
  ConsumerState<SubcategoryRow> createState() => SubcategoryRowState();
}

class SubcategoryRowState extends ConsumerState<SubcategoryRow> {
  late String? _subcategoryId = widget.transaction.subcategoryId;
  late bool _manual = widget.transaction.subcategoryManual;
  bool _busy = false;
  bool _editedLocally = false;

  @override
  void didUpdateWidget(covariant SubcategoryRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Same reconciliation as [CategoryRowState]: take a corrected seed, but not
    // over a change made here that is in flight or already committed.
    final moved =
        oldWidget.transaction.subcategoryId !=
            widget.transaction.subcategoryId ||
        oldWidget.transaction.subcategoryManual !=
            widget.transaction.subcategoryManual;
    if (!_busy &&
        (!_editedLocally || moved) &&
        !identical(oldWidget.transaction, widget.transaction)) {
      _subcategoryId = widget.transaction.subcategoryId;
      _manual = widget.transaction.subcategoryManual;
    }
  }

  Future<void> _pick() async {
    if (_busy) return;
    final previous = (_subcategoryId, _manual);
    await pickSubcategoryFor(
      context,
      widget.transaction,
      widget.onEdit,
      subcategoryId: _subcategoryId,
      manual: _manual,
      onStart: (choice) => setState(() {
        if (choice.subcategory != null) {
          _subcategoryId = choice.subcategory!.id;
          _manual = true;
        }
        _busy = true;
        _editedLocally = true;
      }),
      onSaved: (result) {
        if (!mounted) return;
        setState(() {
          _subcategoryId = result.subcategoryId ?? _subcategoryId;
          _manual = result.subcategoryManual;
        });
      },
      onFailed: () {
        if (!mounted) return;
        setState(() {
          _subcategoryId = previous.$1;
          _manual = previous.$2;
          _editedLocally = false;
        });
      },
    );
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(categoriesConfigProvider);
    final sub = _subcategoryId == null
        ? null
        : state.subcategories.where((s) => s.id == _subcategoryId).firstOrNull;
    final parent = sub == null
        ? null
        : state.categories.where((c) => c.id == sub.categoryId).firstOrNull;
    final elsewhere =
        parent != null &&
        widget.transaction.categoryId != null &&
        parent.id != widget.transaction.categoryId;
    final subtitle = [
      if (elsewhere) 'Usually in ${parent.name}',
      if (_manual) 'Chosen by you',
    ].join(' · ');
    return _ActionRow(
      icon: Icons.label_outline_rounded,
      iconColor: parent != null
          ? parseCategoryColor(parent.color, NafiaColors.brand)
          : context.nc.textMuted,
      title: 'Subcategory',
      subtitle: subtitle.isEmpty ? null : subtitle,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 160),
            child: Text(
              sub?.name ?? 'Automatic',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: context.nc.textSecondary,
                height: 1.2,
              ),
              textAlign: TextAlign.end,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 4),
          const _RowChevron(),
        ],
      ),
      onTap: _pick,
      busy: _busy,
    );
  }
}

/// Opens the category picker for [transaction] and files it under the category
/// the user picks. Only the category changes: its subcategory is a separate
/// choice (see [pickSubcategoryFor]). The server's answer is published on the
/// shared channel, so every copy of the transaction moves together;
/// [onStart]/[onSaved]/[onFailed] let a row show the choice at once and take it
/// back if the write fails. [categoryId] is what the caller shows now (default:
/// the transaction's own).
Future<void> pickCategoryFor(
  BuildContext context,
  Transaction transaction,
  TxEdit onEdit, {
  String? categoryId,
  void Function(Category chosen)? onStart,
  void Function(FilingResult result)? onSaved,
  VoidCallback? onFailed,
}) async {
  final current = categoryId ?? transaction.categoryId;
  final chosen = await showCategoryPickerSheet(
    context,
    selectedId: current,
    title: 'Category',
    subtitle: 'Where this money counts in your budgets and reports.',
  );
  if (chosen == null || chosen.id == current) return;
  onStart?.call(chosen);
  if (!context.mounted) return;
  await _saveFiling(
    context,
    transaction,
    onEdit,
    categoryId: chosen.id,
    failure: 'Could not update category.',
    onSaved: onSaved,
    onFailed: onFailed,
  );
}

/// Opens the subcategory picker for [transaction] — any subcategory, whichever
/// category it is usually filed under — and files it under the one picked,
/// leaving its category alone. A subcategory a person chose ([manual]) can be
/// handed back to the bank from the picker. Callbacks as for [pickCategoryFor].
Future<void> pickSubcategoryFor(
  BuildContext context,
  Transaction transaction,
  TxEdit onEdit, {
  String? subcategoryId,
  bool? manual,
  void Function(SubcategoryChoice choice)? onStart,
  void Function(FilingResult result)? onSaved,
  VoidCallback? onFailed,
}) async {
  final current = subcategoryId ?? transaction.subcategoryId;
  final isManual = manual ?? transaction.subcategoryManual;
  final choice = await showSubcategoryChoiceSheet(
    context,
    selectedId: current,
    selectedNote: isManual ? 'Chosen by you' : null,
    categoryId: transaction.categoryId,
    automaticLabel: isManual ? 'Automatic' : null,
    automaticNote: 'What your bank says',
  );
  if (choice == null) return;
  if (choice.subcategory == null
      ? !isManual
      : choice.subcategory!.id == current) {
    return;
  }
  onStart?.call(choice);
  if (!context.mounted) return;
  await _saveFiling(
    context,
    transaction,
    onEdit,
    subcategoryId: choice.subcategory?.id,
    resetSubcategory: choice.subcategory == null,
    failure: 'Could not update subcategory.',
    onSaved: onSaved,
    onFailed: onFailed,
  );
}

Future<void> _saveFiling(
  BuildContext context,
  Transaction transaction,
  TxEdit onEdit, {
  String? categoryId,
  String? subcategoryId,
  bool resetSubcategory = false,
  required String failure,
  void Function(FilingResult result)? onSaved,
  VoidCallback? onFailed,
}) async {
  try {
    final result = await CategoriesApi.setTransactionCategory(
      transaction.id,
      categoryId: categoryId,
      subcategoryId: subcategoryId,
      resetSubcategory: resetSubcategory,
    );
    // Said to the whole app the moment the write lands, so the Wallet list
    // patches this one row where it stands — no refetch, which would reset it
    // to page 0. `onEdit` falls back to the app's container once a sheet is
    // closed (see [transactionEditsFor]).
    onEdit(
      (t) => t.withFiling(
        categoryId: result.categoryId,
        subcategoryId: result.subcategoryId,
        subcategoryManual: result.subcategoryManual,
      ),
    );
    onSaved?.call(result);
    // Budgets, Home and Insights follow; rootContainer so a closed sheet can't
    // swallow it (see [applyTransactionKind]).
    rootContainer
        .read(dataRefreshProvider.notifier)
        .refresh(refetchTransactions: false)
        .catchError((_) {});
  } catch (_) {
    onFailed?.call();
    final toastContext = context.mounted
        ? context
        : goRouter.routerDelegate.navigatorKey.currentContext;
    if (toastContext != null && toastContext.mounted) {
      showTopToast(toastContext, message: failure);
    }
  }
}

// ── Goal link ─────────────────────────────────────────────────────────────────

/// Sentinel returned by the picker sheet to mean "remove the existing link",
/// distinguishable from any real goal id (a UUID) and from `null` (cancelled).
const _unlinkGoalMarker = '__unlink_goal__';

class _GoalLinkRow extends ConsumerStatefulWidget {
  final Transaction transaction;
  final TxEdit onEdit;

  const _GoalLinkRow({required this.transaction, required this.onEdit});

  @override
  ConsumerState<_GoalLinkRow> createState() => _GoalLinkRowState();
}

class _GoalLinkRowState extends ConsumerState<_GoalLinkRow> {
  late String? _goalId = widget.transaction.goalId;
  bool _busy = false;
  bool _editedLocally = false;

  @override
  void didUpdateWidget(covariant _GoalLinkRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    // See CategoryRowState.didUpdateWidget — same fix, same reason.
    if (!_editedLocally &&
        !identical(oldWidget.transaction, widget.transaction)) {
      _goalId = widget.transaction.goalId;
    }
  }

  Future<void> _setLink(String? goalId) async {
    if (_busy || goalId == _goalId) return;
    final previous = _goalId;
    setState(() {
      _goalId = goalId;
      _busy = true;
      _editedLocally = true;
    });
    try {
      await TransactionsApi.setTransactionGoalLink(widget.transaction.id, goalId);
      // Goal totals are recomputed server-side from linked transactions on
      // next read, so just invalidate rather than patching cached progress —
      // both the old and new goal's numbers may have changed. rootContainer,
      // not `ref` — see [applyTransactionKind]: a closed sheet must
      // not swallow these after a write that already succeeded.
      rootContainer.invalidate(goalsProvider);
      if (previous != null)
        rootContainer.invalidate(goalHistoryProvider(previous));
      if (goalId != null) rootContainer.invalidate(goalHistoryProvider(goalId));
      widget.onEdit((t) => t.withGoalLink(goalId));
    } catch (_) {
      if (mounted) {
        setState(() {
          _goalId = previous;
          _editedLocally = false;
        });
        showTopToast(context, message: 'Could not update goal link.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openPicker() async {
    final goals = ref.read(goalsProvider).goals;
    // Removing the link happens inside the picker (there's no separate "x"
    // on the row itself), so the row's layout never changes shape based on
    // whether a goal is currently linked.
    final selected = await _showGoalPicker(
      context,
      goals,
      currentGoalId: _goalId,
    );
    if (selected == null) return;
    await _setLink(selected == _unlinkGoalMarker ? null : selected);
  }

  @override
  Widget build(BuildContext context) {
    final goals = ref.watch(goalsProvider).goals;
    final linkedGoal = goals.where((g) => g.id == _goalId).firstOrNull;

    return _ActionRow(
      icon: Icons.flag_outlined,
      iconColor: linkedGoal != null ? NafiaColors.brand : context.nc.textMuted,
      title: 'Link to a Goal',
      leading: linkedGoal == null
          ? null
          : GoalIconBadge.forGoal(linkedGoal, size: 34),
      subtitle: linkedGoal?.name ?? 'Not linked',
      trailing: const _RowChevron(),
      onTap: _openPicker,
      busy: _busy,
    );
  }
}

Future<String?> _showGoalPicker(
  BuildContext context,
  List<Goal> goals, {
  required String? currentGoalId,
}) {
  if (goals.isEmpty) {
    showTopToast(
      context,
      message: 'Create a goal first to link this purchase to it.',
    );
    return Future.value(null);
  }

  return showModalBottomSheet<String>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: context.nc.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetCtx) => DraggableScrollableSheet(
      initialChildSize: 0.55,
      minChildSize: 0.3,
      maxChildSize: 0.85,
      expand: false,
      builder: (_, scrollController) => Column(
        children: [
          const SizedBox(height: 12),
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: context.nc.border,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 20),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Link to a goal',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: context.nc.textPrimary,
                  letterSpacing: -0.5,
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Expanded(
            child: ListView.builder(
              controller: scrollController,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: goals.length + (currentGoalId != null ? 1 : 0),
              itemBuilder: (_, index) {
                if (currentGoalId != null && index == 0) {
                  return ListTile(
                    onTap: () => Navigator.pop(sheetCtx, _unlinkGoalMarker),
                    leading: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: context.nc.muted,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        Icons.link_off_rounded,
                        color: context.nc.textMuted,
                        size: 18,
                      ),
                    ),
                    title: Text(
                      'Remove link',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: context.nc.textPrimary,
                      ),
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  );
                }
                final goal = goals[index - (currentGoalId != null ? 1 : 0)];
                final isSelected = goal.id == currentGoalId;
                return ListTile(
                  onTap: () => Navigator.pop(sheetCtx, goal.id),
                  leading: GoalIconBadge.forGoal(goal, size: 40),
                  title: Text(
                    goal.name,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: context.nc.textPrimary,
                    ),
                  ),
                  trailing: isSelected
                      ? const Icon(
                          Icons.check_rounded,
                          color: NafiaColors.brand,
                          size: 20,
                        )
                      : null,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    ),
  );
}

// ── Note ──────────────────────────────────────────────────────────────────────

/// Hard cap on a transaction note, kept in lock-step with the backend
/// (`FinanceService.setNote`) and the `bank_transactions.notes VARCHAR(500)`
/// column. Enforced here at the input (`maxLength`) and again before submit.
const int kTransactionNoteMaxLength = 500;

class _NoteRow extends ConsumerStatefulWidget {
  final Transaction transaction;
  final TxEdit onEdit;

  const _NoteRow({required this.transaction, required this.onEdit});

  @override
  ConsumerState<_NoteRow> createState() => _NoteRowState();
}

class _NoteRowState extends ConsumerState<_NoteRow> {
  late String? _note = widget.transaction.notes;
  bool _busy = false;
  bool _editedLocally = false;

  @override
  void didUpdateWidget(covariant _NoteRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    // See CategoryRowState.didUpdateWidget — same fix, same reason.
    if (!_editedLocally &&
        !identical(oldWidget.transaction, widget.transaction)) {
      _note = widget.transaction.notes;
    }
  }

  Future<void> _setNote(String? value) async {
    if (_busy || value == _note) return;
    final previous = _note;
    setState(() {
      _note = value;
      _busy = true;
      _editedLocally = true;
    });
    try {
      await TransactionsApi.setTransactionNote(widget.transaction.id, value);
      widget.onEdit((t) => t.withNotes(value));
    } catch (_) {
      if (mounted) {
        setState(() {
          _note = previous;
          _editedLocally = false;
        });
        showTopToast(context, message: 'Could not update note.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openEditor() async {
    final result = await _showNoteEditorSheet(context, initial: _note);
    if (result == null) return; // cancelled
    var trimmed = result.trim();
    if (trimmed.length > kTransactionNoteMaxLength) {
      trimmed = trimmed.substring(0, kTransactionNoteMaxLength);
    }
    await _setNote(trimmed.isEmpty ? null : trimmed);
  }

  @override
  Widget build(BuildContext context) {
    final hasNote = _note != null && _note!.isNotEmpty;
    return _ActionRow(
      icon: Icons.sticky_note_2_outlined,
      iconColor: hasNote ? NafiaColors.brand : context.nc.textMuted,
      title: 'Note',
      subtitle: hasNote ? _note : 'Add a note',
      trailing: const _RowChevron(),
      onTap: _openEditor,
      busy: _busy,
    );
  }
}

Future<String?> _showNoteEditorSheet(
  BuildContext context, {
  required String? initial,
}) {
  return showModalBottomSheet<String>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: context.nc.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetCtx) => _NoteEditorSheet(initial: initial),
  );
}

class _NoteEditorSheet extends StatefulWidget {
  final String? initial;

  const _NoteEditorSheet({required this.initial});

  @override
  State<_NoteEditorSheet> createState() => _NoteEditorSheetState();
}

class _NoteEditorSheetState extends State<_NoteEditorSheet> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initial ?? '',
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bottom =
        MediaQuery.viewInsetsOf(context).bottom +
        MediaQuery.paddingOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(24, 0, 24, 24 + bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 12),
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: context.nc.border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 20),
          Text(
            'Note',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: context.nc.textPrimary,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _controller,
            autofocus: true,
            maxLength: kTransactionNoteMaxLength,
            maxLines: 4,
            minLines: 3,
            textCapitalization: TextCapitalization.sentences,
            style: TextStyle(fontSize: 15, color: context.nc.textPrimary),
            decoration: InputDecoration(
              hintText: "e.g. Gift for mom's birthday",
              hintStyle: TextStyle(color: context.nc.textMuted),
              filled: true,
              fillColor: context.nc.muted,
              counterStyle: TextStyle(
                fontSize: 11,
                color: context.nc.textMuted,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(
                  color: NafiaColors.brand,
                  width: 1.5,
                ),
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 14,
              ),
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            height: 50,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: NafiaGradients.brand,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () {
                    final text = _controller.text;
                    Navigator.of(context).pop(
                      text.length > kTransactionNoteMaxLength
                          ? text.substring(0, kTransactionNoteMaxLength)
                          : text,
                    );
                  },
                  child: const Center(
                    child: Text(
                      'Save',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Reporting-currency approximation ────────────────────────────────────────

/// "≈ £X" beside the hero amount, baseline-aligned to it, when the
/// transaction's own currency differs from the caller's reporting one —
/// same native-row/converted-equivalent contract as `_LinkedTxAmount` (goal
/// history) and Amanah: the big number is always the transaction's real,
/// native amount; this is purely an approximation for a user who thinks in a
/// different currency. The decision and formatting live in
/// [approxReportingAmountLabel] (a pure, unit-tested function) — this widget
/// only renders whatever it returns.
///
/// Deliberately a *sibling* of the amount in the same `Row`, not a second
/// line beneath it — a line break would make this block's height depend on
/// whether the label is showing, which nudges the status badge below it up
/// or down depending on the transaction's currency. Collapses to
/// `SizedBox.shrink()` (zero size, not just zero *height*) rather than
/// reserved space when there's nothing to show, so the row is exactly as
/// wide as the amount alone in the common single-currency case and the pair
/// still reads as one centered unit either way.
///
/// Arrives on the **same** detail-endpoint payload as everything else in
/// this sheet — there is no separate fetch and so no skeleton of its own —
/// but it fades in rather than appearing as a flat, instant part of the
/// block, since a number popping in beside the hero amount with no
/// transition reads like a layout glitch rather than a deliberate reveal.
class _ApproxReportingAmount extends StatelessWidget {
  final Transaction transaction;
  const _ApproxReportingAmount({required this.transaction});

  @override
  Widget build(BuildContext context) {
    final label = approxReportingAmountLabel(transaction);
    if (label == null) return const SizedBox.shrink();

    return _FadeInOnce(
      child: Padding(
        padding: const EdgeInsets.only(left: 8),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: context.nc.textMuted,
          ),
        ),
      ),
    );
  }
}

/// Fades its child in once, on first build — for a piece of content that's
/// already fully loaded (no async gap of its own) but still deserves a
/// deliberate entrance rather than popping in flat.
class _FadeInOnce extends StatefulWidget {
  final Widget child;
  const _FadeInOnce({required this.child});

  @override
  State<_FadeInOnce> createState() => _FadeInOnceState();
}

class _FadeInOnceState extends State<_FadeInOnce> {
  double _opacity = 0;

  @override
  void initState() {
    super.initState();
    // Deferred a frame rather than started at opacity 1 in `initState`:
    // AnimatedOpacity only animates a *change* to its target, so the first
    // frame has to actually paint at 0 before the jump to 1 is scheduled.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _opacity = 1);
    });
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      opacity: _opacity,
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOut,
      child: widget.child,
    );
  }
}

// ── Status badge ─────────────────────────────────────────────────────────────

class _StatusBadge extends StatelessWidget {
  final bool pending;
  const _StatusBadge({required this.pending});

  @override
  Widget build(BuildContext context) {
    final color = pending ? context.nc.warning : context.nc.positive;
    final bg = pending ? context.nc.warningSurface : context.nc.positiveSurface;
    final icon = pending ? Icons.schedule_rounded : Icons.check_circle_rounded;
    final label = pending ? 'Pending' : 'Settled';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

/// The "Ignored" pill in the hero's top-left corner, mirroring [_StatusBadge]
/// on the right. It fades in and out rather than being inserted into the flow,
/// so changing the type never moves the amount or anything below it.
class _IgnoredBadge extends StatelessWidget {
  final bool ignored;
  const _IgnoredBadge({required this.ignored});

  @override
  Widget build(BuildContext context) {
    final color = context.nc.textSecondary;
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 200),
      opacity: ignored ? 1 : 0,
      child: IgnorePointer(
        child: Semantics(
          label: ignored ? 'Ignored, left out of income and spending' : null,
          excludeSemantics: !ignored,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: context.nc.muted,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.visibility_off_rounded, size: 14, color: color),
                const SizedBox(width: 5),
                Text(
                  'Ignored',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: color,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ── Where & when ─────────────────────────────────────────────────────────────

/// Account and date as one quiet strip: two labelled cells split by a hairline.
/// It is read-only, so it deliberately doesn't borrow the tappable rows' shape
/// (icon plate, chevron) — that shape means "you can do something here".
class _MetaStrip extends StatelessWidget {
  final String account;
  final String date;
  final String? time;

  const _MetaStrip({required this.account, required this.date, this.time});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: context.nc.surfaceAlt,
        borderRadius: BorderRadius.circular(16),
      ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: _MetaCell(
                icon: Icons.account_balance_outlined,
                label: 'Account',
                value: account,
              ),
            ),
            Container(
              width: 1,
              margin: const EdgeInsets.symmetric(horizontal: 12),
              color: context.nc.border,
            ),
            Expanded(
              child: _MetaCell(
                icon: Icons.calendar_today_outlined,
                label: 'Date',
                value: date,
                detail: time,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MetaCell extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final String? detail;

  const _MetaCell({
    required this.icon,
    required this.label,
    required this.value,
    this.detail,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 1),
          child: Icon(icon, size: 16, color: context.nc.textMuted),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label.toUpperCase(),
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.5,
                  color: context.nc.textMuted,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: context.nc.textPrimary,
                  height: 1.25,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              if (detail != null) ...[
                const SizedBox(height: 1),
                Text(
                  detail!,
                  style: TextStyle(fontSize: 12, color: context.nc.textMuted),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

// ── Kind ─────────────────────────────────────────────────────────────────────

/// Saves [choice] as what [transaction] is, and says so on the shared edit
/// channel (see `providers/transaction_edits.dart`) for **every row the change
/// moved**, not only this one: the server answers with the row and the other
/// rows it let go of or now points at (a transfer's other half, the purchase a
/// refund stopped or started giving back), each as it now stands, and each
/// holder — the Wallet list, the review deck, an open sheet — takes the server's
/// word for those kind facets rather than predicting what its release rules did.
/// The refresh sweep still runs, because a transfer or refund moves income,
/// spending, budgets and Reports. The server has already refreshed every month
/// the change moved before it answers. Returns whether it saved; on failure it
/// says so and changes nothing.
///
/// [context] should be one that outlives the row that started this (a card, a
/// sheet — not the button inside it): it picks the channel and shows the
/// failure toast, and falls back to the app's own container once unmounted, so
/// the write is never lost because the sheet closed before the request landed.
Future<bool> applyTransactionKind(
  BuildContext context,
  Transaction transaction,
  KindChoice choice,
) async {
  try {
    final change = await TransactionsApi.setTransactionKind(
      transaction.id,
      choice.kind,
      counterpartExternalId: choice.counterpart?.id,
      // A split names its payments or its share, never both: the payments when
      // any were connected (the server works the share out from them).
      splitShare:
          choice.kind == TransactionKind.split && choice.splitPayments.isEmpty
          ? choice.splitShare
          : null,
      splitPaymentIds: choice.kind == TransactionKind.split
          ? [for (final p in choice.splitPayments) p.id]
          : null,
    );
    final edits = transactionEditsFor(context);
    edits.publish(transaction.id, (t) => t.withKindState(change.transaction));
    for (final other in change.related) {
      edits.publish(other.id, (t) => t.withKindState(other));
    }
    // A row moving in or out of sadaqah is what the Deen tab lists and totals; the
    // sweep below refreshes Home but not that tab. (rootContainer, like every
    // write after the request: the sheet may already be closed.)
    final nowSadaqah = change.transaction.kind == TransactionKind.sadaqah;
    if (nowSadaqah != transaction.isSadaqah) {
      rootContainer
          .read(sadaqahProvider.notifier)
          .onTransactionSadaqahChanged(transaction, nowSadaqah);
    }
    rootContainer
        .read(dataRefreshProvider.notifier)
        .refresh()
        .catchError((_) {});
    return true;
  } catch (_) {
    if (context.mounted) {
      showTopToast(context, message: 'Could not update what this is.');
    }
    return false;
  }
}

/// Saves everything a [KindChoice] says: the transaction's own kind (unless the
/// person only changed which credits refunded it), then each refund to let go of
/// and each credit to record as one — every one of those is a reclassification
/// of *that credit's* row, saved and published like any other, so all holders
/// of the purchase and of each credit stay in step. Stops at the first failure
/// (which has already said so) and reports whether everything saved.
Future<bool> applyKindChoice(
  BuildContext context,
  Transaction transaction,
  KindChoice choice,
) async {
  if (choice.applyKind &&
      !await applyTransactionKind(context, transaction, choice)) {
    return false;
  }
  for (final credit in choice.unlinkRefunds) {
    if (!await applyTransactionKind(
      context,
      credit,
      const KindChoice(TransactionKind.normal),
    )) {
      return false;
    }
  }
  for (final credit in choice.linkRefunds) {
    if (!await applyTransactionKind(
      context,
      credit,
      KindChoice(TransactionKind.refund, transaction),
    )) {
      return false;
    }
  }
  return true;
}

/// "Transfer with Savings ••4821", "Refund of Uniqlo · Aug 3" — the one line
/// that says what a transfer or refund is paired with, shared by the Type row
/// and the review card so the two say it the same way. Null for a normal row.
String? describeKindPairing(Transaction transaction, List<Account> accounts) {
  final other = transaction.counterpart;
  switch (transaction.kind) {
    case TransactionKind.normal:
      // A refunded purchase is linked from its own end: who gave the money back.
      if (!transaction.isRefunded) return null;
      final refunds = transaction.refunds;
      if (refunds.length == 1) {
        final r = refunds.single;
        return 'By ${r.merchantName ?? r.title} · '
            '${DateFormat('MMM d').format(r.date)}';
      }
      return refunds.isEmpty ? 'Refunded' : 'By ${refunds.length} refunds';
    case TransactionKind.transfer:
      if (transaction.counterpartExternalId == null) {
        return 'With an account that isn’t linked';
      }
      final account = other == null
          ? null
          : accounts.where((a) => a.id == other.accountExternalId).firstOrNull;
      if (account == null) return 'Between your accounts';
      return account.mask.isNotEmpty
          ? 'With ${account.name} ••${account.mask}'
          : 'With ${account.name}';
    case TransactionKind.refund:
      if (transaction.counterpartExternalId == null) {
        return 'Of an earlier purchase';
      }
      if (other == null) return 'Of an earlier purchase';
      return 'Of ${other.merchantName ?? other.title} · '
          '${DateFormat('MMM d').format(other.date)}';
    case TransactionKind.ignored:
      return 'Left out of income and spending';
    case TransactionKind.sadaqah:
      return null;
    case TransactionKind.split:
      final share = transaction.splitShare;
      final paid = formatAmount(
        transaction.displayAmount,
        transaction.isoCurrencyCode,
      );
      if (share == null) return 'Others paid part of $paid';
      return 'Your share ${formatAmount(share, transaction.isoCurrencyCode)} of $paid';
    case TransactionKind.splitPayment:
      if (other == null) return 'Toward a split purchase';
      return 'Toward ${other.merchantName ?? other.title} · '
          '${DateFormat('MMM d').format(other.date)}';
  }
}

/// "Your share of $90.00 · $30.00 paid by others" — the line under a split's
/// amount, which is the share, not what left the account.
String _splitCaption(Transaction t) {
  final paid = formatAmount(t.displayAmount, t.isoCurrencyCode);
  if (t.splitShare == null) return 'Split · you paid $paid';
  return 'Your share of $paid · '
      '${formatAmount(t.splitCovered, t.isoCurrencyCode)} paid by others';
}

/// What this transaction is — normal, a transfer between the user's own
/// accounts, a refund of an earlier purchase, or ignored — and the way to
/// change it. The server decides it on its own until a person does (see
/// `TransactionPairMatcher` and the categorizer, api-side); an automatic answer
/// says "Detected" (a pair) or "Automatic" (Ignored by a rule or category) so
/// the user knows it is a guess they can overrule, and whatever they pick is
/// final. `compact: true` is the review card's pill, like [CategoryRow]'s.
class TransactionKindRow extends ConsumerStatefulWidget {
  final Transaction transaction;
  final TxEdit onEdit;
  final bool compact;

  const TransactionKindRow({
    super.key,
    required this.transaction,
    required this.onEdit,
    this.compact = false,
  });

  @override
  ConsumerState<TransactionKindRow> createState() => TransactionKindRowState();
}

class TransactionKindRowState extends ConsumerState<TransactionKindRow> {
  bool _busy = false;

  Future<void> _choose() async {
    if (_busy) return;
    final choice = await showTransactionKindSheet(context, widget.transaction);
    if (choice == null || !mounted) return;
    setState(() => _busy = true);
    await applyKindChoice(context, widget.transaction, choice);
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final tx = widget.transaction;
    final p = kindPresentationOf(tx);
    // "Set" means it is something other than Normal — the chip is filled, the
    // row is brand-coloured. (Ignored is not a pair, but it is a decision; and a
    // refunded purchase is Normal to the totals but reads as Refunded.)
    final paired = tx.kind != TransactionKind.normal || tx.isRefunded;
    if (widget.compact) {
      return _ChipControl(
        icon: p.icon,
        color: NafiaColors.brand,
        label: p.label,
        active: paired,
        onTap: _choose,
        busy: _busy,
      );
    }
    final accounts = ref.watch(accountsProvider.select((s) => s.accounts));
    final detected = paired && !tx.kindManual;
    final pairing = describeKindPairing(tx, accounts);
    final refundedPurchase = tx.kind == TransactionKind.normal && tx.isRefunded;
    final row = _ActionRow(
      icon: p.icon,
      iconColor: paired ? NafiaColors.brand : context.nc.textMuted,
      title: 'Type',
      // Always a subtitle, so the row's height never depends on the answer.
      // It says *who decided* (and how it is paired only when there is no link
      // to show): what a pair is linked to is the pill in the hero, which is
      // where it is tappable — spelling it out here truncated on every phone
      // ("Detected · by Burger King · S…").
      subtitle: pairing == null || refundedPurchase
          ? p.explanation
          : tx.kind.isPair && tx.counterpartExternalId != null
          ? (detected ? 'Detected automatically' : 'Set by you')
          : detected
          // A pair is detected by the matcher; Ignored comes from a rule or
          // the category, so it is "automatic", not "detected".
          ? '${tx.isIgnored ? 'Automatic' : 'Detected'} · '
                '${pairing[0].toLowerCase()}${pairing.substring(1)}'
          : pairing,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            p.label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: paired ? NafiaColors.brand : context.nc.textSecondary,
            ),
          ),
          const SizedBox(width: 4),
          const _RowChevron(),
        ],
      ),
      onTap: _choose,
      busy: _busy,
    );
    // The link hangs off the row it belongs to (see [_LinkedStrip]).
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        row,
        _LinkedStrip(transaction: tx),
      ],
    );
  }
}

/// What this transaction is linked to — the purchase a refund gives back, a
/// transfer's other half, or the refunds that came back for a purchase — as an
/// **extension of the Type row**: tappable lines hanging off it, indented to its
/// text, that ease open when the link arrives and fold away when it goes.
///
/// Attached rather than a row of its own so it reads as part of the Type row
/// (no divider between them; it *is* what the type is paired with), and animated
/// because a paired sheet is taller than an unpaired one and that change should
/// be seen happening, not jumped to: a list seed knows a row is paired before the
/// detail fetch brings the other row, so the strip opens when that lands (and
/// closes when an unlink removes it). Nothing is shown for the gap — no
/// placeholder, since a shimmer would pulse forever if the fetch never lands.
/// Rows already there when the sheet opens are simply there.
class _LinkedStrip extends ConsumerStatefulWidget {
  final Transaction transaction;

  const _LinkedStrip({required this.transaction});

  @override
  ConsumerState<_LinkedStrip> createState() => _LinkedStripState();
}

class _Link {
  final Transaction other;
  final String caption;

  const _Link(this.other, this.caption);
}

class _LinkedStripState extends ConsumerState<_LinkedStrip>
    with SingleTickerProviderStateMixin {
  static final DateFormat _date = DateFormat('MMM d');

  late final AnimationController _c;
  late final Animation<double> _curve;

  /// What is drawn. Kept while the strip folds away, so it has something to
  /// fade as it shrinks instead of vanishing the frame the link does.
  List<_Link> _shown = const [];

  static List<_Link> _linksOf(Transaction t) {
    if (t.kind.isPair) {
      final other = t.counterpart;
      return other == null
          ? const []
          : [
              _Link(
                other,
                t.isRefund
                    ? 'Refund of'
                    : t.isSplitPayment
                    ? 'Split payment for'
                    : 'Other half',
              ),
            ];
    }
    if (t.isSplit) {
      return [for (final p in t.splitPayments) _Link(p, 'Paid back by')];
    }
    return [for (final r in t.refunds) _Link(r, 'Refunded by')];
  }

  @override
  void initState() {
    super.initState();
    _shown = _linksOf(widget.transaction);
    _c = AnimationController(
      vsync: this,
      duration: kListItemMotion,
      // Already linked when the sheet opens: open already, don't replay it.
      value: _shown.isEmpty ? 0 : 1,
    );
    _curve = CurvedAnimation(parent: _c, curve: Curves.easeOutCubic);
  }

  @override
  void didUpdateWidget(covariant _LinkedStrip old) {
    super.didUpdateWidget(old);
    final links = _linksOf(widget.transaction);
    if (links.isNotEmpty) {
      _shown = links;
      _c.forward();
    } else {
      _c.reverse();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final accounts = ref.watch(accountsProvider.select((s) => s.accounts));
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        if (_c.isDismissed && _shown.isNotEmpty) {
          // Fully folded away: drop the stale rows (and their taps).
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && _c.isDismissed) setState(() => _shown = const []);
          });
        }
        if (_shown.isEmpty) return const SizedBox(width: double.infinity);
        // The height eases open while the branch fades in. The clip lets the
        // connector's first stretch reach up out of the strip to the Type
        // row's icon (see [_TopBleedClipper]).
        return ClipRect(
          key: const ValueKey('linked-strip'),
          clipper: const _TopBleedClipper(_kBranchBleed),
          child: Align(
            alignment: Alignment.topCenter,
            heightFactor: _curve.value,
            child: FadeTransition(
              opacity: _curve,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
                child: AnimatedSize(
                  duration: kListItemMotion,
                  curve: Curves.easeOutCubic,
                  alignment: Alignment.topCenter,
                  clipBehavior: Clip.none,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (var i = 0; i < _shown.length; i++)
                        _LinkedItem(
                          key: ValueKey('linked-item-${_shown[i].other.id}'),
                          link: _shown[i],
                          isFirst: i == 0,
                          isLast: i == _shown.length - 1,
                          account: accounts
                              .where(
                                (a) =>
                                    a.id == _shown[i].other.accountExternalId,
                              )
                              .firstOrNull,
                          date: _date,
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// How far the connector reaches above the strip: the Type row's bottom padding,
/// so its first stretch meets the row's icon plate.
const double _kBranchBleed = 12;

/// Clips like [ClipRect] but lets [bleed] pixels of paint through the top edge.
class _TopBleedClipper extends CustomClipper<Rect> {
  final double bleed;

  const _TopBleedClipper(this.bleed);

  @override
  Rect getClip(Size size) => Rect.fromLTRB(0, -bleed, size.width, size.height);

  @override
  bool shouldReclip(_TopBleedClipper old) => old.bleed != bleed;
}

/// One branch off the Type row: a connector that drops from the row's icon and
/// bends into the linked transaction — what it is to this one ("Refund of",
/// "Refunded by", "Other half"), then when, where and how much — opening that
/// transaction on tap. No container of its own: it sits on the row's surface, its
/// text on the Type row's text column, so it reads as part of the row rather than
/// a card inside a card.
class _LinkedItem extends StatelessWidget {
  final _Link link;
  final Account? account;
  final DateFormat date;
  final bool isFirst;
  final bool isLast;

  const _LinkedItem({
    super.key,
    required this.link,
    required this.account,
    required this.date,
    required this.isFirst,
    required this.isLast,
  });

  @override
  Widget build(BuildContext context) {
    final other = link.other;
    final name = link.caption == 'Other half'
        ? (account == null
              ? 'Other half'
              : (account!.mask.isNotEmpty
                    ? '${account!.name} ••${account!.mask}'
                    : account!.name))
        : '${link.caption} ${other.merchantName ?? other.title}';
    final subtitle = [
      date.format(other.date),
      if (account != null && link.caption != 'Other half') account!.name,
    ].join(' · ');
    return Semantics(
      button: true,
      label: '$name, $subtitle. Opens that transaction.',
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () => showTransactionDetail(context, other),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                // The connector shares the icon plate's column (34 wide), so the
                // line drops straight from the Type row's icon.
                Positioned(
                  left: 0,
                  width: 34,
                  top: isFirst ? -_kBranchBleed : 0,
                  bottom: 0,
                  child: CustomPaint(
                    painter: _BranchPainter(
                      color: context.nc.textMuted.withValues(alpha: 0.4),
                      bleed: isFirst ? _kBranchBleed : 0,
                      continues: !isLast,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      const SizedBox(width: 34 + 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: context.nc.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 1),
                            Text(
                              subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11.5,
                                color: context.nc.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        formatSignedAmount(
                          -other.amount,
                          other.isoCurrencyCode,
                        ),
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: other.amount < 0
                              ? context.nc.positive
                              : context.nc.textSecondary,
                        ),
                      ),
                      const SizedBox(width: 2),
                      Icon(
                        Icons.chevron_right_rounded,
                        size: 18,
                        color: context.nc.textMuted,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The connector: a line dropping from the icon column, bending (a rounded
/// elbow) to point at its item's text. When more branches follow, the line runs
/// on past the elbow to the next one.
class _BranchPainter extends CustomPainter {
  final Color color;

  /// How much of this painter's height is above the item (the first branch
  /// reaches up to the Type row's icon).
  final double bleed;
  final bool continues;

  const _BranchPainter({
    required this.color,
    required this.bleed,
    required this.continues,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;
    const x = 17.0; // the icon plate's centre
    const r = 8.0;
    final mid = bleed + (size.height - bleed) / 2;

    if (continues) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
      canvas.drawPath(
        Path()
          ..moveTo(x, mid - r)
          ..quadraticBezierTo(x, mid, x + r, mid)
          ..lineTo(size.width - 2, mid),
        paint,
      );
    } else {
      canvas.drawPath(
        Path()
          ..moveTo(x, 0)
          ..lineTo(x, mid - r)
          ..quadraticBezierTo(x, mid, x + r, mid)
          ..lineTo(size.width - 2, mid),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_BranchPainter old) =>
      old.color != color || old.bleed != bleed || old.continues != continues;
}

// ── Seen ─────────────────────────────────────────────────────────────────────

/// Tags on this transaction — many, unlike the single Category row above it.
///
/// Editing here only ever writes the user's **manual** tags; anything a rule
/// applied stays server-side and is not removable from this row, which is why
/// the chips are read-only and the whole row opens the picker instead.
class TagsRow extends ConsumerStatefulWidget {
  final Transaction transaction;
  final TxEdit onEdit;
  final bool compact;

  const TagsRow({
    required this.transaction,
    required this.onEdit,
    this.compact = false,
  });

  @override
  ConsumerState<TagsRow> createState() => TagsRowState();
}

class TagsRowState extends ConsumerState<TagsRow> {
  // Seeded synchronously from the already-fetched transaction — no separate
  // `GET .../tags` round trip on open. `widget.transaction` here is the
  // *resolved* detail-endpoint fetch (see `_TransactionDetailSheetState`'s
  // `_future`), and that endpoint now carries `tagIds` inline, exactly for
  // this: a page whose data we already have has nothing left to load.
  late List<String> _tagIds = widget.transaction.tagIds;
  bool _editedLocally = false;

  @override
  void didUpdateWidget(covariant TagsRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    // See CategoryRowState.didUpdateWidget — same fix, same reason.
    if (!_editedLocally &&
        !identical(oldWidget.transaction, widget.transaction)) {
      _tagIds = widget.transaction.tagIds;
    }
  }

  /// Called by the picker sheet on every toggle (debounced) — persists to the
  /// server, reflects success into this row, and patches the Wallet list.
  /// Rethrows on failure so the picker's own optimistic state can roll back
  /// and tell the user, right where they're looking; this row is behind the
  /// still-open sheet either way; nothing here needs its own busy indicator.
  Future<void> _saveTags(Set<String> tagIds) async {
    final saved = await TagsApi.setTransactionTags(
      widget.transaction.id,
      tagIds.toList(),
    );
    // This row's own reflected state needs a live widget; the Wallet-list
    // patch below does not, and must not be skipped just because the sheet
    // closed while the save was in flight (previously a bare `if (!mounted)
    // return` dropped both together — see [applyTransactionKind] for
    // why `ref` itself can't be used once this row is disposed).
    if (mounted) {
      setState(() {
        _tagIds = saved;
        _editedLocally = true;
      });
    }
    // No full refetch (unlike a category change): tags are off the money path,
    // so nothing a server-side re-apply would recompute. The Wallet list, the
    // review deck and any open sheet take it from the shared edit channel.
    widget.onEdit((t) => t.withTags(saved));
  }

  Future<void> _edit() => showTagPickerSheet(
    context,
    selected: _tagIds.toSet(),
    onChanged: _saveTags,
  );

  @override
  Widget build(BuildContext context) {
    final all = ref.watch(tagsProvider);
    final resolved = all.resolve(_tagIds);

    if (widget.compact) {
      return _ChipControl(
        icon: Icons.sell_outlined,
        color: NafiaColors.brand,
        label: resolved.isEmpty
            ? 'Tags'
            : resolved.length == 1
            ? resolved.first.name
            : '${resolved.length} tags',
        active: true,
        onTap: _edit,
      );
    }

    return _ActionRow(
      icon: Icons.sell_outlined,
      iconColor: NafiaColors.brand,
      title: 'Tags',
      onTap: _edit,
      trailing: _TagsSummary(tags: resolved),
    );
  }
}

/// A compact, single-line summary of a transaction's tags for the detail
/// sheet's Tags row: up to two chips, then a "+N" pill, then a chevron. A row
/// of six full chips wrapped onto three lines, which is what a plain Wrap did.
class _TagsSummary extends StatelessWidget {
  final List<Tag> tags;
  const _TagsSummary({required this.tags});

  static const _maxChips = 1;

  @override
  Widget build(BuildContext context) {
    if (tags.isEmpty) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Add',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: context.nc.textSecondary,
              height: 1.2,
            ),
          ),
          const SizedBox(width: 4),
          const _RowChevron(),
        ],
      );
    }

    final shown = tags.take(_maxChips).toList();
    final extra = tags.length - shown.length;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final t in shown) ...[TagChip(tag: t), const SizedBox(width: 6)],
        if (extra > 0) ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
            decoration: BoxDecoration(
              color: context.nc.muted,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              '+$extra',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: context.nc.textSecondary,
              ),
            ),
          ),
          const SizedBox(width: 6),
        ],
        const _RowChevron(),
      ],
    );
  }
}
