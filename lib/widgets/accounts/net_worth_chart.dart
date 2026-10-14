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

part 'net_worth_chart/chart.dart';
part 'net_worth_chart/controls.dart';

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
