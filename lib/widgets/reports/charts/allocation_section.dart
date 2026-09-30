import 'dart:math' as math;

import 'package:flutter/material.dart';
import '../../../config/theme.dart';
import '../../../models/monthly_snapshot.dart';
import '../../../services/api_service.dart' show DebtSummary;
import '../../../utils/currency_format.dart';
import '../../chart_tooltip.dart';

/// The colour each bar segment is drawn in. Shared with the stat tiles above
/// the bar ([MonthlySnapshotCard]), which carry a small dot in the matching
/// colour — that dot is the bar's only key now that it has no legend of its
/// own, so the two must read from one place.
abstract final class AllocationColors {
  static const Color expenses = NafiaColors.gold;
  static const Color sadaqah = NafiaColors.brandViolet;

  /// What income had left over — the green the stat tiles already use for a
  /// good delta, so "saved" reads as the same idea in both places.
  static Color saved(BuildContext context) => context.nc.positive;

  /// Debt is not a segment (see [AllocationSection]); this is the dot on the
  /// line beneath the bar that names it.
  static Color debt(BuildContext context) => context.nc.warning;
}

/// The "Allocation" section of the Cash Flow tab's summary card — where this
/// month's income went, as one horizontal bar: Expenses, Sadaqah, and whatever
/// was left as **Saved**. Lives inside the same glass surface as the stat tiles
/// above it ([CashFlowSummaryCard]), not a second card of its own — see that
/// widget's doc comment for why.
///
/// **Income is the bar.** In a month that ended in the black the bar is exactly
/// income's width and the green Saved segment is the answer to "how much did I
/// keep". In a month that ended in the red the bar has to grow past income to
/// fit everything that left, so income becomes a labelled tick *on* the bar and
/// the stretch beyond it is faded — that faded part is the overspend. One bar,
/// one reference point, both months; a second income-vs-expenses bar would have
/// restated the same two figures the tiles above already print.
///
/// **Saved follows the Net saved tile, not its own arithmetic.** It is the
/// server's `netFlow` (clamped at zero), so the segment and the tile can never
/// disagree — recomputing `income − expenses − sadaqah` here would differ
/// whenever a donation was paid from outside a linked account, which the
/// server's `sadaqah` counts and its `netFlow` cannot see.
///
/// **Debt is deliberately not a segment.** It is a balance owed, not money
/// this month's income went to, and as a segment it swallowed Saved for exactly
/// the users with debt: €5,000 in, €3,000 out and €3,377 owed reads as a
/// blown month rather than one that saved €2,000. It is a hairline *under* the
/// bar instead, in the space the bar already reserved for touch reach — so it
/// adds no height, in any month, whether or not there is debt. It shares the
/// bar's scale, which makes income the reference: debt that runs past the
/// income tick (or, in a month that saved, off the bar's end) is more than a
/// month's income, and one that stops short is less. A debt longer than the
/// whole bar stops at the edge and fades, the usual cue for "continues".
///
/// There is deliberately **no legend below the bar**. Colour is a dot beside the
/// matching stat tile's label ([AllocationColors]), and each segment's amount
/// and share of income is a tooltip ([ChartTooltip]) on touching that part of
/// the bar. Bucket flexes are relative, so the bar can never overflow its own
/// bounds; the tooltip's percentage is still the true share of income, which
/// is why it can read past 100% on an overspent month.
class AllocationSection extends StatelessWidget {
  const AllocationSection({super.key, required this.snapshot, this.debt});

  final MonthlySnapshot snapshot;

  /// This month's outstanding debt (Home's Debt chip figure) — only ever
  /// passed in for the *actual* current calendar month, since the API has
  /// no arbitrary-month equivalent of it yet (see `currentMonthDebtProvider`).
  /// Null hides the debt line entirely: still loading, not requested for this
  /// month, or [DebtSummary.hasDebt] is false.
  final DebtSummary? debt;

  /// Static on purpose. It used to turn into "€X more went out than came in"
  /// on an overspent month, which restated the Net saved tile beside it; the
  /// income tick and the faded stretch already say the same thing on the bar.
  static const String subtitle = "Where this month's income went";

