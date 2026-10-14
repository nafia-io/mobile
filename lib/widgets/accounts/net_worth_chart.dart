import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../config/theme.dart';
import '../../models/bank_connection.dart';
import '../../models/net_worth_history.dart';
import '../../providers/net_worth_history_provider.dart';
import '../../utils/currency_format.dart';
import '../chart_skeleton.dart';
import '../chart_tooltip.dart';
import '../glass_card.dart';
import '../info_sheet.dart';
import 'about_chart_sheet.dart';

/// The redesigned Accounts screen's net-worth chart: a range pill row
/// (1M/3M/6M/1Y/All) plus an fl_chart line, drawn fully axis-free like
/// `budget_burn_chart.dart` — an axis with min/max/date reference labels was
/// tried here first and explicitly rejected twice over: it read as
/// confusing on its own, and once trimmed down to two sparse labels, the
/// reserved space those labels needed still visibly pushed the chart's own
/// content around. Its touch tooltip matches Insights' own chart readout
/// style (`ChartTooltipStyle`) rather than Budget's
/// bordered light-card one — see the `touchTooltipData` below.
///
/// Scrubbing requires a deliberate hold (`_kScrubHoldDuration`, 250ms —
/// shorter than a standard 500ms long press, since that read as
/// noticeably slower than it sounds for this specific gesture) before a
/// drag moves the crosshair, because this chart sits inside the Wallet
/// screen's own swipeable Transactions/Accounts `PageView` and a plain
/// horizontal swipe needs to page that instead. fl_chart's own touch
/// pipeline is disabled entirely — `lineTouchData` carries no
/// `touchCallback`, so `RenderBaseChart.handleEvent` never registers its
/// Pan/Tap/LongPress recognizers at all (see fl_chart's own
/// `render_base_chart.dart`) — and replaced with a single
/// `LongPressGestureRecognizer` of our own, built by hand via
/// `RawGestureDetector` rather than `GestureDetector`'s `onLongPress*`
/// callbacks specifically so the hold duration can be shorter than that
/// widget's hardcoded 500ms default. That recognizer self-rejects the
/// instant a touch moves past the touch slop before its own timer fires, so
/// a quick swipe never even contests the gesture arena against the ancestor
/// `PageView` — it loses immediately and the tab pages as normal; only a
/// touch held still for the configured duration survives to claim the drag.
/// An earlier attempt at the same tab-swipe conflict instead wrapped the chart
/// in a no-op `GestureDetector(onHorizontalDragStart: ...)`, which fought
/// fl_chart's *own* real `PanGestureRecognizer` for every touch and forced
/// scrubbing down to fl_chart's own long-press fallback regardless of what
/// the user intended — a real, reported regression. This is the same
/// "long-press first" shape built on purpose, as one recognizer we own
/// outright, rather than as the side effect of two recognizers from two
/// different owners colliding.
///
/// A selection persists once the finger lifts, so the reading stays up to
/// actually read, and is cleared only by something that would make it
/// stale: switching the range pill, or a `TapRegion` around the whole card
/// that fires the moment a tap lands anywhere else on screen — it needs no
/// gesture-arena participation of its own to see that happen.
///
/// The portion of the series still reconstructed from transaction deltas
/// renders dashed; once a point is backed by a real snapshot the line turns
/// solid. This is **not** a one-time gap that fades away as the feature
/// ages — every account only ever gets its first real snapshot the day it's
/// linked (see `NetWorthHistoryCalculator` server-side), so an account
/// linked five years from now still starts with a fully-dashed history the
/// same as one linked today. The flag is monotonic (once real data exists
/// for a day, every later day is real too), so the series splits into at
/// most two contiguous segments — never an alternating dashed/solid
/// pattern.
/// Which of the card's two pictures is showing.
enum NetWorthChartView {
  /// The net worth line: what you have minus what you owe.
  netWorth,

  /// Both sides of it, so you can see which one is moving.
  assetsAndDebt,
}

class NetWorthChartSection extends ConsumerStatefulWidget {
  /// Whether the caller holds at least one live account whose currency
  /// differs from the reporting currency — the only case FX conversion (and
  /// so the "today's rate" disclosure below) is actually in play. Computed
  /// by the caller ([AccountsTab] already has the full account list in
  /// scope) rather than watched again in here.
  final bool hasForeignCurrencyAccounts;

