import 'dart:math' as math;

import '../../utils/currency_format.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../config/theme.dart';
import '../../models/monthly_snapshot.dart';
import '../../models/spending_breakdown.dart';
import '../../providers/auth_provider.dart';
import '../../providers/insights_provider.dart';
import '../../providers/monthly_summary_provider.dart';
import '../../utils/cashflow_window.dart';
import '../fetch_error.dart';
import 'month_picker.dart';

class SnapshotsTab extends ConsumerWidget {
  const SnapshotsTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selectedMonth = ref.watch(selectedMonthProvider);
    final breakdownAsync = ref.watch(spendingBreakdownProvider(selectedMonth));
    final snapshotAsync = ref.watch(monthlySnapshotProvider(selectedMonth));
    final monthLabel = DateFormat('MMMM yyyy').format(selectedMonth);

    return RefreshIndicator(
      color: NafiaColors.brand,
      onRefresh: () async {
        ref.invalidate(spendingBreakdownProvider(selectedMonth));
        ref.invalidate(monthlySnapshotProvider(selectedMonth));
        ref.invalidate(cashflowHistoryProvider);
      },
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 110),
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          Center(
            child: GestureDetector(
              onTap: () => showMonthPicker(context, ref, selectedMonth),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                decoration: BoxDecoration(
                  color: context.nc.surface,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: NafiaShadows.card,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      monthLabel,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: context.nc.textPrimary,
                        letterSpacing: -0.2,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      Icons.keyboard_arrow_down_rounded,
                      size: 20,
                      color: context.nc.textSecondary,
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          breakdownAsync.when(
            loading: () => const _BreakdownSkeleton(),
            error: (_, __) => Padding(
              padding: const EdgeInsets.only(top: 24),
              child: FetchErrorState(
                title: 'Could not load spending data.',
                onRetry: () =>
                    ref.invalidate(spendingBreakdownProvider(selectedMonth)),
              ),
            ),
            data: (breakdown) => breakdown.hasData
                ? _BreakdownContent(breakdown: breakdown)
                : const _NoDataState(),
          ),
          const SizedBox(height: 12),
          snapshotAsync.when(
            loading: () => const _SnapshotGridSkeleton(),
            error: (_, __) => Padding(
              padding: const EdgeInsets.only(top: 24),
              child: FetchErrorState(
                title: 'Could not load your monthly snapshot.',
                onRetry: () => ref.invalidate(monthlySnapshotProvider(selectedMonth)),
              ),
            ),
            data: (snap) => MonthlySnapshotCard(snapshot: snap),
          ),
          const SizedBox(height: 16),
          const _CashflowCard(),
        ],
      ),
    );
  }
}

// ── No data ───────────────────────────────────────────────────────────────────

class _NoDataState extends StatelessWidget {
  const _NoDataState();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 24),
      decoration: BoxDecoration(
        color: context.nc.surface,
        borderRadius: BorderRadius.circular(20),
        boxShadow: NafiaShadows.card,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.insert_chart_outlined_rounded,
            size: 48,
            color: context.nc.textMuted,
          ),
          SizedBox(height: 12),
          Text(
            'No data yet',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: context.nc.textPrimary,
            ),
          ),
          SizedBox(height: 6),
          Text(
            'Sync your accounts and check back soon.\nSpending for this month will appear here.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              color: context.nc.textMuted,
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }
}

// ── Skeletons ──────────────────────────────────────────────────────────────────

/// Shared shimmer wrapper — pulses [child]'s opacity, matching the skeleton
/// treatment used across the rest of the app (see TransactionSkeleton).
class _SkeletonPulse extends StatefulWidget {
  final Widget child;

  const _SkeletonPulse({required this.child});

  @override
  State<_SkeletonPulse> createState() => _SkeletonPulseState();
}

class _SkeletonPulseState extends State<_SkeletonPulse>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _opacity;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);
    _opacity = Tween<double>(begin: 0.3, end: 0.7).animate(
      CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _opacity,
        builder: (_, child) => Opacity(opacity: _opacity.value, child: child),
        child: widget.child,
      ),
    );
  }
}

