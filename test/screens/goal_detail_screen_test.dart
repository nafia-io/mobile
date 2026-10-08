import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/amanah.dart';
import 'package:nafia/models/goal.dart';
import 'package:nafia/models/goal_monthly_contribution.dart';
import 'package:nafia/models/goal_outlook.dart';
import 'package:nafia/models/goal_preview.dart';
import 'package:nafia/models/goal_contribution.dart';
import 'package:nafia/models/transaction.dart';
import 'package:nafia/providers/amanah_provider.dart';
import 'package:nafia/providers/auth_provider.dart';
import 'package:nafia/providers/goal_history_provider.dart';
import 'package:nafia/providers/goal_plan_provider.dart';
import 'package:nafia/providers/goals_provider.dart';
import 'package:nafia/providers/goal_contributions_provider.dart';
import 'package:nafia/providers/paged_notifier.dart';
import 'package:nafia/screens/goal_detail_screen.dart';
import 'package:nafia/widgets/goals/create/projection_chart.dart';
import 'package:nafia/widgets/goals/goal_outlook_card.dart';
import 'package:nafia/widgets/wallet_transaction_card.dart';
import 'package:nafia/widgets/animated_sliver_list.dart';
import 'package:nafia/widgets/goals/goal_contribution_widgets.dart';

class _Goals extends GoalsNotifier {
  final List<Goal> goals;
  _Goals(this.goals);
  final updates = <Map<String, Object?>>[];
  int fetches = 0;
  @override
  GoalsState build() => GoalsState(goals: goals, isLoading: false);

  @override
  Future<void> fetch() async => fetches++;

  @override
  Future<void> update(
    String id, {
    String? name,
    String? emoji,
    double? targetAmount,
    double? allocationPercent,
    double? initialAmount,
    int? priority,
    bool? completed,
    DateTime? targetDate,
    bool clearTargetDate = false,
    String? icon,
  }) async {
    updates.add({'id': id, 'targetAmount': targetAmount, 'targetDate': targetDate});
  }
}

/// A goal's contribution list that is told what it holds, and counts what it is asked.
class _Contributions extends GoalContributionsNotifier {
  final PagedState<GoalContribution> initial;
  int loadMores = 0;
  int refreshes = 0;

  /// What was asked of the rows leaving, in order: 'begin:<id>', 'cancel:<id>', 'finish:<id>'.
  final removals = <String>[];
  _Contributions(super.goalId, this.initial);
  @override
  PagedState<GoalContribution> build() => initial;
  @override
  Future<void> loadMore() async => loadMores++;
  @override
  Future<void> refresh() async {
    refreshes++;
    // What the server would say: the same rows (a failed removal removed nothing).
    state = initial;
  }

  @override
  void beginRemoval(Object key) {
    removals.add('begin:$key');
    super.beginRemoval(key);
  }

  @override
  void cancelRemoval(Object key) {
    removals.add('cancel:$key');
    super.cancelRemoval(key);
  }

  @override
  void finishRemoval(Object key) {
    removals.add('finish:$key');
    super.finishRemoval(key);
  }
}

PagedState<GoalContribution> _list(List<GoalContribution> rows, {bool loading = false, bool more = false, String? error}) =>
    PagedState<GoalContribution>(items: rows, isLoading: loading, hasMore: more, error: error);

AmanahPayment _payment(String id, {String source = 'TRANSACTION', double amount = 100, int day = 28}) => AmanahPayment(
  id: id,
  amount: amount,
  currency: 'USD',
  paidOn: DateTime(2026, 9, day),
  source: source,
  linkedToTransaction: source == 'TRANSACTION',
);

/// A linked transaction on the goal.
GoalContribution _linked(int i) => GoalContribution(
  id: 'p$i',
  kind: GoalContributionKind.transaction,
  date: DateTime(2026, 9, 28 - i),
  amount: 100.0 + i,
  transaction: Transaction(id: 't$i', accountExternalId: 'a', title: 'Payment ${i + 1}', amount: 100.0 + i, date: DateTime(2026, 9, 28 - i), goalId: 'pd'),
);

/// A payment typed in.
GoalContribution _typed(String id, {double amount = 75, int day = 20, String source = 'MANUAL'}) => GoalContribution(
  id: id,
  kind: source == 'LEGACY' ? GoalContributionKind.earlierPayment : GoalContributionKind.payment,
  date: DateTime(2026, 9, day),
  amount: amount,
  removable: source == 'MANUAL',
);

List<GoalContribution> _linkedRows(int n) => [for (var i = 0; i < n; i++) _linked(i)];

/// What a month's surplus allocated to a savings goal.
GoalContribution _system({int month = 9}) => GoalContribution(
  id: 'system:2026-0$month',
  kind: GoalContributionKind.system,
  date: DateTime(2026, month, 28),
  month: '2026-0$month',
  amount: 240,
);

/// Money the person added to a savings goal.
GoalContribution _manual(String id, {double amount = 120}) => GoalContribution(
  id: id,
  kind: GoalContributionKind.manual,
  date: DateTime(2026, 9, 12),
  amount: amount,
  removable: true,
);

/// What a month's surplus set aside for a debt: not a payment.
GoalContribution _reserved() => GoalContribution(
  id: 'reserved:2026-09',
  kind: GoalContributionKind.reserved,
  date: DateTime(2026, 9, 30),
  month: '2026-09',
  amount: 300,
  countsTowardProgress: false,
);

