import 'package:flutter/material.dart';
import '../config/theme.dart';

// relativeDayLabel moved to utils/calendar_date.dart; re-exported so the files that
// import it from here keep working.
export '../utils/calendar_date.dart' show relativeDayLabel;

/// Day-group header shown above a run of items from the same calendar day —
/// shared by every feed grouped that way (Wallet transactions, Round Ups
/// history) so they read as one consistent pattern rather than each having
/// its own hand-tuned spacing/type.
class DateSectionHeader extends StatelessWidget {
  final String label;
  final bool isFirst;

  const DateSectionHeader({
    super.key,
    required this.label,
    required this.isFirst,
  });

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
