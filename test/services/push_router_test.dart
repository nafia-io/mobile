import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/services/push/push_router.dart';

/// Tapping a push's notification (or the local one shown for it in the
/// foreground) marks its in-app card read — best-effort, never blocking the
/// navigation — then follows its deeplink.
void main() {
  final markedRead = <String>[];

  setUp(() {
    markedRead.clear();
    PushRouter.markRead = (id) async => markedRead.add(id);
  });

  tearDown(() {
    PushRouter.markRead = (id) async {};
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
    expect(() => PushRouter.handleTap({'deeplink': '/review', 'notificationId': 'x'}), returnsNormally);
  });

  test('no deeplink means nothing to navigate to, but a notificationId is still marked', () async {
    PushRouter.handleTap({'notificationId': 'un_9'});
    await Future<void>.delayed(Duration.zero);
    expect(markedRead, ['un_9']);
  });
}
