import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../config/theme.dart';
import '../../models/monthly_snapshot.dart';
import '../../utils/currency_format.dart';
import '../skeleton_text.dart';
import 'charts/allocation_section.dart';

/// The four stat tiles (income / spent / net / sadaqah) and their month-over-month
/// deltas, in the reporting currency the server converted them into.
///
/// A single compact row rather than a 2x2 grid of large cards. Draws no
/// surface of its own — it's the top slice of [CashFlowSummaryCard]'s one
/// glass card, above the Allocation breakdown, so it needs to read at a
/// glance without competing with either for space.
///
/// The Spent, Sadaqah and Net saved labels carry a small dot in the colour of
/// their segment on the Allocation bar below ([AllocationColors]) — the bar's
/// key. Net saved only has a segment (the green Saved one) when the month
/// actually saved something, so it only gets its dot then; an overspent month's
/// negative figure has nothing on the bar to key. Income has no segment of its
/// own — it is the bar's whole width, or the tick on it — so it never gets one.
///
/// Public so it can be widget-tested directly — the currency and the "—" blanking
/// are exactly the kind of thing that regresses silently. Originated as
/// Insights' Snapshots tab card; now the top of the Reports screen's Cash
/// Flow tab summary card.
class MonthlySnapshotCard extends StatelessWidget {
  final MonthlySnapshot snapshot;

  const MonthlySnapshotCard({super.key, required this.snapshot});

  @override
  Widget build(BuildContext context) {
    final snap = snapshot;
    final currencyFmt = currencyFormatFor(snapshot.currency, decimalDigits: 0);

    /// A month that dropped a bucket for want of a rate is *short*, not approximate,
    /// so the figure is blanked rather than understated — and `_pctChange` already
    /// returns null for such a month, which blanks the delta with it.
    String money(double v) =>
        snap.current.incomplete ? '—' : currencyFmt.format(v);

    // Each delta says what it is against — "+197% vs Aug" — rather than leaving
    // a bare percentage to be guessed at. The month's short name is as brief as
    // "vs last mo." and, unlike it, still right when the selected month isn't
    // the current one.
    final comparedTo = DateFormat(
      'MMM',
    ).format(DateTime(snap.previous.year, snap.previous.month));

    return Row(
      children: [
        Expanded(
          child: _SnapshotTile(
            label: 'Income',
            amount: money(snap.current.income),
            changePct: snap.incomeChangePct,
            comparedTo: comparedTo,
            positiveIsGood: true,
          ),
        ),
        _TileDivider(),
        Expanded(
          child: _SnapshotTile(
            label: 'Spent',
            amount: money(snap.current.expenses),
            changePct: snap.expensesChangePct,
            comparedTo: comparedTo,
            positiveIsGood: false,
            keyColor: AllocationColors.expenses,
          ),
        ),
        _TileDivider(),
        Expanded(
          child: _SnapshotTile(
            label: 'Net saved',
            amount: money(snap.current.netFlow),
            changePct: snap.netFlowChangePct,
            comparedTo: comparedTo,
            positiveIsGood: true,
            keyColor: snap.current.incomplete || snap.current.netFlow <= 0
                ? null
                : AllocationColors.saved(context),
          ),
        ),
        _TileDivider(),
        Expanded(
          child: _SnapshotTile(
            label: 'Sadaqah',
            amount: money(snap.current.sadaqah),
            changePct: snap.sadaqahChangePct,
            comparedTo: comparedTo,
            positiveIsGood: true,
            keyColor: AllocationColors.sadaqah,
          ),
        ),
      ],
    );
  }
}

/// Loading placeholder for [MonthlySnapshotCard], shown while the monthly
/// snapshot fetch is in flight. Same row/divider shape and the same static
/// labels (they're known upfront, unlike the amounts and deltas) — only the
/// amount and change-percent pieces pulse, via [SkeletonText] sized to the
/// real values' own [TextStyle] so nothing shifts when the data swaps in.
class MonthlySnapshotCardSkeleton extends StatelessWidget {
  const MonthlySnapshotCardSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return const Row(
      children: [
        Expanded(child: _SnapshotTileSkeleton(label: 'Income')),
        _TileDivider(),
        Expanded(
          child: _SnapshotTileSkeleton(
            label: 'Spent',
            keyColor: AllocationColors.expenses,
          ),
        ),
        _TileDivider(),
        Expanded(child: _SnapshotTileSkeleton(label: 'Net saved')),
        _TileDivider(),
        Expanded(
          child: _SnapshotTileSkeleton(
            label: 'Sadaqah',
            keyColor: AllocationColors.sadaqah,
          ),
        ),
      ],
    );
  }
}

