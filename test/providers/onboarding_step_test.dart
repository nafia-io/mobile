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

    test('accounts reopens the connect step until it has been answered', () {
      expect(
        routerRedirectFor(OnboardingStep.accounts),
        '/onboarding?step=accounts',
      );
      expect(
        routerRedirectFor(OnboardingStep.accounts, connectAnswered: true),
        isNull,
        reason: '"I\'ll connect later" is an answer, not asked every launch',
      );
    });

    test('done redirects nowhere', () {
      expect(routerRedirectFor(OnboardingStep.done), isNull);
    });
  });

  group('postAuthStep — where a sign-in or sign-up continues', () {
    OnboardingStep after({
      required bool registering,
      bool entitled = true,
      bool accounts = false,
    }) => postAuthStep(
      registering: registering,
      entitled: entitled,
      hasLinkedAccounts: accounts,
    );

    test('a new account goes on to connect a bank', () {
      expect(after(registering: true), OnboardingStep.accounts);
      expect(
        locationForPostAuthStep(OnboardingStep.accounts),
        '/onboarding?step=accounts',
      );
    });

    test('a returning user with no bank is not marched back through setup', () {
      expect(after(registering: false), OnboardingStep.done);
      expect(locationForPostAuthStep(OnboardingStep.done), '/home');
    });

    test('the paywall comes first for anyone not entitled, either way', () {
      expect(after(registering: true, entitled: false), OnboardingStep.paywall);
      expect(
        after(registering: false, entitled: false),
        OnboardingStep.paywall,
      );
      expect(
        locationForPostAuthStep(OnboardingStep.paywall),
        '/onboarding?step=paywall',
      );
    });

    test('anyone with a bank already linked goes straight home', () {
      expect(after(registering: true, accounts: true), OnboardingStep.done);
      expect(after(registering: false, accounts: true), OnboardingStep.done);
    });
  });
}
