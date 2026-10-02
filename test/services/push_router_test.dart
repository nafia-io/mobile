import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/services/push/pending_deep_link.dart';
import 'package:nafia/services/push/push_router.dart';

/// Tapping a push's notification (or the local one shown for it in the
/// foreground) marks its in-app card read — best-effort, never blocking the
/// navigation — then follows its deeplink.
void main() {
  final markedRead = <String>[];

  setUp(() {
    markedRead.clear();
    PushRouter.markRead = (id) async => markedRead.add(id);
    // Default to "logged out" so no test accidentally exercises the real
    // AuthService/secure-storage path; tests that care about the token
    // override this themselves.
    PushRouter.getToken = () async => null;
    PendingDeepLink.clear();
    PushRouter.currentPath = () => '/home';
  });

  tearDown(() {
    PushRouter.markRead = (id) async {};
    PushRouter.getToken = () async => null;
    PendingDeepLink.clear();
  });

  test('a push naming a notification marks it read', () async {
    PushRouter.handleTap({'deeplink': '/review', 'notificationId': 'un_123'});
    // markRead is fired unawaited — let its microtask run.
    await Future<void>.delayed(Duration.zero);
    expect(markedRead, ['un_123']);
  });

  test('a push with no notificationId marks nothing', () async {
    PushRouter.handleTap({'deeplink': '/review'});
    await Future<void>.delayed(Duration.zero);
    expect(markedRead, isEmpty);
  });

  test('a failed mark-read never throws out of handleTap', () async {
    PushRouter.markRead = (id) async => throw Exception('offline');
    expect(
      () =>
          PushRouter.handleTap({'deeplink': '/review', 'notificationId': 'x'}),
      returnsNormally,
    );
  });

  test(
    'no deeplink means nothing to navigate to, but a notificationId is still marked',
    () async {
      PushRouter.handleTap({'notificationId': 'un_9'});
      await Future<void>.delayed(Duration.zero);
      expect(markedRead, ['un_9']);
    },
  );

  test(
    'a tap while still on the splash is stashed for the splash, not pushed',
    () async {
      PushRouter.currentPath = () => '/splash';
      PushRouter.getToken = () async => 'a-real-jwt';
      await PushRouter.navigateTo('/review');
      expect(PendingDeepLink.consume(), '/review');
    },
  );

  group('the /review redirect survives being logged out', () {
    test(
      'logged out: the destination is stashed rather than dropped',
      () async {
        PushRouter.getToken = () async => null;
        await PushRouter.navigateTo('/review');
        expect(PendingDeepLink.consume(), '/review');
      },
    );

    test(
      'logged in: navigates live and leaves nothing stashed for later',
      () async {
        PushRouter.getToken = () async => 'a-real-jwt';
        await PushRouter.navigateTo('/review');
        expect(
          PendingDeepLink.consume(),
          isNull,
          reason: 'handled live — nothing left to carry forward',
        );
      },
    );

    test(
      'the stash happens before the token check, so a cold-start race cannot lose it',
      () async {
        // AuthService.getToken() is itself async (secure storage), so the stash must not wait
        // on it — PushService.init() can run before the widget tree even exists.
        final tokenCheckStarted = Completer<void>();
        PushRouter.getToken = () {
          tokenCheckStarted.complete();
          return Completer<String?>().future; // never resolves within this test
        };
        unawaited(PushRouter.navigateTo('/review'));
        await tokenCheckStarted.future;
        expect(PendingDeepLink.consume(), '/review');
      },
    );

    test('other deeplinks are unaffected by the token check', () async {
      PushRouter.getToken = () async => null;
      expect(() => PushRouter.navigateTo('/goals'), returnsNormally);
      await Future<void>.delayed(Duration.zero);
      expect(
        PendingDeepLink.consume(),
        isNull,
        reason: 'only /review is stashed',
      );
    });
  });
}