  /// When given, this is the Accounts screen's hero card: the headline figure
  /// (read off the same connections response as the four parts under it, so it
  /// can never disagree with them), how far it has moved over the range, a
  /// switch to the second view, and the range pills under the chart. Null is
  /// the bare trend card (title, range pills, chart) the widget started as.
  final ConnectionsSummary? summary;

  const NetWorthChartSection({
    super.key,
    this.hasForeignCurrencyAccounts = false,
    this.summary,
  });

  @override
  ConsumerState<NetWorthChartSection> createState() =>
      _NetWorthChartSectionState();
}

class _NetWorthChartSectionState extends ConsumerState<NetWorthChartSection> {
  NetWorthRange _range = NetWorthRange.threeMonths;
  NetWorthChartView _view = NetWorthChartView.netWorth;

  /// Owned here (not by [_Chart]) so it survives a range switch and a
  /// `TapRegion` elsewhere on this same card can reach into it — see the
  /// class doc above for why a selection needs more than one way to clear.
  final ValueNotifier<int?> _selection = ValueNotifier(null);

  @override
  void dispose() {
    _selection.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final historyAsync = ref.watch(netWorthHistoryProvider(_range));
    // Read straight off the same AsyncValue the chart itself renders from
    // (Riverpod 3's `.value` is already the nullable accessor — simply
    // empty while loading/erroring) rather than waiting on _Chart to report
    // it back up — the header needs to know this before _Chart even
    // builds, to decide whether its one info icon appears at all.
    final points = historyAsync.value?.points ?? const [];
    final hasEstimatedPrefix = points.indexWhere((p) => !p.estimated) > 0;
    final summary = widget.summary;
    final hero = summary != null;
    final showInfoIcon =
        hero || widget.hasForeignCurrencyAccounts || hasEstimatedPrefix;

    final chart = historyAsync.when(
      loading: () => const ChartSkeleton(),
      error: (_, __) => SizedBox(
        height: 140,
        child: Center(
          child: Text(
            'Couldn\'t load the chart.',
            style: TextStyle(fontSize: 12, color: context.nc.textMuted),
          ),
        ),
      ),
      data: (history) => _Chart(
        history: history,
        selection: _selection,
        view: _view,
        // Switching the view is a change of picture, so a fresh chart (and
        // its fresh draw-in) rather than a morph between two different sets
        // of lines.
        key: ValueKey(_view),
      ),
    );

    void changeRange(NetWorthRange r) => setState(() {
      _range = r;
      // A stale selection from the old range would otherwise keep showing —
      // same index, different date/value.
      _selection.value = null;
    });

    if (!hero) {
      return TapRegion(
        onTapOutside: (_) => _selection.value = null,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
          decoration: glassSurfaceDecoration(context, radius: 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'NET WORTH TREND',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.0,
                        color: context.nc.textMuted,
                      ),
                    ),
                  ),
                  if (showInfoIcon) ...[
                    const SizedBox(width: 4),
                    _ChartInfoIcon(
                      showEstimated: hasEstimatedPrefix,
                      showFx: widget.hasForeignCurrencyAccounts,
                    ),
                  ],
                  const SizedBox(width: 8),
                  _RangeSelector(selected: _range, onChanged: changeRange),
                ],
              ),
              const SizedBox(height: 12),
              chart,
            ],
          ),
        ),
      );
    }

    final currency = summary.currency;
    final change = historyAsync.value?.change;
    final have = summary.bankAccounts + summary.manualAssets +
        (summary.amanah > 0 ? summary.amanah : 0);
    final owe = summary.liabilities + (summary.amanah < 0 ? -summary.amanah : 0);

    return TapRegion(
      onTapOutside: (_) => _selection.value = null,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
        decoration: glassSurfaceDecoration(context, radius: 22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    _view == NetWorthChartView.netWorth
                        ? 'NET WORTH'
                        : 'WHAT YOU HAVE VS WHAT YOU OWE',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.0,
                      color: context.nc.textMuted,
                    ),
                  ),
                ),
                if (showInfoIcon)
                  _ChartInfoIcon(
                    showEstimated: hasEstimatedPrefix,
                    showFx: widget.hasForeignCurrencyAccounts,
                    aboutSheet: true,
                    size: 18,
                  ),
              ],
            ),
            const SizedBox(height: 8),
            // The headline (or, on the second view, the two sides it is made
            // of) swaps in place — a fixed-height slot, so the chart under it
            // never moves when the view does.
            SizedBox(
              height: 76,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                layoutBuilder: (current, previous) => Stack(
                  alignment: Alignment.topLeft,
                  children: [...previous, if (current != null) current],
                ),
                child: _view == NetWorthChartView.netWorth
                    ? _Headline(
                        key: const ValueKey('headline'),
                        summary: summary,
                        change: change,
                        range: _range,
                      )
                    : _HaveOweLegend(
                        key: const ValueKey('legend'),
                        have: have,
                        owe: owe,
                        currency: currency,
                        incomplete: summary.incomplete,
                      ),
              ),
            ),
            const SizedBox(height: 14),
            _ViewSwitch(
              selected: _view,
              onChanged: (v) => setState(() {
                _view = v;
                _selection.value = null;
              }),
            ),
            const SizedBox(height: 14),
            chart,
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerLeft,
              child: _RangeSelector(selected: _range, onChanged: changeRange),
            ),
          ],
        ),
      ),
    );
  }
}

