import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/amanah.dart';
import 'package:nafia/providers/amanah_provider.dart';
import 'package:nafia/providers/goals_provider.dart';
import 'package:nafia/providers/monthly_summary_provider.dart';
import 'package:nafia/providers/subscription_provider.dart';
import 'package:nafia/screens/goals_screen.dart';
import 'package:nafia/widgets/app_empty_state.dart';
import 'package:nafia/widgets/dismissible_info_banner.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FixedGoals extends GoalsNotifier {
  @override
  GoalsState build() => const GoalsState(goals: [], isLoading: false);
}

class _FixedAmanah extends AmanahNotifier {
  final AmanahState fixed;
  _FixedAmanah(this.fixed);

  @override
  AmanahState build() => fixed;
}

AmanahRecord _debt(double amount) => AmanahRecord(
  id: 'd1',
  type: AmanahType.DEBT_OWED,
  description: 'Owed',
  amount: amount,
  counterparty: 'Ali',
  isPaid: false,
  paidAmount: 0,
  createdAt: 0,
  reportingAmount: amount,
  reportingPaidAmount: 0,
);

Future<void> _pump(
  WidgetTester tester, {
  List<AmanahRecord> debts = const [],
  Size size = const Size(393, 852),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        goalsProvider.overrideWith(_FixedGoals.new),
        amanahProvider.overrideWith(
          () => _FixedAmanah(AmanahState(records: debts, isLoading: false)),
        ),
        currentMonthlyApiSummaryProvider.overrideWithValue(
          MonthlySummary(
            totalIncome: 40,
            totalExpenses: 3835.24,
            netFlow: 40 - 3835.24,
            month: DateTime(2026, 9),
            transactionCount: 1,
          ),
        ),
        isReadOnlyProvider.overrideWithValue(false),
      ],
      child: MaterialApp(theme: NafiaTheme.light, home: const GoalsScreen()),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets(
    'the hero is what is available for goals, with income, expenses and debts',
    (tester) async {
      await _pump(tester, debts: [_debt(250)]);

      expect(find.text('AVAILABLE FOR GOALS'), findsOneWidget);
      expect(find.text('Income'), findsOneWidget);
      expect(find.text('Expenses'), findsOneWidget);
      expect(find.text('Debts'), findsOneWidget);
      expect(find.text(r'$250.00'), findsOneWidget);
    },
  );

  group('the "No goals yet" placeholder', () {
    testWidgets('is centred in the space left below the banner', (
      tester,
    ) async {
      await _pump(tester);

      final banner = tester.getRect(find.byType(DismissibleInfoBanner));
      final placeholder = tester.getRect(find.byType(AppEmptyState));
      final bottomOfScreen = tester.view.physicalSize.height;

      final above = placeholder.top - banner.bottom;
      final below = bottomOfScreen - placeholder.bottom;
      expect(
        (above - below).abs(),
        lessThan(1.0),
        reason: '$above above vs $below below',
      );
    });

    testWidgets('does not make the page scroll', (tester) async {
      await _pump(tester);

      final scrollable = tester.state<ScrollableState>(
        find.byType(Scrollable).first,
      );
      expect(scrollable.position.maxScrollExtent, 0);
    });
  });
}
