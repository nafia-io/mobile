import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../config/theme.dart';
import '../../../services/plaid_link_flow.dart';
import '../illustration_canvas.dart';
import '../onboarding_callout.dart';
import '../onboarding_primary_button.dart';
import 'tour_slides.dart';

/// The last onboarding step: connect a bank. Reuses the existing Plaid flow
/// ([startPlaidLink]), dressed as the tour's final chapter — the same arch
/// template ([TourSlide]) with a bank joined to Nafia through a gold lock.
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
    // Arrives with the tour's own cascade — art settling, then eyebrow,
    // headline, body — played once on entry rather than driven by a swipe.
    return SafeArea(
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 900),
        curve: Curves.easeOut,
        builder: (context, focus, _) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 24),
            Expanded(
              child: TourSlide(
                focus: focus,
                asset: 'assets/illustrations/onboarding/connect.svg',
                eyebrow: 'LAST STEP · CONNECT A BANK',
                headline: 'Bring your accounts\nhome.',
                body:
                    'Nafia reads your transactions to keep everything in sync. '
                    'Your credentials go straight to your bank — we never see them.',
                overlays: (anchor) => [
                  // Flanking the lock: what the connection is, and who runs it.
                  Pinned(
                    at: anchor(244, 410),
                    alignment: Alignment.centerRight,
                    child: OnboardingCallout(
                      label: 'Secured by',
                      value: 'Plaid',
                      dotColor: NafiaColors.brand,
                      focus: focus,
                      start: 0.45,
                      end: 0.85,
                    ),
                  ),
                  Pinned(
                    at: anchor(356, 410),
                    alignment: Alignment.centerLeft,
                    child: OnboardingCallout(
                      label: 'Read-only',
                      dotColor: NafiaColors.positive,
                      focus: focus,
                      start: 0.55,
                      end: 0.95,
                    ),
                  ),
                ],
              ),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(28, 4, 28, 0),
                child: Text(
                  _error!,
                  style: const TextStyle(
                    color: Color(0xFFFECACA),
                    fontSize: 12.5,
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
              child: OnboardingPrimaryButton(
                label: 'Connect a bank',
                onPressed: _connect,
                loading: _linking,
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Center(
                child: TextButton(
                  onPressed: _linking ? null : widget.onDone,
                  style: TextButton.styleFrom(
                    foregroundColor: Colors.white.withValues(alpha: 0.75),
                    minimumSize: const Size(48, 48),
                  ),
                  child: const Text(
                    "I'll connect later",
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
