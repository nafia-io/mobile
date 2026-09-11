import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../config/theme.dart';
import '../../providers/subscription_provider.dart';
import '../../services/subscription_ended_prompt.dart';
import '../animated_banner.dart';

/// The non-dismissible "your subscription has ended" banner on Home.
///
/// Driven by [isReadOnlyProvider] — client state, **not** the notification feed — so a
/// failed feed fetch can never silently unblock the app. Always mounted (never behind an
/// `if`): [AnimatedBanner] must stay in the tree to play its exit animation when the user
/// resubscribes.
///
/// Borrows `InfoBannerPreset.danger`'s colour treatment but not the widget itself —
/// [DismissibleInfoBanner] owns a persisted dismissal, and this must not be dismissible.
class SubscriptionBlockedBanner extends ConsumerWidget {
  const SubscriptionBlockedBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final readOnly = ref.watch(isReadOnlyProvider);
    return AnimatedBanner(
      visible: readOnly,
      margin: const EdgeInsets.only(bottom: 12),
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
      color: nc.negativeSurface,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => SubscriptionEndedPrompt.open(context),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: NafiaColors.negative.withValues(alpha: 0.3)),
          ),
          child: Row(
            children: [
              const Icon(Icons.lock_outline_rounded,
                  color: NafiaColors.negative, size: 22),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Your subscription has ended',
                      style: TextStyle(
                        color: nc.textPrimary,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'You can view everything — changes are paused until you renew.',
                      style: TextStyle(color: nc.textSecondary, fontSize: 12.5),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: nc.textMuted, size: 20),
            ],
          ),
        ),
      ),
    );
  }
}
