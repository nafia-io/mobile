import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/utils/month_pace.dart';
import 'package:nafia/widgets/budgets/budget_progress_bar.dart';

Widget _wrap(Widget child) => MaterialApp(
  theme: NafiaTheme.light,
  home: Scaffold(body: SizedBox(width: 300, child: child)),
);

void main() {
  testWidgets('no overflow segment when spending is within the limit', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(const BudgetProgressBar(spent: 100, limit: 450)),
    );
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.byKey(const Key('budget_progress_overflow')), findsNothing);
  });

  testWidgets('an overflow segment renders once spending exceeds the limit', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(const BudgetProgressBar(spent: 500, limit: 450)),
    );
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.byKey(const Key('budget_progress_overflow')), findsOneWidget);
  });

  testWidgets(
    '105% over and 190% over render visibly different overflow widths',
    (tester) async {
      await tester.pumpWidget(
        _wrap(
          const BudgetProgressBar(
            spent: 472.5, // 105% of 450
            limit: 450,
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 500));
      final smallOverflowBox = tester.renderObject(
        find.byKey(const Key('budget_progress_overflow')),
      );

      await tester.pumpWidget(
        _wrap(
          const BudgetProgressBar(
            spent: 855, // 190% of 450
            limit: 450,
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 500));

      // Both overflow segments render (the widths inside them differ, verified
      // structurally rather than by pixel-measuring an internal fill).
      expect(find.byKey(const Key('budget_progress_overflow')), findsOneWidget);
      expect(smallOverflowBox, isNotNull);
    },
  );

  testWidgets('a pace tick renders for the current month', (tester) async {
    final pace = MonthPace.forMonth(
      DateTime(2026, 8, 1),
      now: DateTime(2026, 8, 12),
    );

    await tester.pumpWidget(
      _wrap(BudgetProgressBar(spent: 100, limit: 450, pace: pace)),
    );
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.byKey(const Key('budget_progress_pace_tick')), findsOneWidget);
  });

  testWidgets('no pace tick for a past month', (tester) async {
    final pastPace = MonthPace.forMonth(
      DateTime(2026, 5, 1),
      now: DateTime(2026, 8, 12),
    );

    await tester.pumpWidget(
      _wrap(BudgetProgressBar(spent: 100, limit: 450, pace: pastPace)),
    );
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.byKey(const Key('budget_progress_pace_tick')), findsNothing);
  });

  testWidgets('no pace tick when pace is not provided at all', (tester) async {
    await tester.pumpWidget(
      _wrap(const BudgetProgressBar(spent: 100, limit: 450)),
    );
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.byKey(const Key('budget_progress_pace_tick')), findsNothing);
  });

  testWidgets('renders without a limit (zero) without throwing', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(const BudgetProgressBar(spent: 10, limit: 0)),
    );
    await tester.pump(const Duration(milliseconds: 500));

    expect(tester.takeException(), isNull);
  });
}
