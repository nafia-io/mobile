import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../utils/currency_format.dart';
import '../config/theme.dart';
import '../models/tag.dart';
import '../models/transaction.dart';
import '../providers/auth_provider.dart';
import '../providers/categories_provider.dart';
import '../utils/transaction_display.dart';
import 'tags/tag_dots.dart';

import 'glass_card.dart';
/// Transaction card displayed in the wallet-style: each transaction is an
/// individual floating card with icon, title, subtitle, and amount.
///
/// [showCategory] controls whether the category name appears in the subtitle.
/// Set to false on the budget detail screen where the category is already the context.
///
/// [subtitleOverride], when provided, replaces the category/time subtitle
/// entirely (e.g. showing the transaction date on the Sadaqah tab).
///
/// [showTags], [showPendingStatus], [showNote] and [showExcluded] are all
/// **off by default** and are the Wallet transactions tab's own opt-in (plus
/// the category detail screen for [showExcluded]), not this widget's — see
/// `transactions_tab.dart`. Two different costs are being avoided here, not
/// one: `showTags` also decides whether this card watches `cachedTagsProvider`
/// at all, so a screen that leaves it off (category detail) never subscribes
/// every row to tag-list updates; the transactions *list itself* backing
/// that screen also asks the server to skip computing tags in the first
/// place (`TransactionsNotifier`'s `includeTags: true` vs.
/// `categoryTransactionsProvider`'s default-off — see FinanceService's own
/// `includeTags` doc). `showPendingStatus`/`showNote`/`showExcluded` cost
/// nothing extra to fetch (all plain columns already on every `Transaction`),
/// so they're opt-in purely to keep a card that's showing category-scoped or
/// budget-scoped context from also sprouting icons nobody asked to see there.
///
/// [showExcluded] marks a transaction the user has taken out of their income and
/// expenses: a small "hidden" glyph and a muted amount, so a row that is on the
/// list but not in the totals reads as exactly that — without it, the
/// difference between the list and the figures above it looks like a bug.
/// Category detail turns it on for the same reason: its list includes rows its
/// own spent figure leaves out.
class WalletTransactionCard extends ConsumerWidget {
  final Transaction tx;
  final bool showCategory;
  final String? subtitleOverride;
  final VoidCallback? onTap;
  final bool showTags;
  final bool showPendingStatus;
  final bool showNote;
  final bool showExcluded;

  const WalletTransactionCard({
    super.key,
    required this.tx,
    this.showCategory = true,
    this.subtitleOverride,
    this.onTap,
    this.showTags = false,
    this.showPendingStatus = false,
    this.showNote = false,
    this.showExcluded = false,
  });

  /// Never for a transfer: a matched card payment is already left out of
  /// income and expenses by nature, and is styled as such on its own.
  bool get _showExcludedMark =>
      showExcluded && tx.isExcluded && tx.type != TransactionType.transfer;

  bool get _showPending => showPendingStatus && tx.pending;

  // `tx.hasNote`, never `tx.notes` — the list response never carries the
  // note text at all (only whether one exists), so checking `notes` here
  // would silently never show the glyph. See Transaction.hasNote.
  bool get _showNoteGlyph => showNote && tx.hasNote;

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
    // Read once here rather than watched inside a per-row TagDots: this card
    // is built for every row, and watching the tag list from the leaf would
    // rebuild every row in the list on any tag edit. Conditional on
    // showTags so a screen that never renders tags (category detail) never
    // even subscribes its rows to tag-list updates.
    final allTags = showTags ? ref.watch(cachedTagsProvider) : const <Tag>[];
    final isIncome = tx.type == TransactionType.income;
    final isTransfer = tx.type == TransactionType.transfer;
    final category = resolveCategoryDisplayName(
      categories,
      tx,
      codeNames: ref.watch(categoryNamesProvider),
    );
    final color = isTransfer
        ? context.nc.textMuted
        : (isIncome ? context.nc.brandAccent : categoryColor(category));
    final icon = isTransfer
        ? Icons.swap_horiz_rounded
        : (isIncome ? Icons.credit_card_outlined : categoryIcon(category));
    // A matched card payment: no visual merchant icon makes sense for it.
    final iconUrl = isTransfer ? null : tx.categoryIconUrl;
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

    // A transfer is neither income nor spending, so it carries no +/- sign —
    // the same reasoning `_StatusBadge`/pending rows follow for "this isn't a
    // settled fact yet", just for "this isn't real money movement" instead.
    final amountDisplay = isTransfer
        ? formatAmount(tx.displayAmount, tx.isoCurrencyCode)
        : formatSignedAmount(isIncome ? tx.displayAmount : -tx.displayAmount, tx.isoCurrencyCode);
    // "$" alone doesn't say whether this is a USD or CAD row — only worth
    // spelling out when this transaction's currency isn't the one everything
    // else on screen is already in. See currency_format.dart's currencyCodeLabel.
    final foreignCurrencyCode =
        currencyCodeLabel(tx.isoCurrencyCode, ref.watch(primaryCurrencyProvider));

    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        decoration: glassSurfaceDecoration(context, radius: 16),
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
                  if (subtitle != null || showTags && tx.tagIds.isNotEmpty || _showPending || _showNoteGlyph || _showExcludedMark) ...[
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        if (subtitle != null)
                          Flexible(
                            child: Text(
                              subtitle,
                              style: TextStyle(
                                fontSize: 11,
                                color: context.nc.textMuted,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        // Status glyphs, then tags, at the tail of the
                        // subtitle line rather than beside the amount, where
                        // they'd compete with the figure. Pending/note/excluded
                        // read as facts about this row; tags are the user's own
                        // labels, so they sit last, closest to the edge.
                        if (_showPending) ...[
                          if (subtitle != null) const SizedBox(width: 6),
                          Semantics(
                            label: 'Pending',
                            child: Icon(Icons.schedule_rounded, size: 13, color: context.nc.warning),
                          ),
                        ],
                        if (_showNoteGlyph) ...[
                          if (subtitle != null || _showPending) const SizedBox(width: 5),
                          Semantics(
                            label: 'Has a note',
                            child: Icon(Icons.sticky_note_2_outlined, size: 13, color: context.nc.textMuted),
                          ),
                        ],
                        if (_showExcludedMark) ...[
                          if (subtitle != null || _showPending || _showNoteGlyph) const SizedBox(width: 5),
                          Semantics(
                            label: 'Excluded from income and expenses',
                            child: Icon(Icons.visibility_off_outlined, size: 13, color: context.nc.textMuted),
                          ),
                        ],
                        if (showTags && tx.tagIds.isNotEmpty) ...[
                          if (subtitle != null || _showPending || _showNoteGlyph || _showExcludedMark) const SizedBox(width: 6),
                          TagDots(tagIds: tx.tagIds, allTags: allTags),
                        ],
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  amountDisplay,
                  style: _amountStyle.copyWith(
                    color: isTransfer || _showExcludedMark
                        ? context.nc.textMuted
                        : (isIncome ? context.nc.brandAccent : context.nc.textPrimary),
                  ),
                ),
                if (foreignCurrencyCode != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    foreignCurrencyCode,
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
      ),
    );
  }
}
