import 'package:flutter/material.dart';
import 'report_pill.dart';

const _kPillMotion = Duration(milliseconds: 260);

/// A year picker pill — "2026 ▾" — the sibling of [MonthPill]: the same [ReportPill], so the type
/// size, padding and chevron are the month pill's by construction. It opens the year sheet
/// (`showYearPicker`).
class YearPill extends StatelessWidget {
  const YearPill({super.key, required this.year, required this.onTap});

  final int year;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return AnimatedSize(
      duration: _kPillMotion,
      curve: Curves.easeOutCubic,
      alignment: Alignment.centerLeft,
      child: ReportPill(label: '$year', onTap: onTap),
    );
  }
}
