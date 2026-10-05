/// The resumable onboarding state machine.
///
/// Two pure functions, because they answer two genuinely different questions:
///  - [resolveOnboardingStep] — "which step is this user actually on?"
///  - [routerRedirectFor] — "where should a launch send them?" (not the same: the
///    accounts step is asked until it has been answered, and a lapsed user with data
///    is never redirected — that's a home-screen banner, not a route change).
///
/// The step is **derived, never stored**. `hasSeenTour` is the one local flag (the tour
/// is a marketing asset, and a pre-signup reinstall has no server state); everything
/// after it comes from server state, so quitting mid-flow and relaunching lands on the
/// right step with no local bookkeeping to go stale.
library;

enum OnboardingStep { tour, auth, paywall, accounts, done }

OnboardingStep resolveOnboardingStep({
  required bool hasSeenTour,
  required bool isAuthenticated,
  required bool entitled,
  required bool hasLinkedAccounts,
}) {
  if (!isAuthenticated) {
    return hasSeenTour ? OnboardingStep.auth : OnboardingStep.tour;
  }
  if (!hasLinkedAccounts) {
    return entitled ? OnboardingStep.accounts : OnboardingStep.paywall;
  }
  return OnboardingStep.done;
}

/// Where a launch should send someone for a given step. Null means "leave them where
/// they are" (Home).
///
/// [connectAnswered]: whether this account has already answered the connect-a-bank
/// step on this device (connected, or chose "I'll connect later"). Someone who closed
/// the app after starting a trial but before answering it is taken back to it; someone
/// who answered is not asked again on every launch.
String? routerRedirectFor(OnboardingStep step, {bool connectAnswered = false}) {
  switch (step) {
    case OnboardingStep.tour:
      return '/onboarding';
    case OnboardingStep.auth:
      return '/login';
    case OnboardingStep.paywall:
      return '/onboarding?step=paywall';
    case OnboardingStep.accounts:
      // "I'll connect later" must not bounce the user straight back in.
      return connectAnswered ? null : '/onboarding?step=accounts';
    case OnboardingStep.done:
      return null;
  }
}

/// Where a successful sign-in or sign-up continues.
///
/// The same as [resolveOnboardingStep] with one difference: the accounts step is
/// advisory for someone **logging in** (Home's banner covers a returning user
/// with no bank linked — they are not marched back through setup), but it is
/// the next step for someone who just **created an account**, whose first
/// minutes should end with a bank connected rather than an empty Home. The
/// paywall, when the account is not entitled, still comes first either way.
OnboardingStep postAuthStep({
  required bool registering,
  required bool entitled,
  required bool hasLinkedAccounts,
}) {
  final step = resolveOnboardingStep(
    hasSeenTour: true,
    isAuthenticated: true,
    entitled: entitled,
    hasLinkedAccounts: hasLinkedAccounts,
  );
  if (step == OnboardingStep.accounts && !registering) {
    return OnboardingStep.done;
  }
  return step;
}

/// The route for a post-sign-in step. Unlike [routerRedirectFor] (which leaves an
/// advisory accounts step alone), this always has somewhere to go.
String locationForPostAuthStep(OnboardingStep step) => switch (step) {
  OnboardingStep.paywall => '/onboarding?step=paywall',
  OnboardingStep.accounts => '/onboarding?step=accounts',
  _ => '/home',
};
