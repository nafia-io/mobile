import 'package:flutter/material.dart';
import '../../config/theme.dart';
import '../glass_card.dart';

/// The control row's type and spacing, in one place. Both pills in the row (the month pill,
/// which is a [ReportPill] too, and Tags) read these, so they cannot drift apart in size — they
/// had: the month label was 15px against Tags' 14px, with different padding and chevrons, which
/// made the row read as two unrelated controls and, at 15px, oversized against the page.
const kReportPillFontSize = 13.0;
const kReportPillIconSize = 14.0;
const kReportPillChevronSize = 16.0;
const _kPillPadding = EdgeInsets.symmetric(horizontal: 12, vertical: 9);

/// A single control-row pill for the Reports screen (month / Tags) —
/// visually the same recipe as Insights' `_HeaderPill` (flat glass surface,
/// brand tint when active), just public so it can be shared across the
/// Cash Flow / Spending / Income tabs instead of being re-declared privately
/// per screen.
class ReportPill extends StatelessWidget {
  const ReportPill({
    super.key,
    required this.label,
    required this.onTap,
    this.icon,
    this.active = false,
  });

  final String label;
  final IconData? icon;
  final VoidCallback onTap;
  final bool active;

  static const _motion = Duration(milliseconds: 220);

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return AnimatedContainer(
      duration: _motion,
      curve: Curves.easeOutCubic,
      decoration: active
          ? BoxDecoration(
              color: NafiaColors.brand.withValues(alpha: isDark ? 0.22 : 0.10),
              borderRadius: BorderRadius.circular(20),
              boxShadow: [
                BoxShadow(
                  color: NafiaColors.brand.withValues(
                    alpha: isDark ? 0.18 : 0.12,
                  ),
                  blurRadius: 12,
                  spreadRadius: -4,
                  offset: const Offset(0, 4),
                ),
              ],
            )
          : glassSurfaceDecoration(context, radius: 20),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(20),
          child: Padding(
            padding: _kPillPadding,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(
                    icon,
                    size: kReportPillIconSize,
                    color: context.nc.textSecondary,
                  ),
                  const SizedBox(width: 5),
                ],
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: kReportPillFontSize,
                    fontWeight: FontWeight.w700,
                    color: context.nc.textPrimary,
                    letterSpacing: -0.1,
                  ),
                ),
                const SizedBox(width: 4),
                Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: kReportPillChevronSize,
                  color: context.nc.textSecondary,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