/// The debts, and a record of what was paid toward them.
class _Debts extends AmanahNotifier {
  final List<AmanahRecord> records;
  final paid = <({String id, double amount, DateTime? paidOn})>[];
  _Debts(this.records);
  @override
  AmanahState build() => AmanahState(records: records, isLoading: false);
  @override
  Future<void> contribute(String id, double amount, {DateTime? paidOn}) async => paid.add((id: id, amount: amount, paidOn: paidOn));
}

const _debt = AmanahRecord(
  id: 'd1',
  type: AmanahType.DEBT_OWED,
  description: 'Car repair',
  amount: 1200,
  counterparty: 'Ahmed',
  isPaid: false,
  paidAmount: 400,
  createdAt: 0,
  currency: 'GBP',
);

class _History extends GoalHistoryNotifier {
  final List<GoalMonthlyContribution> entries;
  _History(super.goalId, this.entries);
  @override
  GoalHistoryState build() => GoalHistoryState(
    entries: entries,
    isLoading: false,
    isLoadingMore: false,
    hasMore: false,
    page: 0,
  );
}

const _plan = GoalPlan(monthlyTarget: 400, setAsideSoFar: 150, status: GoalPlanStatus.onTrack, monthsLeft: 3);

Goal _payDown() => const Goal(
  id: 'pd',
  userId: 'u',
  name: 'Pay back Ahmed',
  emoji: '🎯',
  icon: 'debt_free',
  targetAmount: 1000,
  allocationPercent: 0,
  priority: 1,
  initialAmount: 0,
  currentAmount: 400,
  flowAmount: 400,
  confirmedAmount: 400,
  totalSpent: 400,
  createdAt: 0,
  type: GoalType.paydown,
  amanahId: 'd1',
  plan: _plan,
);

Goal _save() => const Goal(
  id: 'sv',
  userId: 'u',
  name: 'Hajj fund',
  emoji: '🎯',
  icon: 'hajj',
  targetAmount: 8000,
  allocationPercent: 0,
  priority: 1,
  initialAmount: 500,
  currentAmount: 800,
  flowAmount: 300,
  confirmedAmount: 800,
  totalSpent: 200,
  createdAt: 0,
  plan: _plan,
);

GoalMonthlyContribution _month({
  int month = 9,
  double? planned,
  double contribution = 400,
  GoalPortionStatus? portion,
  double reserved = 0,
  double manualAdded = 0,
}) => GoalMonthlyContribution(
  year: 2026,
  month: month,
  netFlow: 1000,
  allocationPercentApplied: 40,
  contribution: contribution,
  cumulativeAmount: 400,
  isPending: false,
  spent: 0,
  linkedTransactions: const [],
  planned: planned,
  portionCovered: planned == null ? null : contribution + manualAdded,
  portion: portion,
  reserved: reserved,
  manualAdded: manualAdded,
);

List<AmanahPayment> _payments(int n) => [
  for (var i = 0; i < n; i++)
    AmanahPayment(
      id: 'p$i',
      amount: 50.0 + i,
      currency: 'USD',
      paidOn: DateTime(2026, 1, 1 + i),
      source: 'MANUAL',
      linkedToTransaction: false,
    ),
];

GoalOutlook _outlook({
  GoalType type = GoalType.save,
  GoalOutlookVerdict verdict = GoalOutlookVerdict.onTrack,
  double? planned = 400,
  double soFar = 150,
  double? projected = 400,
  GoalPortionStatus? status = GoalPortionStatus.onPace,
  int? monthsLate,
  DateTime? finish,
  GoalSuggestion? suggestion,
  List<OutlookUpcoming>? upcoming,
}) => GoalOutlook(
  goalId: type == GoalType.save ? 'sv' : 'pd',
  type: type,
  currency: 'USD',
  verdict: verdict,
  target: 8000,
  saved: 800,
  targetDate: DateTime(2027, 8, 15),
  projectedFinish: finish ?? DateTime(2027, 8),
  monthsLate: monthsLate,
  thisMonth: OutlookMonth(
    month: DateTime(2026, 10),
    planned: planned,
    soFar: soFar,
    projected: projected,
    status: status,
    toGo: planned == null ? null : (planned - soFar).clamp(0, double.infinity).toDouble(),
    daysLeft: 25,
    perDay: planned == null ? null : (planned - soFar) / 25,
    spendingRoom: 1250,
    expectedIncome: 5000,
    spentSoFar: 1800,
    projectedSpent: 3000,
    usualSpent: 3000,
  ),
  upcoming: upcoming ??
      [
        OutlookUpcoming(month: DateTime(2026, 11), planned: 400, projected: 400),
        OutlookUpcoming(month: DateTime(2026, 12), planned: 400, projected: 400),
        OutlookUpcoming(month: DateTime(2027, 1), planned: 400, projected: 400),
      ],
  typicalMonthly: 400,
  typicalSurplus: 2000,
  suggestion: suggestion,
  series: [
    for (var k = 0; k < 6; k++) ProjectionPoint(month: '2026-${(10 + k - 1) % 12 + 1}'.padLeft(7, '0').replaceFirst(RegExp(r'-(\d)$'), '-0\$1'), plan: 800 + 400.0 * k, pace: 800 + 380.0 * k),
  ],
);

