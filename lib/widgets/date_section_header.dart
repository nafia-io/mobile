import 'package:flutter/material.dart';
import '../config/theme.dart';

/// Day-group header shown above a run of items from the same calendar day —
/// shared by every feed grouped that way (Wallet transactions, Round Ups
/// history) so they read as one consistent pattern rather than each having
/// its own hand-tuned spacing/type.
class DateSectionHeader extends StatelessWidget {
  final String label;
  final bool isFirst;

  const DateSectionHeader({super.key, required this.label, required this.isFirst});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(top: isFirst ? 4 : 20, bottom: 10),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: context.nc.textSecondary,
          letterSpacing: 0.2,
        ),
      ),
    );
  }
}

/// "Today"/"Yesterday" for a calendar day, falling back to [format] for
/// anything older.
String relativeDayLabel(DateTime day, String Function(DateTime day) format) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final yesterday = today.subtract(const Duration(days: 1));
  final d = DateTime(day.year, day.month, day.day);
  if (d == today) return 'Today';
  if (d == yesterday) return 'Yesterday';
  return format(d);
}
