import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/widgets/animated_banner.dart';
import 'package:nafia/widgets/dismissible_info_banner.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _wrap(Widget child) => MaterialApp(
  theme: NafiaTheme.light,
  home: Scaffold(body: child),
);

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('shows title and message once the persisted flag resolves', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(
        const DismissibleInfoBanner(
          storageKey: 'test_banner',
          title: 'Heads up',
          message: 'Just an explanation.',
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Heads up'), findsOneWidget);
    expect(find.text('Just an explanation.'), findsOneWidget);
  });

  testWidgets('does not render before the SharedPreferences read resolves', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(
        const DismissibleInfoBanner(
          storageKey: 'test_banner',
          message: 'Just an explanation.',
        ),
      ),
    );
    // Deliberately not pumping past the async load — nothing should flash
    // in before it's known whether the banner was already dismissed.
    expect(find.text('Just an explanation.'), findsNothing);
  });

  testWidgets('tapping the close button collapses the banner away', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(
        const DismissibleInfoBanner(
          storageKey: 'test_banner',
          message: 'Just an explanation.',
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Just an explanation.'), findsOneWidget);
    expect(tester.getSize(find.byType(AnimatedBanner)).height, greaterThan(0));

    await tester.tap(find.byIcon(Icons.close_rounded));
    await tester.pumpAndSettle();

    // AnimatedBanner deliberately keeps its last child mounted (see its own
    // doc comment) so the exit animation has content to shrink/fade — so
    // dismissal is asserted via the collapsed size, not text absence.
    expect(tester.getSize(find.byType(AnimatedBanner)).height, 0);
  });

  testWidgets(
    'dismissal persists — a fresh mount for the same key stays hidden',
    (tester) async {
      await tester.pumpWidget(
        _wrap(
          const DismissibleInfoBanner(
            storageKey: 'test_banner_persist',
            message: 'Just an explanation.',
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pumpAndSettle();

      // Remount the widget tree entirely, simulating navigating back to the
      // screen (or a fresh app launch) after the flag was already persisted.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(
        _wrap(
          const DismissibleInfoBanner(
            storageKey: 'test_banner_persist',
            message: 'Just an explanation.',
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Just an explanation.'), findsNothing);
    },
  );

  testWidgets('a different storageKey is dismissed independently', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(
        const DismissibleInfoBanner(
          storageKey: 'banner_a',
          message: 'Banner A message.',
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.close_rounded));
    await tester.pumpAndSettle();

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(
      _wrap(
        const DismissibleInfoBanner(
          storageKey: 'banner_b',
          message: 'Banner B message.',
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Banner B message.'), findsOneWidget);
  });
}