/// The headline figure and, under it, how far it has moved over the range.
class _Headline extends StatelessWidget {
  final ConnectionsSummary summary;
  final double? change;
  final NetWorthRange range;
  const _Headline({
    super.key,
    required this.summary,
    required this.change,
    required this.range,
  });

  /// "…than 3 months ago" — what the change is measured against.
  static String _since(NetWorthRange r) => switch (r) {
    NetWorthRange.oneMonth => 'than a month ago',
    NetWorthRange.threeMonths => 'than 3 months ago',
    NetWorthRange.sixMonths => 'than 6 months ago',
    NetWorthRange.oneYear => 'than a year ago',
    NetWorthRange.all => 'since you started',
  };

  @override
  Widget build(BuildContext context) {
    final currency = summary.currency;
    final delta = change;
    final showDelta = delta != null && !summary.incomplete;
    final up = (delta ?? 0) > 0;
    final flat = (delta ?? 0).abs() < 0.005;
    final tone = flat
        ? context.nc.textMuted
        : (up ? context.nc.positive : context.nc.negative);
    final surface = flat
        ? context.nc.muted
        : (up ? context.nc.positiveSurface : context.nc.negativeSurface);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          summary.incomplete ? '—' : formatAmount(summary.netWorth, currency),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: NafiaNumberText.style(
            fontSize: 30,
            letterSpacing: -0.6,
            color: context.nc.textPrimary,
          ),
        ),
        const SizedBox(height: 8),
        if (showDelta)
          Container(
            padding: const EdgeInsets.fromLTRB(8, 4, 10, 4),
            decoration: BoxDecoration(
              color: surface,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  flat
                      ? Icons.remove_rounded
                      : (up
                            ? Icons.arrow_upward_rounded
                            : Icons.arrow_downward_rounded),
                  size: 13,
                  color: tone,
                ),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    flat
                        ? 'No change ${_since(range)}'
                        : '${formatAmount(delta.abs(), currency)} '
                              '${up ? 'more' : 'less'} ${_since(range)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: tone,
                    ),
                  ),
                ),
              ],
            ),
          )
        else
          const SizedBox(height: 22),
      ],
    );
  }
}

/// The second view's header: the two sides of the headline, side by side.
class _HaveOweLegend extends StatelessWidget {
  final double have;
  final double owe;
  final String currency;
  final bool incomplete;
  const _HaveOweLegend({
    super.key,
    required this.have,
    required this.owe,
    required this.currency,
    required this.incomplete,
  });

  @override
  Widget build(BuildContext context) {
    Widget side(String label, double value, Color color) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                  color: context.nc.textSecondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              incomplete ? '—' : formatAmount(value, currency),
              maxLines: 1,
              style: NafiaNumberText.style(
                fontSize: 22,
                letterSpacing: -0.4,
                color: context.nc.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        side('You have', have, context.nc.positive),
        const SizedBox(width: 16),
        side('You owe', owe, context.nc.negative),
      ],
    );
  }
}

/// Two pills — the view the card is showing, and the other one.
class _ViewSwitch extends StatelessWidget {
  final NetWorthChartView selected;
  final ValueChanged<NetWorthChartView> onChanged;
  const _ViewSwitch({required this.selected, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    Widget pill(NetWorthChartView v, String label) {
      final on = v == selected;
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          if (!on) onChanged(v);
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          height: 34,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: on ? NafiaColors.brand.withValues(alpha: 0.10) : null,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: on
                  ? NafiaColors.brand.withValues(alpha: 0.20)
                  : context.nc.border,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: on ? NafiaColors.brand : context.nc.textSecondary,
            ),
          ),
        ),
      );
    }

    return Row(
      children: [
        pill(NetWorthChartView.netWorth, 'Net worth'),
        const SizedBox(width: 6),
        pill(NetWorthChartView.assetsAndDebt, 'Assets & debt'),
      ],
    );
  }
}

