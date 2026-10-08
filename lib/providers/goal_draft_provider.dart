import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/amanah.dart';
import '../models/goal.dart';
import '../models/goal_preview.dart';
import '../widgets/goal_icon.dart';

/// The questions of the create flow. One question per screen; which of them are asked depends on
/// the kind of goal (see [GoalDraft.steps]).
enum GoalStep {
  /// Save for something, or pay down a debt. Answered by tapping a card.
  type('Kind'),

  /// The icon, which also suggests a name. Answered by tapping an icon.
  icon('Icon'),

  /// Pay-down: which debt. Answered by tapping one (or "New debt").
  debt('Debt'),

  /// Pay-down: who is owed and how much, for a debt that does not exist yet.
  newDebt('New debt'),

  /// Save: what to call it.
  name('Name'),

  /// Save: how much.
  amount('Amount'),

  /// By when, with the plan that date makes.
  when('Date'),

  /// Save: which accounts feed it.
  accounts('Accounts'),

  /// Save: money already put aside. "Start from zero" is answered by tapping it.
  starting('Starting'),

  /// Everything on one screen, and the button that creates the goal.
  review('Review');

  const GoalStep(this.label);
  final String label;
}

/// A goal being made, across the create flow's steps. Immutable: every change is a new draft, so a
/// preview keyed by what it asks can be compared and cached.
class GoalDraft {
  final GoalType type;

  final GoalIcon? icon;
  final String name;

  /// True once the user has typed in the name field, after which picking an icon no longer
  /// overwrites it with the icon's suggestion.
  final bool nameEdited;
  final double? target;

  /// The currency [target] is typed in. Null is the reporting currency, which is the default; the
  /// server converts anything else once, when the goal is made, so the goal itself is always kept
  /// in the reporting currency.
  final String? currency;
  final DateTime? date;

  /// Accounts the goal is limited to; null means every account (the default, which also covers
  /// accounts linked later).
  final Set<String>? accountScope;

  /// What the goal starts with, per account, in the reporting currency.
  final Map<String, double> funding;
  final bool startWithExisting;

  /// Pay-down: an existing debt, or a new one described by the fields below.
  final AmanahRecord? debt;
  final bool newDebt;
  final String counterparty;
  final double? debtAmount;
  final String? debtCurrency;

  const GoalDraft({
    this.type = GoalType.save,
    this.icon,
    this.name = '',
    this.nameEdited = false,
    this.target,
    this.currency,
    this.date,
    this.accountScope,
    this.funding = const {},
    this.startWithExisting = false,
    this.debt,
    this.newDebt = false,
    this.counterparty = '',
    this.debtAmount,
    this.debtCurrency,
  });

  bool get isPayDown => type == GoalType.paydown;

  /// What the goal starts with: the sum of what is being put in from accounts.
  double get startAmount =>
      startWithExisting ? funding.values.fold(0.0, (a, b) => a + b) : 0.0;

  /// What a pay-down goal clears: what is still owed on the chosen debt, or what was typed for a
  /// new one. In the debt's own currency; the server converts.
  double? get debtOutstanding {
    if (newDebt) return debtAmount;
    final d = debt;
    if (d == null) return null;
    return (d.amount - d.paidAmount).clamp(0.0, d.amount);
  }

  /// The date the goal is planned against: for a pay-down goal, the one chosen here or else the
  /// debt's own due date.
  DateTime? get effectiveDate {
    if (date != null) return date;
    if (isPayDown && !newDebt && debt?.dueDate != null) {
      return DateTime.tryParse(debt!.dueDate!);
    }
    return null;
  }

  /// The questions this goal is asked, in order. A savings goal names itself, sizes itself and
  /// chooses its accounts; a pay-down goal needs only its debt (its size and name come with it) and
  /// a date, since a debt is paid from the whole month's surplus rather than from chosen accounts.
  List<GoalStep> get steps => isPayDown
      ? [
          GoalStep.type,
          GoalStep.debt,
          if (newDebt) GoalStep.newDebt,
          GoalStep.when,
          GoalStep.review,
        ]
      : [
          GoalStep.type,
          GoalStep.icon,
          GoalStep.name,
          GoalStep.amount,
          GoalStep.when,
          GoalStep.accounts,
          GoalStep.starting,
          GoalStep.review,
        ];

  /// Whether the step named has what it needs to move on.
  bool canContinue(GoalStep step) {
    switch (step) {
      case GoalStep.type:
        return true;
      case GoalStep.icon:
        return icon != null;
      case GoalStep.debt:
        return newDebt || debt != null;
      case GoalStep.newDebt:
        return counterparty.trim().isNotEmpty && (debtAmount ?? 0) > 0;
      case GoalStep.name:
        return name.trim().isNotEmpty;
      case GoalStep.amount:
        return (target ?? 0) > 0;
      case GoalStep.when:
        // A date is optional for a savings goal ("No deadline"); a pay-down goal needs a debt to plan.
        return isPayDown ? (debtOutstanding ?? 0) > 0 : true;
      case GoalStep.accounts:
        return accountScope == null || accountScope!.isNotEmpty;
      case GoalStep.starting:
        return true;
      case GoalStep.review:
        return name.trim().isNotEmpty;
    }
  }

  /// What the create flow asks the server about, as the draft changes.
  GoalPreviewRequest get previewRequest => GoalPreviewRequest(
    type: type,
    targetAmount: isPayDown ? 0 : (target ?? 0),
    currency: isPayDown ? null : currency,
    targetDate: effectiveDate,
    startAmount: startAmount,
    accountScope: accountScope?.toList()?..sort(),
    amanahId: isPayDown && !newDebt ? debt?.id : null,
    newDebtAmount: isPayDown && newDebt ? debtAmount : null,
    newDebtCurrency: isPayDown && newDebt ? debtCurrency : null,
  );

