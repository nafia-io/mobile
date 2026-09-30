import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/widgets/navigation/scaffold_with_nav_bar.dart';

/// [ScaffoldWithNavBar] sets `extendBody: true`, and Flutter's own
/// `extendBody` contract already rewrites the body's
/// `MediaQuery.padding.bottom` to the *rendered* height of
/// `bottomNavigationBar` — nothing raw about it. [navBarClearance] must
/// treat that value as the whole answer, not as a bare device inset needing
/// [kNafiaNavBarHeight] added on top — doing so double-counted the pill and
/// pushed every empty state under the shell a whole pill-height too high.
///
/// [navBarSideFabBottom] deliberately does *not* get the same treatment —
/// see its own doc comment in scaffold_with_nav_bar.dart for why deriving
/// it from the corrected [navBarClearance] actually breaks the FAB (it ends
/// up overlapping, and rendering behind, the pill's own footprint).
void main() {
  Future<double> pumpClearance(
    WidgetTester tester, {
    required double deviceInset,
  }) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    tester.view.padding = FakeViewPadding(bottom: deviceInset);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPadding);

    late double clearance;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          extendBody: true,
          body: Builder(
            builder: (context) {
              clearance = context.navBarClearance;
              return const SizedBox.expand();
            },
          ),
          // Mirrors _NafiaNavBar's own shape: SafeArea(top: false) +
          // kNafiaNavPillVMargin + kNafiaNavPillHeight + kNafiaNavPillVMarginBottom.
          bottomNavigationBar: const SafeArea(
            top: false,
            child: Padding(
              padding: EdgeInsets.only(
                top: kNafiaNavPillVMargin,
                bottom: kNafiaNavPillVMarginBottom,
              ),
              child: SizedBox(height: kNafiaNavPillHeight),
            ),
          ),
        ),
      ),
    );
    return clearance;
  }

  testWidgets(
    'navBarClearance is exactly the real pill height, not the pill height twice',
    (tester) async {
      final clearance = await pumpClearance(tester, deviceInset: 34);

      // The real, on-screen height of the nav bar: the device's own bottom
      // inset plus the pill and its margins — never kNafiaNavBarHeight added
      // a second time on top of that.
      expect(clearance, 34 + kNafiaNavBarHeight);
    },
  );

  testWidgets(
    'navBarSideFabBottom keeps floating just above the pill with a small gap, unaffected by the navBarClearance fix',
    (tester) async {
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1.0;
      tester.view.padding = const FakeViewPadding(bottom: 34);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPadding);

      late double fabBottom;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            extendBody: true,
            body: Builder(
              builder: (context) {
                fabBottom = context.navBarSideFabBottom;
                return const SizedBox.expand();
              },
            ),
            bottomNavigationBar: const SafeArea(
              top: false,
              child: Padding(
                padding: EdgeInsets.only(
                  top: kNafiaNavPillVMargin,
                  bottom: kNafiaNavPillVMarginBottom,
                ),
                child: SizedBox(height: kNafiaNavPillHeight),
              ),
            ),
          ),
        ),
      );

      // The already-inflated MediaQuery value (device inset + the bar's full
      // rendered height) plus half the (pill height − FAB diameter) — this is
      // what actually keeps the FAB clear above the pill rather than
      // overlapping it; it must NOT equal navBarClearance's own
      // "centered on the pill" shape.
      expect(
        fabBottom,
        (34 + kNafiaNavBarHeight) +
            (kNafiaNavPillHeight - kNafiaSideFabDiameter) / 2,
      );
    },
  );
}
