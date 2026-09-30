import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../config/theme.dart';
import '../../providers/subscription_provider.dart';
import '../../services/subscription_ended_prompt.dart';
import '../animated_banner.dart';

/// Shown above the transactions list while a subscription is lapsed: bank syncing is
/// paused server-side, so the list is frozen until the user renews.
///
/// Informational (warning-toned), not the hard block the Home banner is. Driven by
/// [isReadOnlyProvider]; always mounted so [AnimatedBanner] can play its exit when the
/// user renews. Tap opens the renewal screen.
class SyncPausedBanner extends ConsumerWidget {
  const SyncPausedBanner({
    super.key,
    this.margin = const EdgeInsets.fromLTRB(20, 16, 20, 0),
  });

  final EdgeInsetsGeometry margin;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final readOnly = ref.watch(isReadOnlyProvider);
    return AnimatedBanner(
      visible: readOnly,
      margin: margin,
      child: readOnly ? const _Card() : null,
    );
  }
}

class _Card extends StatelessWidget {
  const _Card();

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    return Material(
      color: nc.warningSurface,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => SubscriptionEndedPrompt.open(context),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: nc.warning.withValues(alpha: 0.3)),
          ),
          child: Row(
            children: [
              Icon(Icons.sync_disabled_rounded, color: nc.warning, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Syncing is paused — no new transactions will appear here until you renew.',
                  style: TextStyle(
                    color: nc.textSecondary,
                    fontSize: 12.5,
                    height: 1.35,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Icon(Icons.chevron_right_rounded, color: nc.textMuted, size: 18),
            ],
          ),
        ),
      ),
    );
  }
}
