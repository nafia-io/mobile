import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../utils/currency_format.dart';
import '../config/theme.dart';
import '../models/category.dart';
import '../models/tag.dart';
import '../models/transaction.dart';
import '../providers/auth_provider.dart';
import '../providers/categories_provider.dart';
import '../utils/category_color.dart';
import '../utils/category_icons.dart';
import '../utils/transaction_display.dart';
import 'tags/tag_dots.dart';

import 'category_glyph.dart';
import 'glass_card.dart';
import 'press_and_hold.dart';

/// Transaction card displayed in the wallet-style: each transaction is an
/// individual floating card with icon, title, subtitle, and amount.
///
/// [showCategory] controls whether the category name appears in the subtitle.
/// Set to false on the budget detail screen where the category is already the context.
///
/// [subtitleOverride], when provided, replaces the category/time subtitle
/// entirely (e.g. showing the transaction date on the Sadaqah tab).
///
/// [showTags], [showPendingStatus], [showNote], [showSadaqah] and [showKind] are all
/// **off by default** and are the Wallet transactions tab's own opt-in (plus
/// the category detail screen for [showKind]), not this widget's — see
/// `transactions_tab.dart`. Two different costs are being avoided here, not
/// one: `showTags` also decides whether this card watches `cachedTagsProvider`
/// at all, so a screen that leaves it off (category detail) never subscribes
/// every row to tag-list updates; the transactions *list itself* backing
/// that screen also asks the server to skip computing tags in the first
/// place (`TransactionsNotifier`'s `includeTags: true` vs.
/// `categoryTransactionsProvider`'s default-off — see FinanceService's own
/// `includeTags` doc). `showPendingStatus`/`showNote`/`showSadaqah`/`showKind` cost
/// nothing extra to fetch (all plain columns already on every `Transaction`),
/// so they're opt-in purely to keep a card that's showing category-scoped or
/// budget-scoped context from also sprouting icons nobody asked to see there.
///
/// [showSadaqah] marks a transaction that counts as sadaqah with a gold
/// volunteer-activism glyph — the same icon and gold as the sheet's "Count as
/// Sadaqah" row, so the mark on the list and the switch in the sheet read as one
/// thing. Without it a sadaqah row looks like any other, while an ignored one
/// (below) is flagged: giving is exactly what this app's users look for.
///
/// [showKind] says how a row counts toward the totals when that is not just its
/// sign: an Ignored transaction gets a small "hidden" glyph and a muted amount,
/// a refund a "Refund" caption, and a refunded purchase what came back — so a
/// row that is on the list but not in (or not fully in) the totals reads as
/// exactly that. Without it, the difference between the list and the figures
/// above it looks like a bug. Category detail turns it on for the same reason:
/// its list includes rows its own spent figure leaves out.
///
/// [showSeenState] draws exactly two states, nothing in between: an unseen
/// row — one still waiting in the review queue — gets a small dot tucked
/// into the icon plate's top-left corner; a seen one is the card's own
/// plain surface, completely untouched. Only the Wallet tab turns it
/// on, and only while review is on. [onLongPress] makes the row a
/// [PressAndHold]: the tap sinks the card, and holding builds haptics and
/// fills the wash until it fires — the Wallet tab wires this as a **toggle**
/// (seen ⇄ unseen either way), the only place in the app a transaction can be
/// marked back to unseen; opening one (the detail sheet) only ever moves it
/// forward, and the sheet itself has no seen/unseen control at all.
class WalletTransactionCard extends ConsumerWidget {
  final Transaction tx;
  final bool showCategory;
  final String? subtitleOverride;
  final VoidCallback? onTap;
  final bool showTags;
  final bool showPendingStatus;
  final bool showNote;
  final bool showSadaqah;
  final bool showKind;
  final bool showSeenState;
  final VoidCallback? onLongPress;

  /// Draws this icon on the plate instead of a merchant logo or the category's, in the brand colour.
  /// For a row that is not a bank transaction at all (a payment typed in by hand), so it reads as part
  /// of the same list but is plainly not one of the bank's.
  final IconData? iconOverride;

