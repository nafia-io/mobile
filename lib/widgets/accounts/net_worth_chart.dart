import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../config/theme.dart';
import '../../models/net_worth_history.dart';
import '../../providers/net_worth_history_provider.dart';
import '../../utils/currency_format.dart';
import '../glass_card.dart';
import '../skeleton_text.dart';

/// The redesigned Accounts screen's net-worth chart: a range pill row
/// (1M/3M/6M/1Y/All) plus an fl_chart line, drawn fully axis-free like
/// `budget_burn_chart.dart` — an axis with min/max/date reference labels was
/// tried here first and explicitly rejected twice over: it read as
/// confusing on its own, and once trimmed down to two sparse labels, the
/// reserved space those labels needed still visibly pushed the chart's own
/// content around. Its touch tooltip matches Insights' own chart readout
/// style (`_PieCalloutBubble` in `snapshots_tab.dart`) rather than Budget's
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
class NetWorthChartSection extends ConsumerStatefulWidget {
  /// Whether the caller holds at least one live account whose currency
  /// differs from the reporting currency — the only case FX conversion (and
  /// so the "today's rate" disclosure below) is actually in play. Computed
  /// by the caller ([AccountsTab] already has the full account list in
  /// scope) rather than watched again in here.
  final bool hasForeignCurrencyAccounts;

  const NetWorthChartSection({
    super.key,
    this.hasForeignCurrencyAccounts = false,
  });

  @override
  ConsumerState<NetWorthChartSection> createState() =>
      _NetWorthChartSectionState();
}

class _NetWorthChartSectionState extends ConsumerState<NetWorthChartSection> {
  NetWorthRange _range = NetWorthRange.threeMonths;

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
    final showInfoIcon =
        widget.hasForeignCurrencyAccounts || hasEstimatedPrefix;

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
                _RangeSelector(
                  selected: _range,
                  onChanged: (r) => setState(() {
                    _range = r;
                    // A stale selection from the old range would otherwise
                    // keep showing — same index, different date/value.
                    _selection.value = null;
                  }),
                ),
              ],
            ),
            const SizedBox(height: 12),
            historyAsync.when(
              loading: () => const _ChartSkeleton(),
              error: (_, __) => SizedBox(
                height: 140,
                child: Center(
                  child: Text(
                    'Couldn\'t load the chart.',
                    style: TextStyle(fontSize: 12, color: context.nc.textMuted),
                  ),
                ),
              ),
              data: (history) =>
                  _Chart(history: history, selection: _selection),
            ),
          ],
        ),
      ),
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
class _Chart extends StatelessWidget {
  final NetWorthHistory history;
  final ValueNotifier<int?> selection;
  const _Chart({required this.history, required this.selection});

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

    final spots = [
      for (var i = 0; i < points.length; i++)
        FlSpot(i.toDouble(), points[i].netWorth),
    ];
    const lineColor = NafiaColors.brand;

