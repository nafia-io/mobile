import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/services/push/pending_deep_link.dart';

void main() {
  tearDown(() => PendingDeepLink.clear());

  test('nothing stashed by default', () {
    expect(PendingDeepLink.consume(), isNull);
  });

  test('consume returns the stashed value and clears it in one call', () {
    PendingDeepLink.set('/review');
    expect(PendingDeepLink.consume(), '/review');
    expect(
      PendingDeepLink.consume(),
      isNull,
      reason: 'one-shot — a second read finds nothing',
    );
  });

  test('a later set replaces whatever was stashed before', () {
    PendingDeepLink.set('/review');
    PendingDeepLink.set('/goals');
    expect(PendingDeepLink.consume(), '/goals');
  });

  test('clear drops a stashed value without returning it', () {
    PendingDeepLink.set('/review');
    PendingDeepLink.clear();
    expect(PendingDeepLink.consume(), isNull);
  });
}
