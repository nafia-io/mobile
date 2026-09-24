import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../utils/currency_format.dart';
import '../config/theme.dart';
import 'animated_sliver_list.dart' show kListItemMotion;
import '../models/goal.dart';
import '../models/tag.dart';
import '../providers/tags_provider.dart';
import 'tags/tag_chip.dart';
import 'tags/tag_picker_sheet.dart';
import '../models/transaction.dart';
import '../providers/auth_provider.dart';
import '../providers/categories_provider.dart';
import '../providers/categorization_status_provider.dart';
import '../providers/data_refresh.dart';
import '../providers/goal_history_provider.dart';
import '../providers/goals_provider.dart';
import '../providers/home_summary_provider.dart';
import '../providers/review_provider.dart';
import '../providers/sadaqah_provider.dart';
import '../providers/transactions_provider.dart';
import '../services/api_service.dart';
import '../services/root_container.dart';
import '../utils/category_color.dart';
import '../utils/category_icons.dart';
import '../utils/transaction_display.dart';
import 'categories/category_picker_sheet.dart';
import 'copyable_line.dart';
import 'nafia_switch.dart';
import 'top_toast.dart';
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
/// [onChanged], when given, is told about every edit that succeeds inside the
/// sheet — the same `Transaction Function(Transaction current)` transform
/// each row already folds into the sheet's own `_tx` — so a caller holding a
/// *different* widget over the same transaction (the review deck's card,
/// which seeds its own copy rather than sharing this sheet's state) can apply
/// the identical transform to its own copy and stay in sync, without this
/// sheet needing to know anything about who's listening or why.
///
/// [markSeenOnOpen] defaults to true — opening a transaction from the Wallet
/// list is seeing it (see [_TransactionDetailSheetState._markSeenOnOpen]).
/// The review deck passes false: a card it merely opens for a closer look
/// has not been swiped, dismissed, or bulk-acknowledged yet, and none of
/// those happened just because the sheet was opened over it.
Future<void> showTransactionDetail(
  BuildContext context,
  Transaction seed, {
  TxEdit? onChanged,
  bool markSeenOnOpen = true,
}) {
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
    builder: (sheetCtx) => _TransactionDetailSheet(
      seed: seed,
      onChanged: onChanged,
      markSeenOnOpen: markSeenOnOpen,
    ),
  );
}

// ── Sheet ─────────────────────────────────────────────────────────────────────

class _TransactionDetailSheet extends ConsumerStatefulWidget {
  final Transaction seed;
  final TxEdit? onChanged;
  final bool markSeenOnOpen;

  const _TransactionDetailSheet({
    required this.seed,
    this.onChanged,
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
    _markSeenOnOpen();
    _refresh();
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
  /// `rootContainer.read` does not (see `ExcludeToggleRowState._toggle`).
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

  /// Folds a successful edit made by one of the rows back into [_tx], so the
  /// parts of the sheet that *summarise* it (the hero's "Excluded" pill, the
  /// collapsed "More options" line) reflect it without waiting on the next
  /// fetch. Each row still owns its own optimistic state — this only mirrors
  /// what already succeeded, and the rows' `_editedLocally` guard is what
  /// keeps the resulting rebuild from echoing back into them.
  void _applyEdit(Transaction Function(Transaction current) edit) {
    // Told to the caller regardless of whether this sheet is still mounted —
    // the edit already succeeded server-side by the time a row calls this,
    // so a caller mirroring it into its own state (the review card) must not
    // miss it just because the sheet happened to close first.
    widget.onChanged?.call(edit);
    if (!mounted) return;
    setState(() => _tx = edit(_tx));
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
      final fresh = await ApiService.fetchTransaction(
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
            // small phone, large text, "More options" open — scrolls inside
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
        : isIncome
        ? Icons.account_balance_outlined
        : resolvedCategory != null
        ? iconForSlug(resolvedCategory.icon)
        : TransactionListItem.categoryIcon(displayCategory);
    final iconUrl = isTransfer ? null : transaction.categoryIconUrl;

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
                                errorWidget: (_, __, ___) =>
                                    Icon(icon, color: color, size: 28),
                              ),
                            )
                          : Icon(icon, color: color, size: 28),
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
                    if (isTransfer) ...[
                      const SizedBox(height: 4),
                      Text(
                        'Card payment · transfer',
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
                                      : -transaction.displayAmount,
                                  transaction.isoCurrencyCode,
                                ),
                          style: TextStyle(
                            fontSize: 30,
                            fontWeight: FontWeight.w800,
                            // Muted for anything that isn't counted: a card
                            // payment (an internal transfer) or a transaction
                            // the user has excluded from income & expenses.
                            color: isTransfer || transaction.isExcluded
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
                child: _ExcludedBadge(
                  excluded: transaction.isExcluded && !isTransfer,
                ),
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

        const SizedBox(height: 12),

        // The two things worth acting on at a glance: where the money counted
        // (category) and how you file it away (tags). Everything else lives
        // behind "More options".
        _RowCard(
          children: [
            CategoryRow(transaction: transaction, onEdit: onEdit),
            TagsRow(transaction: transaction, onEdit: onEdit),
          ],
        ),

        const SizedBox(height: 12),

        _MoreOptions(
          transaction: transaction,
          children: [
            SadaqahToggleRow(transaction: transaction, onEdit: onEdit),
            // Linking only makes sense for money leaving the account — the
            // backend rejects linking an income transaction to a goal, and a
            // card payment (a transfer) is neither income nor real spending.
            if (!isIncome && !isTransfer)
              _GoalLinkRow(transaction: transaction, onEdit: onEdit),
            _NoteRow(transaction: transaction, onEdit: onEdit),
            // A matched card payment is already out of income and expenses (it
            // is an internal transfer), so there is nothing for the user to flip.
            if (!isTransfer)
              ExcludeToggleRow(transaction: transaction, onEdit: onEdit),
          ],
        ),
      ],
    );
  }
}

// ── Row card ─────────────────────────────────────────────────────────────────

/// One shared grouped-list card — a surfaceAlt container with dividers
/// auto-inserted between rows, so a section reads as one continuous card
/// rather than a stack of individually-bordered rows. Used for the primary
/// (category, tags) rows and for the expanded "More options" rows alike.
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

