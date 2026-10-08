import '../utils/calendar_date.dart';

/// What a goal is for. Mirrors the server's `GoalType`.
enum GoalType {
  /// Put money away toward something.
  save('SAVE'),

  /// Settle an Amana debt by its due date.
  paydown('PAYDOWN');

  const GoalType(this.wire);
  final String wire;

  static GoalType fromWire(String? v) =>
      v == 'PAYDOWN' ? GoalType.paydown : GoalType.save;
}

/// Where a dated goal stands against this month's plan. Mirrors `GoalPlanStatus`.
enum GoalPlanStatus {
  onTrack,
  behind,
  noPlan,
  done;

  static GoalPlanStatus fromWire(String? v) {
    switch (v) {
      case 'BEHIND':
        return GoalPlanStatus.behind;
      case 'DONE':
        return GoalPlanStatus.done;
      case 'NO_PLAN':
        return GoalPlanStatus.noPlan;
      default:
        return GoalPlanStatus.onTrack;
    }
  }
}

/// Whether one month set aside the portion it was meant to. Mirrors the server's
/// `GoalPortionStatus`: the same rule judges a goal's history, its plan and the Insights card.
enum GoalPortionStatus {
  /// The month set aside its portion.
  met,

  /// A closed month that set aside less than its portion.
  short,

  /// The month in progress is projected to set it all aside by its end.
  onPace,

  /// The month in progress is projected to fall short.
  atRisk;

  static GoalPortionStatus? fromWire(String? v) => switch (v) {
    'MET' => GoalPortionStatus.met,
    'SHORT' => GoalPortionStatus.short,
    'ON_PACE' => GoalPortionStatus.onPace,
    'AT_RISK' => GoalPortionStatus.atRisk,
    _ => null,
  };
}

/// Where a goal is headed, from the forecast. Mirrors `GoalOutlookVerdict`.
enum GoalOutlookVerdict {
  done,
  onTrack,
  behind,
  noDate,
  noHistory;

  static GoalOutlookVerdict? fromWire(String? v) => switch (v) {
    'DONE' => GoalOutlookVerdict.done,
    'ON_TRACK' => GoalOutlookVerdict.onTrack,
    'BEHIND' => GoalOutlookVerdict.behind,
    'NO_DATE' => GoalOutlookVerdict.noDate,
    'NO_HISTORY' => GoalOutlookVerdict.noHistory,
    _ => null,
  };
}

/// A dated goal's plan for the month in progress: its portion (a savings goal: *still missing ÷
/// months left*, so a short month raises the next ones; a pay-down goal: its debt's share), and
/// what the month has provided toward it. [shortfall] is what the last closed month missed by.
///
/// The forecast fields say how this month and the goal are going: what the month is
/// [projectedThisMonth] to provide by its end at the usual spending, whether that meets the portion
/// ([monthStatus]), the month the goal is projected to land ([projectedFinish]) and the [verdict].
class GoalPlan {
  final double monthlyTarget;
  final double setAsideSoFar;
  final GoalPlanStatus status;
  final double shortfall;
  final int monthsLeft;
  final double? projectedThisMonth;
  final GoalPortionStatus? monthStatus;

  /// The first day of the month the goal is projected to be covered in.
  final DateTime? projectedFinish;
  final GoalOutlookVerdict? verdict;

  const GoalPlan({
    required this.monthlyTarget,
    required this.setAsideSoFar,
    required this.status,
    this.shortfall = 0,
    this.monthsLeft = 0,
    this.projectedThisMonth,
    this.monthStatus,
    this.projectedFinish,
    this.verdict,
  });

  factory GoalPlan.fromJson(Map<String, dynamic> json) => GoalPlan(
    monthlyTarget: (json['monthlyTarget'] as num?)?.toDouble() ?? 0,
    setAsideSoFar: (json['setAsideSoFar'] as num?)?.toDouble() ?? 0,
    status: GoalPlanStatus.fromWire(json['status'] as String?),
    shortfall: (json['shortfall'] as num?)?.toDouble() ?? 0,
    monthsLeft: (json['monthsLeft'] as num?)?.toInt() ?? 0,
    projectedThisMonth: (json['projectedThisMonth'] as num?)?.toDouble(),
    monthStatus: GoalPortionStatus.fromWire(json['monthStatus'] as String?),
    projectedFinish: parseYearMonth(json['projectedFinish'] as String?),
    verdict: GoalOutlookVerdict.fromWire(json['verdict'] as String?),
  );
}

/// "YYYY-MM" as the first day of that month, or null.
DateTime? parseYearMonth(String? ym) {
  if (ym == null || ym.length < 7) return null;
  final y = int.tryParse(ym.substring(0, 4));
  final m = int.tryParse(ym.substring(5, 7));
  return (y == null || m == null) ? null : DateTime(y, m);
}

