part of '../delete_account_screen.dart';

// ── Page 1 · Before you go ─────────────────────────────────────────────────

class _BeforeYouGo extends StatelessWidget {
  const _BeforeYouGo({
    super.key,
    required this.subscription,
    required this.animate,
    required this.onKeep,
    required this.onContinue,
  });

  final DeletionSubscription? subscription;
  final bool animate;
  final VoidCallback onKeep;
  final VoidCallback onContinue;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Expanded(
          child: ShaderMask(
            blendMode: BlendMode.dstIn,
            shaderCallback: (rect) => _fadeAtBottom.createShader(rect),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
              child: Column(
                children: [
                  const SizedBox(height: 36),
                  const Text(
                    'BEFORE YOU GO',
                    style: OnboardingText.eyebrow,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'We’d be sorry\nto see you go.',
                    textAlign: TextAlign.center,
                    style: OnboardingText.headline(fontSize: 32),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Deleting your account is permanent. Here’s what that means.',
                    textAlign: TextAlign.center,
                    style: OnboardingText.subtitle,
                  ),
                  const SizedBox(height: 26),
                  Container(
                    decoration: _glass(),
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
                    child: const Column(
                      children: [
                        _Consequence(
                          icon: Icons.account_balance_outlined,
                          title: 'Your banks are disconnected',
                          body: 'Nafia’s read-only access ends right away.',
                        ),
                        _Consequence(
                          icon: Icons.receipt_long_outlined,
                          title: 'Your history is erased',
                          body: 'Transactions, categories, tags and insights.',
                        ),
                        _Consequence(
                          icon: Icons.flag_outlined,
                          title: 'Your plans are erased',
                          body: 'Goals, budgets, round-ups and settings.',
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(
                        Icons.history_toggle_off,
                        size: 17,
                        color: _kDangerOnNight,
                      ),
                      const SizedBox(width: 7),
                      Flexible(
                        child: Text(
                          'This can’t be undone.',
                          style: _soft(
                            13.5,
                            alpha: 1,
                            weight: FontWeight.w700,
                          ).copyWith(color: _kDangerOnNight),
                        ),
                      ),
                    ],
                  ),
                  AnimatedSize(
                    duration: const Duration(milliseconds: 300),
                    curve: Curves.easeOutCubic,
                    alignment: Alignment.topCenter,
                    child: subscription == null
                        ? const SizedBox(width: double.infinity)
                        : Padding(
                            padding: const EdgeInsets.only(top: 18),
                            child: _SubscriptionNote(
                              subscription: subscription!,
                            ),
                          ),
                  ),
                ],
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 12),
          child: Column(
            children: [
              OnboardingPrimaryButton(
                label: 'Keep my account',
                icon: Icons.check_rounded,
                onPressed: onKeep,
              ),
              const SizedBox(height: 6),
              TextButton(
                onPressed: onContinue,
                style: TextButton.styleFrom(
                  foregroundColor: Colors.white.withValues(alpha: 0.85),
                  minimumSize: const Size(double.infinity, 48),
                ),
                child: const Text(
                  'Continue to delete',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Consequence extends StatelessWidget {
  const _Consequence({
    required this.icon,
    required this.title,
    required this.body,
  });

  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: OnboardingText.goldOnBlue.withValues(alpha: 0.14),
            ),
            child: Icon(icon, size: 19, color: OnboardingText.goldOnBlue),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: _soft(15, alpha: 1, weight: FontWeight.w700),
                ),
                const SizedBox(height: 2),
                Text(body, style: _soft(13)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A store subscription keeps billing after the account is gone — only the
/// store can cancel it, so the note says exactly where. A Nafia-billed one
/// ends with the account, and the note says that too.
class _SubscriptionNote extends StatelessWidget {
  const _SubscriptionNote({required this.subscription});

  final DeletionSubscription subscription;

  @override
  Widget build(BuildContext context) {
    final store = subscription.continuesAfterDeletion;
    final storeName = switch (subscription.billing) {
      DeletionBilling.appStore => 'the App Store',
      DeletionBilling.googlePlay => 'Google Play',
      DeletionBilling.nafia => 'Nafia',
    };
    final where = subscription.billing == DeletionBilling.googlePlay
        ? 'the Play Store → your profile → Payments & subscriptions'
        : 'Settings → your name → Subscriptions';
    const amber = Color(0xFFFBBF24);
    const green = Color(0xFF6EE7B7);
    return Container(
      decoration: _glass(tint: store ? amber : green, radius: 16),
      padding: const EdgeInsets.all(14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            store ? Icons.warning_amber_rounded : Icons.check_circle_outline,
            size: 20,
            color: store ? amber : green,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  store
                      ? 'Your subscription won’t stop on its own'
                      : 'Your subscription ends with your account',
                  style: _soft(14.5, alpha: 1, weight: FontWeight.w700),
                ),
                const SizedBox(height: 3),
                Text(
                  store
                      ? 'It’s billed by $storeName, and deleting your account '
                            'doesn’t cancel it. To stop being charged, cancel '
                            'it in $where.'
                      : 'You won’t be charged again.',
                  style: _soft(13.5, alpha: 0.8),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