  const _ActionRow({
    required this.icon,
    required this.iconColor,
    required this.title,
    this.subtitle,
    required this.trailing,
    required this.onTap,
    this.busy = false,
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
/// and [ExcludeToggleRow] switch to when built with `compact: true` — used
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

// ── Category ─────────────────────────────────────────────────────────────────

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
    // change the user just made in this same sheet.
    if (!_editedLocally &&
        !identical(oldWidget.transaction, widget.transaction)) {
      _categoryId = widget.transaction.categoryId;
    }
  }

  Future<void> _pick() async {
    if (_busy) return;
    final chosen = await showCategoryPickerSheet(
      context,
      selectedId: _categoryId,
    );
    if (chosen == null || chosen.id == _categoryId) return;

    final previous = _categoryId;
    setState(() {
      _categoryId = chosen.id;
      _busy = true;
      _editedLocally = true;
    });
    try {
      await ApiService.setTransactionCategory(widget.transaction.id, chosen.id);
      // rootContainer, not `ref` — see ExcludeToggleRowState._toggle: a
      // closed sheet must not swallow the categorization-status check that
      // follows a successful write.
      rootContainer.read(categorizationStatusProvider.notifier).checkNow();
      widget.onEdit((t) => t.withCategory(chosen.id));
    } catch (_) {
      if (mounted) {
        setState(() {
          _categoryId = previous;
          _editedLocally = false;
        });
        showTopToast(context, message: 'Could not update category.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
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

    // The resolved subcategory — the finer taxonomy atom under the category
    // (e.g. "Money out" inside Transfers). Shown as the row's muted subtitle
    // (the same slot Goal/Note use), never a second Details row, and only
    // when it actually adds information: many subcategories carry their
    // parent's own name ("Groceries" in Groceries), where a second line
    // would just be visual noise. `subcategoryId` rides the single-
    // transaction detail fetch only, so on a cold open it's null and the
    // subtitle simply isn't there until the silent refresh lands.
    final subName = _subcategoryName(ref);
    final showSub =
        subName != null &&
        subName.trim().toLowerCase() != label.trim().toLowerCase();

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
      subtitle: showSub ? subName : null,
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

  /// The display name for [Transaction.subcategoryId], resolved live against
  /// the versioned `categories` config (ids on the wire, names from config —
  /// same discipline as the category name). Null when there's no id yet
  /// (cold open, pre-refresh) or it no longer resolves.
  String? _subcategoryName(WidgetRef ref) {
    final id = widget.transaction.subcategoryId;
    if (id == null) return null;
    return ref
        .watch(subcategoriesProvider)
        .where((s) => s.id == id)
        .firstOrNull
        ?.name;
  }
}

// ── Sadaqah toggle ────────────────────────────────────────────────────────────

class SadaqahToggleRow extends ConsumerStatefulWidget {
  final Transaction transaction;
  final TxEdit onEdit;
  final bool compact;

  const SadaqahToggleRow({
    required this.transaction,
    required this.onEdit,
    this.compact = false,
  });

  @override
  ConsumerState<SadaqahToggleRow> createState() => SadaqahToggleRowState();
}

class SadaqahToggleRowState extends ConsumerState<SadaqahToggleRow> {
  late bool _isSadaqah = widget.transaction.isSadaqah;
  bool _busy = false;
  bool _editedLocally = false;

  @override
  void didUpdateWidget(covariant SadaqahToggleRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    // See CategoryRowState.didUpdateWidget — same fix, same reason.
    if (!_editedLocally &&
        !identical(oldWidget.transaction, widget.transaction)) {
      _isSadaqah = widget.transaction.isSadaqah;
    }
  }

  Future<void> _toggle(bool value) async {
    if (_busy) return;
    final previous = _isSadaqah;
    setState(() {
      _isSadaqah = value;
      _busy = true;
      _editedLocally = true;
    });
    try {
      await ApiService.setTransactionSadaqah(widget.transaction.id, value);
      // rootContainer, not `ref`, for all three calls below — see
      // ExcludeToggleRowState._toggle: a closed sheet must not swallow
      // these after a write that already succeeded.
      rootContainer
          .read(sadaqahProvider.notifier)
          .onTransactionSadaqahChanged(widget.transaction, value);
      // Patches Wallet's cached list too — otherwise this same transaction
      // re-seeds the sheet with the old flag next time it's opened, even
      // though Deen > Sadaqah already reflects the change (see
      // transactions_provider.dart's onTransactionSadaqahChanged).
      rootContainer
          .read(transactionsProvider.notifier)
          .onTransactionSadaqahChanged(widget.transaction.id, value);
      // homeSummaryProvider is demand-driven (no auto-fetch) and its owning
      // screen stays alive inside the shell's IndexedStack, so initState's
      // isStale check won't fire again on tab re-entry. Call fetch() directly
      // so the Home screen's sadaqah stat is correct next time it's viewed,
      // rather than showing a stale figure for up to 60s.
      rootContainer.read(homeSummaryProvider.notifier).fetch();
      widget.onEdit((t) => t.withSadaqah(value));
    } catch (_) {
      if (mounted) {
        setState(() {
          _isSadaqah = previous;
          _editedLocally = false;
        });
        showTopToast(context, message: 'Could not update sadaqah status.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.compact) {
      return _ChipControl(
        icon: Icons.volunteer_activism_outlined,
        color: NafiaColors.gold,
        label: 'Sadaqah',
        active: _isSadaqah,
        onTap: () => _toggle(!_isSadaqah),
        busy: _busy,
      );
    }
    return _ActionRow(
      icon: Icons.volunteer_activism_outlined,
      // Gold, not brand blue — sadaqah carries the same gold accent as
      // everywhere else this app marks Islamic-finance-specific state (the
      // sadaqah dot on category chips, the Deen tab's own branding).
      iconColor: _isSadaqah ? NafiaColors.gold : context.nc.textMuted,
      title: 'Count as Sadaqah',
      // NafiaSwitch, not a bare Switch.adaptive (this used to be one --
      // the one bare Switch left in the app). IgnorePointer so it never
      // independently handles a tap that would double-toggle alongside
      // the row's own onTap below (same pattern as SwitchRow).
      trailing: IgnorePointer(
        child: NafiaSwitch(value: _isSadaqah, onChanged: _toggle),
      ),
      onTap: () => _toggle(!_isSadaqah),
      busy: _busy,
    );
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
      await ApiService.setTransactionGoalLink(widget.transaction.id, goalId);
      // Goal totals are recomputed server-side from linked transactions on
      // next read, so just invalidate rather than patching cached progress —
      // both the old and new goal's numbers may have changed. rootContainer,
      // not `ref` — see ExcludeToggleRowState._toggle: a closed sheet must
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
      subtitle: linkedGoal != null
          ? '${linkedGoal.emoji} ${linkedGoal.name}'
          : 'Not linked',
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
                  leading: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: NafiaColors.brand.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Center(
                      child: Text(
                        goal.emoji,
                        style: const TextStyle(fontSize: 18),
                      ),
                    ),
                  ),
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
      await ApiService.setTransactionNote(widget.transaction.id, value);
      // Patches the Wallet list's copy of this row in place — see
      // TransactionsNotifier.onTransactionNoteChanged for why a full
      // refetch isn't needed here, same as the tags row beside it.
      // rootContainer, not `ref` — see ExcludeToggleRowState._toggle: a
      // closed sheet must not swallow this after a write that already
      // succeeded.
      rootContainer
          .read(transactionsProvider.notifier)
          .onTransactionNoteChanged(widget.transaction.id, value);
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

/// The "Excluded" pill in the hero's top-left corner, mirroring [_StatusBadge]
/// on the right. It fades in and out rather than being inserted into the flow,
/// so toggling exclusion never moves the amount or anything below it.
class _ExcludedBadge extends StatelessWidget {
  final bool excluded;
  const _ExcludedBadge({required this.excluded});

  @override
  Widget build(BuildContext context) {
    final color = context.nc.textSecondary;
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 200),
      opacity: excluded ? 1 : 0,
      child: IgnorePointer(
        child: Semantics(
          label: excluded ? 'Excluded from income and expenses' : null,
          excludeSemantics: !excluded,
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
                  'Excluded',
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

// ── More options ─────────────────────────────────────────────────────────────

/// The disclosure that holds everything that isn't category or tags: sadaqah,
/// goal, note, and exclusion.
///
/// **Collapsed is the default, and it must still tell the truth.** Hiding
/// options is only acceptable if hiding them doesn't hide their *state*, so the
/// collapsed header names whatever is switched on ("Sadaqah · Note · Excluded",
/// via [moreOptionsSummary]) and falls back to a hint of what is inside when
/// nothing is. A transaction excluded from your totals must never look
/// untouched just because the switch is folded away.
///
/// The header is one fixed-height line either way, so opening and closing only
/// ever moves what is below it, never the header itself.
class _MoreOptions extends StatefulWidget {
  final Transaction transaction;
  final List<Widget> children;

  const _MoreOptions({required this.transaction, required this.children});

  @override
  State<_MoreOptions> createState() => _MoreOptionsState();
}

class _MoreOptionsState extends State<_MoreOptions> {
  static const _duration = Duration(milliseconds: 260);
  bool _open = false;

  /// Someone who expands "More options" wants to see what is in it, so once the
  /// rows have finished growing the sheet scrolls to the bottom. A no-op when
  /// everything already fits, and when the animation that just ended was a close.
  ///
  /// `AnimatedSize.onEnd` fires *during* the final layout, before the enclosing
  /// scroll view has taken the finished size, so the extent is read a frame later;
  /// scrolling to the extent at that instant lands short of the real bottom.
  void _scrollToBottom() {
    if (!_open) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_open) return;
      final position = Scrollable.maybeOf(context)?.position;
      if (position == null || position.maxScrollExtent <= 0.5) return;
      position.animateTo(
        position.maxScrollExtent,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final active = moreOptionsSummary(widget.transaction);
    final hasActive = active.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          button: true,
          expanded: _open,
          label: 'More options',
          value: hasActive ? active.join(', ') : null,
          excludeSemantics: true,
          onTap: () => setState(() => _open = !_open),
          child: Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () => setState(() => _open = !_open),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 56),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 8,
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: context.nc.muted,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.tune_rounded,
                          size: 16,
                          color: context.nc.textSecondary,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'More options',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: context.nc.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              hasActive
                                  ? active.join(' · ')
                                  : 'Sadaqah, goal, note, exclusion',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: hasActive
                                    ? FontWeight.w600
                                    : FontWeight.w400,
                                color: hasActive
                                    ? NafiaColors.brand
                                    : context.nc.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      AnimatedRotation(
                        turns: _open ? 0.5 : 0,
                        duration: _duration,
                        curve: Curves.easeOutCubic,
                        child: Icon(
                          Icons.keyboard_arrow_down_rounded,
                          size: 22,
                          color: context.nc.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        AnimatedSize(
          duration: _duration,
          onEnd: _scrollToBottom,
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: _open
              ? Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: _RowCard(children: widget.children),
                )
              : const SizedBox(width: double.infinity),
        ),
      ],
    );
  }
}

// ── Exclude from totals ──────────────────────────────────────────────────────

/// Takes this transaction out of (or back into) the user's income and
/// expenses. One switch, no third state: whether a rule or the category would
/// have excluded it by default is the server's business, and once the user
/// flips it here their choice is final (`exclude_source = MANUAL`) — no later
/// rule, category edit or sync revisits it.
class ExcludeToggleRow extends ConsumerStatefulWidget {
  final Transaction transaction;
  final TxEdit onEdit;
  final bool compact;

  const ExcludeToggleRow({
    required this.transaction,
    required this.onEdit,
    this.compact = false,
  });

  @override
  ConsumerState<ExcludeToggleRow> createState() => ExcludeToggleRowState();
}

class ExcludeToggleRowState extends ConsumerState<ExcludeToggleRow> {
  late bool _excluded = widget.transaction.isExcluded;
  bool _busy = false;
  bool _editedLocally = false;

  @override
  void didUpdateWidget(covariant ExcludeToggleRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    // See CategoryRowState.didUpdateWidget — same fix, same reason.
    if (!_editedLocally &&
        !identical(oldWidget.transaction, widget.transaction)) {
      _excluded = widget.transaction.isExcluded;
    }
  }

  Future<void> _toggle(bool value) async {
    if (_busy) return;
    final previous = _excluded;
    setState(() {
      _excluded = value;
      _busy = true;
      _editedLocally = true;
    });
    try {
      await ApiService.setTransactionExclusion(widget.transaction.id, value);
      widget.onEdit((t) => t.withExcluded(value));
      // `rootContainer`, not `ref`: closing the sheet mid-request disposes
      // this row before the PATCH above resolves, and `ref.read`/`invalidate`
      // on a disposed ConsumerState throws StateError (flutter_riverpod's
      // ConsumerStatefulElement._assertNotDisposed). That throw used to land
      // in the `catch` below, which is itself gated on `mounted` — so on a
      // closed sheet it was silently swallowed, and *both* lines beneath it
      // (the list patch and the sweep) never ran even though the server
      // write had already succeeded: the Wallet list kept showing the old
      // value, and every other screen stayed stale too. `rootContainer` is
      // the same single `ProviderContainer` backing the whole app (see its
      // doc comment), so reading through it works identically whether or
      // not this particular row is still mounted.
      //
      // Patches Wallet's cached list so this row (and a re-opened sheet) shows
      // the change straight away…
      rootContainer
          .read(transactionsProvider.notifier)
          .onTransactionExclusionChanged(widget.transaction.id, value);
      // …then the sweep every money figure needs: unlike a tag, this moves
      // Home, Insights, budgets and goals, and the server has already
      // refreshed the month before answering, so the refetch sees it. Not
      // awaited — the switch has already done its job — and a failure here
      // must not read as a failed toggle, since the write itself succeeded.
      rootContainer
          .read(dataRefreshProvider.notifier)
          .refresh()
          .catchError((_) {});
    } catch (_) {
      if (mounted) {
        setState(() {
          _excluded = previous;
          _editedLocally = false;
        });
        showTopToast(context, message: 'Could not update exclusion.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.compact) {
      return _ChipControl(
        icon: Icons.visibility_off_outlined,
        color: NafiaColors.brand,
        label: 'Exclude',
        active: _excluded,
        onTap: () => _toggle(!_excluded),
        busy: _busy,
      );
    }
    return _ActionRow(
      icon: Icons.visibility_off_outlined,
      iconColor: _excluded ? NafiaColors.brand : context.nc.textMuted,
      title: 'Exclude from totals',
      // Short and constant: the row's height must not change with its state,
      // and this is what tells the user what "totals" means here.
      subtitle: 'Left out of income & expenses',
      trailing: IgnorePointer(
        child: NafiaSwitch(value: _excluded, onChanged: _toggle),
      ),
      onTap: () => _toggle(!_excluded),
      busy: _busy,
    );
  }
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
    final saved = await ApiService.setTransactionTags(
      widget.transaction.id,
      tagIds.toList(),
    );
    // This row's own reflected state needs a live widget; the Wallet-list
    // patch below does not, and must not be skipped just because the sheet
    // closed while the save was in flight (previously a bare `if (!mounted)
    // return` dropped both together — see ExcludeToggleRowState._toggle for
    // why `ref` itself can't be used once this row is disposed).
    if (mounted) {
      setState(() {
        _tagIds = saved;
        _editedLocally = true;
      });
    }
    // Patches the Wallet list's copy of this row in place — see
    // TransactionsNotifier.onTransactionTagsChanged for why a full refetch
    // isn't needed here the way it is after a category change.
    rootContainer
        .read(transactionsProvider.notifier)
        .onTransactionTagsChanged(widget.transaction.id, saved);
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
