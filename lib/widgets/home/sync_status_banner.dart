import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../config/theme.dart';
import '../../providers/sync_status_provider.dart';
import '../animated_banner.dart';

/// The Home indicator that bank data is still arriving — and the way out when a sync gave up.
///
/// This replaces holding the user on a "syncing" screen. They get into the app straight away;
/// this says the numbers beneath it are still filling in, and goes away on its own once the
/// data is in and the app has refreshed to it (`SyncStatusState.isBusy` stays true through that
/// refresh, so the card clears when the figures on screen are the new ones, not just when the
/// server finished).
///
/// Always mounted (never behind an `if`) so [AnimatedBanner] stays in the tree to play its exit.
/// Informational only — not dismissible and not tappable while syncing: there is nothing to do
/// about it, and a card the user can swipe away would just leave them unsure whether the zeros
/// below it are real.
class SyncStatusBanner extends ConsumerWidget {
  const SyncStatusBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(syncStatusProvider);
    final visible = status.isBusy || status.hasFailed;
    return AnimatedBanner(
      visible: visible,
      margin: const EdgeInsets.only(bottom: 12),
      child: !visible
          ? null
          : status.hasFailed
          ? _FailedCard(
              onRetry: () => ref.read(syncStatusProvider.notifier).retry(),
            )
          : const _SyncingCard(),
    );
  }
}

class _SyncingCard extends StatelessWidget {
  const _SyncingCard();

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    return Semantics(
      // Announced when it appears, so a screen-reader user is told the figures are provisional.
      liveRegion: true,
      container: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: nc.brandLight,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: nc.border),
        ),
        child: Row(
          children: [
            const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(
                strokeWidth: 2.4,
                color: NafiaColors.brand,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Syncing your accounts',
                    style: TextStyle(
                      color: nc.textPrimary,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'You can keep using Nafia — your numbers fill in as they arrive.',
                    style: TextStyle(color: nc.textSecondary, fontSize: 12.5),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FailedCard extends StatelessWidget {
  const _FailedCard({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    return Semantics(
      liveRegion: true,
      container: true,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
        decoration: BoxDecoration(
          color: nc.warningSurface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: nc.warning.withValues(alpha: 0.3)),
        ),
        child: Row(
          children: [
            Icon(Icons.sync_problem_rounded, color: nc.warning, size: 22),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    "Couldn't finish syncing",
                    style: TextStyle(
                      color: nc.textPrimary,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Your accounts are still connected.',
                    style: TextStyle(color: nc.textSecondary, fontSize: 12.5),
                  ),
                ],
              ),
            ),
            TextButton(
              onPressed: onRetry,
              style: TextButton.styleFrom(foregroundColor: nc.warning),
              child: const Text(
                'Retry',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
