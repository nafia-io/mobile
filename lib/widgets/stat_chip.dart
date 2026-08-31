import 'package:flutter/material.dart';
import '../config/theme.dart';

/// A compact label/value tile — an `Expanded` muted-background chip meant to
/// sit in a `Row` of its siblings (e.g. Remaining / Budget / Used). Shared by
/// the category detail screen's budget card and the budgets screen header.
class StatChip extends StatelessWidget {
  final String label;
  final String value;
  final Color valueColor;

  const StatChip({
    super.key,
    required this.label,
    required this.value,
    required this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: context.nc.muted,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          children: [
            Text(
              value,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: valueColor,
                letterSpacing: -0.3,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                color: context.nc.textMuted,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
