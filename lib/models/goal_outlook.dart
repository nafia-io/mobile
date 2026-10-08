import 'goal.dart';
import 'goal_preview.dart';

/// The month in progress, for one goal.
class OutlookMonth {
  final DateTime month;

  /// This month's portion; null for a goal with no date (it takes a share of what is left).
  final double? planned;

  /// What the month has provided toward it so far: a savings goal's allocation and what was added by
  /// hand; a debt, what was paid to the person.
  final double soFar;

  /// What it is projected to have provided by the month's end, at the usual spending.
  final double? projected;
  final GoalPortionStatus? status;

  /// What is left of the portion.
  final double? toGo;
  final int daysLeft;
  final double? perDay;

  /// What can still be spent this month with every goal's and debt's portion met — the same
  /// figure as "safe to spend" on Budgets.
  final double spendingRoom;
  final double expectedIncome;
  final double spentSoFar;
  final double projectedSpent;
  final double? usualSpent;

  /// A pay-down goal: what the month's surplus has set aside to hand over beyond what was paid. Not a payment.
  final double reserved;

  const OutlookMonth({
    required this.month,
    this.planned,
    required this.soFar,
    this.projected,
    this.status,
    this.toGo,
    required this.daysLeft,
    this.perDay,
    required this.spendingRoom,
    required this.expectedIncome,
    required this.spentSoFar,
    required this.projectedSpent,
    this.usualSpent,
    this.reserved = 0,
  });

  factory OutlookMonth.fromJson(Map<String, dynamic> json) => OutlookMonth(
    month: parseYearMonth(json['month'] as String?) ?? DateTime.now(),
    planned: (json['planned'] as num?)?.toDouble(),
    soFar: (json['soFar'] as num?)?.toDouble() ?? 0,
    projected: (json['projected'] as num?)?.toDouble(),
    status: GoalPortionStatus.fromWire(json['status'] as String?),
    toGo: (json['toGo'] as num?)?.toDouble(),
    daysLeft: (json['daysLeft'] as num?)?.toInt() ?? 0,
    perDay: (json['perDay'] as num?)?.toDouble(),
    spendingRoom: (json['spendingRoom'] as num?)?.toDouble() ?? 0,
    expectedIncome: (json['expectedIncome'] as num?)?.toDouble() ?? 0,
    spentSoFar: (json['spentSoFar'] as num?)?.toDouble() ?? 0,
    projectedSpent: (json['projectedSpent'] as num?)?.toDouble() ?? 0,
    usualSpent: (json['usualSpent'] as num?)?.toDouble(),
    reserved: (json['reserved'] as num?)?.toDouble() ?? 0,
  );
}

/// A closed month behind a goal: what it was meant to provide, what it did, and the balance at its start.
/// [original] is the first plan's straight line at that point (null for a goal with no date).
class OutlookPast {
  final DateTime month;
  final double? planned;
  final double covered;
  final double balance;
  final double? original;
  final GoalPortionStatus? portion;
  const OutlookPast({required this.month, this.planned, required this.covered, required this.balance, this.original, this.portion});

  factory OutlookPast.fromJson(Map<String, dynamic> json) => OutlookPast(
    month: parseYearMonth(json['month'] as String?) ?? DateTime.now(),
    planned: (json['planned'] as num?)?.toDouble(),
    covered: (json['covered'] as num?)?.toDouble() ?? 0,
    balance: (json['balance'] as num?)?.toDouble() ?? 0,
    original: (json['original'] as num?)?.toDouble(),
    portion: GoalPortionStatus.fromWire(json['portion'] as String?),
  );
}

/// One month after this one: its portion, and what it is projected to provide.
class OutlookUpcoming {
  final DateTime month;
  final double? planned;
  final double projected;
  const OutlookUpcoming({required this.month, this.planned, required this.projected});

  factory OutlookUpcoming.fromJson(Map<String, dynamic> json) => OutlookUpcoming(
    month: parseYearMonth(json['month'] as String?) ?? DateTime.now(),
    planned: (json['planned'] as num?)?.toDouble(),
    projected: (json['projected'] as num?)?.toDouble() ?? 0,
  );
}

