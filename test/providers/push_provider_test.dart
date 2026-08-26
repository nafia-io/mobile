import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/models/notification_preferences.dart';
import 'package:nafia/providers/push_provider.dart';
import 'package:nafia/services/push/push_service.dart';

void main() {
  group('reconcilePreferences', () {
    test('granted passes the server value through unchanged', () {
      const server = NotificationPreferences(
        notificationsEnabled: true,
        topics: {NotificationTopic.giving: false},
      );

      final result = reconcilePreferences(server, NotificationPermissionResult.granted);

      expect(result.notificationsEnabled, isTrue);
      expect(result.topics, {NotificationTopic.giving: false});
    });

    test('notDetermined forces notificationsEnabled off regardless of the server value', () {
      // The exact bug this exists to prevent: a user who dismissed the
      // priming sheet without tapping Enable is notDetermined, but the
      // server-side preference still defaults to enabled.
      const server = NotificationPreferences(notificationsEnabled: true);

      final result = reconcilePreferences(server, NotificationPermissionResult.notDetermined);

      expect(result.notificationsEnabled, isFalse);
    });

    test('denied forces notificationsEnabled off regardless of the server value', () {
      const server = NotificationPreferences(notificationsEnabled: true);

      final result = reconcilePreferences(server, NotificationPermissionResult.denied);

      expect(result.notificationsEnabled, isFalse);
    });

    test('provisional forces notificationsEnabled off — this app never requests it, '
        'but a stray OS-level grant must not masquerade as a full grant', () {
      const server = NotificationPreferences(notificationsEnabled: true);

      final result = reconcilePreferences(server, NotificationPermissionResult.provisional);

      expect(result.notificationsEnabled, isFalse);
    });

    test('preserves per-topic settings even when forcing the master flag off', () {
      const server = NotificationPreferences(
        notificationsEnabled: true,
        topics: {NotificationTopic.budgets: false, NotificationTopic.reminders: true},
      );

      final result = reconcilePreferences(server, NotificationPermissionResult.denied);

      expect(result.topics, {NotificationTopic.budgets: false, NotificationTopic.reminders: true});
    });
  });
}
