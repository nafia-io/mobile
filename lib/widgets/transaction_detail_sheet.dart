import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../utils/currency_format.dart';
import '../config/theme.dart';
import '../models/goal.dart';
import '../models/tag.dart';
import '../providers/tags_provider.dart';
import 'tags/tag_chip.dart';
import 'tags/tag_picker_sheet.dart';
import '../models/transaction.dart';
import '../providers/auth_provider.dart';
import '../providers/categories_provider.dart';
import '../providers/categorization_status_provider.dart';
import '../providers/goal_history_provider.dart';
import '../providers/goals_provider.dart';
import '../providers/home_summary_provider.dart';
import '../providers/sadaqah_provider.dart';
import '../providers/transactions_provider.dart';
import '../services/api_service.dart';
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
Future<void> showTransactionDetail(BuildContext context, Transaction seed) {
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    backgroundColor: context.nc.surface,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetCtx) => _TransactionDetailSheet(seed: seed),
  );
}

// ── Sheet ─────────────────────────────────────────────────────────────────────

class _TransactionDetailSheet extends ConsumerStatefulWidget {
  final Transaction seed;

  const _TransactionDetailSheet({required this.seed});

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
    _refresh();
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
      final fresh = await ApiService.fetchTransaction(widget.seed.id);
      if (mounted) setState(() => _tx = fresh);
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
            Flexible(
              child: SingleChildScrollView(
                child: _TransactionDetailContent(transaction: _tx),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Content ───────────────────────────────────────────────────────────────────

class _TransactionDetailContent extends ConsumerWidget {
  final Transaction transaction;

  const _TransactionDetailContent({required this.transaction});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final categories = ref.watch(categoriesConfigProvider).categories;
    final codeNames = ref.watch(categoryNamesProvider);
    final isIncome = transaction.type == TransactionType.income;
    final isTransfer = transaction.type == TransactionType.transfer;
    // The resolved Category (same lookup _CategoryRow does for its own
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
    // Date value onto two lines in this compact metadata row.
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
                    Container(
                      width: 64,
                      height: 64,
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(18),
                        boxShadow: [
                          BoxShadow(
                            color: color.withValues(alpha: 0.20),
                            blurRadius: 16,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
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
                              ? formatAmount(transaction.displayAmount, transaction.isoCurrencyCode)
                              : formatSignedAmount(
                                  isIncome
                                      ? transaction.displayAmount
                                      : -transaction.displayAmount,
                                  transaction.isoCurrencyCode,
                                ),
                          style: TextStyle(
                            fontSize: 30,
                            fontWeight: FontWeight.w800,
                            color: isTransfer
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
            ],
          ),
        ),

        const SizedBox(height: 24),
        // "Details" is what this transaction *is* — category included,
        // since it's the most important classifying fact after the
        // amount, not just static metadata like account/date. "Manage" is
        // what the user has *added* to it (sadaqah, a goal link, a note).
        const _SectionLabel('Details'),
        const SizedBox(height: 8),
        _RowCard(
          children: [
            _CategoryRow(transaction: transaction),
            _InfoRow(
              icon: Icons.account_balance_outlined,
              title: 'Account',
              value: transaction.account.isNotEmpty
                  ? transaction.account
                  : '••••',
            ),
            _InfoRow(
              icon: Icons.calendar_today_outlined,
              title: 'Date',
              value: dateFmt.format(effectiveDatetime ?? transaction.date),
            ),
            if (effectiveDatetime != null)
              _InfoRow(
                icon: Icons.access_time_rounded,
                title: 'Time',
                value: timeFmt.format(effectiveDatetime),
              ),
          ],
        ),

        const SizedBox(height: 20),
        const _SectionLabel('Manage'),
        const SizedBox(height: 8),
        _RowCard(
          children: [
            _TagsRow(transaction: transaction),
            _SadaqahToggleRow(transaction: transaction),
            // Linking only makes sense for money leaving the account — the
            // backend rejects linking an income transaction to a goal, and a
            // card payment (a transfer) is neither income nor real spending.
            if (!isIncome && !isTransfer) _GoalLinkRow(transaction: transaction),
            _NoteRow(transaction: transaction),
          ],
        ),
      ],
    );
  }
}

/// Small uppercase label above a card, distinguishing "Details" (read-only
/// metadata) from "Manage" (the actually-editable rows) instead of two
/// visually-identical unlabeled cards with no cue for why they're split.
class _SectionLabel extends StatelessWidget {
  final String text;
  const _SectionLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(
      text.toUpperCase(),
      style: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.5,
        color: context.nc.textMuted,
      ),
    );
  }
}

// ── Row card ─────────────────────────────────────────────────────────────────

/// One shared grouped-list card for both "Details" and "Manage" — a
/// surfaceAlt container with dividers auto-inserted between rows, so a
/// section reads as one continuous card rather than a stack of
/// individually-bordered rows. Replaces what used to be two near-identical
/// hand-rolled cards (one for read-only rows, one for actions) each
/// re-threading its own dividers between children.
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