  @override
  Widget build(BuildContext context) {
    final snap = snapshot.current;
    final incomplete = snap.incomplete;
    final currencyFmt = currencyFormatFor(snapshot.currency, decimalDigits: 0);
    final income = snap.income;
    final hasIncome = !incomplete && income > 0;

    final saved = hasIncome ? math.max(0.0, snap.netFlow) : 0.0;
    final outflow = snap.expenses + snap.sadaqah;

    // The bar's full width. Income unless something outgrew it: an overspent
    // month, or a stray donation the server's `netFlow` did not see.
    final whole = hasIncome ? math.max(income, outflow + saved) : 0.0;

    // Income only becomes a mark on the bar when it is no longer the bar's edge.
    final showIncomeMarker = hasIncome && snap.netFlow < 0 && outflow > income;

    double fractionOf(double v) => hasIncome ? (v / whole).clamp(0.0, 1.0) : 0;
    String pctLabel(double v) =>
        hasIncome ? '${((v / income) * 100).round()}%' : '—';
    String money(double v) => incomplete ? '—' : currencyFmt.format(v);

    final entries = <_AllocationEntry>[
      if (snap.expenses > 0)
        _AllocationEntry(
          label: 'Expenses',
          amount: money(snap.expenses),
          percentLabel: pctLabel(snap.expenses),
          fraction: fractionOf(snap.expenses),
          color: AllocationColors.expenses,
        ),
      if (snap.sadaqah > 0)
        _AllocationEntry(
          label: 'Sadaqah',
          amount: money(snap.sadaqah),
          percentLabel: pctLabel(snap.sadaqah),
          fraction: fractionOf(snap.sadaqah),
          color: AllocationColors.sadaqah,
        ),
      if (saved > 0)
        _AllocationEntry(
          label: 'Saved',
          amount: money(saved),
          percentLabel: pctLabel(saved),
          fraction: fractionOf(saved),
          color: AllocationColors.saved(context),
        ),
    ];

    final showDebt =
        debt != null && debt!.hasDebt && !(debt?.incomplete ?? true);
    final owed = showDebt ? debt!.owed : 0.0;

    // With no income there is nothing to measure debt against: treat it as
    // unboundedly larger, i.e. a full-length, fading hairline.
    final debtLane = showDebt
        ? _DebtLane(
            fraction: hasIncome ? (owed / whole).clamp(0.0, 1.0) : 1.0,
            overflows: !hasIncome || owed > whole,
            message:
                'Debt owed ${currencyFmt.format(owed)}'
                '${hasIncome ? ' · ${pctLabel(owed)} of income' : ''}',
          )
        : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Allocation',
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: context.nc.textPrimary,
            letterSpacing: -0.2,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          subtitle,
          style: TextStyle(fontSize: 12, color: context.nc.textMuted),
        ),
        _AllocationBar(
          entries: hasIncome ? entries : const [],
          incomeMarker: showIncomeMarker ? income / whole : null,
          incomeAmount: money(income),
          debt: debtLane,
        ),
      ],
    );
  }
}

/// What the hairline under the bar draws, and says when touched.
class _DebtLane {
  const _DebtLane({
    required this.fraction,
    required this.overflows,
    required this.message,
  });

  /// Debt as a fraction of the bar's width, in `[0, 1]`.
  final double fraction;

  /// Debt is longer than the whole bar — [fraction] is capped at 1, so the
  /// lane fades out at its end rather than looking like an exact 100%.
  final bool overflows;
  final String message;
}

/// Loading placeholder for [AllocationSection] — same title/subtitle plus a
/// muted static bar standing in for the real one, since the real shape (which
/// buckets show at all, and whether income is the bar's edge or a mark on it)
/// isn't known until the snapshot lands. The debt hairline needs nothing
/// reserved: it lives inside the bar's own touch reach.
class AllocationSectionSkeleton extends StatelessWidget {
  const AllocationSectionSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Allocation',
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: context.nc.textPrimary,
            letterSpacing: -0.2,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          AllocationSection.subtitle,
          style: TextStyle(fontSize: 12, color: context.nc.textMuted),
        ),
        Padding(
          padding: const EdgeInsets.only(
            top: _AllocationBar.reachAbove,
            bottom: _AllocationBar.reachBelow,
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: Container(
              height: _AllocationBar.barHeight,
              color: context.nc.borderLight,
            ),
          ),
        ),
      ],
    );
  }
}

/// One bucket's share of income — the data a bar segment and its matching
/// legend entry both render from, so the two can never disagree.
class _AllocationEntry {
  const _AllocationEntry({
    required this.label,
    required this.amount,
    required this.percentLabel,
    required this.fraction,
    required this.color,
  });

