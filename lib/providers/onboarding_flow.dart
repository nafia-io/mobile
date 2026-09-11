/// The resumable onboarding state machine.
///
/// Two pure functions, because they answer two genuinely different questions:
///  - [resolveOnboardingStep] — "which step is this user actually on?"
///  - [routerRedirectFor] — "where should the router send them?" (not the same: the
///    accounts step is advisory, and a lapsed user with data is never redirected away
///    from it — that's a home-screen banner, not a route change).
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

/// Where the router should send someone for a given step. Null means "leave them where
/// they are".
String? routerRedirectFor(OnboardingStep step) {
  switch (step) {
    case OnboardingStep.tour:
      return '/onboarding';
    case OnboardingStep.auth:
      return '/login';
    case OnboardingStep.paywall:
      return '/onboarding?step=paywall';
    case OnboardingStep.accounts:
      // Advisory — "I'll connect later" must not bounce the user straight back in.
      return null;
    case OnboardingStep.done:
      return null;
  }
}
