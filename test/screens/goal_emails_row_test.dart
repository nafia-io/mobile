import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/providers/goal_emails_provider.dart';
import 'package:nafia/screens/notification_settings_screen.dart';
import 'package:nafia/widgets/nafia_switch.dart';

Future<void> _pump(WidgetTester tester) async {
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(theme: NafiaTheme.light, home: const Scaffold(body: GoalEmailsRow())),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  tearDown(() {
    GoalEmailsNotifier.fetchApi = () async => true;
    GoalEmailsNotifier.setApi = (e) async => e;
  });

  testWidgets('shows what the server holds', (tester) async {
    GoalEmailsNotifier.fetchApi = () async => false;
    await _pump(tester);
    expect(find.text('Monthly goals email'), findsOneWidget);
    expect(tester.widget<NafiaSwitch>(find.byType(NafiaSwitch)).value, isFalse);
  });

  testWidgets('switching it saves the choice', (tester) async {
    final saved = <bool>[];
    GoalEmailsNotifier.fetchApi = () async => true;
    GoalEmailsNotifier.setApi = (e) async {
      saved.add(e);
      return e;
    };
    await _pump(tester);
    await tester.tap(find.byType(NafiaSwitch));
    await tester.pumpAndSettle();
    expect(saved, [false]);
    expect(tester.widget<NafiaSwitch>(find.byType(NafiaSwitch)).value, isFalse);
  });

  testWidgets('a refused save puts the switch back and says so', (tester) async {
    GoalEmailsNotifier.fetchApi = () async => true;
    GoalEmailsNotifier.setApi = (e) async => throw Exception('offline');
    await _pump(tester);
    await tester.tap(find.byType(NafiaSwitch));
    await tester.pumpAndSettle();
    expect(tester.widget<NafiaSwitch>(find.byType(NafiaSwitch)).value, isTrue);
    expect(find.text("Couldn't save that change. Please try again."), findsOneWidget);
    await tester.pump(const Duration(seconds: 8));
  });
}
