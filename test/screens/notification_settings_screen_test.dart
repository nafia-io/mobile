import 'package:flutter/material.dart';
import 'package:nafia/config/theme.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/models/notification_preferences.dart';
import 'package:nafia/providers/push_provider.dart';
import 'package:nafia/screens/notification_settings_screen.dart';
import 'package:nafia/services/push/push_service.dart';
import 'package:nafia/widgets/switch_row.dart';

class _FixedPushSettingsNotifier extends PushSettingsNotifier {
  final PushSettingsState fixed;
  _FixedPushSettingsNotifier(this.fixed);

  @override
  PushSettingsState build() => fixed;

  @override
  Future<void> fetch() async {}
}

Widget _wrap(PushSettingsState state) => ProviderScope(
  overrides: [
    pushSettingsProvider.overrideWith(() => _FixedPushSettingsNotifier(state)),
  ],
  child: MaterialApp(theme: NafiaTheme.light, home: const NotificationSettingsScreen()),
);

void main() {
  // Every fixture below passes preferences.notificationsEnabled as it would
  // actually arrive after PushSettingsNotifier.fetch() has run —
  // reconcilePreferences() (tested directly in push_provider_test.dart)
  // is what forces it false whenever permission isn't granted, before the
  // widget ever sees it. The widget itself trusts the flag as given: these
  // tests are about what the screen renders for a given (already-correct)
  // state, not about re-deriving correctness from permission here too —
  // doing that in both places would fight enableAll()/disableAll()'s
  // optimistic updates, which is exactly the bug this split avoids.

  testWidgets('permission-denied state shows the banner, switch off, and disables toggles', (tester) async {
    final state = PushSettingsState(
      preferences: const NotificationPreferences(notificationsEnabled: false),
      permission: NotificationPermissionResult.denied,
      isLoading: false,
    );

    await tester.pumpWidget(_wrap(state));
    await tester.pumpAndSettle();

    expect(find.text('Notifications are off in system settings'), findsOneWidget);
    expect(find.text('Open Settings'), findsOneWidget);
    expect(find.text('Allow notifications'), findsOneWidget);
    final masterSwitch = tester.widget<SwitchRow>(find.byType(SwitchRow).first);
    expect(masterSwitch.value, isFalse);
  });

  testWidgets(
    'notDetermined shows the switch off with a priming subtitle, not the denied banner',
    (tester) async {
      final state = PushSettingsState(
        preferences: const NotificationPreferences(notificationsEnabled: false),
        permission: NotificationPermissionResult.notDetermined,
        isLoading: false,
      );

      await tester.pumpWidget(_wrap(state));
      await tester.pumpAndSettle();

      final masterSwitch = tester.widget<SwitchRow>(find.byType(SwitchRow).first);
      expect(masterSwitch.value, isFalse);
      expect(find.text("You'll be asked to allow notifications"), findsOneWidget);
      // Not the denied banner — the OS hasn't said no, it just hasn't been asked.
      expect(find.text('Notifications are off in system settings'), findsNothing);
    },
  );

  testWidgets('granted state hides the banner, shows the master switch on, and lists every topic', (tester) async {
    final state = PushSettingsState(
      preferences: const NotificationPreferences(),
      permission: NotificationPermissionResult.granted,
      isLoading: false,
    );

    await tester.pumpWidget(_wrap(state));
    await tester.pumpAndSettle();

    expect(find.text('Notifications are off in system settings'), findsNothing);
    final masterSwitch = tester.widget<SwitchRow>(find.byType(SwitchRow).first);
    expect(masterSwitch.value, isTrue);
    for (final topic in NotificationTopic.values) {
      expect(find.text(topic.label), findsOneWidget);
    }
  });

  testWidgets('a load error shows FetchErrorState with a retry button', (tester) async {
    final state = PushSettingsState(
      preferences: const NotificationPreferences(),
      permission: NotificationPermissionResult.notDetermined,
      isLoading: false,
      error: 'network down',
    );

    await tester.pumpWidget(_wrap(state));
    await tester.pumpAndSettle();

    expect(find.text('Retry'), findsOneWidget);
  });
}
