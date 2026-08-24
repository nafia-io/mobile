import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/widgets/fetch_error.dart';

Widget _wrap(Widget child) => MaterialApp(
  theme: NafiaTheme.light,
  home: Scaffold(body: child),
);

void main() {
  testWidgets('renders the default title, subtitle, and a Retry button', (
    tester,
  ) async {
    await tester.pumpWidget(_wrap(FetchErrorState(onRetry: () {})));

    expect(find.text('Looks like the server went on Umrah.'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
  });

  testWidgets('accepts a custom title and subtitle', (tester) async {
    await tester.pumpWidget(
      _wrap(
        FetchErrorState(
          onRetry: () {},
          title: 'Custom title',
          subtitle: 'Custom subtitle',
        ),
      ),
    );

    expect(find.text('Custom title'), findsOneWidget);
    expect(find.text('Custom subtitle'), findsOneWidget);
  });

  testWidgets('tapping Retry invokes onRetry', (tester) async {
    var tapped = false;
    await tester.pumpWidget(
      _wrap(FetchErrorState(onRetry: () => tapped = true)),
    );

    await tester.tap(find.text('Retry'));
    expect(tapped, isTrue);
  });

  testWidgets(
    'the Retry button stays compact, overriding the app-wide full-width OutlinedButton default',
    (tester) async {
      // NafiaTheme's global outlinedButtonTheme sets
      // minimumSize: Size(double.infinity, 52) for full-width actions like
      // "Delete category" -- Retry is a secondary action and must not
      // inherit that, or it renders as a banner stretching edge to edge.
      await tester.pumpWidget(_wrap(FetchErrorState(onRetry: () {})));

      final button = tester.widget<OutlinedButton>(find.byType(OutlinedButton));
      final minimumSize = button.style?.minimumSize?.resolve({});

      expect(minimumSize, isNotNull);
      expect(minimumSize!.width, isNot(double.infinity));

      final renderBox = tester.renderObject<RenderBox>(
        find.byType(OutlinedButton),
      );
      expect(renderBox.size.width, lessThan(400));
    },
  );

  testWidgets('pads title/subtitle away from the screen edges', (tester) async {
    await tester.pumpWidget(_wrap(FetchErrorState(onRetry: () {})));

    final padding = tester.widget<Padding>(find.byType(Padding).first);
    expect(padding.padding.horizontal, greaterThan(0));
  });
}
