import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/widgets/save_bar.dart';

Widget _wrap(Widget child) =>
    MaterialApp(theme: NafiaTheme.light, home: Scaffold(body: child));

void main() {
  testWidgets('renders the label', (tester) async {
    await tester.pumpWidget(_wrap(SaveBar(label: 'Save', onPressed: () {})));
    expect(find.text('Save'), findsOneWidget);
  });

  testWidgets('tapping the button invokes onPressed', (tester) async {
    var tapped = false;
    await tester.pumpWidget(
      _wrap(SaveBar(label: 'Save', onPressed: () => tapped = true)),
    );

    await tester.tap(find.byType(ElevatedButton));
    expect(tapped, isTrue);
  });

  testWidgets('disabled when enabled is false', (tester) async {
    var tapped = false;
    await tester.pumpWidget(
      _wrap(
        SaveBar(
          label: 'Save',
          enabled: false,
          onPressed: () => tapped = true,
        ),
      ),
    );

    final button = tester.widget<ElevatedButton>(find.byType(ElevatedButton));
    expect(button.onPressed, isNull);
    await tester.tap(find.byType(ElevatedButton));
    expect(tapped, isFalse);
  });

  testWidgets('shows a spinner and disables tapping while loading', (
    tester,
  ) async {
    var tapped = false;
    await tester.pumpWidget(
      _wrap(
        SaveBar(label: 'Save', loading: true, onPressed: () => tapped = true),
      ),
    );

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('Save'), findsNothing);
    await tester.tap(find.byType(ElevatedButton));
    expect(tapped, isFalse);
  });
}