  /// Replaces the icon plate (merchant logo / category glyph) with this widget, which is laid out
  /// in the plate's own 44×44 box. For a row whose picture is not a category at all — a gift's
  /// masjid, drawn with its own logo — so it still sits in the same list, in the same format.
  final Widget? leading;

  /// More facts about this row, drawn after the opt-in ones at the tail of the subtitle line.
  final List<({String label, IconData icon, Color color})> extraGlyphs;

  /// The size of the plate, so a [leading] widget can be drawn to fit it exactly.
  static const double plateSize = _plate;

  const WalletTransactionCard({
    super.key,
    required this.tx,
    this.showCategory = true,
    this.subtitleOverride,
    this.onTap,
    this.showTags = false,
    this.showPendingStatus = false,
    this.showNote = false,
    this.showSadaqah = false,
    this.showKind = false,
    this.showSeenState = false,
    this.onLongPress,
    this.iconOverride,
    this.leading,
    this.extraGlyphs = const [],
  });

  bool get _unseen => showSeenState && !tx.seen;

  /// A transaction typed Ignored: left out of income and spending. (A transfer
  /// is also left out, but by nature — it is styled as such on its own.)
  bool get _showIgnoredMark => showKind && tx.isIgnored;

  bool get _showSadaqahMark => showSadaqah && tx.isSadaqah;

  /// Rides on [showKind]: both say how a row counts toward the totals — a
  /// refund is money in that comes off spending rather than counting as income.
  bool get _showRefundMark => showKind && tx.isRefund;

  /// A split purchase: the amount is the user's share, and a glyph in the
  /// subtitle line says it is one (and, to a screen reader, what was paid). A split payment is money in that is the purchase's,
  /// not income — muted and named, like a refund.
  bool get _showSplitMark => showKind && tx.isSplit;
  bool get _showSplitPaymentMark => showKind && tx.isSplitPayment;