  GoalDraft copyWith({
    GoalType? type,
    GoalIcon? icon,
    String? name,
    bool? nameEdited,
    double? target,
    bool clearTarget = false,
    String? currency,
    bool clearCurrency = false,
    DateTime? date,
    bool clearDate = false,
    Set<String>? accountScope,
    bool allAccounts = false,
    Map<String, double>? funding,
    bool? startWithExisting,
    AmanahRecord? debt,
    bool clearDebt = false,
    bool? newDebt,
    String? counterparty,
    double? debtAmount,
    bool clearDebtAmount = false,
    String? debtCurrency,
  }) => GoalDraft(
    type: type ?? this.type,
    icon: icon ?? this.icon,
    name: name ?? this.name,
    nameEdited: nameEdited ?? this.nameEdited,
    target: clearTarget ? null : (target ?? this.target),
    currency: clearCurrency ? null : (currency ?? this.currency),
    date: clearDate ? null : (date ?? this.date),
    accountScope: allAccounts ? null : (accountScope ?? this.accountScope),
    funding: funding ?? this.funding,
    startWithExisting: startWithExisting ?? this.startWithExisting,
    debt: clearDebt ? null : (debt ?? this.debt),
    newDebt: newDebt ?? this.newDebt,
    counterparty: counterparty ?? this.counterparty,
    debtAmount: clearDebtAmount ? null : (debtAmount ?? this.debtAmount),
    debtCurrency: debtCurrency ?? this.debtCurrency,
  );
}

class GoalDraftNotifier extends Notifier<GoalDraft> {
  @override
  GoalDraft build() => const GoalDraft();

  /// Starts a draft already pointed at [debt] (the Amana "Pay down with a goal" entry).
  void startPayDownFor(AmanahRecord debt) {
    state = GoalDraft(
      type: GoalType.paydown,
      icon: GoalIcon.debtFree,
      debt: debt,
      name: 'Pay back ${debt.counterparty}',
    );
  }

  void setType(GoalType type) {
    if (type == state.type) return;
    // The two kinds name and size themselves differently, so a switch starts the questions over.
    state = GoalDraft(
      type: type,
      icon: type == GoalType.paydown ? GoalIcon.debtFree : null,
    );
  }

  /// Picks an icon, and — while the name is still the app's suggestion — names the goal after it.
  void pickIcon(GoalIcon icon) {
    state = state.copyWith(
      icon: icon,
      name: state.nameEdited ? state.name : icon.suggestedName,
    );
  }

  void setName(String name) =>
      state = state.copyWith(name: name, nameEdited: true);

  void setTarget(double? target) => state = target == null
      ? state.copyWith(clearTarget: true)
      : state.copyWith(target: target);

  /// Chooses the currency the target is typed in. [code] equal to the reporting currency ([base])
  /// goes back to the default.
  void setCurrency(String code, String base) => state = code.toUpperCase() == base.toUpperCase()
      ? state.copyWith(clearCurrency: true)
      : state.copyWith(currency: code.toUpperCase());

  void setDate(DateTime? date) => state = date == null
      ? state.copyWith(clearDate: true)
      : state.copyWith(date: date);

  /// Counts [accountId] in or out. [allIds] is every account the user could choose, so choosing
  /// them all goes back to "all accounts" (null) instead of a list that would miss later ones.
  void toggleAccount(String accountId, Set<String> allIds) {
    final current = state.accountScope ?? {...allIds};
    final next = {...current};
    if (!next.remove(accountId)) next.add(accountId);
    final everything = next.length == allIds.length && next.containsAll(allIds);
    state = everything
        ? state.copyWith(allAccounts: true)
        : state.copyWith(accountScope: next);
    // Money cannot start from an account the goal is not fed by.
    if (state.funding.containsKey(accountId) && !next.contains(accountId)) {
      final f = {...state.funding}..remove(accountId);
      state = state.copyWith(funding: f);
    }
  }

  void setStartWithExisting(bool on) => state = state.copyWith(
    startWithExisting: on,
    funding: on ? state.funding : const {},
  );

  void setFunding(String accountId, double? amount) {
    final f = {...state.funding};
    if (amount == null || amount <= 0) {
      f.remove(accountId);
    } else {
      f[accountId] = amount;
    }
    state = state.copyWith(funding: f);
  }

  void selectDebt(AmanahRecord debt) {
    state = state.copyWith(
      debt: debt,
      newDebt: false,
      name: state.nameEdited ? state.name : 'Pay back ${debt.counterparty}',
      clearDate: true,
    );
  }

  void startNewDebt() => state = state.copyWith(newDebt: true, clearDebt: true);

  void setCounterparty(String v) {
    state = state.copyWith(
      counterparty: v,
      name: state.nameEdited
          ? state.name
          : (v.trim().isEmpty ? '' : 'Pay back ${v.trim()}'),
    );
  }

  void setDebtAmount(double? v) => state = v == null
      ? state.copyWith(clearDebtAmount: true)
      : state.copyWith(debtAmount: v);

  void setDebtCurrency(String? v) =>
      state = state.copyWith(debtCurrency: v);
}

/// The draft of the goal being made. Dropped when the create screen closes, so the next goal
/// starts from nothing.
final goalDraftProvider =
    NotifierProvider.autoDispose<GoalDraftNotifier, GoalDraft>(
      GoalDraftNotifier.new,
    );