Widget _skelBox(BuildContext context, double w, double h, {double radius = 8}) {
  return Container(
    width: w,
    height: h,
    decoration: BoxDecoration(
      color: context.nc.borderLight,
      borderRadius: BorderRadius.circular(radius),
    ),
  );
}

class _BreakdownSkeleton extends StatelessWidget {
  const _BreakdownSkeleton();

  @override
  Widget build(BuildContext context) {
    return _SkeletonPulse(
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: context.nc.surface,
          borderRadius: BorderRadius.circular(20),
          boxShadow: NafiaShadows.card,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _skelBox(context, 150, 15, radius: 6),
            const SizedBox(height: 8),
            _skelBox(context, 110, 12, radius: 6),
            const SizedBox(height: 20),
            Center(
              child: Container(
                width: 200,
                height: 200,
                decoration: BoxDecoration(
                  color: context.nc.borderLight,
                  shape: BoxShape.circle,
                ),
              ),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 16,
              runSpacing: 10,
              children: [
                for (int i = 0; i < 5; i++)
                  _skelBox(context, i.isEven ? 90.0 : 70.0, 13, radius: 6),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SnapshotGridSkeleton extends StatelessWidget {
  const _SnapshotGridSkeleton();

  Widget _tile(BuildContext context) => Expanded(
    child: Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: context.nc.surface,
        borderRadius: BorderRadius.circular(16),
        boxShadow: NafiaShadows.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _skelBox(context, 70, 11, radius: 6),
          const SizedBox(height: 8),
          _skelBox(context, 60, 20, radius: 6),
          const SizedBox(height: 8),
          _skelBox(context, 90, 11, radius: 6),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return _SkeletonPulse(
      child: Column(
        children: [
          Row(children: [_tile(context), const SizedBox(width: 12), _tile(context)]),
          const SizedBox(height: 12),
          Row(children: [_tile(context), const SizedBox(width: 12), _tile(context)]),
        ],
      ),
    );
  }
}

class _CashflowSkeleton extends StatelessWidget {
  const _CashflowSkeleton();

  @override
  Widget build(BuildContext context) {
    return _SkeletonPulse(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _skelBox(context, 150, 15, radius: 6),
          const SizedBox(height: 6),
          _skelBox(context, 170, 12, radius: 6),
          const SizedBox(height: 18),
          for (int i = 0; i < 7; i++) ...[
            Row(
              children: [
                _skelBox(context, 24, 11, radius: 4),
                const SizedBox(width: 10),
                Expanded(child: _skelBox(context, double.infinity, 18, radius: 6)),
              ],
            ),
            if (i < 6) const SizedBox(height: 12),
          ],
        ],
      ),
    );
  }
}

// ── Spending breakdown card ───────────────────────────────────────────────────

class _BreakdownContent extends ConsumerStatefulWidget {
  final SpendingBreakdown breakdown;

  const _BreakdownContent({required this.breakdown});

  @override
  ConsumerState<_BreakdownContent> createState() => _BreakdownContentState();
}

class _BreakdownContentState extends ConsumerState<_BreakdownContent> {
  final _touchedIndex = ValueNotifier<int?>(null);
  final _stackKey = GlobalKey();
  final _chartBoxKey = GlobalKey();
  List<GlobalKey> _legendKeys = [];

  @override
  void dispose() {
    _touchedIndex.dispose();
    super.dispose();
  }

  List<GlobalKey> _keysFor(int length) {
    if (_legendKeys.length != length) {
      _legendKeys = List.generate(length, (_) => GlobalKey());
    }
    return _legendKeys;
  }

  int? _legendIndexAt(Offset globalPosition) {
    for (var i = 0; i < _legendKeys.length; i++) {
      final box =
          _legendKeys[i].currentContext?.findRenderObject() as RenderBox?;
      if (box == null || !box.attached) continue;
      final local = box.globalToLocal(globalPosition);
      if ((Offset.zero & box.size).contains(local)) return i;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final cats = widget.breakdown.categories;
    final keys = _keysFor(cats.length);
    final categoryNames = ref.watch(categoryNamesProvider);
    // The server converts every figure into the reporting currency at read time and
    // tells us which one — `currencyFormatFor(null)` is USD for everyone.
    final currencyFmt =
        currencyFormatFor(widget.breakdown.currency, decimalDigits: 0);

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: context.nc.surface,
        borderRadius: BorderRadius.circular(20),
        boxShadow: NafiaShadows.card,
      ),
      child: Stack(
        key: _stackKey,
        clipBehavior: Clip.none,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Spending Breakdown',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: context.nc.textPrimary,
                  letterSpacing: -0.2,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '${cats.length} ${cats.length == 1 ? 'category' : 'categories'}'
                ' · ${widget.breakdown.incomplete ? '—' : currencyFmt.format(widget.breakdown.totalExpenses)} spent',
                style: TextStyle(
                  fontSize: 12,
                  color: context.nc.textMuted,
                ),
              ),
              const SizedBox(height: 20),
              ValueListenableBuilder<int?>(
                valueListenable: _touchedIndex,
                builder: (_, touched, __) => Column(
                  children: [
                    SizedBox(
                      key: _chartBoxKey,
                      height: 200,
                      child: PieChart(
                        PieChartData(
                          pieTouchData: PieTouchData(
                            touchCallback: (event, response) {
                              if (!event.isInterestedForInteractions ||
                                  response == null ||
                                  response.touchedSection == null) {
                                _touchedIndex.value = null;
                              } else {
                                _touchedIndex.value = response
                                    .touchedSection!.touchedSectionIndex;
                              }
                            },
                          ),
                          sectionsSpace: 3,
                          centerSpaceRadius: 60,
                          sections: List.generate(cats.length, (i) {
                            final cat = cats[i];
                            return PieChartSectionData(
                              color: _categoryColor(cat.categoryId),
                              value: cat.totalSpent,
                              radius: i == touched ? 46 : 34,
                              showTitle: false,
                            );
                          }),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      // Long-press (rather than a raw pointer-down) so this
                      // claims the gesture arena only once the hold is
                      // deliberate — a quick swipe over the legend exceeds
                      // touch slop before the deadline and cancels, leaving
                      // the enclosing scroll view free to handle it normally
                      // instead of fighting with it.
                      onLongPressStart: (details) => _touchedIndex.value =
                          _legendIndexAt(details.globalPosition),
                      onLongPressMoveUpdate: (details) => _touchedIndex.value =
                          _legendIndexAt(details.globalPosition),
                      onLongPressEnd: (_) => _touchedIndex.value = null,
                      onLongPressCancel: () => _touchedIndex.value = null,
                      child: Wrap(
                        spacing: 16,
                        runSpacing: 10,
                        children: [
                          for (var i = 0; i < cats.length; i++)
                            ConstrainedBox(
                              key: keys[i],
                              constraints: const BoxConstraints(maxWidth: 160),
                              child: _LegendItem(
                                cat: cats[i],
                                displayName:
                                    categoryNames[cats[i].categoryName] ??
                                        cats[i].categoryName,
                                highlighted: i == touched,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          // Leader-line callout, painted as the Stack's last child so it
          // always renders above the legend below it, regardless of overlap.
          // Wrapped in Positioned.fill so the nested Stack below (whose
          // children are all Positioned) gets the bounded constraints it
          // needs from the outer Stack's already-resolved size.
          Positioned.fill(
            child: ValueListenableBuilder<int?>(
              valueListenable: _touchedIndex,
              builder: (_, touched, __) {
                if (touched == null) return const SizedBox.shrink();
                final chartBox =
                    _chartBoxKey.currentContext?.findRenderObject()
                        as RenderBox?;
                final stackBox = _stackKey.currentContext?.findRenderObject()
                    as RenderBox?;
                if (chartBox == null ||
                    stackBox == null ||
                    !chartBox.attached ||
                    !stackBox.attached) {
                  return const SizedBox.shrink();
                }
                final callout = _buildPieCallout(
                  cats: cats,
                  touchedIndex: touched,
                  size: chartBox.size,
                  categoryNames: categoryNames,
                  currencyFmt: currencyFmt,
                );
                if (callout == null) return const SizedBox.shrink();

                final chartOrigin =
                    chartBox.localToGlobal(Offset.zero, ancestor: stackBox);
                final absLabelX = chartOrigin.dx + callout.label.dx;

                return IgnorePointer(
                  child: Stack(
                    // The callout bubble sits outside the pie's touched
                    // radius and can land past this Stack's fitted bounds
                    // (it's sized by Positioned.fill, not by its Positioned
                    // children) — without this it gets hard-clipped there
                    // and disappears behind the card edge.
                    clipBehavior: Clip.none,
                    children: [
                      Positioned(
                        left: chartOrigin.dx,
                        top: chartOrigin.dy,
                        width: chartBox.size.width,
                        height: chartBox.size.height,
                        child: CustomPaint(
                          painter: _PieCalloutLinePainter(callout),
                        ),
                      ),
                      Positioned(
                        left: callout.rightSide ? absLabelX + 6 : null,
                        right: callout.rightSide
                            ? null
                            : stackBox.size.width - absLabelX + 6,
                        top: chartOrigin.dy + callout.label.dy,
                        child: FractionalTranslation(
                          translation: const Offset(0, -0.5),
                          child: _PieCalloutBubble(callout: callout),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

// ── Pie callout (leader-line label) ──────────────────────────────────────────
//
// Titles drawn inside a slice get clipped/illegible on small wedges, so the
// touched section's value is shown in a small bubble outside the pie,
// connected back to the slice by a short leader line — the classic
// "exploded label" treatment for narrow pie slices.

const _kPieCenterSpaceRadius = 60.0;
const _kPieTouchedRadius = 46.0;
const _kCalloutEdgeGap = 4.0;
const _kCalloutBendLength = 20.0;
const _kCalloutLabelGap = 8.0;

class _PieCallout {
  final Offset edge;
  final Offset bend;
  final Offset label;
  final bool rightSide;
  final Color color;
  final String name;
  final String amount;

  const _PieCallout({
    required this.edge,
    required this.bend,
    required this.label,
    required this.rightSide,
    required this.color,
    required this.name,
    required this.amount,
  });
}

/// Mirrors fl_chart's own section-angle math (see
/// [PieChartPainter.getBadgeOffsets] in the fl_chart source) so the leader
/// line starts exactly at the touched slice's outer edge.
_PieCallout? _buildPieCallout({
  required List<CategoryBreakdown> cats,
  required int touchedIndex,
  required Size size,
  required Map<String, String> categoryNames,
  required NumberFormat currencyFmt,
}) {
  if (touchedIndex < 0 || touchedIndex >= cats.length) return null;
  final total = cats.fold<double>(0, (s, c) => s + c.totalSpent);
  if (total <= 0) return null;

  var startDeg = 0.0;
  for (var i = 0; i < touchedIndex; i++) {
    startDeg += 360 * (cats[i].totalSpent / total);
  }
  final sweepDeg = 360 * (cats[touchedIndex].totalSpent / total);
  final midRad = (startDeg + sweepDeg / 2) * math.pi / 180;
  final dir = Offset(math.cos(midRad), math.sin(midRad));
  final center = Offset(size.width / 2, size.height / 2);

  final outer = _kPieCenterSpaceRadius + _kPieTouchedRadius;
  final edge = center + dir * (outer + _kCalloutEdgeGap);
  final bend = center + dir * (outer + _kCalloutEdgeGap + _kCalloutBendLength);
  final rightSide = dir.dx >= 0;
  final label =
      bend + Offset(rightSide ? _kCalloutLabelGap : -_kCalloutLabelGap, 0);

  final cat = cats[touchedIndex];
  return _PieCallout(
    edge: edge,
    bend: bend,
    label: label,
    rightSide: rightSide,
    color: _categoryColor(cat.categoryId),
    name: categoryNames[cat.categoryName] ?? cat.categoryName,
    // A category short a dropped bucket shows "—" rather than an understated slice
    // value; the slice's own size is already only as good as the data behind it.
    amount: cat.incomplete ? '—' : currencyFmt.format(cat.totalSpent),
  );
}

class _PieCalloutLinePainter extends CustomPainter {
  final _PieCallout callout;

  const _PieCalloutLinePainter(this.callout);

  @override
  void paint(Canvas canvas, Size size) {
    final linePaint = Paint()
      ..color = callout.color
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke;
    final path = Path()
      ..moveTo(callout.edge.dx, callout.edge.dy)
      ..lineTo(callout.bend.dx, callout.bend.dy)
      ..lineTo(callout.label.dx, callout.label.dy);
    canvas.drawPath(path, linePaint);
    canvas.drawCircle(callout.edge, 2.5, Paint()..color = callout.color);
  }

  @override
  bool shouldRepaint(covariant _PieCalloutLinePainter oldDelegate) => true;
}

class _PieCalloutBubble extends StatelessWidget {
  final _PieCallout callout;

  const _PieCalloutBubble({required this.callout});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        // Fixed dark scrim rather than context.nc.textPrimary: that token
        // flips to a near-white color in dark mode, which combined with
        // this bubble's hardcoded white text made the label unreadable.
        color: NafiaColors.textPrimary.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            callout.name,
            style: const TextStyle(
              fontSize: 10,
              color: Colors.white70,
              fontWeight: FontWeight.w500,
            ),
          ),
          Text(
            callout.amount,
            style: const TextStyle(
              fontSize: 12,
              color: Colors.white,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _LegendItem extends StatelessWidget {
  final CategoryBreakdown cat;
  final String displayName;
  final bool highlighted;

  const _LegendItem({
    required this.cat,
    required this.displayName,
    required this.highlighted,
  });

  @override
  Widget build(BuildContext context) {
    final color = _categoryColor(cat.categoryId);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 7),
        Flexible(
          child: RichText(
            overflow: TextOverflow.ellipsis,
            text: TextSpan(
              children: [
                TextSpan(
                  text: '$displayName ',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w400,
                    color: highlighted
                        ? context.nc.textPrimary
                        : context.nc.textSecondary,
                  ),
                ),
                TextSpan(
                  text: '${cat.percentage.round()}%',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: highlighted ? color : context.nc.textPrimary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

// ── Monthly snapshot cards ────────────────────────────────────────────────────

/// The four stat tiles (income / spent / net / sadaqah) and their month-over-month
/// deltas, in the reporting currency the server converted them into.
///
/// Public so it can be widget-tested directly — the currency and the "—" blanking
/// are exactly the kind of thing that regresses silently.
class MonthlySnapshotCard extends StatelessWidget {
  final MonthlySnapshot snapshot;

  const MonthlySnapshotCard({required this.snapshot});

  @override
  Widget build(BuildContext context) {
    final snap = snapshot;
    final currencyFmt = currencyFormatFor(snapshot.currency, decimalDigits: 0);

    /// A month that dropped a bucket for want of a rate is *short*, not approximate,
    /// so the figure is blanked rather than understated — and `_pctChange` already
    /// returns null for such a month, which blanks the delta with it.
    String money(double v) => snap.current.incomplete ? '—' : currencyFmt.format(v);

    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _SnapshotTile(
                label: 'Monthly Income',
                amount: money(snap.current.income),
                changePct: snap.incomeChangePct,
                positiveIsGood: true,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _SnapshotTile(
                label: 'Total Spent',
                amount: money(snap.current.expenses),
                changePct: snap.expensesChangePct,
                positiveIsGood: false,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _SnapshotTile(
                label: 'Net Saved',
                amount: money(snap.current.netFlow),
                changePct: snap.netFlowChangePct,
                positiveIsGood: true,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _SnapshotTile(
                label: 'Sadaqah Given',
                amount: money(snap.current.sadaqah),
                changePct: snap.sadaqahChangePct,
                positiveIsGood: true,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _SnapshotTile extends StatelessWidget {
  final String label;
  final String amount;
  final double? changePct;
  final bool positiveIsGood;

  const _SnapshotTile({
    required this.label,
    required this.amount,
    required this.changePct,
    required this.positiveIsGood,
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
            ? const Color(0xFF059669)
            : const Color(0xFFDC2626);

    final changeLabel = !hasPrevious
        ? 'New this month'
        : isNeutral
            ? '+0% vs last mo.'
            : '${isPositive ? '+' : ''}${pct.toStringAsFixed(1)}% vs last mo.';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: context.nc.surface,
        borderRadius: BorderRadius.circular(16),
        boxShadow: NafiaShadows.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              color: context.nc.textMuted,
              fontWeight: FontWeight.w400,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            amount,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: context.nc.textPrimary,
              letterSpacing: -0.5,
              fontFamily: 'monospace',
            ),
          ),
          const SizedBox(height: 6),
          Text(
            changeLabel,
            style: TextStyle(
              fontSize: 11,
              color: changeColor,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

// ── Category color ────────────────────────────────────────────────────────────

const _kCategoryPalette = [
  Color(0xFF4F46E5),
  Color(0xFF059669),
  Color(0xFF3B82F6),
  Color(0xFFF59E0B),
  Color(0xFF7C3AED),
  Color(0xFFEC4899),
  Color(0xFF0891B2),
  Color(0xFF65A30D),
  Color(0xFFDC2626),
  Color(0xFFEA580C),
];

Color _categoryColor(String categoryId) =>
    _kCategoryPalette[categoryId.hashCode.abs() % _kCategoryPalette.length];

// ── Cashflow bar chart ────────────────────────────────────────────────────────

class _CashflowCard extends ConsumerWidget {
  const _CashflowCard();

  static const _kMonthAbbr = [
    '', 'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cashflowAsync = ref.watch(cashflowHistoryProvider);
    final selectedMonth = ref.watch(selectedMonthProvider);

    return cashflowAsync.when(
      loading: () => _buildCard(context, child: const _CashflowSkeleton()),
      error: (_, __) => _buildCard(context,
        child: SizedBox(
          height: 120,
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.bar_chart_rounded,
                  size: 32,
                  color: context.nc.textMuted,
                ),
                const SizedBox(height: 6),
                Text(
                  'Cashflow unavailable',
                  style: TextStyle(
                    fontSize: 13,
                    color: context.nc.textMuted,
                  ),
                ),
                TextButton(
                  onPressed: () => ref.invalidate(cashflowHistoryProvider),
                  style: TextButton.styleFrom(
                    minimumSize: Size.zero,
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: const Text(
                    'Retry',
                    style: TextStyle(color: NafiaColors.brand, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      data: (summaries) {
        final sorted = [...summaries]
          ..sort((a, b) => a.month.compareTo(b.month));
        final visibleMonths = windowAroundMonth(sorted, selectedMonth);

        if (visibleMonths.isEmpty) {
          return _buildCard(context,
            child: SizedBox(
              height: 120,
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.bar_chart_rounded,
                      size: 36,
                      color: context.nc.textMuted,
                    ),
                    SizedBox(height: 8),
                    Text(
                      'No cashflow data yet',
                      style: TextStyle(
                        fontSize: 13,
                        color: context.nc.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }

        return _buildCard(context,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Cashflow · Last ${visibleMonths.length} '
                '${visibleMonths.length == 1 ? 'month' : 'months'}',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: context.nc.textPrimary,
                  letterSpacing: -0.2,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                'Income vs. Expenses vs. Sadaqah',
                style: TextStyle(
                  fontSize: 12,
                  color: context.nc.textMuted,
                ),
              ),
              const SizedBox(height: 18),
              for (final s in visibleMonths) ...[
                _CashflowMonthRow(
                  monthLabel: _kMonthAbbr[s.month.month],
                  summary: s,
                  currency: ref.watch(primaryCurrencyProvider),
                  isSelected: s.month.year == selectedMonth.year &&
                      s.month.month == selectedMonth.month,
                  onSelectMonth: () => ref
                      .read(selectedMonthProvider.notifier)
                      .setMonth(s.month),
                ),
                if (s != visibleMonths.last) const SizedBox(height: 12),
              ],
              const SizedBox(height: 14),
              const Row(
                children: [
                  _CashflowLegendDot(color: NafiaColors.brand, label: 'Income'),
                  SizedBox(width: 16),
                  _CashflowLegendDot(color: NafiaColors.gold, label: 'Expenses'),
                  SizedBox(width: 16),
                  _CashflowLegendDot(
                    color: NafiaColors.brandViolet,
                    label: 'Sadaqah',
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  static Widget _buildCard(BuildContext context, {required Widget child}) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: context.nc.surface,
        borderRadius: BorderRadius.circular(20),
        boxShadow: NafiaShadows.card,
      ),
      child: child,
    );
  }
}

/// A single month's horizontal bar, split into segments proportional to
/// income, expenses, and sadaqah relative to each other for that month.
/// Tapping a segment pops up a tooltip with its amount and share of the
/// month's total; tapping the month label jumps the rest of the tab
/// (breakdown, snapshot) to that month.
class _CashflowMonthRow extends StatelessWidget {
  final String monthLabel;
  final MonthlySummary summary;
  final bool isSelected;
  final VoidCallback onSelectMonth;

  /// The reporting currency. `/insights/cashflow` returns a bare array, so it
  /// carries no currency of its own — but every figure in it is already converted
  /// into this one server-side.
  final String? currency;

  const _CashflowMonthRow({
    required this.monthLabel,
    required this.summary,
    required this.isSelected,
    required this.onSelectMonth,
    required this.currency,
  });

  static const _kMinSegmentFlex = 20;
  static const _kFlexScale = 1000;

  @override
  Widget build(BuildContext context) {
    final income = summary.totalIncome.abs();
    final expenses = summary.totalExpenses.abs();
    final sadaqah = summary.totalSadaqah.abs();
    final total = income + expenses + sadaqah;

    final segments = <_CashflowSegment>[
      if (income > 0)
        _CashflowSegment(NafiaColors.brand, 'Income', income),
      if (expenses > 0)
        _CashflowSegment(NafiaColors.gold, 'Expenses', expenses),
      if (sadaqah > 0)
        _CashflowSegment(NafiaColors.brandViolet, 'Sadaqah', sadaqah),
    ];

    return Stack(
      // The highlight is painted in a Positioned that overflows the row's
      // own bounds (via clipBehavior: none) so it gets breathing room around
      // the label and bar without the row itself growing — the Column's
      // inter-row spacing is unaffected since Stack sizes to the Padding
      // child, not the overflowing Positioned.
      clipBehavior: Clip.none,
      children: [
        if (isSelected)
          Positioned(
            left: -12,
            right: -12,
            top: -4,
            bottom: -4,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: NafiaColors.brand.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: [
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onSelectMonth,
                child: SizedBox(
                  width: 32,
                  child: Text(
                    monthLabel,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: isSelected
                          ? NafiaColors.brand
                          : context.nc.textMuted,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: SizedBox(
                    height: 18,
                    child: total <= 0
                        ? Container(color: context.nc.muted)
                        : Row(
                            children: [
                              for (final seg in segments)
                                Expanded(
                                  flex: (seg.amount / total * _kFlexScale)
                                      .round()
                                      .clamp(_kMinSegmentFlex, _kFlexScale),
                                  child: Tooltip(
                                    triggerMode: TooltipTriggerMode.tap,
                                    message: '${seg.label} · '
                                        '${summary.incomplete ? '—' : _amountLabel(seg.amount, currency)} · '
                                        '${(seg.amount / total * 100).round()}%',
                                    textStyle: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                    ),
                                    decoration: BoxDecoration(
                                      // Same fixed dark scrim as the pie
                                      // callout bubble — context.nc.textPrimary
                                      // inverts to near-white in dark mode and
                                      // would hide this tooltip's hardcoded
                                      // white text.
                                      color: NafiaColors.textPrimary
                                          .withValues(alpha: 0.92),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 6,
                                    ),
                                    child: Container(color: seg.color),
                                  ),
                                ),
                            ],
                          ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// Cashflow is a bare array server-side, so it carries no currency of its own —
  /// but every figure in it is already converted into the reporting currency, which
  /// is what [primaryCurrency] is. Passing null here rendered dollars for everyone.
  static String _amountLabel(double v, String? primaryCurrency) =>
      formatAmount(v, primaryCurrency, decimalDigits: 0);
}

class _CashflowSegment {
  final Color color;
  final String label;
  final double amount;

  const _CashflowSegment(this.color, this.label, this.amount);
}

class _CashflowLegendDot extends StatelessWidget {
  final Color color;
  final String label;

  const _CashflowLegendDot({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            color: context.nc.textMuted,
          ),
        ),
      ],
    );
  }
}
