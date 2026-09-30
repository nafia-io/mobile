import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/services/session_expiry_service.dart';

void main() {
  tearDown(() {
    SessionExpiryService.debugOverrideOnExpire(null);
  });

  test('handleUnauthorized invokes the expiry handler', () async {
    var calls = 0;
    SessionExpiryService.debugOverrideOnExpire(() async => calls++);

    await SessionExpiryService.handleUnauthorized();

    expect(calls, 1);
  });

  test('concurrent calls collapse into a single expiry handling', () async {
    var calls = 0;
    final completer = Completer<void>();
    SessionExpiryService.debugOverrideOnExpire(() async {
      calls++;
      await completer.future;
    });

    // Several endpoint calls failing with 401 in the same burst, before the
    // first one's logout/navigation has finished, must not each re-trigger
    // the flow.
    final first = SessionExpiryService.handleUnauthorized();
    final second = SessionExpiryService.handleUnauthorized();
    final third = SessionExpiryService.handleUnauthorized();

    completer.complete();
    await Future.wait([first, second, third]);

    expect(calls, 1);
  });

  test(
    'a later expiry after the first one finished is handled again',
    () async {
      var calls = 0;
      SessionExpiryService.debugOverrideOnExpire(() async => calls++);

      await SessionExpiryService.handleUnauthorized();
      await SessionExpiryService.handleUnauthorized();

      expect(calls, 2);
    },
  );
}