Future<_Goals> _open(
  WidgetTester tester,
  Goal goal, {
  GoalOutlook? outlook,
  List<GoalMonthlyContribution>? history,
  PagedState<GoalContribution>? contributions,
  _Contributions? list,
  _Debts? debts,
  Future<void> Function(String debtId, String paymentId)? onRemovePayment,
  Future<void> Function(String goalId, String contributionId)? onRemoveContribution,
  Future<void> Function(String goalId, double amount, DateTime date)? onAddMoney,

  /// A loading skeleton pulses for ever, so a test that shows one cannot `pumpAndSettle`.
  bool settle = true,
}) async {
  tester.view.physicalSize = const Size(402, 3000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final goals = _Goals([goal]);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        goalsProvider.overrideWith(() => goals),
        goalHistoryProvider.overrideWith(() => _History(goal.id, history ?? [_month()])),
        goalContributionsProvider.overrideWith(() => list ?? _Contributions(goal.id, contributions ?? _list(_linkedRows(2)))),
        amanahProvider.overrideWith(() => debts ?? _Debts(const [_debt])),
        goalOutlookProvider.overrideWith((ref, id) async => outlook ?? _outlook(type: goal.type)),
        primaryCurrencyProvider.overrideWithValue('USD'),
      ],
      child: MaterialApp(
        theme: NafiaTheme.light,
        home: GoalDetailScreen(goalId: goal.id, onRemovePayment: onRemovePayment, onRemoveContribution: onRemoveContribution, onAddMoney: onAddMoney),
      ),
    ),
  );
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump(const Duration(milliseconds: 500));
  }
  return goals;
}

Future<void> _openMenu(WidgetTester tester) async {
  await tester.tap(find.bySemanticsLabel('Goal options'));
  await tester.pumpAndSettle();
}

