import 'package:flutter/material.dart';
import 'package:nafia/config/theme.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/models/notification_preferences.dart';
import 'package:nafia/providers/goal_emails_provider.dart';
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
  child: MaterialApp(
    theme: NafiaTheme.light,
    home: const NotificationSettingsScreen(),
  ),
);

class _TopicRecordingPushSettingsNotifier extends PushSettingsNotifier {
  final PushSettingsState fixed;
  final List<(NotificationTopic, bool)> setTopicCalls = [];
  _TopicRecordingPushSettingsNotifier(this.fixed);

  @override
  PushSettingsState build() => fixed;

  @override
  Future<void> setTopic(NotificationTopic topic, bool enabled) async {
    setTopicCalls.add((topic, enabled));
  }
}

class _RecordingPushSettingsNotifier extends PushSettingsNotifier {
  final PushSettingsState fixed;
  int recheckPermissionCalls = 0;
  _RecordingPushSettingsNotifier(this.fixed);

  @override
  PushSettingsState build() => fixed;

  @override
  Future<void> recheckPermission() async {
    recheckPermissionCalls++;
  }
}

void main() {
  setUp(() {
    GoalEmailsNotifier.fetchApi = () async => true;
  });

  // Every fixture below passes preferences.notificationsEnabled as it would
  // actually arrive after PushSettingsNotifier.fetch() has run —
  // reconcilePreferences() (tested directly in push_provider_test.dart)
  // is what forces it false whenever permission isn't granted, before the
  // widget ever sees it. The widget itself trusts the flag as given: these
  // tests are about what the screen renders for a given (already-correct)
  // state, not about re-deriving correctness from permission here too —
  // doing that in both places would fight enableAll()/disableAll()'s
  // optimistic updates, which is exactly the bug this split avoids.

  testWidgets(
    'permission-denied state shows the banner, switch off, and disables toggles',
    (tester) async {
      final state = PushSettingsState(
        serverPreferences: const NotificationPreferences(
          notificationsEnabled: false,
        ),
        permission: NotificationPermissionResult.denied,
        isLoading: false,
      );

      await tester.pumpWidget(_wrap(state));
      await tester.pumpAndSettle();

      expect(
        find.text('Notifications are off in system settings'),
        findsOneWidget,
      );
      expect(find.text('Open Settings'), findsOneWidget);
      expect(find.text('Allow notifications'), findsOneWidget);
      final switches = tester
          .widgetList<SwitchRow>(find.byType(SwitchRow))
          .where((r) => r.title != 'Monthly goals email')
          .toList();
      final masterSwitch = switches.first;
      expect(masterSwitch.value, isFalse);
      // Every row — the master switch and all five topics — must render
      // visibly disabled (grayed, unresponsive), not merely functionally
      // inert while still looking interactive.
      for (final row in switches) {
        expect(
          row.enabled,
          isFalse,
          reason: '"${row.title}" should render disabled',
        );
      }
    },
  );

  testWidgets(
    'notDetermined shows the switch off with a priming subtitle, not the denied banner',
    (tester) async {
      final state = PushSettingsState(
        serverPreferences: const NotificationPreferences(
          notificationsEnabled: false,
        ),
        permission: NotificationPermissionResult.notDetermined,
        isLoading: false,
      );

      await tester.pumpWidget(_wrap(state));
      await tester.pumpAndSettle();

      final masterSwitch = tester.widget<SwitchRow>(
        find.byType(SwitchRow).first,
      );
      expect(masterSwitch.value, isFalse);
      expect(
        find.text("You'll be asked to allow notifications"),
        findsOneWidget,
      );
      // Not the denied banner — the OS hasn't said no, it just hasn't been asked.
      expect(
        find.text('Notifications are off in system settings'),
        findsNothing,
      );
    },
  );

  testWidgets(
    'granted state hides the banner, shows the master switch on, and lists every topic',
    (tester) async {
      final state = PushSettingsState(
        serverPreferences: const NotificationPreferences(),
        permission: NotificationPermissionResult.granted,
        isLoading: false,
      );

      // Tall enough to build all seven topic rows at once — the sliver list
      // doesn't build children below the viewport.
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(_wrap(state));
      await tester.pumpAndSettle();

      expect(
        find.text('Notifications are off in system settings'),
        findsNothing,
      );
      final switches = tester
          .widgetList<SwitchRow>(find.byType(SwitchRow))
          .where((r) => r.title != 'Monthly goals email')
          .toList();
      final masterSwitch = switches.first;
      expect(masterSwitch.value, isTrue);
      for (final row in switches) {
        expect(
          row.enabled,
          isTrue,
          reason: '"${row.title}" should render enabled',
        );
      }
      for (final topic in NotificationTopic.values) {
        expect(find.text(topic.label), findsOneWidget);
      }
    },
  );

  testWidgets(
    'resuming the app while on this screen silently re-checks OS permission '
    '(covers coming back from Settings after enabling notifications there)',
    (tester) async {
      final state = PushSettingsState(
        serverPreferences: const NotificationPreferences(
          notificationsEnabled: false,
        ),
        permission: NotificationPermissionResult.denied,
        isLoading: false,
      );
      final notifier = _RecordingPushSettingsNotifier(state);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [pushSettingsProvider.overrideWith(() => notifier)],
          child: MaterialApp(
            theme: NafiaTheme.light,
            home: const NotificationSettingsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();

      expect(notifier.recheckPermissionCalls, 1);
    },
  );

  testWidgets('backgrounding (not resuming) does not trigger a refetch', (
    tester,
  ) async {
    final state = PushSettingsState(
      serverPreferences: const NotificationPreferences(
        notificationsEnabled: false,
      ),
      permission: NotificationPermissionResult.denied,
      isLoading: false,
    );
    final notifier = _RecordingPushSettingsNotifier(state);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [pushSettingsProvider.overrideWith(() => notifier)],
        child: MaterialApp(
          theme: NafiaTheme.light,
          home: const NotificationSettingsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();

    expect(notifier.recheckPermissionCalls, 0);
  });

  testWidgets(
    'transaction review is one more push topic, on by default, last in the list',
    (tester) async {
      final state = PushSettingsState(
        serverPreferences: const NotificationPreferences(),
        permission: NotificationPermissionResult.granted,
        isLoading: false,
      );

      await tester.pumpWidget(_wrap(state));
      await tester.pumpAndSettle();
      // Last row, below the six older topics — off the default test viewport
      // (the sliver list doesn't build offscreen children).
      await tester.dragUntilVisible(
        find.text('Transaction review'),
        find.byType(Scrollable),
        const Offset(0, -300),
      );

      final row = tester.widget<SwitchRow>(
        find.widgetWithText(SwitchRow, 'Transaction review'),
      );
      expect(row.value, isTrue, reason: 'unset topics default to on');
      expect(row.enabled, isTrue);
      expect(
        tester
            .widgetList<SwitchRow>(find.byType(SwitchRow))
            .where((r) => r.title != 'Monthly goals email')
            .last
            .title,
        'Transaction review',
      );
    },
  );

  testWidgets('turning transaction review off only mutes its push topic', (
    tester,
  ) async {
    final state = PushSettingsState(
      serverPreferences: const NotificationPreferences(),
      permission: NotificationPermissionResult.granted,
      isLoading: false,
    );
    final notifier = _TopicRecordingPushSettingsNotifier(state);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [pushSettingsProvider.overrideWith(() => notifier)],
        child: MaterialApp(
          theme: NafiaTheme.light,
          home: const NotificationSettingsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.dragUntilVisible(
      find.text('Transaction review'),
      find.byType(Scrollable),
      const Offset(0, -300),
    );

    await tester.tap(find.widgetWithText(SwitchRow, 'Transaction review'));
    await tester.pumpAndSettle();

    // A topic preference like the rest — nothing here touches the review
    // mode itself, so the deck and the unseen markers stay on.
    expect(notifier.setTopicCalls, [(NotificationTopic.review, false)]);
  });

  testWidgets(
    'a muted review topic renders its row off while the others stay on',
    (tester) async {
      final state = PushSettingsState(
        serverPreferences: const NotificationPreferences(
          topics: {NotificationTopic.review: false},
        ),
        permission: NotificationPermissionResult.granted,
        isLoading: false,
      );

      await tester.pumpWidget(_wrap(state));
      await tester.pumpAndSettle();
      await tester.dragUntilVisible(
        find.text('Transaction review'),
        find.byType(Scrollable),
        const Offset(0, -300),
      );

      expect(
        tester
            .widget<SwitchRow>(
              find.widgetWithText(SwitchRow, 'Transaction review'),
            )
            .value,
        isFalse,
      );
      await tester.dragUntilVisible(
        find.text('Transactions & payments'),
        find.byType(Scrollable),
        const Offset(0, 300),
      );
      expect(
        tester
            .widget<SwitchRow>(
              find.widgetWithText(SwitchRow, 'Transactions & payments'),
            )
            .value,
        isTrue,
      );
    },
  );

  testWidgets('a load error shows FetchErrorState with a retry button', (
    tester,
  ) async {
    final state = PushSettingsState(
      serverPreferences: const NotificationPreferences(),
      permission: NotificationPermissionResult.notDetermined,
      isLoading: false,
      error: 'network down',
    );

    await tester.pumpWidget(_wrap(state));
    await tester.pumpAndSettle();

    expect(find.text('Retry'), findsOneWidget);
  });
}
