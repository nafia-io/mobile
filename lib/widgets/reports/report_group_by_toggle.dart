import 'package:flutter/material.dart';
import '../../config/theme.dart';
import '../../models/report_query.dart';
import '../glass_card.dart';
import '../nafia_switch.dart';

extension ReportGroupByLabel on ReportGroupBy {
  String get label => switch (this) {
    ReportGroupBy.category => 'Category',
    ReportGroupBy.merchant => 'Merchant',
  };

  IconData get icon => switch (this) {
    ReportGroupBy.category => Icons.category_rounded,
    ReportGroupBy.merchant => Icons.storefront_rounded,
  };
}

/// Each segment is a full 48dp square (the app's touch-target floor); the pill is one segment
/// wide.
const kReportGroupByToggleWidth = 48.0;
const _kSegment = 48.0;
const _kIndicatorInset = 4.0;

/// Where the toggle sits in a chart box of size [chart] — flush right, vertically centred —
/// and a breath of space around it, for the chart to keep its callout out of.
Rect reportGroupByToggleKeepClear(Size chart) {
  const gap = 8.0;
  final height = _kSegment * ReportGroupBy.values.length;
  return Rect.fromCenter(
    center: Offset(
      chart.width - kReportGroupByToggleWidth / 2,
      chart.height / 2,
    ),
    width: kReportGroupByToggleWidth + gap * 2,
    height: height + gap * 2,
  );
}

/// The "Display by" choice for the Income / Spending pies — Category or Merchant — as a
/// vertical, icon-only pill that floats beside the chart.
///
/// Both options are always visible, and the selected one sits on a brand-tinted plate that
/// slides between them, so what is chosen reads from the pill alone without a label. The
/// names live in a long-press [Tooltip] and in the semantics ("Display by Category, selected"),
/// and the legend beneath the pie re-labels itself the moment the choice changes.
class ReportGroupByToggle extends StatelessWidget {
  const ReportGroupByToggle({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final ReportGroupBy value;
  final ValueChanged<ReportGroupBy> onChanged;

  @override
  Widget build(BuildContext context) {
    final options = ReportGroupBy.values;
    final selectedIndex = options.indexOf(value);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      width: kReportGroupByToggleWidth,
      height: _kSegment * options.length,
      decoration: glassSurfaceDecoration(
        context,
        radius: kReportGroupByToggleWidth / 2,
      ),
      child: Stack(
        children: [
          AnimatedPositioned(
            duration: NafiaSwitch.duration,
            curve: Curves.easeOutCubic,
            left: _kIndicatorInset,
            right: _kIndicatorInset,
            top: selectedIndex * _kSegment + _kIndicatorInset,
            height: _kSegment - _kIndicatorInset * 2,
            child: DecoratedBox(
              key: const ValueKey('groupByIndicator'),
              decoration: BoxDecoration(
                color: NafiaColors.brand.withValues(
                  alpha: isDark ? 0.22 : 0.10,
                ),
                shape: BoxShape.circle,
              ),
            ),
          ),
          Column(
            children: [
              for (final option in options)
                _Segment(
                  option: option,
                  selected: option == value,
                  onTap: () => onChanged(option),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Segment extends StatelessWidget {
  const _Segment({
    required this.option,
    required this.selected,
    required this.onTap,
  });

  final ReportGroupBy option;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: 'Display by ${option.label}',
      excludeSemantics: true,
      child: Tooltip(
        message: option.label,
        child: GestureDetector(
          key: ValueKey('groupBy-${option.name}'),
          behavior: HitTestBehavior.opaque,
          onTap: selected ? null : onTap,
          child: SizedBox(
            width: kReportGroupByToggleWidth,
            height: _kSegment,
            child: Center(
              child: TweenAnimationBuilder<Color?>(
                duration: NafiaSwitch.duration,
                tween: ColorTween(
                  end: selected ? NafiaColors.brand : context.nc.textMuted,
                ),
                builder: (context, color, _) =>
                    Icon(option.icon, size: 20, color: color),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