/// How many months a page of the ones coming up holds. The server's first page (the one that ships with
/// the outlook) is this size, so the pages after it line up.
const int kUpcomingPageSize = 6;

/// A page of the months coming up, in order; [total] is every month there is.
class OutlookUpcomingPage {
  final List<OutlookUpcoming> items;
  final int total;
  const OutlookUpcomingPage({required this.items, required this.total});

  factory OutlookUpcomingPage.fromJson(Map<String, dynamic> json) => OutlookUpcomingPage(
    items: [for (final u in (json['items'] as List?) ?? const []) OutlookUpcoming.fromJson(u as Map<String, dynamic>)],
    total: (json['total'] as num?)?.toInt() ?? 0,
  );
}

/// Where one goal stands and is headed: `GET /goals/{id}/outlook`. Every figure comes from the same
/// walk and forecast as the goals list and the Insights set-aside card, so none of them disagree.
class GoalOutlook {
  final String goalId;
  final GoalType type;
  final String currency;
  final GoalOutlookVerdict verdict;
  final double target;
  final double saved;
  final DateTime? targetDate;

  /// The first day of the month the goal is projected to be covered in.
  final DateTime? projectedFinish;

  /// Months between the date's month and [projectedFinish]: 0 on time, positive late.
  final int? monthsLate;
  final OutlookMonth thisMonth;

  /// The first page of the months coming up; the rest come a page at a time ([goalUpcomingProvider]).
  final List<OutlookUpcoming> upcoming;

  /// How many months there are in all, this first page included.
  final int upcomingTotal;

  /// What the goal usually gets in a month from here on.
  final double? typicalMonthly;

  /// What months usually leave over before any goal or debt.
  final double? typicalSurplus;
  final GoalSuggestion? suggestion;
  final List<ProjectionPoint> series;

  /// The closed months before this one, oldest first: what each was meant to provide and what it did.
  final List<OutlookPast> past;
  final bool incomplete;

  const GoalOutlook({
    required this.goalId,
    required this.type,
    required this.currency,
    required this.verdict,
    required this.target,
    required this.saved,
    this.targetDate,
    this.projectedFinish,
    this.monthsLate,
    required this.thisMonth,
    this.upcoming = const [],
    this.upcomingTotal = 0,
    this.typicalMonthly,
    this.typicalSurplus,
    this.suggestion,
    this.series = const [],
    this.past = const [],
    this.incomplete = false,
  });

  bool get isPayDown => type == GoalType.paydown;

  factory GoalOutlook.fromJson(Map<String, dynamic> json) => GoalOutlook(
    goalId: json['goalId'] as String,
    type: GoalType.fromWire(json['type'] as String?),
    currency: json['currency'] as String? ?? 'USD',
    verdict: GoalOutlookVerdict.fromWire(json['verdict'] as String?) ?? GoalOutlookVerdict.noHistory,
    target: (json['target'] as num?)?.toDouble() ?? 0,
    saved: (json['saved'] as num?)?.toDouble() ?? 0,
    targetDate: json['targetDate'] == null ? null : DateTime.tryParse(json['targetDate'] as String),
    projectedFinish: parseYearMonth(json['projectedFinish'] as String?),
    monthsLate: (json['monthsLate'] as num?)?.toInt(),
    thisMonth: OutlookMonth.fromJson(json['thisMonth'] as Map<String, dynamic>),
    upcoming: [
      for (final u in (json['upcoming'] as List?) ?? const []) OutlookUpcoming.fromJson(u as Map<String, dynamic>),
    ],
    upcomingTotal: (json['upcomingTotal'] as num?)?.toInt() ?? 0,
    typicalMonthly: (json['typicalMonthly'] as num?)?.toDouble(),
    typicalSurplus: (json['typicalSurplus'] as num?)?.toDouble(),
    suggestion: json['suggestion'] == null ? null : GoalSuggestion.fromJson(json['suggestion'] as Map<String, dynamic>),
    series: [
      for (final p in (json['series'] as List?) ?? const []) ProjectionPoint.fromJson(p as Map<String, dynamic>),
    ],
    incomplete: json['incomplete'] as bool? ?? false,
    past: [
      for (final p in (json['past'] as List?) ?? const []) OutlookPast.fromJson(p as Map<String, dynamic>),
    ],
  );
}
