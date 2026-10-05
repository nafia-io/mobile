import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../providers/auth_flow_provider.dart';
import '../../../services/auth_flow.dart';
import '../../top_toast.dart';
import '../auth_buttons.dart';
import 'tour_slides.dart';

/// The tour's last page: the same arch-over-copy page as the five before it, with
/// three ways in. Google signs up *or* logs in; Apple is a placeholder; email
/// opens the login screen already on **Create an account** (its button switches
/// to Sign in for someone who has one). The tour is *replaced* by it (`go`, not
/// `push`): they have chosen a way in, so Back has no tour to return to.
///
/// Deliberately its own page rather than the login screen again — the tour ends
/// the way it went on, and the login screen stays the place for credentials.
class JoinSlide extends ConsumerStatefulWidget {
  const JoinSlide({super.key, required this.focus});

  final double focus;

  /// Three buttons, two 10 gaps, and the breathing room around them.
  static const footerHeight =
      3 * kAuthButtonHeight + 2 * kAuthButtonGap + 8 + 16;

  @override
  ConsumerState<JoinSlide> createState() => _JoinSlideState();
}

class _JoinSlideState extends ConsumerState<JoinSlide> {
  /// Returns the Future, so Google's button shows its own progress until it ends.
  Future<void> _google() async {
    final outcome = await ref.read(authFlowProvider).google();
    if (!mounted) return;
    switch (outcome) {
      case AuthSucceeded(:final newAccount):
        continueAfterAuth(context, ref, newAccount: newAccount);
      case AuthFailed(:final message):
        showTopToast(context, message: message);
      // Only an email sign-up or log-in needs a code; Google confirms the address itself.
      case AuthVerificationRequired():
      case AuthCancelled():
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    return TourSlide(
      focus: widget.focus,
      asset: 'assets/illustrations/onboarding/join.svg',
      artShare: 0.62,
      eyebrow: 'JOIN NAFIA',
      headline: 'Ahlan wa sahlan.',
      body: 'Create your account in a minute — or pick up where you left off.',
      footerHeight: JoinSlide.footerHeight,
      // Eyebrow, a one-line headline and two lines of body, with their gaps.
      copyMinHeight: 130,
      footer: Padding(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Apple first on iOS, Google first on Android. Apple's white style:
            // the tour is dark, and Apple says not to put its black button on a
            // dark background.
            ProviderButtons(onDark: true, onGoogle: _google),
            const SizedBox(height: kAuthButtonGap),
            EmailAuthButton(
              onDark: true,
              onPressed: () => context.go('/login?mode=register'),
            ),
          ],
        ),
      ),
    );
  }
}
