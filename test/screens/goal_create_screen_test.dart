import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/account_earmark.dart';
import 'package:nafia/models/amanah.dart';
import 'package:nafia/models/goal.dart';
import 'package:nafia/models/goal_preview.dart';
import 'package:nafia/models/set_aside.dart';
import 'package:nafia/providers/amanah_provider.dart';
import 'package:nafia/providers/auth_provider.dart';
import 'package:nafia/providers/goal_draft_provider.dart';
import 'package:nafia/providers/goal_plan_provider.dart';
import 'package:nafia/providers/goals_provider.dart';
import 'package:nafia/screens/goal_create_screen.dart';
import 'package:nafia/widgets/donations/donations_widgets.dart';
import 'package:nafia/widgets/goal_icon.dart';
import 'package:nafia/widgets/goals/create/projection_chart.dart';
import 'package:nafia/widgets/goals/create/when_step.dart';
import 'package:nafia/widgets/navigation/header_back_button.dart';

class _Seeded extends GoalDraftNotifier {
  final GoalDraft seed;
  _Seeded(this.seed);
  @override
  GoalDraft build() => seed;
}

class _FakeGoals extends GoalsNotifier {
  Map<String, Object?>? created;
  @override
  GoalsState build() => const GoalsState(goals: [], isLoading: false);

  @override
  Future<Goal?> create({
    required String name,
    String? emoji,
    double targetAmount = 0,
    double allocationPercent = 0,
    double initialAmount = 0,
    int? priority,
    DateTime? targetDate,
    GoalType type = GoalType.save,
    String? icon,
    List<String>? accountScope,
    List<GoalFundingLine> funding = const [],
    String? amanahId,
    NewDebtDraft? newDebt,
    String? currency,
  }) async {
    created = {
      'name': name,
      'icon': icon,
      'type': type,
      'target': targetAmount,
      'currency': currency,
      'initial': initialAmount,
      'date': targetDate,
      'scope': accountScope,
      'funding': {for (final f in funding) f.accountId: f.amount},
      'amanahId': amanahId,
      'newDebt': newDebt,
    };
    return Goal(
      id: 'new-goal',
      userId: 'u',
      name: name,
      emoji: '🎯',
      targetAmount: targetAmount,
      allocationPercent: 0,
      priority: 1,
      initialAmount: initialAmount,
      currentAmount: 0,
      flowAmount: 0,
      confirmedAmount: 0,
      totalSpent: 0,
      createdAt: 0,
    );
  }
}

class _FixedAmanah extends AmanahNotifier {
  final List<AmanahRecord> records;
  _FixedAmanah(this.records);
  @override
  AmanahState build() => AmanahState(records: records, isLoading: false);
}

GoalPreview _preview({
  GoalVerdict verdict = GoalVerdict.onTrack,
  double monthly = 615,
  double? shortfall,
  GoalSuggestion? suggestion,
}) => GoalPreview(
  months: 11,
  requiredMonthly: monthly,
  verdict: verdict,
  avgMonthlySurplus: 2310,
  committedPerMonth: 640,
  freeCapacity: 1670,
  shortfallPerMonth: shortfall,
  suggestion: suggestion,
  series: [
    for (var k = 0; k <= 11; k++)
      ProjectionPoint(
        month: '2026-${(10 + k - 1) % 12 + 1}'.replaceAllMapped(RegExp(r'-(\d)$'), (m) => '-0${m[1]}'),
        plan: 1240 + 614.5 * k,
        pace: (1240 + 1670.0 * k).clamp(0, 8000).toDouble(),
      ),
  ],
);

const _accounts = [
  AccountEarmark(accountId: 'chk', name: 'Chase Checking', mask: '4821', balance: 3420, balanceCurrency: 'USD', currency: 'USD', available: 3420, earmarked: 1240, free: 2180),
  AccountEarmark(accountId: 'sav', name: 'Ally Savings', mask: '7710', balance: 5860, balanceCurrency: 'USD', currency: 'USD', available: 5860, free: 5860),
  AccountEarmark(accountId: 'card', name: 'Amex Gold', mask: '1009', liability: true, balance: 412, balanceCurrency: 'USD', currency: 'USD'),
];

AmanahRecord _debt() => const AmanahRecord(
  id: 'd1',
  type: AmanahType.DEBT_OWED,
  description: 'Car repair',
  amount: 1200,
  counterparty: 'Ahmed',
  dueDate: '2026-12-15',
  isPaid: false,
  paidAmount: 0,
  createdAt: 0,
);

final _seed = GoalDraft(
  icon: GoalIcon.hajj,
  name: 'Hajj fund',
  nameEdited: true,
  target: 8000,
  date: DateTime(2027, 8, 15),
);

