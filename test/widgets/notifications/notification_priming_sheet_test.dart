import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/services/push/push_service.dart';
import 'package:nafia/widgets/notifications/notification_priming_sheet.dart';

Widget _wrap({required void Function(NotificationPrimingResult) onResult}) =>
    MaterialApp(
      theme: NafiaTheme.light,
      home: Scaffold(
        body: Builder(
          builder: (context) => ElevatedButton(
            onPressed: () async {
              onResult(await showNotificationPrimingSheet(context));
            },
            child: const Text('open'),
          ),
        ),
      ),
    );

void main() {
  tearDown(() => PushService.debugOverrideRequestPermission(null));

  /// Every test needs a tall enough surface for the sheet's content to fit
  /// without overflow (the default flutter_test canvas is only 600px tall,
  /// far shorter than any real device) — see app_empty_state_test.dart for
  /// the same pattern.
  void useTallSurface(WidgetTester tester) {
    tester.view.physicalSize = const Size(400, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  testWidgets('shows the headline and all three bullets', (tester) async {
    useTallSurface(tester);

    await tester.pumpWidget(_wrap(onResult: (_) {}));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text('Stay in the loop, inshaAllah'), findsOneWidget);
    expect(find.text('New transactions and payments'), findsOneWidget);
    expect(find.text('Budget alerts before you overspend'), findsOneWidget);
    expect(find.text('Zakat reminders and giving updates'), findsOneWidget);
  });

  testWidgets('"Not now" declines without calling requestPermission', (
    tester,
  ) async {
    useTallSurface(tester);
    var called = false;
    PushService.debugOverrideRequestPermission(() async {
      called = true;
      return NotificationPermissionResult.granted;
    });
    NotificationPrimingResult? result;

    await tester.pumpWidget(_wrap(onResult: (r) => result = r));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Not now'));
    await tester.pumpAndSettle();

    expect(called, isFalse, reason: '"Not now" must never spend the OS prompt');
    expect(result, NotificationPrimingResult.declined);
    expect(find.text('Stay in the loop, inshaAllah'), findsNothing);
  });

  testWidgets(
    '"Enable notifications" calls requestPermission and reports granted',
    (tester) async {
      useTallSurface(tester);
      var called = false;
      PushService.debugOverrideRequestPermission(() async {
        called = true;
        return NotificationPermissionResult.granted;
      });
      NotificationPrimingResult? result;

      await tester.pumpWidget(_wrap(onResult: (r) => result = r));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Enable notifications'));
      await tester.pumpAndSettle();

      expect(called, isTrue);
      expect(result, NotificationPrimingResult.granted);
    },
  );

  testWidgets(
    '"Enable notifications" reports requestDenied when the OS declines',
    (tester) async {
      useTallSurface(tester);
      PushService.debugOverrideRequestPermission(
        () async => NotificationPermissionResult.denied,
      );
      NotificationPrimingResult? result;

      await tester.pumpWidget(_wrap(onResult: (r) => result = r));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Enable notifications'));
      await tester.pumpAndSettle();

      expect(result, NotificationPrimingResult.requestDenied);
    },
  );

  testWidgets('swiping the sheet away reports dismissed, not declined', (
    tester,
  ) async {
    useTallSurface(tester);
    NotificationPrimingResult? result;

    await tester.pumpWidget(_wrap(onResult: (r) => result = r));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    // Tap outside the sheet — the modal barrier — rather than either button.
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();

    expect(result, NotificationPrimingResult.dismissed);
  });
}
