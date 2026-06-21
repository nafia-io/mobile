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
  final int createdAt;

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
    required this.createdAt,
  });

  double get progress =>
      targetAmount > 0 ? (currentAmount / targetAmount).clamp(0.0, 1.0) : 0.0;

  bool get isCompleted => currentAmount >= targetAmount;

  double get remaining =>
      (targetAmount - currentAmount).clamp(0.0, targetAmount);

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
    int? createdAt,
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
    createdAt: createdAt ?? this.createdAt,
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
    createdAt: json['createdAt'] as int,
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
    'createdAt': createdAt,
  };
}