  /// A purchase that has been (fully or partly) refunded says so under its
  /// amount — the refund is a different row, so without this the purchase reads
  /// as money that is simply gone. Never for the refund itself or a transfer.
  bool get _showRefunded =>
      showKind && tx.isRefunded && !tx.isRefund && !tx.isTransfer;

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
    fontSize: 15,
    fontWeight: FontWeight.w600,
  );

  /// Plaid's own stand-in for a merchant it has no logo for: a white disc with
  /// black line art, identical for every transaction in a category (a bare "$"
  /// for all of "Other"). Fine on a light page, but on the dark theme a column
  /// of them is a stack of bright coins that says nothing about the row — the
  /// user's own category icon and colour say more and follow their theme.
  static bool _isGenericCategoryIcon(String? url) =>
      url != null &&
      Uri.tryParse(url)?.host == 'plaid-category-icons.plaid.com';

  static const double _plate = 44;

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
    var color = isTransfer
        ? context.nc.textMuted
        : (isIncome ? context.nc.brandAccent : categoryColor(category));
    var icon = isTransfer
        ? Icons.swap_horiz_rounded
        : (isIncome ? Icons.credit_card_outlined : categoryIcon(category));
    // A matched card payment: no visual merchant icon makes sense for it.
    var iconUrl = isTransfer || iconOverride != null ? null : tx.categoryIconUrl;
    if (iconOverride != null) color = context.nc.brandAccent;
    // No real merchant logo (none at all, or only Plaid's generic category
    // disc): draw the user's own category — its icon and colour, tinted — so a
    // row with nothing better to show still reads as belonging to its category.
    Color? plateTint;
    if (!isTransfer && (iconUrl == null || _isGenericCategoryIcon(iconUrl))) {
      iconUrl = null;
      Category? own;
      for (final c in categories) {
        if (c.id == tx.categoryId) {
          own = c;
          break;
        }
      }
      if (own != null) {
        color = parseCategoryColor(own.color, color);
        icon = iconForSlug(own.icon);
        plateTint = tintFor(
          color,
          isDark: Theme.of(context).brightness == Brightness.dark,
        );
      }
    }
    // What the plate holds when there is no merchant logo to show: the
    // subcategory's own icon, fetched once and kept on the device (it draws a
    // skeleton until it is there, so the row never waits for it), and the
    // category's Material glyph when the row has no subcategory or the server
    // has no art for it. A transfer is neither, and keeps its own arrows.
    final Widget fallbackGlyph = iconOverride != null
        ? Icon(iconOverride, color: color, size: 22)
        : isTransfer || tx.subcategoryId == null
        ? Icon(icon, color: color, size: 22)
        : CategoryGlyph(
            subcategoryId: tx.subcategoryId,
            color: color,
            fallback: icon,
            size: 26,
          );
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
    // The line under the amount: what came back for a purchase, or "Refund" on
    // the credit itself. A refund is money in that comes *off spending*, so it
    // must not read as income — no income colour on it either (see below).
    final String? amountCaption = _showRefunded
        ? (tx.isFullyRefunded
              ? 'Refunded'
              : '${formatAmount(tx.refundedAmount, tx.isoCurrencyCode)} refunded')
        : _showRefundMark
        ? 'Refund'
        : _showSplitPaymentMark
        ? 'Split payment'
        : null;

    final amountDisplay = isTransfer
        ? formatAmount(tx.displayAmount, tx.isoCurrencyCode)
        : formatSignedAmount(
            // A split purchase counts at the user's share.
            isIncome ? tx.displayAmount : -tx.countedAmount.abs(),
            tx.isoCurrencyCode,
          );
    // "$" alone doesn't say whether this is a USD or CAD row — only worth
    // spelling out when this transaction's currency isn't the one everything
    // else on screen is already in. See currency_format.dart's currencyCodeLabel.
    final foreignCurrencyCode = currencyCodeLabel(
      tx.isoCurrencyCode,
      ref.watch(primaryCurrencyProvider),
    );

    // Facts about this row, in reading order. Each is opt-in (see the class doc)
    // and individually gated on presence, so an opted-in row that has none draws
    // nothing.
    final glyphs = <({String label, IconData icon, Color color})>[
      if (_showPending)
        (
          label: 'Pending',
          icon: Icons.schedule_rounded,
          color: context.nc.warning,
        ),
      if (_showNoteGlyph)
        (
          label: 'Has a note',
          icon: Icons.sticky_note_2_outlined,
          color: context.nc.textMuted,
        ),
      if (_showSadaqahMark)
        (
          label: 'Counts as sadaqah',
          icon: Icons.volunteer_activism_outlined,
          color: NafiaColors.gold,
        ),
      // A split says so in the subtitle line, with a glyph like its siblings —
      // never a line under the amount, which would make this row taller than
      // every other one.
      if (_showSplitMark)
        (
          label:
              'Split, your share of ${formatAmount(tx.displayAmount, tx.isoCurrencyCode)}',
          icon: Icons.call_split_rounded,
          color: NafiaColors.brand,
        ),
      if (_showIgnoredMark)
        (
          label: 'Ignored, left out of income and spending',
          icon: Icons.visibility_off_outlined,
          color: context.nc.textMuted,
        ),
      ...extraGlyphs,
    ];

    final unseen = _unseen;
    return RepaintBoundary(
      child: PressAndHold(
        onTap: onTap,
        onHold: onLongPress,
        // A toggle — see _WalletRow — so the label names whichever direction
        // holding this row will actually take it.
        holdLabel: onLongPress == null
            ? null
            : (tx.seen ? 'Mark as not seen' : 'Mark as seen'),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          decoration: glassSurfaceDecoration(context, radius: 18),
          child: Row(
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  leading != null
                      ? SizedBox(width: _plate, height: _plate, child: leading)
                      : Container(
                          width: _plate,
                          height: _plate,
                          decoration: BoxDecoration(
                            color: plateTint ?? color.withValues(alpha: 0.10),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: iconUrl != null
                              ? ClipRRect(
                                  borderRadius: BorderRadius.circular(14),
                                  child: CachedNetworkImage(
                                    imageUrl: iconUrl,
                                    width: _plate,
                                    height: _plate,
                                    fit: BoxFit.cover,
                                    errorWidget: (_, __, ___) => fallbackGlyph,
                                  ),
                                )
                              : fallbackGlyph,
                        ),
                  // The unread signal, full stop: a small dot tucked into
                  // the icon's own top-left corner — closer to a
                  // notification dot on an app icon than a flag stuck on
                  // the row. The card's own surface is otherwise completely
                  // untouched; no wash, no glow, no border anywhere else on
                  // the row. A ring in the card's own surface color keeps
                  // the dot legibly separate from whatever the icon
                  // underneath it happens to be.
                  if (unseen)
                    Positioned(
                      top: -3,
                      left: -3,
                      child: Semantics(
                        label: 'Not yet seen',
                        child: Container(
                          width: 12,
                          height: 12,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: context.nc.brandAccent,
                            border: Border.all(
                              color: context.nc.surface,
                              width: 2,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            tx.title,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: context.nc.textPrimary,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    if (subtitle != null ||
                        glyphs.isNotEmpty ||
                        showTags && tx.tagIds.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Row(
                        children: [
                          if (subtitle != null)
                            Flexible(
                              child: Text(
                                subtitle,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: context.nc.textMuted,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          // Status glyphs, then tags, at the tail of the
                          // subtitle line rather than beside the amount, where
                          // they'd compete with the figure. The glyphs read as
                          // facts about this row; tags are the user's own
                          // labels, so they sit last, closest to the edge.
                          for (var i = 0; i < glyphs.length; i++) ...[
                            if (i > 0 || subtitle != null)
                              const SizedBox(width: 6),
                            Semantics(
                              label: glyphs[i].label,
                              child: Icon(
                                glyphs[i].icon,
                                size: 14,
                                color: glyphs[i].color,
                              ),
                            ),
                          ],
                          if (showTags && tx.tagIds.isNotEmpty) ...[
                            if (subtitle != null || glyphs.isNotEmpty)
                              const SizedBox(width: 6),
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
                      color:
                          isTransfer ||
                              _showIgnoredMark ||
                              _showRefundMark ||
                              _showSplitPaymentMark ||
                              (_showRefunded && tx.isFullyRefunded)
                          ? context.nc.textMuted
                          : (isIncome
                                ? context.nc.brandAccent
                                : context.nc.textPrimary),
                      // Everything spent came back: net, this cost nothing.
                      decoration: _showRefunded && tx.isFullyRefunded
                          ? TextDecoration.lineThrough
                          : null,
                    ),
                  ),
                  if (amountCaption != null) ...[
                    const SizedBox(height: 2),
                    Semantics(
                      label: amountCaption == 'Refund'
                          ? 'Refund, comes off spending'
                          : amountCaption == 'Split payment'
                          ? 'Split payment, not income'
                          : amountCaption,
                      excludeSemantics: true,
                      // The currency rides on the caption's line, after a
                      // bullet, instead of taking a line of its own — one
                      // line under the amount, never two.
                      child: Text.rich(
                        TextSpan(
                          text: amountCaption,
                          style: TextStyle(
                            color: _showRefunded
                                ? context.nc.positive
                                : context.nc.textMuted,
                          ),
                          children: [
                            if (foreignCurrencyCode != null)
                              TextSpan(
                                text: ' · $foreignCurrencyCode',
                                style: TextStyle(color: context.nc.textMuted),
                              ),
                          ],
                        ),
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0.1,
                        ),
                      ),
                    ),
                  ],
                  if (amountCaption == null && foreignCurrencyCode != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      foreignCurrencyCode,
                      style: TextStyle(
                        fontSize: 10.5,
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
      ),
    );
  }
}
