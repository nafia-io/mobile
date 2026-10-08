import 'goal.dart';

/// How a goal that does not exist yet looks against what the last months left over.
/// Mirrors the server's `GoalVerdict`.
enum GoalVerdict {
  /// Needs at most 80% of what is usually left over.
  onTrack,

  /// Needs 80–100% of it: possible, with little room.
  stretch,

  /// Needs more than is usually left over. Still allowed.
  unaffordable,

  /// Fewer than two closed months to judge from.
  noHistory,

  /// No target date, so there is no monthly amount to judge.
  noDate;

  static GoalVerdict fromWire(String? v) {
    switch (v) {
      case 'STRETCH':
        return GoalVerdict.stretch;
      case 'UNAFFORDABLE':
        return GoalVerdict.unaffordable;
      case 'NO_HISTORY':
        return GoalVerdict.noHistory;
      case 'NO_DATE':
        return GoalVerdict.noDate;
      default:
        return GoalVerdict.onTrack;
    }
  }
}

/// A later date and a smaller target that would make the goal comfortable.
class GoalSuggestion {
  final DateTime? date;
  final double? monthlyAtDate;
  final double? affordableTarget;

  /// An existing goal: how much more a month it would need, on top of what it usually gets, to keep its date.
  final double? extraMonthly;

  const GoalSuggestion({this.date, this.monthlyAtDate, this.affordableTarget, this.extraMonthly});

  factory GoalSuggestion.fromJson(Map<String, dynamic> json) => GoalSuggestion(
    date: json['date'] == null ? null : DateTime.tryParse(json['date'] as String),
    monthlyAtDate: (json['monthlyAtDate'] as num?)?.toDouble(),
    affordableTarget: (json['affordableTarget'] as num?)?.toDouble(),
    extraMonthly: (json['extraMonthly'] as num?)?.toDouble(),
  );
}

/// One point on the chart: the balance at the start of [month] ("YYYY-MM"), on plan and at the
/// pace the last months suggest ([pace] is null when there is not enough history).
class ProjectionPoint {
  final String month;
  final double plan;
  final double? pace;

  /// The plan as first drawn: a straight line from where the goal started to its target on its date.
  /// Null for a goal with no date.
  final double? original;
  const ProjectionPoint({required this.month, required this.plan, this.pace, this.original});

  factory ProjectionPoint.fromJson(Map<String, dynamic> json) => ProjectionPoint(
    month: json['month'] as String,
    plan: (json['plan'] as num).toDouble(),
    pace: (json['pace'] as num?)?.toDouble(),
    original: (json['original'] as num?)?.toDouble(),
  );
}

/// The answer to "can I afford this?" for a goal being made. Read-only: nothing is stored.
class GoalPreview {
  final int months;

  /// What to set aside this month; null when there is no date.
  final double? requiredMonthly;
  final GoalVerdict verdict;
  final double? avgMonthlySurplus;

  /// What other plans and debts already take each month.
  final double committedPerMonth;

  /// [avgMonthlySurplus] − [committedPerMonth].
  final double? freeCapacity;
  final double? shortfallPerMonth;
  final GoalSuggestion? suggestion;
  final List<ProjectionPoint> series;
  final String? paceReachesOn;
  final bool incomplete;
  final String currency;

  const GoalPreview({
    required this.months,
    required this.verdict,
    this.requiredMonthly,
    this.avgMonthlySurplus,
    this.committedPerMonth = 0,
    this.freeCapacity,
    this.shortfallPerMonth,
    this.suggestion,
    this.series = const [],
    this.paceReachesOn,
    this.incomplete = false,
    this.currency = 'USD',
  });

  factory GoalPreview.fromJson(Map<String, dynamic> json) => GoalPreview(
    months: (json['months'] as num?)?.toInt() ?? 0,
    requiredMonthly: (json['requiredMonthly'] as num?)?.toDouble(),
    verdict: GoalVerdict.fromWire(json['verdict'] as String?),
    avgMonthlySurplus: (json['avgMonthlySurplus'] as num?)?.toDouble(),
    committedPerMonth: (json['committedPerMonth'] as num?)?.toDouble() ?? 0,
    freeCapacity: (json['freeCapacity'] as num?)?.toDouble(),
    shortfallPerMonth: (json['shortfallPerMonth'] as num?)?.toDouble(),
    suggestion: json['suggestion'] is Map<String, dynamic>
        ? GoalSuggestion.fromJson(json['suggestion'] as Map<String, dynamic>)
        : null,
    series: [
      for (final p in (json['series'] as List?) ?? const [])
        ProjectionPoint.fromJson(p as Map<String, dynamic>),
    ],
    paceReachesOn: json['paceReachesOn'] as String?,
    incomplete: json['incomplete'] as bool? ?? false,
    currency: json['currency'] as String? ?? 'USD',
  );
}

/// A debt about to be recorded together with a pay-down goal.
class NewDebtDraft {
  final String? description;
  final String counterparty;
  final double amount;
  final String? currency;
  final DateTime? dueDate;

  const NewDebtDraft({
    this.description,
    required this.counterparty,
    required this.amount,
    this.currency,
    this.dueDate,
  });
}

/// What the create flow asks the server about, as it changes. Equal drafts are equal requests, so
/// the preview provider (keyed by it) never asks twice for the same thing.
class GoalPreviewRequest {
  final GoalType type;
  final double targetAmount;

  /// The currency [targetAmount] is typed in; null is the reporting currency.
  final String? currency;
  final DateTime? targetDate;
  final double startAmount;
  final List<String>? accountScope;
  final String? amanahId;
  final double? newDebtAmount;
  final String? newDebtCurrency;

  const GoalPreviewRequest({
    this.type = GoalType.save,
    this.targetAmount = 0,
    this.currency,
    this.targetDate,
    this.startAmount = 0,
    this.accountScope,
    this.amanahId,
    this.newDebtAmount,
    this.newDebtCurrency,
  });

  Map<String, dynamic> toJson() => {
    'type': type.wire,
    'targetAmount': targetAmount,
    if (currency != null) 'currency': currency,
    if (targetDate != null) 'targetDate': _iso(targetDate!),
    'startAmount': startAmount,
    if (accountScope != null) 'accountScope': accountScope,
    if (amanahId != null) 'amanahId': amanahId,
    if (newDebtAmount != null)
      'newDebt': {
        'amount': newDebtAmount,
        if (newDebtCurrency != null) 'currency': newDebtCurrency,
      },
  };

  static String _iso(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  @override
  bool operator ==(Object other) =>
      other is GoalPreviewRequest &&
      other.type == type &&
      other.targetAmount == targetAmount &&
      other.currency == currency &&
      other.targetDate == targetDate &&
      other.startAmount == startAmount &&
      _listEq(other.accountScope, accountScope) &&
      other.amanahId == amanahId &&
      other.newDebtAmount == newDebtAmount &&
      other.newDebtCurrency == newDebtCurrency;

  @override
  int get hashCode => Object.hash(
    type,
    targetAmount,
    currency,
    targetDate,
    startAmount,
    accountScope == null ? null : Object.hashAll(accountScope!),
    amanahId,
    newDebtAmount,
    newDebtCurrency,
  );

  static bool _listEq(List<String>? a, List<String>? b) {
    if (a == null || b == null) return a == b;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