  final String label;
  final String amount;
  final String percentLabel;

  /// This bucket's share of income, in `[0, 1]` — never past 1 even when the
  /// bucket itself exceeds income, so the bar's flex-based layout (see
  /// [_AllocationBar]) can't be handed a negative leftover.
  final double fraction;
  final Color color;
}

/// The single horizontal stacked bar: one flex-sized segment per
/// [_AllocationEntry], in order, plus a trailing plain-track segment for
/// whatever of the bar's width no bucket claimed (a sliver, when a donation the
/// server's net flow did not see nudges the buckets past income).
/// [Row]/[Expanded] divides the available width by flex ratio regardless of
/// whether the ratios sum to 1, so the bar can never render wider than the
/// card itself.
///
/// When [incomeMarker] is set the month overspent, and the bar is wider than
/// income: a tick labelled "Income" stands at that fraction of the width and
/// everything to its right is faded. The tick is a touch target of its own so
/// its figure is one tap away like every other part of the bar.
///
/// [debt], when there is any, is a hairline in the [reachBelow] strip directly
/// under the bar, on the bar's own scale. That strip was already part of the
/// section's height, so the hairline takes none — and the section is the same
/// height in a month with debt as in one without, so nothing below it moves
/// when the (separate) debt fetch lands. Its touch target is the lane's own
/// length, reaching up into the bar's lower edge because a 3px line alone
/// could not be hit.
///
/// Touching a segment reveals its amount and share of income. The 12px bar is
/// far too thin to hit reliably, so the touch layer is a second row laid over
/// a taller box — [reachAbove]/[reachBelow] of transparent hit area around the
/// painted bar. Both rows are built from the same flex list so a touch always
/// lands on the segment it visually sits over. The reach above the bar is also
/// where the income tick's label lives, so the bar sits exactly where it did.
class _AllocationBar extends StatelessWidget {
  const _AllocationBar({
    required this.entries,
    this.incomeMarker,
    this.incomeAmount = '',
    this.debt,
  });

  final List<_AllocationEntry> entries;
  final _DebtLane? debt;

  /// Income as a fraction of the bar's width, or null when income *is* the
  /// bar's edge (nothing to mark).
  final double? incomeMarker;
  final String incomeAmount;

  static const double barHeight = 12;
  static const double reachAbove = 16;
  static const double reachBelow = 4;

  // The debt hairline fills [reachBelow] exactly: a 1px gap under the bar, then
  // the line. Changing either means changing the section's height.
  static const double _debtGap = 1;
  static const double _debtHeight = reachBelow - _debtGap;
  static const double _debtHitReach = 6;
  static const double _debtMinHit = 24;

  static const double _tickWidth = 2;
  static const double _labelWidth = 48;
  static const double _labelHeight = 12;

