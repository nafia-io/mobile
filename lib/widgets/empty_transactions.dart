import 'package:flutter/material.dart';
import '../config/theme.dart';

class EmptyTransactions extends StatelessWidget {
  const EmptyTransactions({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Container(
          width: 68,
          height: 68,
          decoration: BoxDecoration(
            color: NafiaColors.surfaceElevated,
            borderRadius: BorderRadius.circular(20),
          ),
          child: const Icon(
            Icons.receipt_long_outlined,
            size: 30,
            color: NafiaColors.textMuted,
          ),
        ),
        const SizedBox(height: 16),
        const Text(
          'No transactions yet',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: NafiaColors.textPrimary,
          ),
        ),
        const SizedBox(height: 6),
        const Text(
          'Your transactions will appear here',
          style: TextStyle(fontSize: 13, color: NafiaColors.textMuted),
        ),
      ],
    );
  }
}
