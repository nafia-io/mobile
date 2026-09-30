import '../utils/calendar_date.dart';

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
  });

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
  };
}
