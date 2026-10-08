import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/amanah.dart';
import 'package:nafia/models/goal.dart';
import 'package:nafia/providers/amanah_provider.dart';
import 'package:nafia/providers/auth_provider.dart';
import 'package:nafia/providers/goals_provider.dart';
import 'package:nafia/widgets/deen/deen_widgets.dart';

class _Amanah extends AmanahNotifier {
  final List<AmanahRecord> records;
  Map<String, Object?>? created;
  _Amanah(this.records);

  @override
  AmanahState build() => AmanahState(records: records, isLoading: false);

  @override
  Future<AmanahRecord?> create({
    required String type,
    required String description,
    required double amount,
    required String counterparty,
    String? dueDate,
    String? notes,
    String? currency,
    bool createGoal = false,
    String? goalIcon,
  }) async {
    created = {'type': type, 'counterparty': counterparty, 'amount': amount, 'createGoal': createGoal};
    return null;
  }
}

class _Goals extends GoalsNotifier {
  final List<Goal> goals;
  _Goals(this.goals);
  @override
  GoalsState build() => GoalsState(goals: goals, isLoading: false);
}

AmanahRecord _debt(String id, {String? goalId, String? due, String who = 'Ahmed'}) => AmanahRecord(
  id: id,
  type: AmanahType.DEBT_OWED,
  description: 'Car repair',
  amount: 1200,
  counterparty: who,
  dueDate: due,
  isPaid: false,
  paidAmount: 0,
  createdAt: 0,
  goalId: goalId,
);

Goal _goal() => const Goal(
  id: 'g1',
  userId: 'u',
  name: 'Pay back Ahmed',
  emoji: '🎯',
  targetAmount: 1200,
  allocationPercent: 0,
  priority: 1,
  initialAmount: 0,
  currentAmount: 0,
  flowAmount: 0,
  confirmedAmount: 0,
  totalSpent: 0,
  createdAt: 0,
  type: GoalType.paydown,
  amanahId: 'd1',
  plan: GoalPlan(monthlyTarget: 400, setAsideSoFar: 0, status: GoalPlanStatus.onTrack),
);

Future<_Amanah> _pumpList(WidgetTester tester, List<AmanahRecord> records, List<Goal> goals) async {
  tester.view.physicalSize = const Size(402, 874);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final amanah = _Amanah(records);
  final router = GoRouter(routes: [
    GoRoute(path: '/', builder: (_, _) => const Scaffold(body: AmanaSubTabBody(subTab: AmanaSubTab.debtsOwed))),
    GoRoute(path: '/goals/new', builder: (_, s) => Text('new goal for ${s.uri.queryParameters['amanahId']}')),
    GoRoute(path: '/goals/:id', builder: (_, s) => Text('goal ${s.pathParameters['id']}')),
  ]);
  await tester.pumpWidget(ProviderScope(
    overrides: [
      amanahProvider.overrideWith(() => amanah),
      goalsProvider.overrideWith(() => _Goals(goals)),
      primaryCurrencyProvider.overrideWithValue('USD'),
    ],
    child: MaterialApp.router(theme: NafiaTheme.light, routerConfig: router),
  ));
  await tester.pumpAndSettle();
  return amanah;
}

