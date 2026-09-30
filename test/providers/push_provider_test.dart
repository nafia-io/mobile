import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/models/notification_preferences.dart';
import 'package:nafia/providers/push_provider.dart';
import 'package:nafia/services/push/push_service.dart';

class _SeededPushSettingsNotifier extends PushSettingsNotifier {
  final PushSettingsState seed;
  _SeededPushSettingsNotifier(this.seed);

  @override
  PushSettingsState build() => seed;
}

void main() {
  group('reconcilePreferences', () {
    test('granted passes the server value through unchanged', () {
      const server = NotificationPreferences(
        notificationsEnabled: true,
        topics: {NotificationTopic.giving: false},
      );

      final result = reconcilePreferences(
        server,
        NotificationPermissionResult.granted,
      );

      expect(result.notificationsEnabled, isTrue);
      expect(result.topics, {NotificationTopic.giving: false});
    });

    test(
      'notDetermined forces notificationsEnabled off regardless of the server value',
      () {
        // The exact bug this exists to prevent: a user who dismissed the
        // priming sheet without tapping Enable is notDetermined, but the
        // server-side preference still defaults to enabled.
        const server = NotificationPreferences(notificationsEnabled: true);

        final result = reconcilePreferences(
          server,
          NotificationPermissionResult.notDetermined,
        );

        expect(result.notificationsEnabled, isFalse);
      },
    );

    test(
      'denied forces notificationsEnabled off regardless of the server value',
      () {
        const server = NotificationPreferences(notificationsEnabled: true);

        final result = reconcilePreferences(
          server,
          NotificationPermissionResult.denied,
        );

        expect(result.notificationsEnabled, isFalse);
      },
    );

    test(
      'provisional forces notificationsEnabled off — this app never requests it, '
      'but a stray OS-level grant must not masquerade as a full grant',
      () {
        const server = NotificationPreferences(notificationsEnabled: true);

        final result = reconcilePreferences(
          server,
          NotificationPermissionResult.provisional,
        );

        expect(result.notificationsEnabled, isFalse);
      },
    );

    test(
      'preserves per-topic settings even when forcing the master flag off',
      () {
        const server = NotificationPreferences(
          notificationsEnabled: true,
          topics: {
            NotificationTopic.budgets: false,
            NotificationTopic.reminders: true,
          },
        );

        final result = reconcilePreferences(
          server,
          NotificationPermissionResult.denied,
        );

        expect(result.topics, {
          NotificationTopic.budgets: false,
          NotificationTopic.reminders: true,
        });
      },
    );
  });

  group('PushSettingsNotifier.fetch', () {
    // Neither PushService nor ApiService has a platform channel / HTTP
    // client wired up in a unit test, so a real fetch() always fails here —
    // this just confirms it surfaces that as a normal loading/error cycle.
    test(
      'sets isLoading synchronously, then surfaces the failure as an error',
      () async {
        final container = ProviderContainer();
        addTearDown(container.dispose);
        final notifier = container.read(pushSettingsProvider.notifier);
        // Let build()'s own initial Future.microtask(fetch) settle first so
        // it doesn't race with the fetch() under test below.
        await Future<void>.delayed(Duration.zero);

        final pending = notifier.fetch();
        expect(container.read(pushSettingsProvider).isLoading, isTrue);
        await pending;

        final state = container.read(pushSettingsProvider);
        expect(state.isLoading, isFalse);
        expect(state.error, isNotNull);
      },
    );
  });

  group('PushSettingsNotifier.recheckPermission', () {
    tearDown(() => PushService.debugOverrideCurrentStatus(null));

    test('updates permission and never touches isLoading', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final notifier = container.read(pushSettingsProvider.notifier);
      await Future<void>.delayed(Duration.zero);

      PushService.debugOverrideCurrentStatus(
        () async => NotificationPermissionResult.denied,
      );
      final pending = notifier.recheckPermission();
      expect(container.read(pushSettingsProvider).isLoading, isFalse);
      await pending;

      expect(
        container.read(pushSettingsProvider).permission,
        NotificationPermissionResult.denied,
      );
    });

    test('does nothing when the permission hasn\'t actually changed', () async {
      final fixed = PushSettingsState(
        serverPreferences: const NotificationPreferences(),
        permission: NotificationPermissionResult.denied,
        isLoading: false,
      );
      final container = ProviderContainer(
        overrides: [
          pushSettingsProvider.overrideWith(
            () => _SeededPushSettingsNotifier(fixed),
          ),
        ],
      );
      addTearDown(container.dispose);

      PushService.debugOverrideCurrentStatus(
        () async => NotificationPermissionResult.denied,
      );
      await container.read(pushSettingsProvider.notifier).recheckPermission();

      // No new state object was ever assigned — proves this path never
      // needed (and never made) the preferences endpoint call `fetch()`
      // would have made.
      expect(identical(container.read(pushSettingsProvider), fixed), isTrue);
    });

    test(
      'a newly-granted permission correctly restores the true stored preference, '
      'without a fresh preferences fetch to recover it',
      () async {
        // The exact bug this exists to prevent: a user enables notifications
        // in system Settings and comes back to find the switch still off.
        // serverPreferences already holds the true value (true) — it was
        // never actually changed server-side, only forced off for display
        // while permission was denied.
        final seed = PushSettingsState(
          serverPreferences: const NotificationPreferences(
            notificationsEnabled: true,
          ),
          permission: NotificationPermissionResult.denied,
          isLoading: false,
        );
        final container = ProviderContainer(
          overrides: [
            pushSettingsProvider.overrideWith(
              () => _SeededPushSettingsNotifier(seed),
            ),
          ],
        );
        addTearDown(container.dispose);
        expect(
          container.read(pushSettingsProvider).preferences.notificationsEnabled,
          isFalse,
        );

        PushService.debugOverrideCurrentStatus(
          () async => NotificationPermissionResult.granted,
        );
        await container.read(pushSettingsProvider.notifier).recheckPermission();

        final state = container.read(pushSettingsProvider);
        expect(state.permission, NotificationPermissionResult.granted);
        expect(state.preferences.notificationsEnabled, isTrue);
      },
    );
  });
}