  @override
  Widget build(BuildContext context) {
    final allocated = entries.fold(0.0, (sum, e) => sum + e.fraction);
    final leftover = (1 - allocated).clamp(0.0, 1.0);

    // [Expanded.flex] must be a positive integer — round each fraction into a
    // fine-grained (1-in-1000) share rather than a handful of whole percent,
    // so a small bucket (e.g. a 2% sadaqah sliver) still renders as *something*
    // instead of getting rounded away to a zero flex, which Flutter rejects.
    int flexOf(double fraction) => (fraction * 1000).round().clamp(1, 1000);

    final flexes = [for (final e in entries) flexOf(e.fraction)];
    final leftoverFlex = leftover > 0.001 ? flexOf(leftover) : 0;
    final marker = incomeMarker;
    final debtLane = debt;

    return SizedBox(
      height: reachAbove + barHeight + reachBelow,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final markerX = marker == null ? null : width * marker;
          final debtWidth = debtLane == null ? 0.0 : width * debtLane.fraction;

          return Stack(
            children: [
              Positioned(
                left: 0,
                right: 0,
                top: reachAbove,
                height: barHeight,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Container(
                        color: context.nc.borderLight,
                        child: entries.isEmpty
                            ? null
                            : Row(
                                children: [
                                  for (var i = 0; i < entries.length; i++)
                                    Expanded(
                                      flex: flexes[i],
                                      child: Container(color: entries[i].color),
                                    ),
                                  if (leftoverFlex > 0)
                                    Spacer(flex: leftoverFlex),
                                ],
                              ),
                      ),
                      if (markerX != null)
                        // Past income: the money that was not there to spend.
                        Positioned(
                          key: const ValueKey('allocation-over-income'),
                          left: markerX,
                          right: 0,
                          top: 0,
                          bottom: 0,
                          child: ColoredBox(
                            color: context.nc.surface.withValues(alpha: 0.55),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              if (entries.isNotEmpty)
                Positioned.fill(
                  child: Row(
                    children: [
                      for (var i = 0; i < entries.length; i++)
                        Expanded(
                          flex: flexes[i],
                          child: ChartTooltip(
                            // Above the bar, so the thumb that is touching it
                            // isn't what covers the readout.
                            preferBelow: false,
                            message:
                                '${entries[i].label} · ${entries[i].amount} · '
                                '${entries[i].percentLabel}',
                            child: const SizedBox.expand(),
                          ),
                        ),
                      if (leftoverFlex > 0) Spacer(flex: leftoverFlex),
                    ],
                  ),
                ),
              // Always mounted, fading with the debt fetch that lands after the
              // bar: the lane's *space* is permanent, only its ink is not.
              Positioned(
                left: 0,
                top: reachAbove + barHeight + _debtGap,
                width: debtWidth,
                height: _debtHeight,
                child: AnimatedOpacity(
                  opacity: debtLane == null ? 0 : 1,
                  duration: const Duration(milliseconds: 260),
                  curve: Curves.easeOutCubic,
                  child: _debtHairline(context, debtLane, debtWidth),
                ),
              ),
              if (debtLane != null)
                Positioned(
                  left: 0,
                  width: math.min(width, math.max(debtWidth, _debtMinHit)),
                  top: reachAbove + barHeight - _debtHitReach,
                  bottom: 0,
                  child: ChartTooltip(
                    preferBelow: false,
                    message: debtLane.message,
                    child: const SizedBox.expand(),
                  ),
                ),
              if (markerX != null) ..._incomeMark(context, markerX, width),
            ],
          );
        },
      ),
    );
  }

  /// The debt hairline. A debt longer than the bar is capped at the bar's edge
  /// and fades out over its last stretch, so it reads as running on rather than
  /// as landing on exactly 100%.
  Widget _debtHairline(BuildContext context, _DebtLane? lane, double width) {
    final color = AllocationColors.debt(context);
    final fadeFrom = width <= 0 ? 0.0 : math.max(0.0, 1 - 20 / width);
    return DecoratedBox(
      key: const ValueKey('allocation-debt-lane'),
      decoration: BoxDecoration(
        color: lane?.overflows == true ? null : color,
        gradient: lane?.overflows == true
            ? LinearGradient(
                colors: [color, color, color.withValues(alpha: 0.12)],
                stops: [0, fadeFrom, 1],
              )
            : null,
        borderRadius: BorderRadius.circular(_debtHeight / 2),
      ),
    );
  }

  /// The tick, its label and the tick's own touch target, all centred on
  /// [x]. The label's box is a fixed width clamped inside the bar so a marker
  /// near either end can't push it out of the card.
  List<Widget> _incomeMark(BuildContext context, double x, double width) {
    final labelLeft = (x - _labelWidth / 2)
        .clamp(0.0, math.max(0.0, width - _labelWidth))
        .toDouble();
    const hit = 24.0;
    final hitLeft = (x - hit / 2)
        .clamp(0.0, math.max(0.0, width - hit))
        .toDouble();

    return [
      Positioned(
        left: labelLeft,
        top: 0,
        width: _labelWidth,
        height: _labelHeight,
        child: ExcludeSemantics(
          child: FittedBox(
            child: Text(
              'Income',
              key: const ValueKey('allocation-income-label'),
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w600,
                color: context.nc.textSecondary,
              ),
            ),
          ),
        ),
      ),
      Positioned(
        left: x - _tickWidth / 2,
        top: _labelHeight + 1,
        width: _tickWidth,
        bottom: 0,
        child: DecoratedBox(
          key: const ValueKey('allocation-income-tick'),
          decoration: BoxDecoration(
            color: context.nc.textPrimary,
            borderRadius: BorderRadius.circular(1),
          ),
        ),
      ),
      Positioned(
        left: hitLeft,
        top: 0,
        width: hit,
        bottom: 0,
        child: ChartTooltip(
          preferBelow: false,
          message: 'Income · $incomeAmount',
          child: const SizedBox.expand(),
        ),
      ),
    ];
  }
}
