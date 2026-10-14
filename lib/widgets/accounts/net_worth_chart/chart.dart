part of '../net_worth_chart.dart';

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
