part of '../transaction_detail_sheet.dart';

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
  final container = containerFor(context);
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
    // sweep below refreshes Home but not that tab. (The container captured above, like every
    // write after the request: the sheet may already be closed.)
    final nowSadaqah = change.transaction.kind == TransactionKind.sadaqah;
    if (nowSadaqah != transaction.isSadaqah) {
      container
          .read(sadaqahProvider.notifier)
          .onTransactionSadaqahChanged(transaction, nowSadaqah);
    }
    container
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
