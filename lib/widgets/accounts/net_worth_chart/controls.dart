part of '../net_worth_chart.dart';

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
