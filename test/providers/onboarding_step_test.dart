import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/providers/onboarding_flow.dart';

void main() {
  OnboardingStep step({
    bool tour = false,
    bool auth = false,
    bool entitled = false,
    bool accounts = false,
  }) => resolveOnboardingStep(
    hasSeenTour: tour,
    isAuthenticated: auth,
    entitled: entitled,
    hasLinkedAccounts: accounts,
  );

  group('resolveOnboardingStep — the full truth table', () {
    // Not authenticated: the tour flag is the only thing that matters.
    test('fresh visitor, tour unseen -> tour', () {
      expect(step(), OnboardingStep.tour);
      expect(
        step(entitled: true, accounts: true),
        OnboardingStep.tour,
        reason: 'server flags are meaningless with no session',
      );
    });

    test('fresh visitor, tour seen -> auth', () {
      expect(step(tour: true), OnboardingStep.auth);
      expect(
        step(tour: true, entitled: true, accounts: true),
        OnboardingStep.auth,
      );
    });

    // Authenticated, no accounts: entitlement decides paywall vs accounts.
    test('signed in, not entitled, no accounts -> paywall', () {
      expect(step(auth: true), OnboardingStep.paywall);
      expect(step(auth: true, tour: true), OnboardingStep.paywall);
    });

    test('signed in, entitled, no accounts -> accounts', () {
      expect(step(auth: true, entitled: true), OnboardingStep.accounts);
      expect(
        step(auth: true, entitled: true, tour: true),
        OnboardingStep.accounts,
      );
    });

    // Authenticated with accounts: onboarding is over.
    test('signed in, entitled, has accounts -> done', () {
      expect(
        step(auth: true, entitled: true, accounts: true),
        OnboardingStep.done,
      );
    });

    test(
      'signed in, NOT entitled, has accounts -> done (a lapsed established user)',
      () {
        // The hasLinkedAccounts branch is what separates "still onboarding" from
        // "has data and lapsed" — the latter goes home and meets the blocking banner.
        expect(
          step(auth: true, entitled: false, accounts: true),
          OnboardingStep.done,
        );
        expect(
          step(auth: true, tour: true, accounts: true),
          OnboardingStep.done,
        );
      },
    );
  });

  group('routerRedirectFor', () {
    test('tour / auth / paywall redirect somewhere', () {
      expect(routerRedirectFor(OnboardingStep.tour), '/onboarding');
      expect(routerRedirectFor(OnboardingStep.auth), '/login');
      expect(
        routerRedirectFor(OnboardingStep.paywall),
        '/onboarding?step=paywall',
      );
    });

    test('accounts and done redirect nowhere', () {
      expect(routerRedirectFor(OnboardingStep.accounts), isNull);
      expect(routerRedirectFor(OnboardingStep.done), isNull);
    });
  });
}
