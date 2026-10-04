import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../config/theme.dart';
import '../providers/categorization_status_provider.dart';

/// Non-blocking banner shown wherever a categorization change is visible
/// (Categories, Rules, Insights, Wallet) while a background re-apply job is
/// running, or after one fails. Renders nothing when idle — safe to drop
/// into any screen's widget tree unconditionally.
class CategorizationBanner extends ConsumerWidget {
  const CategorizationBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(categorizationStatusProvider);
    if (status == null || status.state == 'idle')
      return const SizedBox.shrink();

    if (status.state == 'failed') {
      final negative = context.nc.negative;
      return _Banner(
        color: negative,
        icon: Icons.error_outline_rounded,
        child: Row(
          children: [
            Icon(Icons.error_outline_rounded, size: 18, color: negative),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                "Couldn't finish updating your categories",
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: negative,
                ),
              ),
            ),
            TextButton(
              onPressed: () =>
                  ref.read(categorizationStatusProvider.notifier).checkNow(),
              child: const Text(
                'Retry',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            IconButton(
              icon: const Icon(Icons.close_rounded, size: 18),
              onPressed: () =>
                  ref.read(categorizationStatusProvider.notifier).dismiss(),
              color: negative,
            ),
          ],
        ),
      );
    }

    final rows = status.rowsUpdated;
    return _Banner(
      color: NafiaColors.brand,
      icon: Icons.autorenew_rounded,
      child: Row(
        children: [
          const SizedBox(
            width: 14,
            height: 14,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: NafiaColors.brand,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              rows != null && rows > 0
                  ? 'Updating your transactions… $rows so far'
                  : 'Updating your transactions…',
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: NafiaColors.brand,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Banner extends StatelessWidget {
  final Color color;
  final IconData icon;
  final Widget child;

  const _Banner({required this.color, required this.icon, required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(20, 0, 20, 12),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: child,
    );
  }
}