void main() {
  group('a debt payback', () {
    testWidgets('says what has been paid once, with one bar, and nothing about purchases', (tester) async {
      await _open(tester, _payDown());
      expect(find.text(r'$400 paid of $1,000'), findsOneWidget);
      expect(find.text('Every payment on the debt counts'), findsOneWidget);
      expect(find.text('Spent toward purchase'), findsNothing);
      expect(find.text('From savings'), findsNothing);
      expect(find.text('Started with'), findsNothing);
      expect(find.byIcon(Icons.shopping_bag_outlined), findsNothing);
    });

    testWidgets("this month's portion is paid or set aside, not just set aside", (tester) async {
      await _open(tester, _payDown());
      expect(find.text(r'$250 to go'), findsOneWidget);
      expect(find.textContaining(r'$150 of $400 paid or set aside'), findsOneWidget);
    });

    testWidgets('the menu pays the debt: a contribution typed in, or transactions linked, and no purchase spend', (tester) async {
      await _open(tester, _payDown());
      await _openMenu(tester);
      expect(find.text('Add a Payment'), findsNothing);
      expect(find.text('Add a Contribution'), findsOneWidget);
      expect(find.text('Link Transactions'), findsOneWidget);
      expect(find.text('Mark this done and stop setting money aside for it'), findsOneWidget);
      expect(find.text('Change the name, icon or date'), findsOneWidget);
      expect(find.text('Remove this goal. The debt stays in Amana'), findsOneWidget);
      expect(find.textContaining('savings'), findsNothing);
    });
  });

  group('the contributions', () {
    testWidgets('are one list under one label, linked transactions as wallet rows', (tester) async {
      await _open(tester, _payDown(), contributions: _list(_linkedRows(3)));
      expect(find.text('CONTRIBUTIONS'), findsOneWidget);
      expect(find.text('TRANSACTIONS'), findsNothing);
      expect(find.text('PAYMENTS'), findsNothing);
      expect(find.byType(WalletTransactionCard), findsNWidgets(3));
      expect(find.text('Payment 1'), findsOneWidget);
      expect(find.byKey(const Key('paged-list-count')), findsOneWidget);
      expect(find.text('3'), findsOneWidget);
      expect(find.text('MONTHLY HISTORY'), findsNothing);
      expect(find.textContaining('applied'), findsNothing);
    });

    testWidgets('a payment typed in sits among them, plainly marked, in the same card', (tester) async {
      await _open(tester, _payDown(), contributions: _list([_linked(0), _typed('m1', amount: 75, day: 25), _linked(2)]));
      expect(find.byType(WalletTransactionCard), findsNWidgets(3), reason: 'the same row for every kind');
      expect(find.text('Payment you added'), findsOneWidget);
      expect(find.text('Added manually'), findsOneWidget);
      expect(find.byIcon(Icons.edit_note_rounded), findsOneWidget);
      expect(find.text('Payment 1'), findsOneWidget);
      expect(find.text('Payment 3'), findsOneWidget);
    });

    testWidgets('they are grouped under the day they were made, newest first', (tester) async {
      await _open(tester, _payDown(), contributions: _list([_linked(0), _typed('m1', day: 27), _linked(2)]));
      final headers = ['September 28', 'September 27', 'September 26'];
      for (final h in headers) {
        expect(find.textContaining(h), findsOneWidget, reason: h);
      }
      expect(tester.getTopLeft(find.textContaining('September 28')).dy, lessThan(tester.getTopLeft(find.textContaining('September 27')).dy));
    });

    testWidgets('one from before payments were listed is shown, and cannot be removed', (tester) async {
      await _open(tester, _payDown(), contributions: _list([_typed('old', source: 'LEGACY', amount: 200)]));
      expect(find.text('Paid earlier'), findsOneWidget);
      expect(find.text('Recorded before payments were listed'), findsOneWidget);
      await tester.tap(find.text('Paid earlier'));
      await tester.pumpAndSettle();
      expect(find.text('Remove this contribution?'), findsNothing);
    });

    testWidgets('tapping one typed in offers to remove it, and cancelling leaves it', (tester) async {
      await _open(tester, _payDown(), contributions: _list([_typed('m1', amount: 75)]));
      await tester.tap(find.text('Payment you added'));
      await tester.pumpAndSettle();
      expect(find.text('Remove this contribution?'), findsOneWidget);
      expect(find.textContaining(r'$75.00 on Sep 20, 2026 will no longer count'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('Payment you added'), findsOneWidget);
    });

    testWidgets('removing one starts it leaving at once, sliding and fading out, while the request runs', (tester) async {
      final list = _Contributions('pd', _list([_typed('m1', amount: 75), _linked(0)]));
      await _open(tester, _payDown(), list: list, onRemovePayment: (_, _) => Completer<void>().future);
      await tester.tap(find.text('Payment you added'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remove'));
      await tester.pump();
      expect(list.removals.first, 'begin:m1');
      await tester.pump(const Duration(milliseconds: 100));
      final slot = find.ancestor(of: find.text('Payment you added'), matching: find.byType(AnimatedListSlot));
      expect(slot, findsOneWidget, reason: 'it is playing its exit');
      expect(tester.widget<FadeTransition>(find.descendant(of: slot, matching: find.byType(FadeTransition)).first).opacity.value, lessThan(1));
      expect(tester.widget<SlideTransition>(find.descendant(of: slot, matching: find.byType(SlideTransition)).first).position.value.dy, lessThan(0));
      await tester.pumpAndSettle();
    });

    testWidgets('and when the request goes through, the row is gone for good and the goal is reloaded', (tester) async {
      final list = _Contributions('pd', _list([_typed('m1', amount: 75), _linked(0)]));
      final removed = <String>[];
      final goals = await _open(tester, _payDown(), list: list, onRemovePayment: (debt, payment) async => removed.add('$debt/$payment'));
      await tester.tap(find.text('Payment you added'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remove'));
      await tester.pumpAndSettle();
      expect(removed, ['d1/m1'], reason: 'the debt\'s payment');
      expect(list.removals, ['begin:m1', 'finish:m1']);
      expect(find.text('Payment you added'), findsNothing);
      expect(find.text('Payment 1'), findsOneWidget, reason: 'the rest are untouched');
      expect(goals.fetches, greaterThan(0), reason: 'what is paid, the outlook and the month all moved');
    });

    testWidgets('and when the request fails the row comes back, and says so', (tester) async {
      final list = _Contributions('pd', _list([_typed('m1', amount: 75)]));
      await _open(tester, _payDown(), list: list, onRemovePayment: (_, _) async => throw Exception('offline'));
      await tester.tap(find.text('Payment you added'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remove'));
      await tester.pumpAndSettle();
      expect(list.removals, contains('cancel:m1'));
      expect(list.refreshes, greaterThan(0), reason: 'reloaded, so the row is back even if its exit had already finished');
      expect(list.state.removing, isEmpty);
      expect(find.text('Payment you added'), findsOneWidget, reason: 'it is back');
      expect(find.text('Couldn’t remove that contribution.'), findsOneWidget);
      await tester.pump(const Duration(seconds: 6));
    });

    testWidgets('a long list says there is more, and asks for the next page near the end', (tester) async {
      final list = _Contributions('pd', _list(_linkedRows(10), more: true));
      await _open(tester, _payDown(), list: list);
      expect(find.text('10+'), findsOneWidget);
      expect(list.loadMores, 0, reason: 'nothing is asked for until the end is near');
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -4000));
      await tester.pumpAndSettle();
      expect(list.loadMores, greaterThan(0));
    });

    testWidgets('while the first page loads it shows skeleton rows, and no count', (tester) async {
      await _open(tester, _payDown(), contributions: _list(const [], loading: true), settle: false);
      expect(find.byKey(const Key('paged-list-loading')), findsOneWidget);
      expect(find.byKey(const Key('paged-list-count')), findsNothing);
      expect(find.byType(WalletTransactionCard), findsNothing);
    });

    testWidgets('with none yet the section is not there at all: no label, no empty state, no switch', (tester) async {
      await _open(tester, _payDown(), contributions: _list(const []));
      expect(find.text('CONTRIBUTIONS'), findsNothing);
      expect(find.text('No contributions yet'), findsNothing);
      expect(find.byKey(const Key('goal-view-switch')), findsNothing);
      expect(find.byType(WalletTransactionCard), findsNothing);
      expect(find.text('MONTHLY HISTORY'), findsOneWidget, reason: 'the months are what there is to show');
    });

    testWidgets('the first one is added from the goal\'s options, since there is no section to add it from', (tester) async {
      await _open(tester, _payDown(), contributions: _list(const []));
      await _openMenu(tester);
      expect(find.text('Add a Contribution'), findsOneWidget);
      expect(find.text('Link Transactions'), findsOneWidget);
    });

    testWidgets('while the first page loads the section is a skeleton, and it is shown once there is something', (tester) async {
      await _open(tester, _payDown(), contributions: _list(const [], loading: true), settle: false);
      expect(find.byKey(const Key('paged-list-loading')), findsOneWidget);
    });

    testWidgets('a failed first load says so, and a failed next page keeps the rows', (tester) async {
      await _open(tester, _payDown(), contributions: _list(const [], error: 'offline'));
      expect(find.text('Could not load transactions'), findsOneWidget);
    });

    testWidgets('a failed next page does not wipe what is already there', (tester) async {
      await _open(tester, _payDown(), contributions: _list(_linkedRows(3), error: 'offline'));
      expect(find.byType(WalletTransactionCard), findsNWidgets(3));
      expect(find.text('Could not load transactions'), findsNothing);
    });

    testWidgets('the list reloads in place when the goal changes (a payment linked, unlinked or typed in)', (tester) async {
      final list = _Contributions('pd', _list(_linkedRows(2)));
      await _open(tester, _payDown(), list: list);
      final container = ProviderScope.containerOf(tester.element(find.byType(GoalDetailScreen)));
      container.read(goalsProvider.notifier).state = container.read(goalsProvider).copyWith(goals: [_payDown()]);
      await tester.pump();
      expect(list.refreshes, greaterThan(0));
    });

    testWidgets('a savings goal lists what went into it too, and a switch moves to its months', (tester) async {
      await _open(tester, _save(), contributions: _list([_system(), _manual('m1'), _system(month: 8)]));
      expect(find.text('CONTRIBUTIONS'), findsOneWidget);
      expect(find.text('Added by Nafia'), findsNWidgets(2));
      expect(find.text('Added by you'), findsOneWidget);
      expect(find.text('MONTHLY HISTORY'), findsNothing);
      await tester.tap(find.text('By month'));
      await tester.pumpAndSettle();
      expect(find.text('MONTHLY HISTORY'), findsOneWidget);
      expect(find.text('CONTRIBUTIONS'), findsNothing);
      await tester.tap(find.text('Contributions'));
      await tester.pumpAndSettle();
      expect(find.text('CONTRIBUTIONS'), findsOneWidget);
    });

    testWidgets('what Nafia set aside for a debt is shown as not a payment, and cannot be removed', (tester) async {
      await _open(tester, _payDown(), contributions: _list([_reserved(), _typed('m1')]));
      expect(find.text('Set aside by Nafia'), findsOneWidget);
      expect(find.textContaining('Not paid'), findsOneWidget);
      await tester.tap(find.text('Set aside by Nafia'));
      await tester.pumpAndSettle();
      expect(find.text('Remove this contribution?'), findsNothing);
    });

    testWidgets('money the person added to a savings goal can be removed, and the request names the goal and the row', (tester) async {
      final removed = <String>[];
      final list = _Contributions('sv', _list([_manual('m1', amount: 120)]));
      await _open(tester, _save(), list: list, onRemoveContribution: (g, c) async => removed.add('$g/$c'));
      await tester.tap(find.text('Added by you'));
      await tester.pumpAndSettle();
      expect(find.text('Remove this contribution?'), findsOneWidget);
      await tester.tap(find.text('Remove'));
      await tester.pumpAndSettle();
      expect(removed, ['sv/m1']);
      expect(list.removals, contains('begin:m1'));
    });

    testWidgets('and when that request fails the row comes back, and says so', (tester) async {
      final list = _Contributions('sv', _list([_manual('m1')]));
      await _open(tester, _save(), list: list, onRemoveContribution: (_, _) async => throw Exception('offline'));
      await tester.tap(find.text('Added by you'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remove'));
      await tester.pumpAndSettle();
      expect(list.removals, contains('cancel:m1'));
      expect(find.text('Added by you'), findsOneWidget);
      expect(find.text('Couldn’t remove that contribution.'), findsOneWidget);
      await tester.pump(const Duration(seconds: 6));
    });
  });

  group('adding money to a savings goal', () {
    testWidgets('the menu offers it, and the sheet is in the goal\'s currency, capped at what is missing', (tester) async {
      await _open(tester, _save());
      await _openMenu(tester);
      expect(find.text('Add Money'), findsOneWidget);
      await tester.tap(find.text('Add Money'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('contribution-amount')), findsOneWidget);
      await tester.enterText(find.byKey(const Key('contribution-amount')), '9000');
      await tester.pump();
      expect(tester.widget<ElevatedButton>(find.byKey(const Key('contribution-save'))).onPressed, isNull, reason: 'more than the goal is missing');
    });

    testWidgets('saving records the amount on the goal, with the day', (tester) async {
      final added = <({String goalId, double amount, DateTime date})>[];
      await _open(tester, _save(), onAddMoney: (g, a, d) async => added.add((goalId: g, amount: a, date: d)));
      await _openMenu(tester);
      await tester.tap(find.text('Add Money'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('contribution-amount')), '200');
      await tester.pump();
      await tester.tap(find.byKey(const Key('contribution-save')));
      await tester.pumpAndSettle();
      expect(added.single.goalId, 'sv');
      expect(added.single.amount, 200);
      final n = DateTime.now();
      expect(added.single.date, DateTime(n.year, n.month, n.day));
    });
  });

  group('adding a contribution', () {
    Future<_Debts> openSheet(WidgetTester tester) async {
      final debts = _Debts(const [_debt]);
      await _open(tester, _payDown(), debts: debts, contributions: _list(_linkedRows(1)));
      await _openMenu(tester);
      await tester.tap(find.text('Add a Contribution'));
      await tester.pumpAndSettle();
      return debts;
    }

    testWidgets('opens the sheet, in the debt\'s own currency, with what is still owed', (tester) async {
      await openSheet(tester);
      expect(find.byKey(const Key('contribution-amount')), findsOneWidget);
      expect(find.text('Pay back Ahmed'), findsWidgets);
      expect(find.text('£400.00 paid of £1,200.00'), findsOneWidget);
      expect(find.text('£ '), findsOneWidget);
    });

    testWidgets('saving records the amount on the debt, with the day', (tester) async {
      final debts = await openSheet(tester);
      await tester.enterText(find.byKey(const Key('contribution-amount')), '150');
      await tester.pump();
      await tester.tap(find.byKey(const Key('contribution-save')));
      await tester.pumpAndSettle();
      expect(debts.paid.single.id, 'd1', reason: 'the goal\'s debt');
      expect(debts.paid.single.amount, 150);
      final n = DateTime.now();
      expect(debts.paid.single.paidOn, DateTime(n.year, n.month, n.day));
    });

    testWidgets('cannot pay more than is still owed', (tester) async {
      await openSheet(tester);
      await tester.enterText(find.byKey(const Key('contribution-amount')), '900');
      await tester.pump();
      expect(find.textContaining('More than the £800.00 still owed'), findsOneWidget);
      expect(tester.widget<ElevatedButton>(find.byKey(const Key('contribution-save'))).onPressed, isNull);
    });
  });

  group('a savings goal', () {
    testWidgets('keeps its make-up, its spent bar and its monthly history', (tester) async {
      await _open(tester, _save());
      expect(find.text('Started with'), findsOneWidget);
      expect(find.text('From savings'), findsOneWidget);
      expect(find.text('Spent toward purchase'), findsOneWidget);
      await tester.tap(find.text('By month'));
      await tester.pumpAndSettle();
      expect(find.text('MONTHLY HISTORY'), findsOneWidget);
    });

    testWidgets('keeps the add-a-payment option and the savings wording', (tester) async {
      await _open(tester, _save());
      await _openMenu(tester);
      expect(find.text('Add a Payment'), findsOneWidget);
      expect(find.text('Mark this done and stop its monthly savings share'), findsOneWidget);
    });
  });

  group('the outlook', () {
    testWidgets('this month first: what is left, how far it has come, and the room to spend', (tester) async {
      await _open(tester, _save());
      expect(find.byKey(const Key('goal-outlook-card')), findsOneWidget);
      expect(find.text('THIS MONTH · OCTOBER'), findsOneWidget);
      expect(find.text(r'$250 to go'), findsOneWidget);
      expect(find.textContaining(r'$150 of $400 set aside · 25 days left'), findsOneWidget);
      expect(find.text('On pace'), findsOneWidget);
      expect(find.textContaining(r'Keep spending under $1,250 for the rest of the month ($50 a day)'), findsOneWidget);
      final now = tester.widget<FractionallySizedBox>(find.byKey(const Key('portion-so-far')));
      final ahead = tester.widget<FractionallySizedBox>(find.byKey(const Key('portion-projected')));
      expect(now.widthFactor, closeTo(150 / 400, 1e-9));
      expect(ahead.widthFactor, closeTo(1, 1e-9), reason: 'projected to reach the full portion');
    });

    testWidgets('a month done says so', (tester) async {
      await _open(tester, _save(), outlook: _outlook(soFar: 400, status: GoalPortionStatus.met));
      expect(find.text(r'$400 set aside'), findsOneWidget);
      expect(find.text('Done for October.'), findsOneWidget);
      expect(find.text('Met'), findsOneWidget);
    });

    testWidgets('a month at risk says how much short, and what to do about it', (tester) async {
      await _open(
        tester,
        _save(),
        outlook: _outlook(
          projected: 280,
          status: GoalPortionStatus.atRisk,
          upcoming: [OutlookUpcoming(month: DateTime(2026, 11), planned: 440, projected: 400)],
        ),
      );
      expect(find.text('At risk'), findsOneWidget);
      expect(
        find.textContaining(r'sets aside about $280, $120 short. Spend $120 less to make it, or the next months rise by about $40 each.'),
        findsOneWidget,
      );
    });

    testWidgets('the months coming up, one bar each, a short one marked', (tester) async {
      await _open(
        tester,
        _save(),
        outlook: _outlook(upcoming: [
          OutlookUpcoming(month: DateTime(2026, 11), planned: 400, projected: 400),
          OutlookUpcoming(month: DateTime(2026, 12), planned: 400, projected: 250),
        ]),
      );
      expect(find.byKey(const Key('outlook-coming-up')), findsOneWidget);
      expect(find.text("Nov '26"), findsOneWidget, reason: 'the first month carries the year');
      expect(find.text('Dec'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp(r"^December 2026: \$400, projected \$250$")), findsOneWidget);
    });

    testWidgets('on track says when it lands', (tester) async {
      await _open(tester, _save());
      expect(find.text('On track for Aug 2027'), findsOneWidget);
      expect(find.byKey(const Key('outlook-fix-date')), findsNothing);
    });

    testWidgets('behind says how late, offers the fixes, and applies one after asking', (tester) async {
      final goals = await _open(
        tester,
        _save(),
        outlook: _outlook(
          verdict: GoalOutlookVerdict.behind,
          finish: DateTime(2027, 11),
          monthsLate: 3,
          suggestion: GoalSuggestion(date: DateTime(2027, 11, 30), monthlyAtDate: 520, affordableTarget: 6800, extraMonthly: 90),
        ),
      );
      expect(find.text('Lands Nov 2027 at your usual pace'), findsOneWidget);
      expect(find.textContaining('3 months after your date'), findsOneWidget);
      expect(find.text('Move to Nov 2027'), findsOneWidget);
      expect(find.text(r'Lower to $6,800'), findsOneWidget);
      expect(find.textContaining(r'find $90 more a month'), findsOneWidget);

      await tester.tap(find.byKey(const Key('outlook-fix-date')));
      await tester.pumpAndSettle();
      expect(find.text('Move the date to Nov 30, 2027?'), findsOneWidget);
      await tester.tap(find.text('Change'));
      await tester.pumpAndSettle();
      expect(goals.updates.single['targetDate'], DateTime(2027, 11, 30));
      await tester.pump(const Duration(seconds: 6)); // the "Date moved." toast leaves
    });

    testWidgets('a payback cannot be fixed by lowering what is owed', (tester) async {
      await _open(
        tester,
        _payDown(),
        outlook: _outlook(
          type: GoalType.paydown,
          verdict: GoalOutlookVerdict.behind,
          finish: DateTime(2027, 11),
          monthsLate: 3,
          suggestion: GoalSuggestion(date: DateTime(2027, 11, 30), affordableTarget: 600),
        ),
      );
      expect(find.byKey(const Key('outlook-fix-date')), findsOneWidget);
      expect(find.byKey(const Key('outlook-fix-target')), findsNothing);
    });

    testWidgets('with too little history it says so instead of guessing', (tester) async {
      await _open(tester, _save(), outlook: _outlook(verdict: GoalOutlookVerdict.noHistory, projected: null, status: null, upcoming: const []));
      expect(find.textContaining('two full months of history'), findsOneWidget);
      expect(find.text('Not enough history yet'), findsOneWidget);
      expect(find.byKey(const Key('outlook-coming-up')), findsNothing);
    });

    testWidgets('a goal with no date is told when it would land, and offered a date', (tester) async {
      await _open(
        tester,
        _save(),
        outlook: _outlook(verdict: GoalOutlookVerdict.noDate, planned: null, status: null, finish: DateTime(2027, 3), upcoming: const []),
      );
      expect(find.text(r'$150 so far'), findsOneWidget);
      expect(find.text('At this pace: Mar 2027'), findsOneWidget);
      expect(find.byKey(const Key('outlook-add-date')), findsOneWidget);
    });

    testWidgets('the chart and the figures behind it are folded away until asked for', (tester) async {
      await _open(tester, _save());
      expect(find.byType(ProjectionChart), findsNothing);
      await tester.tap(find.byKey(const Key('outlook-details-toggle')));
      await tester.pumpAndSettle();
      expect(find.byType(ProjectionChart), findsOneWidget);
      expect(find.text(r'$2,000/mo'), findsOneWidget, reason: 'what months usually leave over');
      expect(find.text('You usually spend \$3,000'), findsOneWidget);
    });

    testWidgets('a completed goal has no outlook', (tester) async {
      await _open(tester, _save().copyWith(completedAt: 1));
      expect(find.byType(GoalOutlookCard), findsNothing);
    });
  });

  group('the options button', () {
    testWidgets('is a round button at the bottom right, not an icon in the header', (tester) async {
      await _open(tester, _payDown());
      final fab = find.byKey(const Key('goal-options'));
      expect(fab, findsOneWidget);
      final screen = tester.getSize(find.byType(Scaffold).first);
      final r = tester.getRect(fab);
      expect(r.right, greaterThan(screen.width - 40), reason: 'on the right');
      expect(r.bottom, greaterThan(screen.height - 100), reason: 'at the bottom');
      expect(find.byIcon(Icons.more_vert_rounded), findsNothing, reason: 'nothing left in the header');
      expect(find.bySemanticsLabel('Goal options'), findsOneWidget);
    });

    testWidgets('opens the goal\'s options', (tester) async {
      await _open(tester, _save());
      await tester.tap(find.byKey(const Key('goal-options')));
      await tester.pumpAndSettle();
      expect(find.text('Mark as Complete'), findsOneWidget);
      expect(find.text('Edit Goal'), findsOneWidget);
    });

    testWidgets('does not sit on the last row: there is room under everything for it', (tester) async {
      await _open(tester, _payDown(), contributions: _list(_linkedRows(3)));
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -5000));
      await tester.pumpAndSettle();
      final lastRow = tester.getRect(find.text('Payment 3'));
      final fab = tester.getRect(find.byKey(const Key('goal-options')));
      expect(lastRow.bottom, lessThan(fab.top), reason: 'scrolled all the way, the last row clears the button');
    });
  });

  group('the figures grow into place', () {
    testWidgets('the percentage counts up to its value, and the bar fills with it', (tester) async {
      tester.view.physicalSize = const Size(402, 3000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            goalsProvider.overrideWith(() => _Goals([_save()])),
            goalHistoryProvider.overrideWith(() => _History('sv', [_month()])),
            goalContributionsProvider.overrideWith(() => _Contributions('sv', _list(const []))),
            goalOutlookProvider.overrideWith((ref, id) async => _outlook()),
            amanahProvider.overrideWith(() => _Debts(const [_debt])),
            primaryCurrencyProvider.overrideWithValue('USD'),
          ],
          child: MaterialApp(theme: NafiaTheme.light, home: const GoalDetailScreen(goalId: 'sv')),
        ),
      );
      await tester.pump(); // first frame: nothing has grown yet
      int shown() {
        final texts = [for (final e in find.byType(Text).evaluate()) (e.widget as Text).data ?? ''];
        final pct = texts.firstWhere((t) => t.endsWith('%') && int.tryParse(t.substring(0, t.length - 1)) != null);
        return int.parse(pct.substring(0, pct.length - 1));
      }
      final start = shown();
      await tester.pump(const Duration(milliseconds: 250));
      final mid = shown();
      await tester.pumpAndSettle();
      final end = shown();
      expect(end, 10, reason: '800 of 8,000');
      expect(start, lessThan(end));
      expect(mid, greaterThan(start));
      expect(mid, lessThanOrEqualTo(end));
    });

    testWidgets("this month's bar fills in, and the projected part follows", (tester) async {
      tester.view.physicalSize = const Size(402, 3000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            goalsProvider.overrideWith(() => _Goals([_save()])),
            goalHistoryProvider.overrideWith(() => _History('sv', [_month()])),
            goalContributionsProvider.overrideWith(() => _Contributions('sv', _list(const []))),
            goalOutlookProvider.overrideWith((ref, id) async => _outlook()),
            amanahProvider.overrideWith(() => _Debts(const [_debt])),
            primaryCurrencyProvider.overrideWithValue('USD'),
          ],
          child: MaterialApp(theme: NafiaTheme.light, home: const GoalDetailScreen(goalId: 'sv')),
        ),
      );
      await tester.pumpAndSettle(const Duration(milliseconds: 50));
      await tester.pump(const Duration(seconds: 3)); // the card has faded in and its bars have settled
      final settled = tester.widget<FractionallySizedBox>(find.byKey(const Key('portion-so-far'))).widthFactor!;
      expect(settled, closeTo(150 / 400, 1e-6));
    });

    testWidgets('the months coming up rise one after another, to their heights', (tester) async {
      tester.view.physicalSize = const Size(402, 3000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            goalsProvider.overrideWith(() => _Goals([_save()])),
            goalHistoryProvider.overrideWith(() => _History('sv', [_month()])),
            goalContributionsProvider.overrideWith(() => _Contributions('sv', _list(const []))),
            goalOutlookProvider.overrideWith((ref, id) async => _outlook()),
            amanahProvider.overrideWith(() => _Debts(const [_debt])),
            primaryCurrencyProvider.overrideWithValue('USD'),
          ],
          child: MaterialApp(theme: NafiaTheme.light, home: const GoalDetailScreen(goalId: 'sv')),
        ),
      );
      List<double> heights() => [
        for (final e in find.descendant(of: find.byKey(const Key('outlook-coming-up')), matching: find.byType(ClipRRect)).evaluate())
          (e.renderObject! as RenderBox).size.height,
      ];
      // The card fades in once the outlook is read; the bars start from there.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump(const Duration(milliseconds: 100));
      final early = heights();
      expect(early.length, 3);
      await tester.pumpAndSettle();
      final end = heights();
      expect(end.every((h) => h > 30), isTrue, reason: 'they reach their height');
      expect(early.first, lessThan(end.first));
      expect(early.last, lessThan(end.last));
    });

    testWidgets('someone who has asked for reduced motion sees every figure at once', (tester) async {
      tester.view.physicalSize = const Size(402, 3000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            goalsProvider.overrideWith(() => _Goals([_save()])),
            goalHistoryProvider.overrideWith(() => _History('sv', [_month()])),
            goalContributionsProvider.overrideWith(() => _Contributions('sv', _list(const []))),
            goalOutlookProvider.overrideWith((ref, id) async => _outlook()),
            amanahProvider.overrideWith(() => _Debts(const [_debt])),
            primaryCurrencyProvider.overrideWithValue('USD'),
          ],
          child: MaterialApp(
            theme: NafiaTheme.light,
            builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(disableAnimations: true), child: child!),
            home: const GoalDetailScreen(goalId: 'sv'),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('10%'), findsOneWidget, reason: 'already there on the first frames');
    });
  });

  group('the monthly history', () {
    Future<void> openMonths(WidgetTester tester, Goal goal, List<GoalMonthlyContribution> history) async {
      await _open(tester, goal, history: history);
      await tester.tap(find.text('By month'));
      await tester.pumpAndSettle();
    }

    testWidgets('a planned month says met or short, by the same rule as Insights', (tester) async {
      await openMonths(tester, _save(), [
        _month(month: 9, planned: 400, contribution: 400, portion: GoalPortionStatus.met),
        _month(month: 8, planned: 400, contribution: 280, portion: GoalPortionStatus.short),
      ]);
      expect(find.text('Met'), findsOneWidget);
      expect(find.text('Short'), findsOneWidget);
      expect(find.text(r'Planned $400 · $120 short'), findsOneWidget);
      expect(find.textContaining('applied'), findsNothing, reason: 'a planned goal is not a percentage of anything');
    });

    testWidgets('a goal funded by its percentage still says its percentage', (tester) async {
      await openMonths(tester, _save(), [_month()]);
      expect(find.textContaining('40% applied'), findsOneWidget);
    });

    testWidgets('a debt\'s month says what was recommended against what was paid, never what was set aside', (tester) async {
      await openMonths(tester, _payDown(), [
        _month(month: 9, planned: 400, contribution: 400, portion: GoalPortionStatus.met),
        _month(month: 8, planned: 400, contribution: 100, portion: GoalPortionStatus.short, reserved: 300),
      ]);
      expect(find.text(r'Recommended $400 · Paid $400'), findsOneWidget);
      expect(find.text(r'Recommended $400 · Paid $100 · $300 short'), findsOneWidget);
      expect(find.text(r'Nafia set aside $300 · not paid yet'), findsOneWidget);
      expect(find.textContaining('applied'), findsNothing);
      expect(find.textContaining('Paid so far'), findsNWidgets(2));
    });

    testWidgets('a savings month credits what the person added, apart from what Nafia added', (tester) async {
      await openMonths(tester, _save(), [_month(month: 9, planned: 400, contribution: 240, manualAdded: 160, portion: GoalPortionStatus.met)]);
      expect(find.text(r'You added $160 · Nafia added $240'), findsOneWidget);
      expect(find.text(r'+$400'), findsOneWidget);
    });
  });
}
