import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/widgets/nafia_app_bar.dart';
import 'package:nafia/widgets/navigation/back_title_header.dart';
import 'package:nafia/widgets/navigation/header_back_button.dart';
import 'package:nafia/widgets/navigation/page_tab_header.dart';
import 'package:nafia/widgets/tap_scale_button.dart';

/// The banner on pushed pages (Recurring via [PageTabHeader], Budgets / Goals
/// via [BackTitleHeader]): the title shares the back button's centre line, and
/// the button sinks on press like every other round icon button.
void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  Widget wrap(Widget child) => MaterialApp(
    theme: NafiaTheme.light,
    home: Scaffold(
      body: Align(alignment: Alignment.topCenter, child: child),
    ),
  );

  double centreY(WidgetTester tester, Finder f) => tester.getCenter(f).dy;

  for (final t in [0.0, 0.5, 1.0]) {
    testWidgets('PageTabHeader: title is centred on the back button (t=$t)', (
      tester,
    ) async {
      await tester.pumpWidget(
        wrap(
          PageTabHeader(
            title: 'Recurring',
            tabs: const ['Upcoming', 'All'],
            selectedIndex: 0,
            onChanged: (_) {},
            onBack: () {},
            t: t,
          ),
        ),
      );

      expect(
        centreY(tester, find.text('Recurring')),
        closeTo(centreY(tester, find.byType(HeaderBackButton)), 0.5),
      );
    });
  }

  testWidgets('BackTitleHeader: title is centred on the back button', (
    tester,
  ) async {
    await tester.pumpWidget(wrap(const BackTitleHeader(title: 'Budgets')));

    expect(
      centreY(tester, find.text('Budgets')),
      closeTo(centreY(tester, find.byType(HeaderBackButton)), 0.5),
    );
  });

  testWidgets('the back button sinks on press, like other round buttons', (
    tester,
  ) async {
    var tapped = 0;
    await tester.pumpWidget(
      wrap(BackTitleHeader(title: 'Goals', onBack: () => tapped++)),
    );
    expect(
      find.descendant(
        of: find.byType(HeaderBackButton),
        matching: find.byType(TapScaleButton),
      ),
      findsOneWidget,
    );

    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(HeaderBackButton)),
    );
    // The ticker's first frame is its zero point, so run a few frames.
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 30));
    }
    final scale = tester
        .widgetList<Transform>(
          find.descendant(
            of: find.byType(HeaderBackButton),
            matching: find.byType(Transform),
          ),
        )
        .map((w) => w.transform.storage[0])
        .reduce((a, b) => a < b ? a : b);
    expect(scale, lessThan(1.0), reason: 'pressed state should be scaled down');

    await gesture.up();
    await tester.pumpAndSettle();
    expect(tapped, 1);
  });

  testWidgets('BackTitleHeader pins the status bar icons light', (
    tester,
  ) async {
    await tester.pumpWidget(wrap(const BackTitleHeader(title: 'Goals')));

    final region = tester.widget<AnnotatedRegion>(
      find.byWidgetPredicate((w) => w is AnnotatedRegion),
    );
    expect(region.value, BackTitleHeader.overlayStyle);
  });

  testWidgets(
    'NafiaAppBar is the banner: title and back button centred, actions on it',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: NafiaTheme.light,
          home: Scaffold(
            appBar: NafiaAppBar(
              title: 'Rules',
              actions: [
                HeaderActionButton(
                  icon: Icons.delete_outline_rounded,
                  semanticLabel: 'Delete rule',
                  onTap: () {},
                ),
              ],
            ),
            body: const SizedBox(),
          ),
        ),
      );

      expect(find.byType(BackTitleHeader), findsOneWidget);
      expect(find.text('Rules'), findsOneWidget);
      expect(
        centreY(tester, find.text('Rules')),
        closeTo(centreY(tester, find.byType(HeaderBackButton)), 0.5),
      );
      expect(
        centreY(tester, find.byType(HeaderActionButton)),
        closeTo(centreY(tester, find.byType(HeaderBackButton)), 0.5),
      );
    },
  );
}
