import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/services/subscription_expiry_service.dart';

void main() {
  // The wrapper-level interception (_watchForSubscriptionRequired) is private to
  // api_service.dart; these cover the debounce contract of the service it calls, which is
  // the observable behaviour a screen firing several writes depends on.

  setUp(SubscriptionExpiryService.debugReset);
  tearDown(SubscriptionExpiryService.debugReset);

  test(
    'a burst of payment-required responses produces exactly one action',
    () async {
      var calls = 0;
      SubscriptionExpiryService.debugOverrideOnRequired(() async => calls++);

      await SubscriptionExpiryService.handlePaymentRequired();
      await SubscriptionExpiryService.handlePaymentRequired();
      await SubscriptionExpiryService.handlePaymentRequired();

      expect(
        calls,
        1,
        reason: 'the 3s debounce collapses a screen\'s burst of writes',
      );
    },
  );

  test(
    'a later, separate lapse fires again once the debounce has elapsed',
    () async {
      var calls = 0;
      SubscriptionExpiryService.debugOverrideOnRequired(() async => calls++);

      await SubscriptionExpiryService.handlePaymentRequired();
      SubscriptionExpiryService.debugReset();
      SubscriptionExpiryService.debugOverrideOnRequired(() async => calls++);
      await SubscriptionExpiryService.handlePaymentRequired();

      expect(calls, 2);
    },
  );
}