/// Money a goal started with, from one account, in the goal's currency.
class GoalFundingLine {
  final String accountId;
  final double amount;
  const GoalFundingLine({required this.accountId, required this.amount});

  factory GoalFundingLine.fromJson(Map<String, dynamic> json) =>
      GoalFundingLine(
        accountId: json['accountId'] as String,
        amount: (json['amount'] as num).toDouble(),
      );

  Map<String, dynamic> toJson() => {'accountId': accountId, 'amount': amount};
}

class Goal {
  final String id;
  final String userId;
  final String name;
  final String emoji;
  final double targetAmount;

  /// 0 = auto-distribute remaining monthly savings; 1..100 = explicit share.
  final double allocationPercent;
  final int priority;
  final double initialAmount;
  final double currentAmount;
  final double flowAmount;

  /// Same as [currentAmount] but excludes the current in-progress month, so it
  /// only ever reflects completed, closed-book months. [isReached] is based
  /// on this rather than [currentAmount] so a goal doesn't flip to "reached"
  /// from live, still-changing savings and then flip back if a later expense
  /// this month drags net savings back down.
  final double confirmedAmount;

  /// Total ever spent via transactions manually linked to this goal — money
  /// actually put toward the purchase, tracked as its own dimension alongside
  /// [currentAmount]. Never subtracted from currentAmount/confirmedAmount.
  final double totalSpent;

  /// The currency [targetAmount] / [initialAmount] are stamped in.
  ///
  /// Normally the reporting currency — a currency change rewrites the target and
  /// moves `primaryCurrency` in one transaction — so this exists to label the
  /// target honestly rather than assume. Everything *derived* ([currentAmount],
  /// [confirmedAmount], [flowAmount], [totalSpent]) is in the reporting currency.
  final String currency;
  final int createdAt;

  /// Optional date the user wants this goal met by (date-only; time is midnight
  /// local and not meaningful). Advisory — it never changes progress; the server
  /// sends one "target date is here" notification when it arrives. Null = no
  /// deadline.
  final DateTime? targetDate;

  /// When the user marked this goal complete, or null while it's still active.
  ///
  /// Deliberately distinct from [isReached]: that is derived from savings and can
  /// move back down, while this is a persisted, explicit user action that also
  /// stops the goal drawing from the monthly savings split server-side.
  final int? completedAt;

  /// The server couldn't convert a currency this goal's figures depend on (a
  /// month's net flow, or a linked bank spend) into the reporting currency.
  /// [currentAmount] / [confirmedAmount] / [flowAmount] / [totalSpent] then
  /// understate reality, so the UI shows `—` for the figure and everything
  /// derived from it (progress %, bar, "reached"/"completed" state) rather than
  /// a wrong number. Always false for single-currency users.
  final bool incomplete;

  /// Save for something, or pay down a debt. See [GoalType].
  final GoalType type;

  /// A slug in the goal icon set (`widgets/goal_icon.dart`), or null to show [emoji] — every goal
  /// made before icons existed.
  final String? icon;

  /// The Amana debt a pay-down goal settles.
  final String? amanahId;

  /// The accounts this goal is limited to; null means every account.
  final List<String>? accountScope;

  /// This month's plan; null for a goal with no target date, and for a pay-down goal.
  final GoalPlan? plan;

  /// What the goal started with, per account.
  final List<GoalFundingLine> funding;

  const Goal({
    required this.id,
    required this.userId,
    required this.name,
    required this.emoji,
    required this.targetAmount,
    required this.allocationPercent,
    required this.priority,
    required this.initialAmount,
    required this.currentAmount,
    required this.flowAmount,
    required this.confirmedAmount,
    required this.totalSpent,
    this.currency = 'USD',
    required this.createdAt,
    this.targetDate,
    this.completedAt,
    this.incomplete = false,
    this.type = GoalType.save,
    this.icon,
    this.amanahId,
    this.accountScope,
    this.plan,
    this.funding = const [],
  });

  bool get isPayDown => type == GoalType.paydown;

  double get progress =>
      targetAmount > 0 ? (currentAmount / targetAmount).clamp(0.0, 1.0) : 0.0;

  double get spentProgress =>
      targetAmount > 0 ? (totalSpent / targetAmount).clamp(0.0, 1.0) : 0.0;

  /// The goal's savings have covered its target, based on closed-book months only.
  ///
  /// This is *not* the same as [isCompleted] — a goal can be reached without the
  /// user having finished with it, and marked complete without ever reaching it.
  bool get isReached => confirmedAmount >= targetAmount;

  /// The user has explicitly marked this goal done. See [completedAt].
  bool get isCompleted => completedAt != null;

  double get remaining =>
      (targetAmount - currentAmount).clamp(0.0, targetAmount);

