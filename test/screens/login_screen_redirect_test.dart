import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/screens/login_screen.dart';
import 'package:nafia/services/push/pending_deep_link.dart';

/// `consumePostAuthRedirect` is the pure decision behind `LoginScreen`'s
/// post-sign-in navigation: a push tapped while logged out must win over the
/// ordinary onboarding-resume route, since GoRouter's own auth redirect would
/// otherwise have already discarded it.
void main() {
  tearDown(() => PendingDeepLink.clear());

  test('a stashed /review redirect wins over onboarding-resume', () {
    PendingDeepLink.set('/review');
    expect(consumePostAuthRedirect(), '/review');
  });

  test('nothing stashed falls back to onboarding-resume', () {
    expect(consumePostAuthRedirect(), isNull);
  });

  test(
    'it is one-shot — a second call after a successful login finds nothing',
    () {
      PendingDeepLink.set('/review');
      consumePostAuthRedirect();
      expect(consumePostAuthRedirect(), isNull);
    },
  );

  test(
    'an unrecognized stashed value is ignored, not blindly navigated to',
    () {
      // Defensive: only the one route this mechanism was built for is honored.
      PendingDeepLink.set('/some/unrelated/route');
      expect(consumePostAuthRedirect(), isNull);
    },
  );
}