Future<(ProviderContainer, _FakeGoals)> _pump(
  WidgetTester tester, {
  GoalDraft? draft,
  GoalPreview? preview,
  List<AccountEarmark> accounts = _accounts,
  List<AmanahRecord> debts = const [],
  String? amanahId,
  Size size = const Size(402, 874),
  double textScale = 1,
  Future<GoalPreview> Function()? previewLoader,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final goals = _FakeGoals();
  final router = GoRouter(
    initialLocation: '/new',
    routes: [
      GoRoute(path: '/new', builder: (_, _) => GoalCreateScreen(amanahId: amanahId)),
      GoRoute(path: '/goals/:id', builder: (_, s) => Text('detail ${s.pathParameters['id']}')),
    ],
  );
  final container = ProviderContainer(
    overrides: [
      if (draft != null) goalDraftProvider.overrideWith(() => _Seeded(draft)),
      goalsProvider.overrideWith(() => goals),
      amanahProvider.overrideWith(() => _FixedAmanah(debts)),
      primaryCurrencyProvider.overrideWithValue('USD'),
      accountEarmarksProvider.overrideWith((_) async => accounts),
      goalPreviewProvider.overrideWith((ref, req) => previewLoader != null ? previewLoader() : Future.value(preview ?? _preview())),
      currentSetAsideProvider.overrideWith(
        (_) async => const SetAside(
          year: 2026, month: 10, currency: 'USD', planned: 0, contributed: 0, debts: 0, items: [],
          incomeSoFar: 2000, spent: 800, expectedIncome: 5000, safeToSpend: 2310, daysLeft: 25, perDay: 92.4,
        ),
      ),
    ],
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(
        theme: NafiaTheme.light,
        routerConfig: router,
        // The test font (Ahem) is about twice as wide as the app's real ones; a smaller scale stands in for them.
        builder: (context, app) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
          child: app!,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return (container, goals);
}

Future<void> _cont(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('goal-create-next')));
  await tester.pumpAndSettle(const Duration(milliseconds: 600));
}

Future<void> _tap(WidgetTester tester, Key key) async {
  await tester.ensureVisible(find.byKey(key));
  await tester.pump();
  await tester.tap(find.byKey(key));
  await tester.pumpAndSettle(const Duration(milliseconds: 600));
}

bool _hasContinue(WidgetTester tester) => find.byKey(const Key('goal-create-next')).evaluate().isNotEmpty;

bool _continueEnabled(WidgetTester tester) =>
    tester.widget<ElevatedButton>(find.byKey(const Key('goal-create-next'))).onPressed != null;

/// Walks the savings path from the first question to [target], answering each as a person would.
Future<void> _toSave(WidgetTester tester, GoalStep target) async {
  const order = [GoalStep.type, GoalStep.icon, GoalStep.name, GoalStep.amount, GoalStep.when, GoalStep.accounts, GoalStep.starting];
  for (final step in order) {
    if (step == target) return;
    switch (step) {
      case GoalStep.type:
        await _tap(tester, const Key('goal-type-save'));
      case GoalStep.icon:
        await _tap(tester, const Key('goal-icon-hajj'));
      case GoalStep.starting:
        await _tap(tester, const Key('goal-start-zero'));
      default:
        await _cont(tester);
    }
  }
}

/// Arrives on "by when" without settling: while the plan is pending its skeleton pulses for ever,
/// so `pumpAndSettle` would never return.
Future<void> _toWhenPending(WidgetTester tester) async {
  await _toSave(tester, GoalStep.amount);
  await tester.tap(find.byKey(const Key('goal-create-next')));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
}

/// Walks the pay-down path (an existing debt) from the first question to [target].
Future<void> _toPay(WidgetTester tester, GoalStep target) async {
  const order = [GoalStep.type, GoalStep.debt, GoalStep.when];
  for (final step in order) {
    if (step == target) return;
    switch (step) {
      case GoalStep.type:
        await _tap(tester, const Key('goal-type-paydown'));
      case GoalStep.debt:
        await _tap(tester, const Key('goal-debt-d1'));
      default:
        await _cont(tester);
    }
  }
}

void main() {
  group('choices go on by themselves', () {
    testWidgets('opens on the kind of goal, with no button: the choice is the action', (tester) async {
      await _pump(tester);
      expect(find.text('What kind of goal?'), findsOneWidget);
      expect(find.text('Save for something'), findsOneWidget);
      expect(find.text('Pay down a debt'), findsOneWidget);
      expect(find.text('1 of 8'), findsOneWidget);
      expect(_hasContinue(tester), isFalse);
    });

    testWidgets('tapping a kind slides the next question in', (tester) async {
      await _pump(tester);
      await _tap(tester, const Key('goal-type-save'));
      expect(find.text('What is it for?'), findsOneWidget);
      expect(find.text('2 of 8'), findsOneWidget);
    });

    testWidgets('paying down is a shorter path, and asks which debt', (tester) async {
      await _pump(tester, debts: [_debt()]);
      await _tap(tester, const Key('goal-type-paydown'));
      expect(find.text('Which debt?'), findsOneWidget);
      expect(find.text('2 of 4'), findsOneWidget);
      expect(_hasContinue(tester), isFalse);
    });

    testWidgets('the Islamic tab offers ten icons, the everyday tab fourteen', (tester) async {
      await _pump(tester);
      await _tap(tester, const Key('goal-type-save'));
      expect(find.text('What is it for?'), findsOneWidget);
      for (final i in GoalIcon.islamicIcons) {
        expect(find.byKey(Key('goal-icon-${i.slug}'), skipOffstage: false), findsOneWidget, reason: i.slug);
      }
      expect(find.byType(SlidingSegmentedControl), findsOneWidget, reason: 'the app\'s own tabs, not a one-off');
      await tester.tap(find.text('Everyday'));
      await tester.pumpAndSettle();
      for (final i in GoalIcon.everydayIcons) {
        expect(find.byKey(Key('goal-icon-${i.slug}'), skipOffstage: false), findsOneWidget, reason: i.slug);
      }
      for (final i in GoalIcon.islamicIcons) {
        expect(find.byKey(Key('goal-icon-${i.slug}'), skipOffstage: false), findsNothing, reason: i.slug);
      }
      await tester.tap(find.text('Islamic'));
      await tester.pumpAndSettle();
      for (final i in GoalIcon.islamicIcons) {
        expect(find.byKey(Key('goal-icon-${i.slug}'), skipOffstage: false), findsOneWidget, reason: i.slug);
      }
    });

    testWidgets('the icon tiles have no border, and sink under the finger', (tester) async {
      await _pump(tester);
      await _tap(tester, const Key('goal-type-save'));
      final tile = find.byKey(const Key('goal-icon-hajj'));
      for (final box in tester.widgetList<AnimatedContainer>(find.descendant(of: tile, matching: find.byType(AnimatedContainer)))) {
        expect((box.decoration as BoxDecoration?)?.border, isNull);
      }
      double scale() => tester.widget<Transform>(find.descendant(of: tile, matching: find.byType(Transform)).first).transform.storage[0];
      expect(scale(), 1);
      final gesture = await tester.startGesture(tester.getCenter(tile));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 130));
      expect(scale(), lessThan(1));
      await gesture.moveBy(const Offset(0, 80)); // a scroll starting on it is not a tap
      await gesture.up();
      await tester.pumpAndSettle();
    });

    testWidgets('picking an icon names the goal after it and goes on to the name', (tester) async {
      final (c, _) = await _pump(tester);
      await _tap(tester, const Key('goal-type-save'));
      expect(_hasContinue(tester), isFalse);
      await _tap(tester, const Key('goal-icon-hajj'));
      expect(find.text('Name your goal'), findsOneWidget);
      expect(find.widgetWithText(TextField, 'Hajj fund'), findsOneWidget);
      expect(c.read(goalDraftProvider).icon, GoalIcon.hajj);
      expect(_continueEnabled(tester), isTrue);
    });

    testWidgets('"Start from zero" goes on by itself; "I already have some" waits for Continue', (tester) async {
      final (c, _) = await _pump(tester, draft: _seed);
      await _toSave(tester, GoalStep.starting);
      expect(find.text('Already put some aside?'), findsOneWidget);
      expect(_hasContinue(tester), isFalse);
      await _tap(tester, const Key('goal-start-some'));
      expect(find.text('Already put some aside?'), findsOneWidget, reason: 'opening the amounts is not an answer yet');
      expect(c.read(goalDraftProvider).startWithExisting, isTrue);
      expect(_hasContinue(tester), isTrue);
    });

    testWidgets('tapping a debt goes on to its date; "New debt" goes on to describing it', (tester) async {
      await _pump(tester, debts: [_debt()]);
      await _toPay(tester, GoalStep.when);
      expect(find.text('Pay it back by when?'), findsOneWidget);
      expect(find.text('Due Dec 15'), findsOneWidget);
    });

    testWidgets('a debt that is not in Amana yet is asked who and how much', (tester) async {
      final (c, _) = await _pump(tester, debts: [_debt()]);
      await _tap(tester, const Key('goal-type-paydown'));
      await _tap(tester, const Key('goal-debt-new'));
      expect(find.text('Who do you owe?'), findsOneWidget);
      expect(find.text('3 of 5'), findsOneWidget);
      expect(_continueEnabled(tester), isFalse);
      await tester.enterText(find.byKey(const Key('new-debt-counterparty')), 'Sara');
      await tester.enterText(find.byKey(const Key('new-debt-amount')), '500');
      await tester.pump();
      expect(c.read(goalDraftProvider).name, 'Pay back Sara');
      expect(_continueEnabled(tester), isTrue);
    });

    testWidgets('a debt that already has a goal cannot be picked again', (tester) async {
      final taken = AmanahRecord(
        id: 'd1', type: AmanahType.DEBT_OWED, description: 'Car repair', amount: 1200, counterparty: 'Ahmed',
        dueDate: '2026-12-15', isPaid: false, paidAmount: 0, createdAt: 0, goalId: 'g9',
      );
      await _pump(tester, debts: [taken]);
      await _tap(tester, const Key('goal-type-paydown'));
      await tester.tap(find.byKey(const Key('goal-debt-d1')));
      await tester.pumpAndSettle();
      expect(find.text('Which debt?'), findsOneWidget);
    });
  });

  group('questions that need an answer', () {
    testWidgets('the amount question is big, and Continue waits for a number', (tester) async {
      await _pump(tester, draft: _seed.copyWith(clearTarget: true));
      await _toSave(tester, GoalStep.amount);
      expect(find.text('How much do you need?'), findsOneWidget);
      expect(_continueEnabled(tester), isFalse);
      await tester.enterText(find.byKey(const Key('goal-target-field')), '8000');
      await tester.pump();
      expect(_continueEnabled(tester), isTrue);
    });

    testWidgets('an emptied name stops the flow', (tester) async {
      await _pump(tester, draft: _seed);
      await _toSave(tester, GoalStep.name);
      await tester.enterText(find.byKey(const Key('goal-name-field')), '  ');
      await tester.pump();
      expect(_continueEnabled(tester), isFalse);
    });

    testWidgets('the keyboard\'s own "next" goes on when the question is answered', (tester) async {
      await _pump(tester, draft: _seed);
      await _toSave(tester, GoalStep.name);
      await tester.testTextInput.receiveAction(TextInputAction.next);
      await tester.pumpAndSettle(const Duration(milliseconds: 600));
      expect(find.text('How much do you need?'), findsOneWidget);
    });
  });

  group('by when', () {
    testWidgets('a quick pick sets the date in one tap, and "No deadline" takes it away', (tester) async {
      final (c, _) = await _pump(tester, draft: GoalDraft(icon: GoalIcon.hajj, name: 'Hajj fund', nameEdited: true, target: 8000));
      await _toSave(tester, GoalStep.when);
      expect(find.text('By when?'), findsOneWidget);
      expect(c.read(goalDraftProvider).date, isNull);
      final now = DateTime.now();
      await _tap(tester, const Key('goal-date-12'));
      expect(c.read(goalDraftProvider).date, goalDateIn(DateTime(now.year, now.month, now.day), 12));
      expect(find.byKey(const Key('goal-date-caption')), findsOneWidget);
      await _tap(tester, const Key('goal-date-none'));
      expect(c.read(goalDraftProvider).date, isNull);
    });

    testWidgets('shows the monthly amount, the verdict and what the last months left over', (tester) async {
      await _pump(tester, draft: _seed);
      await _toSave(tester, GoalStep.when);
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('goal-required-monthly')), findsOneWidget);
      expect(find.text(r'$615'), findsOneWidget);
      expect(find.text('On track'), findsOneWidget);
      expect(find.text(r'$1,670/mo'), findsOneWidget);
      expect(find.byKey(const Key('goal-shortfall-callout')), findsNothing);
    });

    testWidgets('not affordable yet names the shortfall, offers two fixes, and still lets the user go on', (tester) async {
      await _pump(
        tester,
        draft: _seed,
        preview: _preview(
          verdict: GoalVerdict.unaffordable,
          monthly: 2293,
          shortfall: 623,
          suggestion: GoalSuggestion(date: DateTime(2027, 8, 15), monthlyAtDate: 1251, affordableTarget: 11260),
        ),
      );
      await _toSave(tester, GoalStep.when);
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      expect(find.text('Not affordable yet'), findsOneWidget);
      expect(find.text(r'$623 a month short'), findsOneWidget);
      expect(find.byKey(const Key('goal-fix-date')), findsOneWidget);
      expect(find.byKey(const Key('goal-fix-target')), findsOneWidget);
      expect(find.text('Continue anyway'), findsOneWidget);
      expect(_continueEnabled(tester), isTrue);
    });

    testWidgets('while the plan is worked out the button says so, and never says Continue', (tester) async {
      final gate = Completer<GoalPreview>();
      await _pump(tester, draft: _seed, previewLoader: () => gate.future);
      await _toWhenPending(tester);
      expect(find.byKey(const Key('goal-preview-loading')), findsOneWidget);
      expect(find.text('Checking your plan…'), findsOneWidget);
      expect(find.text('Continue'), findsNothing);
      expect(find.text('Continue anyway'), findsNothing);
      expect(_continueEnabled(tester), isFalse, reason: 'held for the moment it takes, not hidden');

      gate.complete(_preview(verdict: GoalVerdict.unaffordable, monthly: 2293, shortfall: 623));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('goal-preview-loading')), findsNothing);
      expect(find.text('Checking your plan…'), findsNothing);
      expect(find.text('Continue anyway'), findsOneWidget);
      expect(_continueEnabled(tester), isTrue);
    });

    testWidgets('an affordable plan goes from checking straight to Continue', (tester) async {
      final gate = Completer<GoalPreview>();
      await _pump(tester, draft: _seed, previewLoader: () => gate.future);
      await _toWhenPending(tester);
      expect(find.text('Checking your plan…'), findsOneWidget);
      gate.complete(_preview());
      await tester.pumpAndSettle();
      expect(find.text('Continue'), findsOneWidget);
      expect(find.text('Continue anyway'), findsNothing);
      expect(find.textContaining('set aside'), findsWidgets);
    });

    testWidgets('a plan that cannot be worked out does not hold the button', (tester) async {
      await _pump(tester, draft: _seed, previewLoader: () => Future<GoalPreview>.error(Exception('offline')));
      await _toSave(tester, GoalStep.when);
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('goal-preview-error')), findsOneWidget);
      expect(find.text('Continue'), findsOneWidget);
      expect(_continueEnabled(tester), isTrue);
    });

    testWidgets('not affordable keeps the same brand button, and says why you can go on', (tester) async {
      await _pump(tester, draft: _seed, preview: _preview(verdict: GoalVerdict.unaffordable, monthly: 2293, shortfall: 623));
      await _toSave(tester, GoalStep.when);
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      final style = tester.widget<ElevatedButton>(find.byKey(const Key('goal-create-next'))).style!;
      expect(style.backgroundColor!.resolve({}), NafiaColors.brand, reason: 'the callout carries the warning, not the button');
      expect(find.text('You can change the date or amount later'), findsOneWidget);
    });

    testWidgets('the skeleton is the shape of the card that replaces it', (tester) async {
      final gate = Completer<GoalPreview>();
      // The test font is about twice as wide as the app's; a smaller scale stands in for it.
      await _pump(tester, draft: _seed, previewLoader: () => gate.future, textScale: 0.6);
      await _toWhenPending(tester);
      final loading = tester.getSize(find.byKey(const Key('goal-preview-loading')));
      gate.complete(_preview());
      await tester.pumpAndSettle();
      final loaded = tester.getSize(find.byKey(const Key('goal-projection-card')));
      expect(loading.width, loaded.width);
      expect((loading.height - loaded.height).abs(), lessThan(12), reason: 'the card does not jump when the plan arrives');
    });

    testWidgets('"3 months" is three months of saving, not four', (tester) async {
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      // The plan counts calendar months, this one and the date's included.
      int planned(DateTime d) => (d.year - today.year) * 12 + d.month - today.month + 1;
      for (final m in [3, 6, 12, 24]) {
        expect(planned(goalDateIn(today, m)), m, reason: '$m months');
      }
      expect(goalDateIn(DateTime(2026, 10, 6), 3), DateTime(2026, 12, 31));
      expect(goalDateIn(DateTime(2026, 12, 30), 3), DateTime(2027, 2, 28));
      expect(goalDateIn(DateTime(2027, 1, 31), 1), DateTime(2027, 1, 31));
    });

    testWidgets('the dates are one swipeable row, and the one chosen is brought into view', (tester) async {
      final (c, _) = await _pump(tester, draft: _seed.copyWith(clearDate: true));
      await _toSave(tester, GoalStep.when);
      await tester.pump(const Duration(milliseconds: 500));
      final tops = {
        for (final k in ['goal-date-3', 'goal-date-6', 'goal-date-12', 'goal-date-24', 'goal-date-pick', 'goal-date-none'])
          tester.getTopLeft(find.byKey(Key(k), skipOffstage: false)).dy,
      };
      expect(tops.length, 1, reason: 'every date is on the same row, not wrapped under each other');
      final row = tester.getRect(find.byKey(const Key('goal-date-row')));
      final scroller = tester.state<ScrollableState>(find.descendant(of: find.byKey(const Key('goal-date-row')), matching: find.byType(Scrollable)));
      expect(scroller.position.maxScrollExtent, greaterThan(0), reason: 'more than fits, so it swipes');
      bool inView(String key) {
        final r = tester.getRect(find.byKey(Key(key)));
        return r.left >= row.left && r.right <= row.right;
      }
      // No date means "No deadline" is the chosen one, and the row opens showing it.
      expect(inView('goal-date-none'), isTrue);
      expect(scroller.position.pixels, greaterThan(0));

      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final notifier = c.read(goalDraftProvider.notifier);
      notifier.setDate(goalDateIn(today, 3));
      await tester.pumpAndSettle();
      expect(inView('goal-date-3'), isTrue, reason: 'it slid back to the three months that were picked');
      final early = scroller.position.pixels;
      notifier.setDate(goalDateIn(today, 24));
      await tester.pumpAndSettle();
      expect(inView('goal-date-24'), isTrue);
      expect(scroller.position.pixels, greaterThan(early));
      expect(find.text('By when?'), findsOneWidget, reason: 'and the page did not move');
    });

    testWidgets('the question and the dates stay put while the plan scrolls under them', (tester) async {
      await _pump(
        tester,
        draft: _seed,
        size: const Size(402, 560),
        preview: _preview(verdict: GoalVerdict.unaffordable, monthly: 2293, shortfall: 623),
      );
      await _toSave(tester, GoalStep.when);
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      final heading = tester.getTopLeft(find.text('By when?'));
      final dates = tester.getTopLeft(find.byKey(const Key('goal-date-3')));
      final amount = tester.getTopLeft(find.byKey(const Key('goal-required-monthly')));
      await tester.drag(find.byKey(const Key('goal-plan-scroll')), const Offset(0, -200));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(find.text('By when?')), heading);
      expect(tester.getTopLeft(find.byKey(const Key('goal-date-3'))), dates);
      expect(tester.getTopLeft(find.byKey(const Key('goal-required-monthly'))).dy, lessThan(amount.dy), reason: 'only the plan moved');
    });

    testWidgets('what is wrong with the plan is shown straight under the figure, above the chart', (tester) async {
      await _pump(
        tester,
        draft: _seed,
        preview: _preview(
          verdict: GoalVerdict.unaffordable,
          monthly: 2293,
          shortfall: 623,
          suggestion: GoalSuggestion(date: DateTime(2027, 8, 15), monthlyAtDate: 1251, affordableTarget: 11260),
        ),
      );
      await _toSave(tester, GoalStep.when);
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      final amount = tester.getRect(find.byKey(const Key('goal-required-monthly')));
      final callout = tester.getRect(find.byKey(const Key('goal-shortfall-callout')));
      final fix = tester.getRect(find.byKey(const Key('goal-fix-date')));
      final chart = tester.getRect(find.byType(ProjectionChart, skipOffstage: false));
      expect(callout.top, greaterThan(amount.bottom));
      expect(callout.bottom, lessThan(chart.top), reason: 'the explanation and its fixes come before the chart');
      expect(fix.bottom, lessThanOrEqualTo(callout.bottom));
    });

    testWidgets('a plan that runs on below the button says so, and the pill takes you there', (tester) async {
      await _pump(tester, draft: _seed, size: const Size(402, 600));
      await _toSave(tester, GoalStep.when);
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      double shown() => tester.widget<AnimatedOpacity>(find.byKey(const Key('goal-plan-more'))).opacity;
      expect(shown(), 1);
      expect(find.text('Chart & details'), findsOneWidget);
      await tester.tap(find.text('Chart & details'));
      await tester.pumpAndSettle();
      expect(shown(), 0, reason: 'at the end there is nothing more to point at');
    });

    testWidgets('and says nothing when the whole plan is already in view', (tester) async {
      await _pump(tester, draft: _seed, size: const Size(402, 1800));
      await _toSave(tester, GoalStep.when);
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      expect(tester.widget<AnimatedOpacity>(find.byKey(const Key('goal-plan-more'))).opacity, 0);
    });

    testWidgets('a suggested date or target is applied in one tap', (tester) async {
      final (c, _) = await _pump(
        tester,
        draft: _seed,
        preview: _preview(
          verdict: GoalVerdict.unaffordable,
          monthly: 2293,
          shortfall: 623,
          suggestion: GoalSuggestion(date: DateTime(2027, 12, 15), monthlyAtDate: 1251, affordableTarget: 11260),
        ),
      );
      await _toSave(tester, GoalStep.when);
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('goal-fix-date')));
      await tester.tap(find.byKey(const Key('goal-fix-date')));
      await tester.pump();
      expect(c.read(goalDraftProvider).date, DateTime(2027, 12, 15));
      await tester.ensureVisible(find.byKey(const Key('goal-fix-target')));
      await tester.tap(find.byKey(const Key('goal-fix-target')));
      await tester.pump();
      expect(c.read(goalDraftProvider).target, 11260);
    });

    testWidgets('without a date there is no plan to show, only why a date helps', (tester) async {
      await _pump(tester, draft: GoalDraft(icon: GoalIcon.hajj, name: 'Hajj fund', nameEdited: true, target: 8000));
      await _toSave(tester, GoalStep.when);
      expect(find.byKey(const Key('goal-no-date')), findsOneWidget);
      expect(find.byKey(const Key('goal-projection-card')), findsNothing);
    });
  });

  group('accounts and starting money', () {
    testWidgets('every account is counted by default; a card is shown but not offered', (tester) async {
      final (c, _) = await _pump(tester, draft: _seed);
      await _toSave(tester, GoalStep.accounts);
      expect(find.text('Which accounts feed it?'), findsOneWidget);
      expect(find.byKey(const Key('goal-account-chk')), findsOneWidget);
      expect(find.byKey(const Key('goal-account-sav')), findsOneWidget);
      expect(find.text('Card or loan, not counted'), findsOneWidget);
      expect(c.read(goalDraftProvider).accountScope, isNull);
    });

    testWidgets('unticking an account narrows the goal to the others', (tester) async {
      final (c, _) = await _pump(tester, draft: _seed);
      await _toSave(tester, GoalStep.accounts);
      await tester.tap(find.byKey(const Key('goal-account-chk')));
      await tester.pump();
      expect(c.read(goalDraftProvider).accountScope, {'sav'});
    });

    testWidgets('starting money is counted per account and totalled', (tester) async {
      final (c, _) = await _pump(tester, draft: _seed);
      await _toSave(tester, GoalStep.starting);
      await _tap(tester, const Key('goal-start-some'));
      await tester.enterText(find.byKey(const Key('goal-start-chk')), '800');
      await tester.enterText(find.byKey(const Key('goal-start-sav')), '440');
      await tester.pump();
      expect(c.read(goalDraftProvider).startAmount, 1240);
      expect(find.text(r'$1,240'), findsWidgets);
    });

    testWidgets('asking for more than an account has free stops the flow', (tester) async {
      await _pump(tester, draft: _seed);
      await _toSave(tester, GoalStep.starting);
      await _tap(tester, const Key('goal-start-some'));
      await tester.enterText(find.byKey(const Key('goal-start-chk')), '3000'); // 2,180 free
      await tester.pumpAndSettle();
      expect(_continueEnabled(tester), isFalse);
      await tester.enterText(find.byKey(const Key('goal-start-chk')), '2000');
      await tester.pumpAndSettle();
      expect(_continueEnabled(tester), isTrue);
    });
  });

  group('the amount question', () {
    testWidgets('is asked in the reporting currency unless another is chosen', (tester) async {
      final (c, _) = await _pump(tester, draft: _seed.copyWith(clearTarget: true));
      await _toSave(tester, GoalStep.amount);
      expect(find.text('How much do you need?'), findsOneWidget);
      expect(find.byKey(const Key('goal-target-field')), findsOneWidget);
      expect(find.text('USD'), findsOneWidget);
      expect(find.textContaining('converted'), findsNothing);
      expect(c.read(goalDraftProvider).currency, isNull);
    });

    testWidgets('the number has no box that grows with it', (tester) async {
      await _pump(tester, draft: _seed.copyWith(clearTarget: true));
      await _toSave(tester, GoalStep.amount);
      final field = tester.widget<TextField>(find.byKey(const Key('goal-target-field')));
      expect(field.decoration!.filled, isFalse);
      await tester.enterText(find.byKey(const Key('goal-target-field')), '12500');
      await tester.pump();
      expect(find.text(r'$'), findsOneWidget, reason: 'the symbol sits before the number');
    });

    testWidgets('another currency can be chosen, and the goal says it will be converted', (tester) async {
      final (c, _) = await _pump(tester, draft: _seed.copyWith(clearTarget: true));
      await _toSave(tester, GoalStep.amount);
      await tester.tap(find.text('USD'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('British Pound'));
      await tester.pumpAndSettle();
      expect(c.read(goalDraftProvider).currency, 'GBP');
      expect(find.text('GBP'), findsOneWidget);
      expect(find.textContaining('Saved in USD, converted'), findsOneWidget);
      expect(find.text('£'), findsOneWidget);
    });

    testWidgets('choosing the reporting currency again takes the note away', (tester) async {
      final (c, _) = await _pump(tester, draft: _seed.copyWith(clearTarget: true, currency: 'GBP'));
      await _toSave(tester, GoalStep.amount);
      expect(find.textContaining('Saved in USD, converted'), findsOneWidget);
      await tester.tap(find.text('GBP'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('US Dollar'));
      await tester.pumpAndSettle();
      expect(c.read(goalDraftProvider).currency, isNull);
      expect(find.textContaining('converted'), findsNothing);
    });

    testWidgets('the goal is created with the currency the target was typed in', (tester) async {
      final (_, goals) = await _pump(tester, draft: _seed.copyWith(currency: 'GBP'));
      await _toSave(tester, GoalStep.review);
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      await _cont(tester);
      expect(goals.created!['currency'], 'GBP');
      expect(goals.created!['target'], 8000);
    });

    testWidgets('and with none at all when it was the reporting currency', (tester) async {
      final (_, goals) = await _pump(tester, draft: _seed);
      await _toSave(tester, GoalStep.review);
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      await _cont(tester);
      expect(goals.created!['currency'], isNull);
    });
  });

  group('review and create', () {
    testWidgets('shows what changes this month and creates the goal with everything chosen', (tester) async {
      final seeded = _seed.copyWith(startWithExisting: true, funding: {'chk': 800, 'sav': 440});
      final (_, goals) = await _pump(tester, draft: seeded);
      await _toSave(tester, GoalStep.starting);
      await _tap(tester, const Key('goal-start-some'));
      await _cont(tester);
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('goal-review-name')), findsOneWidget);
      expect(find.byKey(const Key('goal-what-changes')), findsOneWidget);
      expect(find.text('8 of 8'), findsOneWidget);
      // safe to spend 2,310 before; the plan of 615 comes out of it
      expect(find.byKey(const Key('goal-safe-after')), findsOneWidget);
      expect(find.text(r'$1,695'), findsOneWidget);
      expect(find.text('Create goal'), findsOneWidget);

      await _cont(tester);
      expect(goals.created, isNotNull);
      expect(goals.created!['name'], 'Hajj fund');
      expect(goals.created!['icon'], 'hajj');
      expect(goals.created!['type'], GoalType.save);
      expect(goals.created!['target'], 8000);
      expect(goals.created!['initial'], 1240);
      expect(goals.created!['scope'], isNull);
      expect(goals.created!['funding'], {'chk': 800.0, 'sav': 440.0});
      expect(find.text('detail new-goal'), findsOneWidget);
    });

    testWidgets('the name can still be changed on the last screen', (tester) async {
      final (_, goals) = await _pump(tester, draft: _seed);
      await _toSave(tester, GoalStep.review);
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('goal-review-name')), 'Our Hajj');
      await tester.pump();
      await _cont(tester);
      expect(goals.created!['name'], 'Our Hajj');
    });

    testWidgets('a pay-down goal is created against its debt, with no target of its own', (tester) async {
      final draft = GoalDraft(type: GoalType.paydown, icon: GoalIcon.debtFree, debt: _debt(), name: 'Pay back Ahmed', nameEdited: true);
      final (_, goals) = await _pump(tester, draft: draft, debts: [_debt()], preview: _preview(monthly: 400));
      await _toPay(tester, GoalStep.review); // type → debt → date
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      expect(find.text('4 of 4'), findsOneWidget);
      await _cont(tester); // create
      expect(goals.created!['type'], GoalType.paydown);
      expect(goals.created!['amanahId'], 'd1');
      expect(goals.created!['target'], 0);
      expect(goals.created!['icon'], 'debt_free');
    });

    testWidgets('a new debt is created together with the goal', (tester) async {
      final draft = GoalDraft(
        type: GoalType.paydown,
        icon: GoalIcon.debtFree,
        newDebt: true,
        counterparty: 'Sara',
        debtAmount: 500,
        name: 'Pay back Sara',
        nameEdited: true,
        date: DateTime(2027, 1, 15),
      );
      final (_, goals) = await _pump(tester, draft: draft, debts: [_debt()], preview: _preview(monthly: 100));
      await _tap(tester, const Key('goal-type-paydown'));
      await _tap(tester, const Key('goal-debt-new'));
      await _cont(tester); // describe the debt
      await _cont(tester); // by when
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      await _cont(tester); // create
      final debt = goals.created!['newDebt'] as NewDebtDraft;
      expect(debt.counterparty, 'Sara');
      expect(debt.amount, 500);
      expect(debt.dueDate, DateTime(2027, 1, 15));
      expect(goals.created!['amanahId'], isNull);
    });
  });

  testWidgets('back steps through the questions before it leaves the flow', (tester) async {
    await _pump(tester, draft: _seed);
    await _toSave(tester, GoalStep.amount);
    expect(find.text('4 of 8'), findsOneWidget);
    await tester.tap(find.byType(HeaderBackButton));
    await tester.pumpAndSettle();
    expect(find.text('3 of 8'), findsOneWidget);
    expect(find.text('Name your goal'), findsOneWidget);
  });

  testWidgets('the questions slide sideways, as the Round Ups setup does: the next one is not faded in', (tester) async {
    await _pump(tester);
    await tester.tap(find.byKey(const Key('goal-type-save')));
    await tester.pump(const Duration(milliseconds: 200)); // the tapped choice's pause
    await tester.pump(const Duration(milliseconds: 160)); // half the slide
    final first = tester.getTopLeft(find.text('What kind of goal?')).dx;
    final second = tester.getTopLeft(find.text('What is it for?')).dx;
    expect(first, lessThan(0), reason: 'the old question is on its way out to the left');
    expect(second, greaterThan(0), reason: 'the new one is on its way in from the right');
    expect(find.byType(FadeTransition).evaluate().where((e) => (e.widget as FadeTransition).opacity.value < 1).isEmpty, isTrue);
  });

  testWidgets('the progress bar fills as the questions are answered', (tester) async {
    await _pump(tester, draft: _seed);
    double fill() => tester.getSize(find.byType(FractionallySizedBox).first).width;
    final first = fill();
    await _toSave(tester, GoalStep.name);
    expect(find.text('3 of 8'), findsOneWidget);
    expect(fill() / first, closeTo(3, 0.05));
  });

  testWidgets('the kind cards are banner pictures with no border, not icons', (tester) async {
    await _pump(tester);
    for (final key in ['goal-type-save', 'goal-type-paydown']) {
      final card = find.byKey(Key(key));
      expect(find.descendant(of: card, matching: find.byType(Image)), findsOneWidget, reason: key);
      expect(find.descendant(of: card, matching: find.byType(GoalIconBadge)), findsNothing, reason: key);
      expect(find.descendant(of: card, matching: find.byType(ImageFiltered)), findsOneWidget, reason: '$key: the picture is blurred so the words are what is looked at');
      final box = tester.widget<Container>(
        find.descendant(of: card, matching: find.byType(Container)).first,
      );
      expect((box.decoration! as BoxDecoration).border, isNull, reason: '$key must have no border, selected or not');
    }
    final images = tester.widgetList<Image>(find.byType(Image)).map((i) => (i.image as ResizeImage).imageProvider as AssetImage);
    expect(images.map((a) => a.assetName), containsAll([
      'assets/illustrations/goals/kind_save.jpg',
      'assets/illustrations/goals/kind_paydown.jpg',
    ]));
  });

  testWidgets('the kind question fills the screen: the cards and the line under them, with nothing to scroll', (tester) async {
    await _pump(tester, textScale: 0.55);
    expect(find.byType(SingleChildScrollView), findsNothing);
    final save = tester.getRect(find.byKey(const Key('goal-type-save')));
    final pay = tester.getRect(find.byKey(const Key('goal-type-paydown')));
    expect(save.height, closeTo(pay.height, 0.5), reason: 'the two cards share the height equally');
    expect(save.height, greaterThan(220));
    final note = tester.getRect(find.text('Debts come first: what you owe is set aside before savings.'));
    expect(note.bottom, lessThanOrEqualTo(874));
    expect(874 - note.bottom, lessThan(60), reason: 'the footnote sits at the foot of the screen, not floating mid-way');
    expect(pay.bottom, lessThan(note.top));
  });

  testWidgets('a screen too short for that scrolls rather than cramming the cards', (tester) async {
    await _pump(tester, size: const Size(320, 568));
    expect(tester.takeException(), isNull);
    expect(find.byType(SingleChildScrollView), findsOneWidget);
    final save = tester.getRect(find.byKey(const Key('goal-type-save')));
    expect(save.height, greaterThanOrEqualTo(240), reason: 'never smaller than the least it reads at');
  });

  testWidgets('a kind card sinks under the finger, as every other tappable surface does', (tester) async {
    await _pump(tester);
    double scaleOf(String key) {
      final t = tester.widget<Transform>(find.descendant(of: find.byKey(Key(key)), matching: find.byType(Transform)).first);
      return t.transform.storage[0]; // x scale (the z scale stays 1, so getMaxScaleOnAxis would too)
    }
    expect(scaleOf('goal-type-save'), 1);
    final gesture = await tester.startGesture(tester.getCenter(find.byKey(const Key('goal-type-save'))));
    await tester.pump(); // the ticker starts on the first frame
    await tester.pump(const Duration(milliseconds: 130));
    expect(scaleOf('goal-type-save'), lessThan(1), reason: 'pressed in');
    expect(scaleOf('goal-type-paydown'), 1, reason: 'only the one being pressed');
    await gesture.moveBy(const Offset(0, 80)); // a scroll starting on it is not a tap
    await gesture.up();
    await tester.pumpAndSettle();
    expect(scaleOf('goal-type-save'), 1);
    expect(find.text('What kind of goal?'), findsOneWidget, reason: 'and did not go on');
  });

  testWidgets('the progress bar moves with the slide itself, not after it', (tester) async {
    await _pump(tester);
    double fill() => tester.getSize(find.byType(FractionallySizedBox).first).width;
    final first = fill();
    await tester.tap(find.byKey(const Key('goal-type-save')));
    await tester.pump(const Duration(milliseconds: 200)); // the pause is over, the slide begins
    await tester.pump(const Duration(milliseconds: 100));
    final mid = fill();
    expect(mid, greaterThan(first), reason: 'already moving while the page is mid-slide');
    await tester.pumpAndSettle();
    expect(fill() / first, closeTo(2, 0.05));
    expect(mid, lessThan(fill()));
  });

  testWidgets('arriving from a debt starts on its date', (tester) async {
    final (c, _) = await _pump(tester, debts: [_debt()], amanahId: 'd1');
    expect(find.text('Pay it back by when?'), findsOneWidget);
    expect(find.text('3 of 4'), findsOneWidget);
    expect(c.read(goalDraftProvider).debt?.id, 'd1');
    expect(c.read(goalDraftProvider).name, 'Pay back Ahmed');
  });
}
