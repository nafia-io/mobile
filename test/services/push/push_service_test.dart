import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/services/push/push_service.dart';

void main() {
  group('mapAuthorizationStatus', () {
    test('authorized maps to granted', () {
      expect(
        PushService.mapAuthorizationStatus(AuthorizationStatus.authorized),
        NotificationPermissionResult.granted,
      );
    });

    test('provisional maps to provisional', () {
      expect(
        PushService.mapAuthorizationStatus(AuthorizationStatus.provisional),
        NotificationPermissionResult.provisional,
      );
    });

    test('notDetermined maps to notDetermined', () {
      expect(
        PushService.mapAuthorizationStatus(AuthorizationStatus.notDetermined),
        NotificationPermissionResult.notDetermined,
      );
    });

    test('denied maps to denied', () {
      expect(
        PushService.mapAuthorizationStatus(AuthorizationStatus.denied),
        NotificationPermissionResult.denied,
      );
    });

    test('deniedPermanently also maps to denied', () {
      // Android 13+'s "don't ask again" state — the UI treats it identically
      // to a plain denial (same permission-denied banner, same escape hatch
      // to system settings), so both collapse onto one domain value.
      expect(
        PushService.mapAuthorizationStatus(
          AuthorizationStatus.deniedPermanently,
        ),
        NotificationPermissionResult.denied,
      );
    });
  });
}
