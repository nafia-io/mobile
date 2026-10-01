import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../config/theme.dart';
import '../../../services/plaid_link_flow.dart';
import '../onboarding_text_styles.dart';

/// The last onboarding step: connect a bank. Reuses the existing Plaid flow
/// ([startPlaidLink]).
///
/// [onDone] fires as soon as a bank is linked — it does **not** wait for the transactions to
/// arrive — or when the user taps "I'll connect later". The sync carries on behind Home, which
/// shows an indicator while it runs and refreshes itself as data lands (see
/// `SyncStatusNotifier`). Holding the user on this slide for it meant minutes of a spinner for
/// a first import, with nothing to do and no way to know how long was left.
class AccountSetupSlide extends ConsumerStatefulWidget {
  const AccountSetupSlide({super.key, required this.onDone});

  final VoidCallback onDone;

  @override
  ConsumerState<AccountSetupSlide> createState() => _AccountSetupSlideState();
}

class _AccountSetupSlideState extends ConsumerState<AccountSetupSlide> {
  bool _linking = false;
  String? _error;

  Future<void> _connect() async {
    setState(() {
      _linking = true;
      _error = null;
    });
    final result = await startPlaidLink(ref);
    if (!mounted) return;
    setState(() => _linking = false);
    switch (result.outcome) {
      case PlaidLinkOutcome.linked:
      case PlaidLinkOutcome.addedToExistingBank:
        // The sync is already on its way (startPlaidLink told SyncStatusNotifier), and Home
        // is where its progress shows.
        widget.onDone();
      case PlaidLinkOutcome.cancelled:
        break;
      case PlaidLinkOutcome.error:
      case PlaidLinkOutcome.limitReached:
        setState(
          () => _error = result.errorMessage ?? 'Could not connect. Try again.',
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: isDark ? NafiaGradients.brandDark : NafiaGradients.brand,
      ),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(28, 32, 28, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Spacer(),
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.account_balance_rounded,
                  color: Colors.white,
                  size: 34,
                ),
              ),
              const SizedBox(height: 24),
              Text(
                'Connect your bank',
                style: OnboardingText.headline(
                  fontSize: 30,
                ).copyWith(color: Colors.white),
              ),
              const SizedBox(height: 12),
              Text(
                'Nafia reads your transactions to keep everything in sync. '
                'Your credentials go straight to your bank — we never see them.',
                style: OnboardingText.subtitle.copyWith(
                  color: Colors.white.withValues(alpha: 0.82),
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 16),
                Text(
                  _error!,
                  style: const TextStyle(
                    color: Color(0xFFFECACA),
                    fontSize: 12.5,
                  ),
                ),
              ],
              const Spacer(),
              SizedBox(
                width: double.infinity,
                height: 56,
                child: ElevatedButton(
                  onPressed: _linking ? null : _connect,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: NafiaColors.brandDeep,
                    disabledBackgroundColor: Colors.white70,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  child: _linking
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.4,
                            color: NafiaColors.brandDeep,
                          ),
                        )
                      : const Text(
                          'Connect a bank',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                ),
              ),
              const SizedBox(height: 8),
              Center(
                child: TextButton(
                  onPressed: _linking ? null : widget.onDone,
                  style: TextButton.styleFrom(foregroundColor: Colors.white70),
                  child: const Text(
                    "I'll connect later",
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
