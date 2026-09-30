import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/utils/budget_status.dart';
import 'package:nafia/utils/month_pace.dart';

void main() {
  MonthPace paceOnDay(int day, {int daysInMonth = 31}) {
    // August 2026 has 31 days; pick a base month with the right length.
    final month = daysInMonth == 31
        ? DateTime(2026, 8, 1)
        : DateTime(2026, 4, 1);
    return MonthPace.forMonth(
      month,
      now: DateTime(month.year, month.month, day),
    );
  }

  group('budgetStatusFor', () {
    test('over: spent exceeds the limit outright, regardless of pace', () {
      final status = budgetStatusFor(
        spent: 500.0,
        limit: 450.0,
        pace: paceOnDay(5),
      );
      expect(status, BudgetStatus.over);
    });

    test(
      'atRisk: not over yet, but current pace projects past the limit by month end',
      () {
        // Day 8 of 31: elapsed ~26%. $300 of $450 spent already projects to
        // ~$1163 by month end — a plain 67%-used reading looks fine, but the
        // pace projection catches it.
        final status = budgetStatusFor(
          spent: 300.0,
          limit: 450.0,
          pace: paceOnDay(8),
        );
        expect(status, BudgetStatus.atRisk);
      },
    );

    test(
      'watch: heavily used but pace projection does not exceed the limit',
      () {
        // Day 28 of 31: elapsed ~90%. $350 of $450 is 78% used (>=75% watch
        // threshold) but projects to ~$388 by month end — under the limit,
        // so this is a plain "watch", not "atRisk".
        final status = budgetStatusFor(
          spent: 350.0,
          limit: 450.0,
          pace: paceOnDay(28),
        );
        expect(status, BudgetStatus.watch);
      },
    );

    test(
      'onTrack: comfortably under both the percentage and pace thresholds',
      () {
        final status = budgetStatusFor(
          spent: 100.0,
          limit: 450.0,
          pace: paceOnDay(15),
        );
        expect(status, BudgetStatus.onTrack);
      },
    );

    test(
      'a past month never reports atRisk — pace projection is only meaningful mid-month',
      () {
        final pastMonthPace = MonthPace.forMonth(
          DateTime(2026, 5, 1),
          now: DateTime(2026, 8, 12),
        );
        final status = budgetStatusFor(
          spent: 300.0,
          limit: 450.0,
          pace: pastMonthPace,
        );
        expect(status, isNot(BudgetStatus.atRisk));
      },
    );

    test('a future month with zero elapsed days does not divide by zero', () {
      final futureMonthPace = MonthPace.forMonth(
        DateTime(2026, 12, 1),
        now: DateTime(2026, 8, 12),
      );
      expect(
        () => budgetStatusFor(spent: 0.0, limit: 450.0, pace: futureMonthPace),
        returnsNormally,
      );
    });

    test(
      'a zero or negative limit is onTrack rather than dividing by zero',
      () {
        final status = budgetStatusFor(
          spent: 10.0,
          limit: 0.0,
          pace: paceOnDay(10),
        );
        expect(status, BudgetStatus.onTrack);
      },
    );
  });

  group('colorForBudgetStatus', () {
    for (final entry in {
      'light': () => NafiaTheme.light,
      'dark': () => NafiaTheme.dark,
    }.entries) {
      testWidgets(
        '${entry.key}: maps each status to that theme\'s semantic color',
        (tester) async {
          final theme = entry.value();
          late BuildContext ctx;
          await tester.pumpWidget(
            MaterialApp(
              theme: theme,
              home: Builder(
                builder: (context) {
                  ctx = context;
                  return const SizedBox.shrink();
                },
              ),
            ),
          );
          final nc = theme.extension<NafiaThemeExt>()!;
          expect(colorForBudgetStatus(ctx, BudgetStatus.over), nc.negative);
          expect(colorForBudgetStatus(ctx, BudgetStatus.atRisk), nc.warning);
          expect(colorForBudgetStatus(ctx, BudgetStatus.watch), nc.warning);
          expect(colorForBudgetStatus(ctx, BudgetStatus.onTrack), nc.positive);
        },
      );
    }
  });
}