    final values = points.map((p) => p.netWorth).toList();
    final minY = values.reduce((a, b) => a < b ? a : b);
    final maxY = values.reduce((a, b) => a > b ? a : b);
    final pad = (maxY - minY).abs() * 0.15;
    final rangeMinY = minY - (pad == 0 ? 1.0 : pad);
    final rangeMaxY = maxY + (pad == 0 ? 1.0 : pad);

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
        LineChartBarData bar({
          required int fromInclusive,
          required int toInclusive,
          required bool dashed,
        }) => LineChartBarData(
          spots: spots.sublist(fromInclusive, toInclusive + 1),
          isCurved: false,
          color: lineColor,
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
                      lineColor.withValues(alpha: 0.12),
                      lineColor.withValues(alpha: 0.0),
                    ],
                  ),
                ),
        );

        final bars = <LineChartBarData>[
          if (hasEstimatedPrefix)
            bar(
              fromInclusive: 0,
              toInclusive: hasRealSuffix ? splitIndex : points.length - 1,
              dashed: true,
            ),
          if (hasRealSuffix)
            bar(
              fromInclusive: splitIndex,
              toInclusive: points.length - 1,
              dashed: false,
            )
          else if (!hasEstimatedPrefix)
            // Every point is real (no reconstruction needed at all).
            bar(
              fromInclusive: 0,
              toInclusive: points.length - 1,
              dashed: false,
            ),
        ];
        // The solid segment is always last in `bars` (or the only one) —
        // that's the one the touch tooltip reads from.
        final solidBarIndex = bars.length - 1;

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
                                  LineBarSpot(
                                    bars[solidBarIndex],
                                    solidBarIndex,
                                    spots[selectedIndex],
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
                          // the x-axis (fl_chart's own default touch-line
                          // start is the chart's bottom edge) plus a
                          // brand-colored dot right on the line at the
                          // touched point — so scrubbing always shows
                          // exactly where on the chart the reading came
                          // from, not just a floating number.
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
                                              color: NafiaColors.brand,
                                              strokeWidth: 2,
                                              strokeColor: context.nc.surface,
                                            ),
                                  ),
                                );
                              }).toList(),
                          // Matches the dark-scrim callout Insights already
                          // uses for its own chart readout
                          // (`_PieCalloutBubble` in snapshots_tab.dart) — a
                          // fixed dark fill and white text, never
                          // theme-adaptive, rather than the bordered
                          // light-card tooltip style Budget's own charts
                          // use. One app, one "tooltip" look.
                          touchTooltipData: LineTouchTooltipData(
                            getTooltipColor: (_) =>
                                NafiaColors.textPrimary.withValues(alpha: 0.92),
                            tooltipBorder: BorderSide.none,
                            tooltipRoundedRadius: 8,
                            getTooltipItems: (spots) => spots.map((spot) {
                              final i = spot.x.round().clamp(
                                0,
                                points.length - 1,
                              );
                              final point = points[i];
                              return LineTooltipItem(
                                '${dateFmt(point.date)}\n',
                                GoogleFonts.dmMono(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w500,
                                  color: Colors.white70,
                                ),
                                children: [
                                  TextSpan(
                                    text: point.incomplete
                                        ? '—'
                                        : currFmt.format(point.netWorth),
                                    style: GoogleFonts.dmMono(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: Colors.white,
                                    ),
                                  ),
                                ],
                              );
                            }).toList(),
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

/// Extra clearance above the screen's own top safe-area inset when capping
/// [_showChartInfoSheet]'s height — without it, a sheet tall enough to need
/// the cap would sit flush against the status bar/notch on a device with a
/// small inset, rather than leaving it any breathing room.
const _kSheetTopClearance = 32.0;

/// The explanation sheet [_ChartInfoIcon] opens — the app's "popup from
/// below" convention (a bottom sheet) rather than a `Tooltip` bubble, which
/// is easy to dismiss by accident and cannot be scrolled or take a real
/// button.
///
/// The cap is derived from the screen's own top safe-area inset
/// (`screenHeight - topInset - _kSheetTopClearance`) rather than a flat
/// fraction of the screen: a flat 80% either wasted room on a tall phone
/// (forcing a scroll the content didn't need) or, on a short one, could in
/// principle still reach the status bar — deriving it from the actual inset
/// gives every device the same real clearance and the most height the
/// content could ever need before scrolling kicks in at all. Follows
/// `currency_change_sheet.dart`'s scrollable-sheet shape otherwise (handle
/// bar → header outside the scroll → a scrollable message → a pinned
/// footer button), not a plain `Column` sized to its natural height: the
/// combined estimated+FX explanation can still exceed even this taller cap
/// on a short device at a large text scale — a real `RenderFlex overflowed`
/// in testing, not a hypothetical one.
Future<void> _showChartInfoSheet(
  BuildContext context, {
  required String title,
  required String message,
}) {
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    backgroundColor: context.nc.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetCtx) => ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight:
            MediaQuery.sizeOf(sheetCtx).height -
            MediaQuery.paddingOf(sheetCtx).top -
            _kSheetTopClearance,
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 16),
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: sheetCtx.nc.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 24),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Text(
                title,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: sheetCtx.nc.textPrimary,
                  letterSpacing: -0.5,
                ),
              ),
            ),
            Flexible(child: _ScrollableSheetMessage(message: message)),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
              child: ElevatedButton(
                onPressed: () => Navigator.pop(sheetCtx),
                style: ElevatedButton.styleFrom(
                  backgroundColor: NafiaColors.brand,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  elevation: 0,
                ),
                child: const Text(
                  'Got it',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// [_showChartInfoSheet]'s scrollable message, with a bottom fade that
/// appears only while there's more text below the fold — the cue that was
/// missing before: a plain `ListView` gives no visible sign that swiping
/// reveals anything further, and cutting the message off mid-sentence at
/// the fold read as broken rather than as "keep scrolling." The fade fades
/// itself back out once the user actually reaches the end, so it never
/// lingers as a permanent hint past the point it's still true.
class _ScrollableSheetMessage extends StatefulWidget {
  final String message;
  const _ScrollableSheetMessage({required this.message});

  @override
  State<_ScrollableSheetMessage> createState() =>
      _ScrollableSheetMessageState();
}

class _ScrollableSheetMessageState extends State<_ScrollableSheetMessage> {
  final _controller = ScrollController();
  bool _hasMoreBelow = false;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_updateHasMoreBelow);
    // The controller has no metrics yet during this very first build — the
    // real content height (and so whether it overflows at all) is only
    // known once the ListView has actually laid out.
    WidgetsBinding.instance.addPostFrameCallback((_) => _updateHasMoreBelow());
  }

  void _updateHasMoreBelow() {
    if (!_controller.hasClients) return;
    final hasMore =
        _controller.position.maxScrollExtent - _controller.position.pixels > 4;
    if (hasMore != _hasMoreBelow) setState(() => _hasMoreBelow = hasMore);
  }

  @override
  void dispose() {
    _controller.removeListener(_updateHasMoreBelow);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        ListView(
          controller: _controller,
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 4),
          children: [
            Text(
              widget.message,
              style: TextStyle(
                fontSize: 14,
                color: context.nc.textSecondary,
                height: 1.5,
              ),
            ),
          ],
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: IgnorePointer(
            child: AnimatedOpacity(
              duration: const Duration(milliseconds: 150),
              opacity: _hasMoreBelow ? 1 : 0,
              child: Container(
                height: 24,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                    colors: [
                      context.nc.surface,
                      context.nc.surface.withValues(alpha: 0),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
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
/// reserved for it. Tapping it opens [_showChartInfoSheet] — a bottom sheet
/// rather than a `Tooltip` bubble, which dismisses on the next stray touch
/// and can't hold more than a single short line comfortably.
class _ChartInfoIcon extends StatelessWidget {
  final bool showEstimated;
  final bool showFx;
  const _ChartInfoIcon({required this.showEstimated, required this.showFx});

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
      onTap: () => _showChartInfoSheet(context, title: title, message: message),
      child: Icon(
        Icons.info_outline_rounded,
        size: 14,
        color: context.nc.textMuted,
      ),
    );
  }
}

/// The chart's first-load placeholder — same 140px height as the real
/// `LineChart` so nothing shifts when the data arrives, per the app's
/// skeletons-not-spinners convention (a bare `CircularProgressIndicator`
/// gives no sense of the shape about to appear).
///
/// Deliberately not a plain [SkeletonPulse] rectangle: a chart's own shape
/// (a line, filled below, trending somewhere) is such a recognizable silhouette
/// that a gray box in its place reads as broken rather than loading. Painted
/// directly rather than composed from widgets, and pulses on its own
/// `AnimationController` — matching [SkeletonPulse]'s own 900ms/0.35–0.75/
/// easeInOut pulse exactly, so it doesn't invent a second skeleton speed.
class _ChartSkeleton extends StatefulWidget {
  const _ChartSkeleton();

  @override
  State<_ChartSkeleton> createState() => _ChartSkeletonState();
}

class _ChartSkeletonState extends State<_ChartSkeleton>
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
    _opacity = Tween<double>(
      begin: 0.35,
      end: 0.75,
    ).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut));
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = context.nc.borderLight;
    return RepaintBoundary(
      child: SizedBox(
        width: double.infinity,
        height: 140,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: AnimatedBuilder(
            animation: _opacity,
            builder: (_, __) => Opacity(
              opacity: _opacity.value,
              // SizedBox.expand imposes tight constraints on the CustomPaint
              // below it, which is what actually gives it a size — a
              // CustomPaint with no child and no explicit `size` otherwise
              // defaults to zero, the exact bug the plain-rectangle version
              // of this skeleton just shipped with.
              child: SizedBox.expand(
                child: CustomPaint(
                  painter: _ChartSkeletonPainter(color: color),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Paints a generic upward-trending line with a gradient fill below it — the
/// same visual language [_Chart] itself uses (a stroked line over a
/// top-to-transparent fill) — over invented points that mean nothing, purely
/// to read as "a chart is coming" rather than a stand-in shape.
class _ChartSkeletonPainter extends CustomPainter {
  final Color color;
  const _ChartSkeletonPainter({required this.color});

  /// Fractional (x, y) points, y measured from the top — not real data, just
  /// a shape with enough movement to read as a chart at a glance.
  static const _points = [
    Offset(0.00, 0.72),
    Offset(0.14, 0.60),
    Offset(0.28, 0.66),
    Offset(0.42, 0.48),
    Offset(0.58, 0.55),
    Offset(0.72, 0.34),
    Offset(0.86, 0.40),
    Offset(1.00, 0.20),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final linePath = Path();
    for (var i = 0; i < _points.length; i++) {
      final p = Offset(_points[i].dx * size.width, _points[i].dy * size.height);
      if (i == 0) {
        linePath.moveTo(p.dx, p.dy);
      } else {
        linePath.lineTo(p.dx, p.dy);
      }
    }

    final fillPath = Path.from(linePath)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();

    canvas.drawPath(
      fillPath,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [color.withValues(alpha: 0.6), color.withValues(alpha: 0.0)],
        ).createShader(Rect.fromLTWH(0, 0, size.width, size.height)),
    );

    canvas.drawPath(
      linePath,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(covariant _ChartSkeletonPainter oldDelegate) =>
      oldDelegate.color != color;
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
