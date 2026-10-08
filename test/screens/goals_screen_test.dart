import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/amanah.dart';
import 'package:nafia/providers/amanah_provider.dart';
import 'package:nafia/models/goal.dart';
import 'package:nafia/providers/goal_plan_provider.dart';
import 'package:nafia/providers/goals_provider.dart';
import 'package:nafia/providers/monthly_summary_provider.dart';
import 'package:nafia/providers/subscription_provider.dart';
import 'package:nafia/screens/goals_screen.dart';
import 'package:nafia/widgets/app_empty_state.dart';
import 'package:nafia/widgets/navigation/back_title_header.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FixedGoals extends GoalsNotifier {
  final List<Goal> goals;
  _FixedGoals([this.goals = const []]);

  @override
  GoalsState build() => GoalsState(goals: goals, isLoading: false);
}

Goal _goal(String id, String name, {GoalType type = GoalType.save, GoalPlan? plan, int? completedAt}) => Goal(
  id: id,
  userId: 'u',
  name: name,
  emoji: '🎯',
  targetAmount: 1000,
  allocationPercent: 0,
  priority: 1,
  initialAmount: 0,
  currentAmount: 100,
  flowAmount: 100,
  confirmedAmount: 100,
  totalSpent: 0,
  createdAt: 0,
  type: type,
  plan: plan,
  completedAt: completedAt,
);

const _plan = GoalPlan(monthlyTarget: 200, setAsideSoFar: 50, status: GoalPlanStatus.onTrack, monthStatus: GoalPortionStatus.onPace, verdict: GoalOutlookVerdict.onTrack);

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
  List<Goal> goals = const [],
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
        goalsProvider.overrideWith(() => _FixedGoals(goals)),
        setAsideProvider.overrideWith((ref, m) async => throw Exception('not under test')),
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

  group('with goals', () {
    testWidgets('they are grouped into paying back and saving, a section of several totalled for the month', (tester) async {
      await _pump(
        tester,
        goals: [
          _goal('a', 'Pay back Karim', type: GoalType.paydown, plan: _plan),
          _goal('b', 'Egypt Trip', plan: _plan),
          _goal('d', 'Umrah', plan: _plan),
          _goal('c', 'Old car', completedAt: 1),
        ],
      );
      expect(find.text('PAYING BACK'), findsOneWidget);
      expect(find.text('SAVING'), findsOneWidget);
      expect(find.text('COMPLETED'), findsOneWidget);
      expect(find.text(r'$100 of $400 this month'), findsOneWidget, reason: 'only a section with several goals is totalled');
      expect(find.text('Pay back Karim'), findsOneWidget);
    });

    testWidgets('with no set-aside to report the top falls back to what is available for goals', (tester) async {
      await _pump(tester, goals: [_goal('b', 'Egypt Trip')], debts: [_debt(250)]);
      expect(find.text('AVAILABLE FOR GOALS'), findsOneWidget);
    });

    testWidgets('the explainer banner is gone: the list is the goals', (tester) async {
      await _pump(tester, goals: [_goal('b', 'Egypt Trip')]);
      expect(find.text('Goals are virtual'), findsNothing);
    });
  });

  group('the "No goals yet" placeholder', () {
    testWidgets('is centred in the space left below the header', (
      tester,
    ) async {
      await _pump(tester);

      final header = tester.getRect(find.byType(BackTitleHeader));
      final placeholder = tester.getRect(find.byType(AppEmptyState));
      final bottomOfScreen = tester.view.physicalSize.height;

      final above = placeholder.top - header.bottom;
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
