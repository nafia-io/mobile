import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/report_query.dart';
import 'package:nafia/widgets/nafia_switch.dart';
import 'package:nafia/widgets/reports/report_group_by_toggle.dart';

void main() {
  Future<void> pump(
    WidgetTester tester, {
    ReportGroupBy value = ReportGroupBy.category,
    ValueChanged<ReportGroupBy>? onChanged,
  }) {
    return tester.pumpWidget(
      MaterialApp(
        theme: NafiaTheme.light,
        home: Scaffold(
          body: Center(
            child: ReportGroupByToggle(
              value: value,
              onChanged: onChanged ?? (_) {},
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('shows both options as icons, with no text', (tester) async {
    await pump(tester);

    expect(find.byIcon(Icons.category_rounded), findsOneWidget);
    expect(find.byIcon(Icons.storefront_rounded), findsOneWidget);
    expect(find.byType(Text), findsNothing);
  });

  testWidgets('every option is a full 48dp touch target', (tester) async {
    await pump(tester);

    for (final option in ReportGroupBy.values) {
      final size = tester.getSize(
        find.byKey(ValueKey('groupBy-${option.name}')),
      );
      expect(size.width, greaterThanOrEqualTo(48));
      expect(size.height, greaterThanOrEqualTo(48));
    }
  });

  testWidgets('the selected option is the one the highlight sits behind', (
    tester,
  ) async {
    await pump(tester);
    final indicator = find.byKey(const ValueKey('groupByIndicator'));

    expect(
      tester.getCenter(indicator).dy,
      closeTo(tester.getCenter(find.byIcon(Icons.category_rounded)).dy, 0.5),
    );

    await pump(tester, value: ReportGroupBy.merchant);
    await tester.pump(NafiaSwitch.duration + const Duration(milliseconds: 50));

    expect(
      tester.getCenter(indicator).dy,
      closeTo(tester.getCenter(find.byIcon(Icons.storefront_rounded)).dy, 0.5),
    );
  });

  testWidgets(
    'tapping the other option asks for it; tapping the selected one does nothing',
    (tester) async {
      final picked = <ReportGroupBy>[];
      await pump(tester, onChanged: picked.add);

      await tester.tap(find.byKey(const ValueKey('groupBy-category')));
      expect(picked, isEmpty);

      await tester.tap(find.byKey(const ValueKey('groupBy-merchant')));
      expect(picked, [ReportGroupBy.merchant]);
    },
  );

  testWidgets(
    'names the options for assistive tech, and says which is selected',
    (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, value: ReportGroupBy.merchant);

      expect(
        tester.getSemantics(find.byKey(const ValueKey('groupBy-merchant'))),
        matchesSemantics(
          label: 'Display by Merchant',
          isButton: true,
          isSelected: true,
          hasSelectedState: true,
          hasTapAction: false,
          hasEnabledState: false,
          isEnabled: false,
        ),
      );
      expect(find.bySemanticsLabel('Display by Category'), findsOneWidget);
      handle.dispose();
    },
  );
}
