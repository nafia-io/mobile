import 'package:flutter/material.dart';
import '../config/theme.dart';

/// Inline retry row — use inside sheets when showing seed data but a fetch failed.
class FetchErrorInline extends StatelessWidget {
  final VoidCallback onRetry;

  const FetchErrorInline({super.key, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onRetry,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: context.nc.muted,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.wifi_off_rounded, size: 13, color: context.nc.textMuted),
            const SizedBox(width: 6),
            Text(
              "Couldn't load full details",
              style: TextStyle(fontSize: 13, color: context.nc.textSecondary),
            ),
            const SizedBox(width: 8),
            const Icon(Icons.refresh_rounded, size: 14, color: NafiaColors.brand),
            const SizedBox(width: 3),
            const Text(
              'Retry',
              style: TextStyle(
                fontSize: 13,
                color: NafiaColors.brand,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
