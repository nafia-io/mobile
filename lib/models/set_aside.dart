import 'goal.dart';

/// One goal's share of what a month reserves.
class SetAsideItem {
  final String goalId;
  final String name;
  final String emoji;
  final String? icon;
  final GoalType type;

  /// What the month is meant to reserve for it: its plan, or for a pay-down goal its debt's claim.
  final double planned;

  /// What the month has produced toward that so far (a pay-down goal: paid, plus set aside).
  final double contributed;

  /// Whether [planned] is a real portion (a plan, a debt's share) rather than what a percentage drew.
  final bool hasPlan;

  /// Met / short for a closed month; met / on pace / at risk for the month in progress.
  final GoalPortionStatus? status;

  /// The month in progress only: what it is projected to have set aside by its end.
  final double? projected;

  const SetAsideItem({
    required this.goalId,
    required this.name,
    required this.emoji,
    this.icon,
    required this.type,
    required this.planned,
    required this.contributed,
    this.hasPlan = false,
    this.status,
    this.projected,
  });

  factory SetAsideItem.fromJson(Map<String, dynamic> json) => SetAsideItem(
    goalId: json['goalId'] as String,
    name: json['name'] as String,
    emoji: json['emoji'] as String? ?? '🎯',
    icon: json['icon'] as String?,
    type: GoalType.fromWire(json['type'] as String?),
    planned: (json['planned'] as num?)?.toDouble() ?? 0,
    contributed: (json['contributed'] as num?)?.toDouble() ?? 0,
    hasPlan: json['hasPlan'] as bool? ?? false,
    status: GoalPortionStatus.fromWire(json['status'] as String?),
    projected: (json['projected'] as num?)?.toDouble(),
  );
}

/// What goals and debts reserve out of a month, and what is safe to spend once they have.
///
/// Reserved money stays in the accounts: this is a figure to subtract on screen (Home, Budgets,
/// the Cash flow lane), never a movement of money. Every surface reads it from one endpoint so
/// they cannot disagree.
class SetAside {
  final int year;
  final int month;
  final String currency;

  /// What the month is meant to reserve (savings plans plus debt claims).
  final double planned;

  /// How much of that the month's surplus has covered so far.
  final double contributed;

  /// Of [planned], what is owed on debts; the rest is savings plans.
  final double debts;
  final List<SetAsideItem> items;
  final double incomeSoFar;

  /// Everything that has left the accounts this month: spending and sadaqah.
  final double spent;

  /// What the month is expected to bring in: the usual, or what has arrived if that is more.
  final double expectedIncome;

  /// `max(0, expectedIncome − spent − planned)`.
  final double safeToSpend;

  /// Days left in the month, today included; 0 for any month but the current one.
  final int daysLeft;
  final double perDay;

  /// A currency could not be converted, so the figures understate — show a dash.
  final bool incomplete;

  /// The month in progress only: what goals and debts are projected to have set aside by its end.
  final double? projected;

  /// How many goals had a portion this month, and how many met it.
  final int portionsPlanned;
  final int portionsMet;

  const SetAside({
    required this.year,
    required this.month,
    required this.currency,
    required this.planned,
    required this.contributed,
    required this.debts,
    required this.items,
    required this.incomeSoFar,
    required this.spent,
    required this.expectedIncome,
    required this.safeToSpend,
    required this.daysLeft,
    required this.perDay,
    this.incomplete = false,
    this.projected,
    this.portionsPlanned = 0,
    this.portionsMet = 0,
  });

  /// Savings plans only: [planned] without the debts.
  double get goals => planned - debts;

  bool get isEmpty => planned <= 0 && items.isEmpty;

  factory SetAside.fromJson(Map<String, dynamic> json) => SetAside(
    year: json['year'] as int,
    month: json['month'] as int,
    currency: json['currency'] as String? ?? 'USD',
    planned: (json['planned'] as num?)?.toDouble() ?? 0,
    contributed: (json['contributed'] as num?)?.toDouble() ?? 0,
    debts: (json['debts'] as num?)?.toDouble() ?? 0,
    items: [
      for (final i in (json['items'] as List?) ?? const [])
        SetAsideItem.fromJson(i as Map<String, dynamic>),
    ],
    incomeSoFar: (json['incomeSoFar'] as num?)?.toDouble() ?? 0,
    spent: (json['spent'] as num?)?.toDouble() ?? 0,
    expectedIncome: (json['expectedIncome'] as num?)?.toDouble() ?? 0,
    safeToSpend: (json['safeToSpend'] as num?)?.toDouble() ?? 0,
    daysLeft: (json['daysLeft'] as num?)?.toInt() ?? 0,
    perDay: (json['perDay'] as num?)?.toDouble() ?? 0,
    incomplete: json['incomplete'] as bool? ?? false,
    projected: (json['projected'] as num?)?.toDouble(),
    portionsPlanned: (json['portionsPlanned'] as num?)?.toInt() ?? 0,
    portionsMet: (json['portionsMet'] as num?)?.toInt() ?? 0,
  );
}
