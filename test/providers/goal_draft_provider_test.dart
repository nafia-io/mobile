import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/models/amanah.dart';
import 'package:nafia/models/goal.dart';
import 'package:nafia/providers/goal_draft_provider.dart';
import 'package:nafia/widgets/goal_icon.dart';

AmanahRecord _debt({String? due = '2026-12-15'}) => AmanahRecord(
  id: 'd1',
  type: AmanahType.DEBT_OWED,
  description: 'Car',
  amount: 1200,
  counterparty: 'Ahmed',
  dueDate: due,
  isPaid: false,
  paidAmount: 200,
  createdAt: 0,
);

void main() {
  late ProviderContainer c;
  GoalDraftNotifier n() => c.read(goalDraftProvider.notifier);
  GoalDraft d() => c.read(goalDraftProvider);

  setUp(() {
    c = ProviderContainer();
    c.listen(goalDraftProvider, (_, _) {}); // autoDispose
  });
  tearDown(() => c.dispose());

  group('naming', () {
    test('picking an icon names the goal while the name is still the suggestion', () {
      n().pickIcon(GoalIcon.hajj);
      expect(d().name, 'Hajj fund');
      n().pickIcon(GoalIcon.umrah);
      expect(d().name, 'Umrah fund');
    });

    test('a name the user typed is never overwritten by an icon', () {
      n().setName('Our Hajj');
      n().pickIcon(GoalIcon.hajj);
      expect(d().name, 'Our Hajj');
      expect(d().icon, GoalIcon.hajj);
    });
  });

  group('type', () {
    test('switching kind starts the choices over, and pay-down defaults its icon', () {
      n().pickIcon(GoalIcon.hajj);
      n().setType(GoalType.paydown);
      expect(d().type, GoalType.paydown);
      expect(d().icon, GoalIcon.debtFree);
      expect(d().name, '');
    });

    test('choosing the same kind again keeps the draft', () {
      n().pickIcon(GoalIcon.hajj);
      n().setType(GoalType.save);
      expect(d().icon, GoalIcon.hajj);
    });
  });

  group('accounts', () {
    const all = {'a', 'b', 'c'};

    test('every account is the default, stored as null', () {
      expect(d().accountScope, isNull);
    });

    test('unticking one narrows to the rest; ticking it back returns to all', () {
      n().toggleAccount('b', all);
      expect(d().accountScope, {'a', 'c'});
      n().toggleAccount('b', all);
      expect(d().accountScope, isNull);
    });

    test('money cannot start from an account the goal no longer counts', () {
      n().setStartWithExisting(true);
      n().setFunding('b', 300);
      n().setFunding('a', 100);
      n().toggleAccount('b', all);
      expect(d().funding, {'a': 100});
      expect(d().startAmount, 100);
    });

    test('switching starting money off forgets the amounts', () {
      n().setStartWithExisting(true);
      n().setFunding('a', 100);
      n().setStartWithExisting(false);
      expect(d().funding, isEmpty);
      expect(d().startAmount, 0);
    });

    test('a zero or empty amount removes the line', () {
      n().setStartWithExisting(true);
      n().setFunding('a', 100);
      n().setFunding('a', 0);
      expect(d().funding, isEmpty);
    });
  });

  group('which questions are asked', () {
    test('a savings goal is asked its icon, name, amount, date, accounts and starting money', () {
      expect(d().steps, [
        GoalStep.type,
        GoalStep.icon,
        GoalStep.name,
        GoalStep.amount,
        GoalStep.when,
        GoalStep.accounts,
        GoalStep.starting,
        GoalStep.review,
      ]);
    });

    test('a pay-down goal is asked its debt and a date, and nothing a debt already knows', () {
      n().setType(GoalType.paydown);
      expect(d().steps, [GoalStep.type, GoalStep.debt, GoalStep.when, GoalStep.review]);
    });

    test('a debt that is not in Amana yet adds the question that describes it', () {
      n().setType(GoalType.paydown);
      n().startNewDebt();
      expect(d().steps, [GoalStep.type, GoalStep.debt, GoalStep.newDebt, GoalStep.when, GoalStep.review]);
      n().selectDebt(_debt());
      expect(d().steps, isNot(contains(GoalStep.newDebt)));
    });

    test('going back to the first question and changing the kind changes the rest', () {
      n().pickIcon(GoalIcon.hajj);
      n().setType(GoalType.paydown);
      expect(d().steps.length, 4);
      n().setType(GoalType.save);
      expect(d().steps.length, 8);
    });
  });

  group('what the steps need', () {
    test('choosing a kind needs nothing', () {
      expect(d().canContinue(GoalStep.type), isTrue);
    });

    test('a savings goal needs an icon, a name, then an amount', () {
      expect(d().canContinue(GoalStep.icon), isFalse);
      n().pickIcon(GoalIcon.home);
      expect(d().canContinue(GoalStep.icon), isTrue);
      expect(d().canContinue(GoalStep.name), isTrue); // the icon's own suggestion
      n().setName('   ');
      expect(d().canContinue(GoalStep.name), isFalse);
      n().setName('Home');
      expect(d().canContinue(GoalStep.name), isTrue);
      expect(d().canContinue(GoalStep.amount), isFalse);
      n().setTarget(5000);
      expect(d().canContinue(GoalStep.amount), isTrue);
    });

    test('a savings goal may have no date; the question never blocks', () {
      expect(d().canContinue(GoalStep.when), isTrue);
    });

    test('a pay-down goal needs a debt, existing or new', () {
      n().setType(GoalType.paydown);
      expect(d().canContinue(GoalStep.debt), isFalse);
      n().selectDebt(_debt());
      expect(d().canContinue(GoalStep.debt), isTrue);
      expect(d().canContinue(GoalStep.when), isTrue);
      n().startNewDebt();
      expect(d().canContinue(GoalStep.debt), isTrue); // "New debt" is an answer
      expect(d().canContinue(GoalStep.newDebt), isFalse);
      n().setCounterparty('Sara');
      expect(d().canContinue(GoalStep.newDebt), isFalse);
      n().setDebtAmount(300);
      expect(d().canContinue(GoalStep.newDebt), isTrue);
      expect(d().canContinue(GoalStep.when), isTrue);
    });

    test('a pay-down goal with nothing owed has no date to plan', () {
      n().setType(GoalType.paydown);
      expect(d().canContinue(GoalStep.when), isFalse);
    });

    test('with no accounts chosen the goal cannot go on', () {
      n().toggleAccount('a', {'a'});
      expect(d().accountScope, <String>{});
      expect(d().canContinue(GoalStep.accounts), isFalse);
    });

    test('starting money never blocks the question', () {
      expect(d().canContinue(GoalStep.starting), isTrue);
    });

    test('the review needs the name it will create the goal with', () {
      n().setName('');
      expect(d().canContinue(GoalStep.review), isFalse);
      n().setName('Hajj fund');
      expect(d().canContinue(GoalStep.review), isTrue);
    });
  });

  group('pay-down', () {
    test('the goal clears what is still owed and takes the debt\'s date', () {
      n().setType(GoalType.paydown);
      n().selectDebt(_debt());
      expect(d().debtOutstanding, 1000);
      expect(d().effectiveDate, DateTime(2026, 12, 15));
      n().setDate(DateTime(2027, 1, 20));
      expect(d().effectiveDate, DateTime(2027, 1, 20));
    });

    test('a debt with no date has none to plan against', () {
      n().setType(GoalType.paydown);
      n().selectDebt(_debt(due: null));
      expect(d().effectiveDate, isNull);
    });

    test('naming follows the counterparty until the user names it', () {
      n().setType(GoalType.paydown);
      n().startNewDebt();
      n().setCounterparty('Ahmed K.');
      expect(d().name, 'Pay back Ahmed K.');
      n().setName('Ahmed');
      n().setCounterparty('Ahmed Khan');
      expect(d().name, 'Ahmed');
    });
  });

  group('the preview it asks for', () {
    test('equal drafts ask equal questions, so a preview is never fetched twice', () {
      n().setTarget(8000);
      n().setDate(DateTime(2027, 8, 15));
      final a = d().previewRequest;
      final b = d().previewRequest;
      expect(a, b);
      expect(a.hashCode, b.hashCode);
    });

    test('starting money is part of the question, and only when it is on', () {
      n().setTarget(8000);
      n().setDate(DateTime(2027, 8, 15));
      final without = d().previewRequest;
      n().setStartWithExisting(true);
      n().setFunding('a', 500);
      expect(d().previewRequest.startAmount, 500);
      expect(d().previewRequest, isNot(without));
    });

    test('the currency a target is typed in is part of the question', () {
      n().setTarget(8000);
      expect(d().currency, isNull, reason: 'the reporting currency is the default');
      final base = d().previewRequest;
      expect(base.currency, isNull);
      n().setCurrency('gbp', 'USD');
      expect(d().currency, 'GBP');
      expect(d().previewRequest.currency, 'GBP');
      expect(d().previewRequest, isNot(base));
      expect(d().previewRequest.toJson()['currency'], 'GBP');
    });

    test('choosing the reporting currency again goes back to the default', () {
      n().setTarget(8000);
      n().setCurrency('GBP', 'USD');
      n().setCurrency('usd', 'USD');
      expect(d().currency, isNull);
      expect(d().previewRequest.toJson().containsKey('currency'), isFalse);
    });

    test('a pay-down has no currency of its own to ask about', () {
      n().setCurrency('GBP', 'USD');
      n().setType(GoalType.paydown);
      n().selectDebt(_debt());
      expect(d().previewRequest.currency, isNull);
    });

    test('a pay-down asks about its debt, not a target', () {
      n().setType(GoalType.paydown);
      n().selectDebt(_debt());
      final r = d().previewRequest;
      expect(r.amanahId, 'd1');
      expect(r.targetAmount, 0);
      expect(r.targetDate, DateTime(2026, 12, 15));
    });
  });
}