class _SnapshotTile extends StatelessWidget {
  final String label;
  final String amount;
  final double? changePct;

  /// Short name of the month [changePct] is measured against (`Aug`).
  final String comparedTo;
  final bool positiveIsGood;

  /// The Allocation bar segment this tile's figure is drawn in, if it has one.
  final Color? keyColor;

  const _SnapshotTile({
    required this.label,
    required this.amount,
    required this.changePct,
    required this.comparedTo,
    required this.positiveIsGood,
    this.keyColor,
  });

  @override
  Widget build(BuildContext context) {
    final pct = changePct;
    final hasPrevious = pct != null;
    final isPositive = pct != null && pct > 0;
    final isNeutral = pct != null && pct == 0;
    final isGood = !hasPrevious || isNeutral
        ? null
        : positiveIsGood
        ? isPositive
        : !isPositive;

    final changeColor = isGood == null || isNeutral
        ? context.nc.textMuted
        : isGood
        ? context.nc.positive
        : context.nc.negative;

    final changeLabel = !hasPrevious
        ? 'New'
        : isNeutral
        ? '+0%'
        : '${isPositive ? '+' : ''}${pct.toStringAsFixed(0)}%';

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _TileLabel(label, keyColor: keyColor),
        const SizedBox(height: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            amount,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: context.nc.textPrimary,
              letterSpacing: -0.3,
              fontFamily: 'monospace',
            ),
          ),
        ),
        const SizedBox(height: 3),
        // scaleDown only ever kicks in at large text scales; at normal size the
        // FittedBox is exactly the text's own size, so nothing shifts.
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: changeLabel,
                  style: TextStyle(
                    color: changeColor,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                // "New" has no month to be against.
                if (hasPrevious)
                  TextSpan(
                    text: ' vs $comparedTo',
                    style: TextStyle(
                      color: context.nc.textMuted,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
              ],
            ),
            maxLines: 1,
            style: const TextStyle(fontSize: 10),
          ),
        ),
      ],
    );
  }
}

/// A tile's caption, optionally with a small [keyColor] dot hanging off its
/// left. The dot must not move the label: the dot makes the row wider on its
/// left, which would push the (centered) text right by half of that, so the
/// row is shifted back left by the same amount and the text stays exactly
/// where it sits with no dot. Every label
/// is centered in its own tile, so nothing else is pushed either.
class _TileLabel extends StatelessWidget {
  final String label;
  final Color? keyColor;

  const _TileLabel(this.label, {this.keyColor});

  static const double _dot = 6;
  static const double _gap = 4;

  @override
  Widget build(BuildContext context) {
    final text = Text(
      label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: 10,
        color: context.nc.textMuted,
        fontWeight: FontWeight.w500,
      ),
    );
    final color = keyColor;
    if (color == null) return text;

    return Transform.translate(
      offset: const Offset(-(_dot + _gap) / 2, 0),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // The dot is decoration — the bar's tooltips name each segment.
          ExcludeSemantics(
            child: Container(
              key: ValueKey('allocation-key-$label'),
              width: _dot,
              height: _dot,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
          ),
          const SizedBox(width: _gap),
          Flexible(child: text),
        ],
      ),
    );
  }
}

class _TileDivider extends StatelessWidget {
  const _TileDivider();

  @override
  Widget build(BuildContext context) =>
      Container(width: 1, height: 40, color: context.nc.border);
}

/// The skeleton counterpart of [_SnapshotTile] — same label, same [amountStyle]
/// and [changeStyle] as the real tile so [SkeletonText] reserves the exact
/// line boxes the real amount/change text will occupy.
class _SnapshotTileSkeleton extends StatelessWidget {
  final String label;
  final Color? keyColor;

  const _SnapshotTileSkeleton({required this.label, this.keyColor});

  static const _amountStyle = TextStyle(
    fontSize: 15,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.3,
    fontFamily: 'monospace',
  );

  static const _changeStyle = TextStyle(
    fontSize: 10,
    fontWeight: FontWeight.w600,
  );

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _TileLabel(label, keyColor: keyColor),
        const SizedBox(height: 4),
        SkeletonText(
          style: _amountStyle,
          sample: r'$0,000',
          align: Alignment.center,
        ),
        const SizedBox(height: 3),
        SkeletonText(
          style: _changeStyle,
          sample: '+00% vs Aug',
          align: Alignment.center,
        ),
      ],
    );
  }
}
