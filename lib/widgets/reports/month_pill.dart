import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'report_pill.dart';

const _kPillMotion = Duration(milliseconds: 260);
const _kPillCurve = Curves.easeOutCubic;

/// A month picker pill — "September 2026 ▾" — that opens [onTap] when
/// tapped. `ReportControlRow` puts it first on every Reports tab, with its own
/// Tags pill beside it reading/writing the same shared
/// `insightsTagScopeProvider`.
///
/// It is a [ReportPill] rather than a lookalike: the type size, padding and chevron are then
/// the Tags pill's by construction, and a change to one is a change to both.
class MonthPill extends StatelessWidget {
  const MonthPill({super.key, required this.month, required this.onTap});

  final DateTime month;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return AnimatedSize(
      duration: _kPillMotion,
      curve: _kPillCurve,
      alignment: Alignment.centerLeft,
      child: ReportPill(
        label: DateFormat('MMMM yyyy').format(month),
        onTap: onTap,
      ),
    );
  }
}
