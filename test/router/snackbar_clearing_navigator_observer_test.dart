import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/router/snackbar_clearing_navigator_observer.dart';

void main() {
  testWidgets('a route pushed on top clears an active SnackBar', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        navigatorObservers: [SnackBarClearingNavigatorObserver()],
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () {
                  ScaffoldMessenger.of(
                    context,
                  ).showSnackBar(const SnackBar(content: Text('Hello')));
                },
                child: const Text('show'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('show'));
    await tester.pumpAndSettle();
    expect(find.text('Hello'), findsOneWidget);

    // Push a new route on top — this is the "expand transaction" case:
    // some other popover opening while a confirmation SnackBar is showing.
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    navigator.push(
      MaterialPageRoute(builder: (_) => const Scaffold(body: Text('Next'))),
    );
    await tester.pumpAndSettle();

    expect(find.text('Hello'), findsNothing);
  });

  testWidgets('does nothing when no SnackBar is showing', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        navigatorObservers: [SnackBarClearingNavigatorObserver()],
        home: const Scaffold(body: Text('Home')),
      ),
    );

    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    navigator.push(
      MaterialPageRoute(builder: (_) => const Scaffold(body: Text('Next'))),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Next'), findsOneWidget);
  });
}
