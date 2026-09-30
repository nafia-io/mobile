import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/widgets/navigation/collapsing_scroll_header.dart';
import 'package:nafia/widgets/navigation/scaffold_with_nav_bar.dart';

/// The header's body viewport is a constant height translated *down* by the
/// collapse travel, so its bottom `travel` pixels are clipped away whenever
/// the header is expanded — and a list shorter than `collapseExtent` can never
/// collapse it, so those pixels are gone for good. The header hands that lost
/// space to the child as a bottom padding inset instead.
void main() {
  Widget host({
    required double expanded,
    required double collapsed,
    required Widget child,
  }) {
    return MaterialApp(
      home: MediaQuery(
        // A real device inset, so the test proves the travel is *added* to
        // what's already there rather than replacing it.
        data: const MediaQueryData(padding: EdgeInsets.only(bottom: 34)),
        child: CollapsingScrollHeader(
          collapseExtent: 240,
          expandedExtent: expanded,
          collapsedExtent: collapsed,
          headerBuilder: (context, t) => SizedBox(height: expanded),
          child: child,
        ),
      ),
    );
  }

  testWidgets('hands the collapse travel to the child as bottom padding', (
    tester,
  ) async {
    late EdgeInsets seen;
    await tester.pumpWidget(
      host(
        expanded: 124,
        collapsed: 58,
        child: Builder(
          builder: (context) {
            seen = MediaQuery.paddingOf(context);
            return const SizedBox.expand();
          },
        ),
      ),
    );

    // 34 (the device's own inset) + 66 (124 - 58 of clipped travel).
    expect(seen.bottom, 100);
  });

  testWidgets(
    'that padding flows into navBarClearance, so a tab clears both the bar and the clip',
    (tester) async {
      late double clearance;
      await tester.pumpWidget(
        host(
          expanded: 124,
          collapsed: 58,
          child: Builder(
            builder: (context) {
              clearance = context.navBarClearance;
              return const SizedBox.expand();
            },
          ),
        ),
      );

      // navBarClearance is just the inherited bottom padding (see
      // scaffold_with_nav_bar_test.dart for why it no longer adds
      // kNafiaNavBarHeight on top) — the device inset (34) + the travel (66).
      expect(clearance, 34 + 66);
    },
  );

  testWidgets('a header with no travel leaves the inset untouched', (
    tester,
  ) async {
    late EdgeInsets seen;
    await tester.pumpWidget(
      host(
        expanded: 58,
        collapsed: 58,
        child: Builder(
          builder: (context) {
            seen = MediaQuery.paddingOf(context);
            return const SizedBox.expand();
          },
        ),
      ),
    );

    expect(seen.bottom, 34);
  });
}