/// A tab-bar-style segmented control: one indicator slides from the old
/// selection to the new one (`AnimatedAlign`, the same shared 260ms/
/// easeOutCubic motion `_SegmentedPill` in `rule_editor_screen.dart` uses
/// for its own sliding-indicator selects — a separate copy of that visual
/// language rather than shared code, since that one is private to its own
/// file). Replaced an earlier version where every pill faded its own
/// background in and out independently, which read as a set of buttons
/// reacting rather than as one control switching position — the "feels
/// like switching tabs" this exists for is specifically the shared,
/// continuous indicator, not just an animated color.
class _RangeSelector extends StatelessWidget {
  final NetWorthRange selected;
  final ValueChanged<NetWorthRange> onChanged;
  const _RangeSelector({required this.selected, required this.onChanged});

  static const _segmentWidth = 30.0;
  static const _motion = Duration(milliseconds: 260);

  @override
  Widget build(BuildContext context) {
    final segments = NetWorthRange.values;
    final selectedIndex = segments.indexOf(selected);

    return Container(
      width: _segmentWidth * segments.length,
      height: 26,
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: context.nc.muted,
        borderRadius: BorderRadius.circular(9),
      ),
      child: Stack(
        children: [
          AnimatedAlign(
            duration: _motion,
            curve: Curves.easeOutCubic,
            alignment: Alignment(
              segments.length == 1
                  ? 0
                  : (selectedIndex / (segments.length - 1)) * 2 - 1,
              0,
            ),
            child: FractionallySizedBox(
              widthFactor: 1 / segments.length,
              heightFactor: 1,
              // The inset is what actually reads as "padding between them" —
              // without it the indicator is exactly as wide as its slot, so
              // two adjacent slots' indicators would touch edge-to-edge and
              // the whole row reads as one continuous bar rather than a
              // pill moving between separate segments.
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: NafiaColors.brand,
                    borderRadius: BorderRadius.circular(7),
                  ),
                ),
              ),
            ),
          ),
          Row(
            children: [
              for (final r in segments)
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => onChanged(r),
                    child: Center(
                      child: AnimatedDefaultTextStyle(
                        duration: _motion,
                        curve: Curves.easeOutCubic,
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.visible,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: r == selected
                              ? Colors.white
                              : context.nc.textMuted,
                        ),
                        child: Text(r.label),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Shorter than [LongPressGestureRecognizer]'s own 500ms default —
/// `GestureDetector`'s `onLongPress*` callbacks always use that default with
/// no way to override it, which is why the chart below builds its own
/// recognizer via `RawGestureDetector` instead. 500ms measured as
/// noticeably slower than it sounds on this specific gesture (reported
/// directly), so this is a deliberately quicker hold than the OS-standard
/// long-press elsewhere in the app.
const _kScrubHoldDuration = Duration(milliseconds: 250);

/// The chart itself: an fl_chart line, a hold-to-scrub crosshair, and the
/// "estimated" legend when part of the series is still reconstructed. Owns
/// no selection state of its own — see [NetWorthChartSection]'s class doc
/// for why a shared, externally-owned [ValueNotifier] and a single
/// long-press recognizer replace fl_chart's own touch pipeline entirely.
/// One line of the chart: what it draws and what it is called in the readout.
class _ChartLine {
  final Color color;
  final double Function(NetWorthPoint) value;
  final String name;
  const _ChartLine(this.color, this.value, this.name);
}

class _Chart extends StatelessWidget {
  final NetWorthHistory history;
  final ValueNotifier<int?> selection;

  /// Which picture: the net worth line, or what you have and what you owe as
  /// two lines. Both read the same history points, so nothing is fetched twice.
  final NetWorthChartView view;
  const _Chart({
    super.key,
    required this.history,
    required this.selection,
    this.view = NetWorthChartView.netWorth,
  });

  /// Maps a horizontal touch position to the nearest point index. Valid
  /// only once the axis is genuinely gone (see the class doc on
  /// [NetWorthChartSection]) — with no reserved title space on either edge,
  /// the chart's plotted area spans this box's full width, so a plain
  /// fraction-of-width is exact rather than an approximation.
  static int _indexForDx(double dx, double width, int pointCount) {
    if (width <= 0 || pointCount < 2) return 0;
    final fraction = (dx / width).clamp(0.0, 1.0);
    return (fraction * (pointCount - 1)).round().clamp(0, pointCount - 1);
  }

  @override
  Widget build(BuildContext context) {
    final points = history.points;
    if (points.length < 2) {
      return SizedBox(
        height: 140,
        child: Center(
          child: Text(
            'Not enough history yet.',
            style: TextStyle(fontSize: 12, color: context.nc.textMuted),
          ),
        ),
      );
    }

    // The estimated flag is monotonic (see the class doc) — find where the
    // series turns from reconstructed to real, if at all.
    final splitIndex = points.indexWhere((p) => !p.estimated);
    final hasEstimatedPrefix = splitIndex > 0;
    final hasRealSuffix = splitIndex != -1;

    final lines = view == NetWorthChartView.netWorth
        ? [_ChartLine(NafiaColors.brand, (p) => p.netWorth, 'Net worth')]
        : [
            _ChartLine(context.nc.positive, (p) => p.have, 'You have'),
            _ChartLine(context.nc.negative, (p) => p.owe, 'You owe'),
          ];

    final all = [
      for (final l in lines) for (final p in points) l.value(p),
    ];
    final minV = all.reduce((a, b) => a < b ? a : b);
    final maxV = all.reduce((a, b) => a > b ? a : b);
    final pad = (maxV - minV).abs() * 0.15;
    // The two-sided view is anchored at zero: its whole point is the gap
    // between the lines, and a floating baseline would make that gap lie.
    final rangeMinY = view == NetWorthChartView.assetsAndDebt
        ? (minV < 0 ? minV - pad : 0.0)
        : minV - (pad == 0 ? 1.0 : pad);
    final rangeMaxY = maxV + (pad == 0 ? 1.0 : pad);

    final currFmt = currencyFormatFor(history.currency, decimalDigits: 0);
    final dateFmt = _dateFormatFor(history.granularity);

    return ValueListenableBuilder<int?>(
      valueListenable: selection,
      builder: (context, rawSelectedIndex, _) {
        // A defensive clamp, not a mutation: the notifier is owned by the
        // parent and can in principle outlive the series it was set
        // against (e.g. the same range reloading with a shorter window) —
        // this only affects what's drawn this frame, never the stored value.
        final selectedIndex =
            (rawSelectedIndex != null && rawSelectedIndex < points.length)
            ? rawSelectedIndex
            : null;

        // `showingIndicators` (the touched-point crosshair — see below) is
        // relative to *this bar's own* spots list, not the global point
        // index, since a bar only ever holds a sublist. Computed per bar so
        // whichever segment the touch actually falls in (dashed or solid)
        // gets it, not always the solid one.
        LineChartBarData bar(
          _ChartLine line, {
          required int fromInclusive,
          required int toInclusive,
          required bool dashed,
        }) {
          final spots = [
            for (var i = fromInclusive; i <= toInclusive; i++)
              FlSpot(i.toDouble(), line.value(points[i])),
          ];
          return LineChartBarData(
            spots: spots,
            isCurved: false,
            color: line.color,
            barWidth: 2.5,
            dashArray: dashed ? const [5, 4] : null,
            dotData: const FlDotData(show: false),
            showingIndicators:
                (selectedIndex != null &&
                    selectedIndex >= fromInclusive &&
                    selectedIndex <= toInclusive)
                ? [selectedIndex - fromInclusive]
                : const [],
            belowBarData: dashed
                ? BarAreaData(show: false)
                : BarAreaData(
                    show: true,
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        line.color.withValues(alpha: 0.12),
                        line.color.withValues(alpha: 0.0),
                      ],
                    ),
                  ),
          );
        }

        // Each line is one or two bars (dashed prefix, solid rest); the solid
        // one is the last of its line's, and the touch readout reads from it.
        final bars = <LineChartBarData>[];
        final solidIndexOfLine = <int>[];
        for (final line in lines) {
          if (hasEstimatedPrefix) {
            bars.add(
              bar(
                line,
                fromInclusive: 0,
                toInclusive: hasRealSuffix ? splitIndex : points.length - 1,
                dashed: true,
              ),
            );
          }
          if (hasRealSuffix) {
            bars.add(
              bar(
                line,
                fromInclusive: splitIndex,
                toInclusive: points.length - 1,
                dashed: false,
              ),
            );
          } else if (!hasEstimatedPrefix) {
            // Every point is real (no reconstruction needed at all).
            bars.add(
              bar(
                line,
                fromInclusive: 0,
                toInclusive: points.length - 1,
                dashed: false,
              ),
            );
          }
          solidIndexOfLine.add(bars.length - 1);
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              height: 140,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final width = constraints.maxWidth;
                  void select(Offset localPosition) {
                    selection.value = _indexForDx(
                      localPosition.dx,
                      width,
                      points.length,
                    );
                  }

                  return RawGestureDetector(
                    behavior: HitTestBehavior.opaque,
                    gestures: {
                      LongPressGestureRecognizer:
                          GestureRecognizerFactoryWithHandlers<
                            LongPressGestureRecognizer
                          >(
                            () => LongPressGestureRecognizer(
                              duration: _kScrubHoldDuration,
                            ),
                            (instance) => instance
                              ..onLongPressStart = (details) {
                                HapticFeedback.selectionClick();
                                select(details.localPosition);
                              }
                              ..onLongPressMoveUpdate = (details) =>
                                  select(details.localPosition),
                          ),
                    },
                    child: LineChart(
                      LineChartData(
                        minX: 0,
                        maxX: (points.length - 1).toDouble(),
                        minY: rangeMinY,
                        maxY: rangeMaxY,
                        // Fully axis-free, matching `budget_burn_chart.dart` —
                        // see the class doc on NetWorthChartSection for why
                        // the reference-labels version of this was dropped.
                        gridData: const FlGridData(show: false),
                        titlesData: const FlTitlesData(show: false),
                        borderData: FlBorderData(show: false),
                        showingTooltipIndicators: selectedIndex == null
                            ? []
                            : [
                                ShowingTooltipIndicators([
                                  for (var l = 0; l < lines.length; l++)
                                    LineBarSpot(
                                      bars[solidIndexOfLine[l]],
                                      solidIndexOfLine[l],
                                      FlSpot(
                                        selectedIndex.toDouble(),
                                        lines[l].value(points[selectedIndex]),
                                      ),
                                    ),
                                ]),
                              ],
                        lineTouchData: LineTouchData(
                          // fl_chart's own touch pipeline is off — no
                          // `touchCallback` means `RenderBaseChart` never
                          // registers a recognizer of its own (see the class
                          // doc above), so `enabled: false` here is a
                          // statement of intent as much as a setting.
                          // `getTouchedSpotIndicator`/`touchTooltipData`
                          // below are pure rendering directives driven by
                          // `showingIndicators`/`showingTooltipIndicators`
                          // and fire regardless of this flag.
                          enabled: false,
                          // The crosshair: a muted vertical guide down to
                          // the x-axis plus a dot on each line at the touched
                          // point — so scrubbing always shows exactly where
                          // on the chart the reading came from.
                          getTouchedSpotIndicator: (barData, indicators) =>
                              indicators.map((_) {
                                return TouchedSpotIndicatorData(
                                  FlLine(
                                    color: context.nc.border,
                                    strokeWidth: 1,
                                    dashArray: const [4, 4],
                                  ),
                                  FlDotData(
                                    show: true,
                                    getDotPainter:
                                        (spot, percent, bar, index) =>
                                            FlDotCirclePainter(
                                              radius: 4,
                                              color:
                                                  barData.color ??
                                                  NafiaColors.brand,
                                              strokeWidth: 2,
                                              strokeColor: context.nc.surface,
                                            ),
                                  ),
                                );
                              }).toList(),
                          // The shared dark-scrim readout (`ChartTooltipStyle`)
                          // — a fixed dark fill and white text, never
                          // theme-adaptive. One app, one "tooltip" look.
                          touchTooltipData: LineTouchTooltipData(
                            fitInsideHorizontally: true,
                            fitInsideVertically: true,
                            getTooltipColor: (_) => ChartTooltipStyle.scrim,
                            tooltipBorder: BorderSide.none,
                            tooltipRoundedRadius: ChartTooltipStyle.radius,
                            getTooltipItems: (spots) {
                              // One readout for the whole touch: the date and
                              // every line's figure, on the first spot; the
                              // rest say nothing (two bubbles would overlap).
                              return [
                                for (var k = 0; k < spots.length; k++)
                                  if (k > 0)
                                    null
                                  else
                                    () {
                                      final i = spots[k].x.round().clamp(
                                        0,
                                        points.length - 1,
                                      );
                                      final point = points[i];
                                      TextStyle figure() => GoogleFonts.dmMono(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: Colors.white,
                                      );
                                      return LineTooltipItem(
                                        '${dateFmt(point.date)}\n',
                                        GoogleFonts.dmMono(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w500,
                                          color: Colors.white70,
                                        ),
                                        children: [
                                          for (var l = 0; l < lines.length; l++)
                                            TextSpan(
                                              text:
                                                  '${lines.length > 1 ? '${lines[l].name} ' : ''}'
                                                  '${point.incomplete ? '—' : currFmt.format(lines[l].value(point))}'
                                                  '${l < lines.length - 1 ? '\n' : ''}',
                                              style: figure(),
                                            ),
                                        ],
                                      );
                                    }(),
                              ];
                            },
                          ),
                        ),
                        lineBarsData: bars,
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }
}

const _kEstimatedTitle = 'Why part of this line is dashed';
const _kEstimatedMessage =
    'We only know an account\'s exact daily balance from the day it\'s '
    'connected onward — true for every account, not just older ones. '
    'Earlier days are rebuilt by working backward from today\'s balance '
    'using its transaction history.\n\n'
    'It\'s an estimate: a few transactions from that far back might be '
    'missing, and some changes — fees, interest, holds — don\'t always '
    'leave one. Each day\'s real balance we fetch locks that day in for '
    'good.';

const _kFxTitle = 'About this conversion';
const _kFxMessage =
    "Every point here converts at today's exchange rate, not the rate that "
    'applied on that day. Each account still shows its own exact native '
    "balance — only this converted total looks back at today's rate.";

/// The chart's one info icon, covering both of its disclosures — why part
/// of the line is dashed, and (only for a caller holding a foreign-currency
/// account) that every point converts at today's rate. These used to be two
/// separate affordances: this icon on its own (FX only, so most users never
/// saw it) plus a whole second row with its own icon and caption sitting
/// below the chart just to explain the dashed segment, which was on screen
/// for nearly every user, every time — reported as one disclosure too many
/// once the axis was already gone. One icon that adapts its sheet to
/// whichever condition(s) actually apply says the same thing with one
/// affordance instead of two.
///
/// A fixed-size `Icon` rather than a full row, so its presence never
/// disturbs the range-pill row's own layout beyond the small, constant gap
/// reserved for it. Tapping it opens [showInfoSheet] — a bottom sheet
/// rather than a `Tooltip` bubble, which dismisses on the next stray touch
/// and can't hold more than a single short line comfortably.
class _ChartInfoIcon extends StatelessWidget {
  final bool showEstimated;
  final bool showFx;

  /// The hero card opens the fuller "About this chart" sheet (the two views,
  /// what is included); the bare trend card keeps its single explanation.
  final bool aboutSheet;
  final double size;
  const _ChartInfoIcon({
    required this.showEstimated,
    required this.showFx,
    this.aboutSheet = false,
    this.size = 14,
  });

  @override
  Widget build(BuildContext context) {
    final title = switch ((showEstimated, showFx)) {
      (true, true) => 'About this chart',
      (true, false) => _kEstimatedTitle,
      (false, true) => _kFxTitle,
      (false, false) => '', // Unreachable — the icon isn't shown at all.
    };
    final message = [
      if (showEstimated) _kEstimatedMessage,
      if (showFx) _kFxMessage,
    ].join('\n\n');

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => aboutSheet
          ? showAboutChartSheet(
              context,
              showEstimated: showEstimated,
              showFx: showFx,
            )
          : showInfoSheet(context, title: title, message: message),
      child: Padding(
        // A 14–18px glyph is far under a thumb: pad the tap target out.
        padding: const EdgeInsets.all(6),
        child: Icon(
          Icons.info_outline_rounded,
          size: size,
          color: context.nc.textMuted,
        ),
      ),
    );
  }
}

String Function(DateTime) _dateFormatFor(String granularity) {
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  return (d) => granularity == 'MONTHLY'
      ? '${months[d.month - 1]} ${d.year}'
      : '${months[d.month - 1]} ${d.day}';
}
