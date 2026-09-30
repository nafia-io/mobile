import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/widgets/switch_row.dart';

Widget _wrap(Widget child) => MaterialApp(
  theme: NafiaTheme.light,
  home: Scaffold(body: child),
);

void main() {
  testWidgets('renders the title and subtitle', (tester) async {
    await tester.pumpWidget(
      _wrap(
        SwitchRow(
          title: 'Treat as sadaqah',
          subtitle: 'Spending here counts toward your sadaqah total',
          value: false,
          onChanged: (_) {},
        ),
      ),
    );

    expect(find.text('Treat as sadaqah'), findsOneWidget);
    expect(
      find.text('Spending here counts toward your sadaqah total'),
      findsOneWidget,
    );
  });

  testWidgets('tapping anywhere on the row toggles it exactly once', (
    tester,
  ) async {
    final calls = <bool>[];
    await tester.pumpWidget(
      _wrap(
        SwitchRow(
          title: 'Treat as sadaqah',
          subtitle: 'Spending here counts toward your sadaqah total',
          value: false,
          onChanged: calls.add,
        ),
      ),
    );

    // Tap the label text, nowhere near the switch itself.
    await tester.tap(find.text('Treat as sadaqah'));
    expect(calls, [true]);
  });

  testWidgets('tapping directly on the switch does not double-toggle', (
    tester,
  ) async {
    final calls = <bool>[];
    await tester.pumpWidget(
      _wrap(
        SwitchRow(
          title: 'Treat as sadaqah',
          subtitle: 'Spending here counts toward your sadaqah total',
          value: false,
          onChanged: calls.add,
        ),
      ),
    );

    // The switch is IgnorePointer-wrapped (hence warnIfMissed: false — the
    // tap deliberately lands on ignored pointer geometry), so this must be
    // caught by the row's own InkWell exactly once, not fire both handlers.
    await tester.tap(find.byType(AnimatedContainer), warnIfMissed: false);
    expect(calls, [true]);
  });

  testWidgets('toggling off calls onChanged with false', (tester) async {
    final calls = <bool>[];
    await tester.pumpWidget(
      _wrap(
        SwitchRow(
          title: 'Treat as sadaqah',
          subtitle: 'Spending here counts toward your sadaqah total',
          value: true,
          onChanged: calls.add,
        ),
      ),
    );

    await tester.tap(find.text('Treat as sadaqah'));
    expect(calls, [false]);
  });
}
