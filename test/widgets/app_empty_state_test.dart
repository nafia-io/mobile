import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/widgets/app_empty_state.dart';

void main() {
  // Regression coverage: an earlier per-screen empty state duplicated this
  // shape with a Column that had no mainAxisSize set, defaulting to
  // MainAxisSize.max. That's invisible inside a ListView (children get
  // infinite constraints there, so Max falls back to content-sizing), but
  // once centered via Center under a finite-but-loose bound (e.g.
  // SliverFillRemaining(hasScrollBody: false) + Center, the pattern used to
  // vertically center an empty state on a full screen), it greedily filled
  // the entire available height instead of staying compact. AppEmptyState
  // sets mainAxisSize.min itself so every screen using it is safe by
  // construction — this test guards that from regressing.
  testWidgets(
    'stays its natural compact size when centered in a finite-but-loose viewport',
    (tester) async {
      tester.view.physicalSize = const Size(400, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          theme: NafiaTheme.light,
          home: Scaffold(
            body: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: AppEmptyState(
                      icon: Icons.info_outline_rounded,
                      title: 'Nothing here yet',
                      message: 'A short description of the empty state.',
                      buttonLabel: 'Do Something',
                      onButtonTap: () {},
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final size = tester.getSize(find.byType(AppEmptyState));
      expect(size.height, lessThan(500));
    },
  );

  testWidgets('renders no button when the CTA is omitted', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: NafiaTheme.light,
        home: const Scaffold(
          body: Center(
            child: AppEmptyState(
              icon: Icons.info_outline_rounded,
              title: 'Nothing here yet',
              message: 'A short description of the empty state.',
            ),
          ),
        ),
      ),
    );

    expect(find.byType(InkWell), findsNothing);
    expect(find.text('Nothing here yet'), findsOneWidget);
  });

  testWidgets('tapping the button invokes onButtonTap', (tester) async {
    var tapped = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: NafiaTheme.light,
        home: Scaffold(
          body: Center(
            child: AppEmptyState(
              icon: Icons.info_outline_rounded,
              title: 'Nothing here yet',
              message: 'A short description of the empty state.',
              buttonLabel: 'Do Something',
              onButtonTap: () => tapped = true,
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Do Something'));
    expect(tapped, isTrue);
  });
}