/// A read-only [_ActionRow] (no `onTap`, plain trailing text) — Account,
/// Date, and Time all use this so every row in the sheet, tappable or not,
/// shares the same icon-badge shape instead of switching between two row
/// idioms depending on whether the row happens to be editable.
class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String value;

  const _InfoRow({
    required this.icon,
    required this.title,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return _ActionRow(
      icon: icon,
      iconColor: context.nc.textMuted,
      title: title,
      onTap: null,
      trailing: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 190),
        child: Text(
          value,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: context.nc.textSecondary,
            height: 1.2,
          ),
          textAlign: TextAlign.end,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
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

// ── Category ─────────────────────────────────────────────────────────────────

class _CategoryRow extends ConsumerStatefulWidget {
  final Transaction transaction;

  const _CategoryRow({required this.transaction});

  @override
  ConsumerState<_CategoryRow> createState() => _CategoryRowState();
}

class _CategoryRowState extends ConsumerState<_CategoryRow> {
  late String? _categoryId = widget.transaction.categoryId;
  bool _busy = false;
  bool _editedLocally = false;

  @override
  void didUpdateWidget(covariant _CategoryRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    // The sheet's silent background refresh (`_TransactionDetailSheetState._refresh`)
    // replaces `_tx` wholesale once the real fetch lands, which is what's supposed
    // to correct a stale seed (e.g. reopening this sheet from a list — like Deen >
    // Sadaqah's own cached feed — that wasn't patched after an earlier edit made
    // elsewhere). Without this, `_categoryId` stays locked to whatever it was
    // seeded with at construction and never picks up the correction. Skipped while
    // a local edit is in flight or already committed, so it can't clobber the very
    // change the user just made in this same sheet.
    if (!_editedLocally && !identical(oldWidget.transaction, widget.transaction)) {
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
      ref.read(categorizationStatusProvider.notifier).checkNow();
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
    final showSub = subName != null &&
        subName.trim().toLowerCase() != label.trim().toLowerCase();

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
          // Bounded + ellipsized, matching `_InfoRow` — the trailing slot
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

class _SadaqahToggleRow extends ConsumerStatefulWidget {
  final Transaction transaction;

  const _SadaqahToggleRow({required this.transaction});

  @override
  ConsumerState<_SadaqahToggleRow> createState() => _SadaqahToggleRowState();
}

class _SadaqahToggleRowState extends ConsumerState<_SadaqahToggleRow> {
  late bool _isSadaqah = widget.transaction.isSadaqah;
  bool _busy = false;
  bool _editedLocally = false;

  @override
  void didUpdateWidget(covariant _SadaqahToggleRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    // See _CategoryRowState.didUpdateWidget — same fix, same reason.
    if (!_editedLocally && !identical(oldWidget.transaction, widget.transaction)) {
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
      ref
          .read(sadaqahProvider.notifier)
          .onTransactionSadaqahChanged(widget.transaction, value);
      // Patches Wallet's cached list too — otherwise this same transaction
      // re-seeds the sheet with the old flag next time it's opened, even
      // though Deen > Sadaqah already reflects the change (see
      // transactions_provider.dart's onTransactionSadaqahChanged).
      ref
          .read(transactionsProvider.notifier)
          .onTransactionSadaqahChanged(widget.transaction.id, value);
      // homeSummaryProvider is demand-driven (no auto-fetch) and its owning
      // screen stays alive inside the shell's IndexedStack, so initState's
      // isStale check won't fire again on tab re-entry. Call fetch() directly
      // so the Home screen's sadaqah stat is correct next time it's viewed,
      // rather than showing a stale figure for up to 60s.
      ref.read(homeSummaryProvider.notifier).fetch();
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

  const _GoalLinkRow({required this.transaction});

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
    // See _CategoryRowState.didUpdateWidget — same fix, same reason.
    if (!_editedLocally && !identical(oldWidget.transaction, widget.transaction)) {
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
      // both the old and new goal's numbers may have changed.
      ref.invalidate(goalsProvider);
      if (previous != null) ref.invalidate(goalHistoryProvider(previous));
      if (goalId != null) ref.invalidate(goalHistoryProvider(goalId));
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

  const _NoteRow({required this.transaction});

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
    // See _CategoryRowState.didUpdateWidget — same fix, same reason.
    if (!_editedLocally && !identical(oldWidget.transaction, widget.transaction)) {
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
      ref.read(transactionsProvider.notifier).onTransactionNoteChanged(widget.transaction.id, value);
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

/// Tags on this transaction — many, unlike the single Category row above it.
///
/// Editing here only ever writes the user's **manual** tags; anything a rule
/// applied stays server-side and is not removable from this row, which is why
/// the chips are read-only and the whole row opens the picker instead.
class _TagsRow extends ConsumerStatefulWidget {
  final Transaction transaction;

  const _TagsRow({required this.transaction});

  @override
  ConsumerState<_TagsRow> createState() => _TagsRowState();
}

class _TagsRowState extends ConsumerState<_TagsRow> {
  // Seeded synchronously from the already-fetched transaction — no separate
  // `GET .../tags` round trip on open. `widget.transaction` here is the
  // *resolved* detail-endpoint fetch (see `_TransactionDetailSheetState`'s
  // `_future`), and that endpoint now carries `tagIds` inline, exactly for
  // this: a page whose data we already have has nothing left to load.
  late List<String> _tagIds = widget.transaction.tagIds;
  bool _editedLocally = false;

  @override
  void didUpdateWidget(covariant _TagsRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    // See _CategoryRowState.didUpdateWidget — same fix, same reason.
    if (!_editedLocally && !identical(oldWidget.transaction, widget.transaction)) {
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
    if (!mounted) return;
    setState(() {
      _tagIds = saved;
      _editedLocally = true;
    });
    // Patches the Wallet list's copy of this row in place — see
    // TransactionsNotifier.onTransactionTagsChanged for why a full refetch
    // isn't needed here the way it is after a category change.
    ref
        .read(transactionsProvider.notifier)
        .onTransactionTagsChanged(widget.transaction.id, saved);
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
