import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/insights_query.dart';
import 'package:nafia/models/tag.dart';
import 'package:nafia/widgets/insights/insights_tag_filter_sheet.dart';

const _tags = [
  Tag(id: 'tag_umrah', name: 'Umrah', color: '#1D4ED8'),
  Tag(id: 'tag_ramadan', name: 'Ramadan', color: '#C4962A'),
  Tag(id: 'tag_family', name: 'Family', color: '#059669'),
];

/// Opens the sheet and hands back a future for whatever it resolves to.
Future<Future<InsightsTagScope?>> _open(
  WidgetTester tester, {
  InsightsTagScope selected = InsightsTagScope.none,
  List<Tag> tags = _tags,
  double textScale = 1.0,
}) async {
  late Future<InsightsTagScope?> result;
  await tester.pumpWidget(
    MaterialApp(
      theme: NafiaTheme.light,
      home: MediaQuery(
        data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
        child: Scaffold(
          body: Builder(
            builder: (ctx) => TextButton(
              onPressed: () => result = showInsightsTagFilterSheet(
                ctx,
                tags: tags,
                selected: selected,
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return result;
}

void main() {
  testWidgets('opens with the current scope already ticked', (tester) async {
    await _open(tester, selected: InsightsTagScope(['tag_ramadan']));

    expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);
    expect(find.byIcon(Icons.circle_outlined), findsNWidgets(2));
    expect(find.text('1 selected'), findsOneWidget);
  });

  testWidgets('Apply returns exactly what was ticked', (tester) async {
    final result = await _open(tester);

    await tester.tap(find.text('Umrah'));
    await tester.tap(find.text('Family'));
    await tester.pump();
    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();

    expect(await result, InsightsTagScope(['tag_umrah', 'tag_family']));
  });

  testWidgets(
    'Reset applies the empty scope rather than only clearing the list',
    (tester) async {
      // "Reset" that empties the ticks but still needs an Apply tap is a button
      // that looks done and isn't.
      final result = await _open(
        tester,
        selected: InsightsTagScope(['tag_umrah']),
      );

      await tester.tap(find.text('Reset'));
      await tester.pumpAndSettle();

      expect(await result, InsightsTagScope.none);
    },
  );

  testWidgets('dismissing abandons the change, it does not mean "none"', (
    tester,
  ) async {
    // The rule every committing sheet in this app follows.
    final result = await _open(
      tester,
      selected: InsightsTagScope(['tag_umrah']),
    );

    Navigator.of(tester.element(find.text('Apply'))).pop();
    await tester.pumpAndSettle();

    expect(await result, isNull);
  });

  testWidgets('the copy says ANY, not ALL, once more than one tag is picked', (
    tester,
  ) async {
    // The Wallet list's tag filter is ALL; someone who has used it will assume
    // this one is too unless told otherwise.
    await _open(
      tester,
      selected: InsightsTagScope(['tag_umrah', 'tag_family']),
    );

    expect(find.textContaining('any of these 2 tags'), findsOneWidget);
  });

  testWidgets('survives a narrow screen at a large text scale', (tester) async {
    tester.view.physicalSize = const Size(320 * 3, 800 * 3);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    await _open(
      tester,
      tags: const [
        Tag(id: 'tag_long', name: 'Ramadan groceries 1447', color: '#C4962A'),
      ],
      textScale: 1.6,
    );

    expect(tester.takeException(), isNull);
  });
}