void main() {
  testWidgets('a debt with a goal shows it, with its monthly plan, and opens it', (tester) async {
    await _pumpList(tester, [_debt('d1', goalId: 'g1', due: '2030-12-15')], [_goal()]);
    expect(find.byKey(const Key('debt-goal-chip')), findsOneWidget);
    expect(find.textContaining('Pay back Ahmed'), findsWidgets);
    expect(find.textContaining(r'$400.00 a month'), findsOneWidget);
    expect(find.byKey(const Key('debt-create-goal')), findsNothing);
    await tester.tap(find.byKey(const Key('debt-goal-chip')));
    await tester.pumpAndSettle();
    expect(find.text('goal g1'), findsOneWidget);
  });

  testWidgets('a debt without one offers to create it, and says why a missing date matters', (tester) async {
    await _pumpList(tester, [_debt('d2')], const []);
    expect(find.byKey(const Key('debt-goal-chip')), findsNothing);
    expect(find.textContaining('No date, so the whole balance'), findsOneWidget);
    await tester.tap(find.byKey(const Key('debt-create-goal')));
    await tester.pumpAndSettle();
    expect(find.text('new goal for d2'), findsOneWidget);
  });

  testWidgets('a debt that has a date is not nagged about one', (tester) async {
    await _pumpList(tester, [_debt('d3', due: '2030-12-15')], const []);
    expect(find.textContaining('No date, so the whole balance'), findsNothing);
    expect(find.byKey(const Key('debt-create-goal')), findsOneWidget);
  });

  group('the add-debt sheet', () {
    Future<_Amanah> openSheet(WidgetTester tester, AmanahType type) async {
      tester.view.physicalSize = const Size(402, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final amanah = _Amanah(const []);
      await tester.pumpWidget(ProviderScope(
        overrides: [
          amanahProvider.overrideWith(() => amanah),
          primaryCurrencyProvider.overrideWithValue('USD'),
        ],
        child: MaterialApp(
          theme: NafiaTheme.light,
          home: Builder(builder: (ctx) => Scaffold(body: Center(child: TextButton(onPressed: () => showAmanahRecordSheet(ctx, type: type), child: const Text('open'))))),
        ),
      ));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      return amanah;
    }

    testWidgets('a debt offers a pay-down goal, off by default', (tester) async {
      await openSheet(tester, AmanahType.DEBT_OWED);
      await tester.ensureVisible(find.byKey(const Key('amanah-paydown-toggle')));
      expect(find.byKey(const Key('amanah-paydown-toggle')), findsOneWidget);
      expect(find.byKey(const Key('amanah-paydown-monthly')), findsNothing);
    });

    testWidgets('a loan given has no goal to offer', (tester) async {
      await openSheet(tester, AmanahType.LOAN_GIVEN);
      expect(find.byKey(const Key('amanah-paydown-toggle')), findsNothing);
    });

    testWidgets('turned on without a date it says a date is needed to spread it out', (tester) async {
      await openSheet(tester, AmanahType.DEBT_OWED);
      await tester.ensureVisible(find.byKey(const Key('amanah-paydown-toggle')));
      await tester.tap(find.descendant(of: find.byKey(const Key('amanah-paydown-toggle')), matching: find.byType(GestureDetector)).first);
      await tester.pumpAndSettle();
      expect(find.textContaining('Add a payback date'), findsOneWidget);
    });

    testWidgets('saving with it on asks the server for the goal too', (tester) async {
      final amanah = await openSheet(tester, AmanahType.DEBT_OWED);
      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), 'Car repair');
      await tester.enterText(fields.at(1), '1200');
      await tester.enterText(fields.at(2), 'Ahmed');
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('amanah-paydown-toggle')));
      await tester.tap(find.descendant(of: find.byKey(const Key('amanah-paydown-toggle')), matching: find.byType(GestureDetector)).first);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Save Record'));
      await tester.tap(find.text('Save Record'));
      await tester.pumpAndSettle();
      expect(amanah.created, {'type': 'DEBT_OWED', 'counterparty': 'Ahmed', 'amount': 1200.0, 'createGoal': true});
    });

    testWidgets('saving with it off creates only the debt', (tester) async {
      final amanah = await openSheet(tester, AmanahType.DEBT_OWED);
      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), 'Car repair');
      await tester.enterText(fields.at(1), '1200');
      await tester.enterText(fields.at(2), 'Ahmed');
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Save Record'));
      await tester.tap(find.text('Save Record'));
      await tester.pumpAndSettle();
      expect(amanah.created!['createGoal'], false);
    });
  });
}