  /// A target date is set, it's in the past, and the goal isn't finished with —
  /// neither reached (closed-book) nor explicitly completed. `incomplete` goals
  /// can't be judged reached, so an unconvertible goal is treated as past due.
  bool get isPastDue {
    final d = targetDate;
    if (d == null || isCompleted || (isReached && !incomplete)) return false;
    final today = DateTime.now();
    final due = DateTime(d.year, d.month, d.day);
    return due.isBefore(DateTime(today.year, today.month, today.day));
  }

  Goal copyWith({
    String? id,
    String? userId,
    String? name,
    String? emoji,
    double? targetAmount,
    double? allocationPercent,
    int? priority,
    double? initialAmount,
    double? currentAmount,
    double? flowAmount,
    double? confirmedAmount,
    double? totalSpent,
    String? currency,
    int? createdAt,
    DateTime? targetDate,
    bool clearTargetDate = false,
    int? completedAt,
    bool clearCompletedAt = false,
    bool? incomplete,
    String? icon,
    List<String>? accountScope,
    bool clearAccountScope = false,
    GoalPlan? plan,
  }) => Goal(
    id: id ?? this.id,
    userId: userId ?? this.userId,
    name: name ?? this.name,
    emoji: emoji ?? this.emoji,
    targetAmount: targetAmount ?? this.targetAmount,
    allocationPercent: allocationPercent ?? this.allocationPercent,
    priority: priority ?? this.priority,
    initialAmount: initialAmount ?? this.initialAmount,
    currentAmount: currentAmount ?? this.currentAmount,
    flowAmount: flowAmount ?? this.flowAmount,
    confirmedAmount: confirmedAmount ?? this.confirmedAmount,
    totalSpent: totalSpent ?? this.totalSpent,
    currency: currency ?? this.currency,
    createdAt: createdAt ?? this.createdAt,
    targetDate: clearTargetDate ? null : (targetDate ?? this.targetDate),
    completedAt: clearCompletedAt ? null : (completedAt ?? this.completedAt),
    incomplete: incomplete ?? this.incomplete,
    type: type,
    icon: icon ?? this.icon,
    amanahId: amanahId,
    accountScope: clearAccountScope ? null : (accountScope ?? this.accountScope),
    plan: plan ?? this.plan,
    funding: funding,
  );

  factory Goal.fromJson(Map<String, dynamic> json) => Goal(
    id: json['id'] as String,
    userId: json['userId'] as String,
    name: json['name'] as String,
    emoji: json['emoji'] as String,
    targetAmount: (json['targetAmount'] as num).toDouble(),
    allocationPercent: (json['allocationPercent'] as num).toDouble(),
    priority: json['priority'] as int,
    initialAmount: (json['initialAmount'] as num?)?.toDouble() ?? 0.0,
    currentAmount: (json['currentAmount'] as num?)?.toDouble() ?? 0.0,
    flowAmount: (json['flowAmount'] as num?)?.toDouble() ?? 0.0,
    confirmedAmount: (json['confirmedAmount'] as num?)?.toDouble() ?? 0.0,
    totalSpent: (json['totalSpent'] as num?)?.toDouble() ?? 0.0,
    currency: json['currency'] as String? ?? 'USD',
    createdAt: json['createdAt'] as int,
    targetDate: json['targetDate'] == null
        ? null
        : DateTime.tryParse(json['targetDate'] as String),
    completedAt: (json['completedAt'] as num?)?.toInt(),
    incomplete: json['incomplete'] as bool? ?? false,
    type: GoalType.fromWire(json['type'] as String?),
    icon: json['icon'] as String?,
    amanahId: json['amanahId'] as String?,
    accountScope: (json['accountScope'] as List?)?.map((e) => e as String).toList(),
    plan: json['plan'] is Map<String, dynamic>
        ? GoalPlan.fromJson(json['plan'] as Map<String, dynamic>)
        : null,
    funding: [
      for (final f in (json['funding'] as List?) ?? const [])
        GoalFundingLine.fromJson(f as Map<String, dynamic>),
    ],
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'userId': userId,
    'name': name,
    'emoji': emoji,
    'targetAmount': targetAmount,
    'allocationPercent': allocationPercent,
    'priority': priority,
    'initialAmount': initialAmount,
    'currentAmount': currentAmount,
    'flowAmount': flowAmount,
    'confirmedAmount': confirmedAmount,
    'totalSpent': totalSpent,
    'currency': currency,
    'createdAt': createdAt,
    'targetDate': targetDate == null ? null : formatIsoDate(targetDate!),
    'completedAt': completedAt,
    'incomplete': incomplete,
    'type': type.wire,
    'icon': icon,
    'amanahId': amanahId,
    'accountScope': accountScope,
  };
}
