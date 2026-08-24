// A categorization rule as the user sees it — mirrors the backend's
// RuleDto (GET/POST/PATCH /api/rules). Rules run in `priority` order
// (ascending); the first enabled rule whose condition matches wins.
// See CategoryResolver.matchRule / service/rules/RuleDsl.kt server-side.

enum RuleField { merchant, description, amount, currency, plaidCode, plaidGroup }

extension RuleFieldWire on RuleField {
  String get wire => switch (this) {
    RuleField.merchant => 'MERCHANT',
    RuleField.description => 'DESCRIPTION',
    RuleField.amount => 'AMOUNT',
    RuleField.currency => 'CURRENCY',
    RuleField.plaidCode => 'PLAID_CODE',
    RuleField.plaidGroup => 'PLAID_GROUP',
  };

  /// A user-facing label for pickers and the plain-English rule summary.
  String get label => switch (this) {
    RuleField.merchant => 'Merchant',
    RuleField.description => 'Description',
    RuleField.amount => 'Amount',
    RuleField.currency => 'Currency',
    RuleField.plaidCode => 'Original category (code)',
    RuleField.plaidGroup => 'Original category (group)',
  };

  bool get isNumeric => this == RuleField.amount;

  static RuleField fromWire(String wire) => switch (wire) {
    'MERCHANT' => RuleField.merchant,
    'DESCRIPTION' => RuleField.description,
    'AMOUNT' => RuleField.amount,
    'CURRENCY' => RuleField.currency,
    'PLAID_CODE' => RuleField.plaidCode,
    'PLAID_GROUP' => RuleField.plaidGroup,
    _ => throw ArgumentError('Unknown RuleField wire value: $wire'),
  };
}

enum RuleOp {
  equals, notEquals, contains, notContains, startsWith, endsWith, isIn, notIn, gt, gte, lt, lte, between,
}

extension RuleOpWire on RuleOp {
  String get wire => switch (this) {
    RuleOp.equals => 'EQUALS',
    RuleOp.notEquals => 'NOT_EQUALS',
    RuleOp.contains => 'CONTAINS',
    RuleOp.notContains => 'NOT_CONTAINS',
    RuleOp.startsWith => 'STARTS_WITH',
    RuleOp.endsWith => 'ENDS_WITH',
    RuleOp.isIn => 'IN',
    RuleOp.notIn => 'NOT_IN',
    RuleOp.gt => 'GT',
    RuleOp.gte => 'GTE',
    RuleOp.lt => 'LT',
    RuleOp.lte => 'LTE',
    RuleOp.between => 'BETWEEN',
  };

  String get label => switch (this) {
    RuleOp.equals => 'is',
    RuleOp.notEquals => 'is not',
    RuleOp.contains => 'contains',
    RuleOp.notContains => 'does not contain',
    RuleOp.startsWith => 'starts with',
    RuleOp.endsWith => 'ends with',
    RuleOp.isIn => 'is one of',
    RuleOp.notIn => 'is not one of',
    RuleOp.gt => 'is more than',
    RuleOp.gte => 'is at least',
    RuleOp.lt => 'is less than',
    RuleOp.lte => 'is at most',
    RuleOp.between => 'is between',
  };

  /// AMOUNT accepts only the numeric ops; every other field accepts only
  /// the string ops. Mirrors RuleValidator's field/op compatibility check.
  bool get isNumeric => this == RuleOp.gt || this == RuleOp.gte || this == RuleOp.lt || this == RuleOp.lte || this == RuleOp.between;

  bool get needsSingleValue => !isNumeric && this != RuleOp.isIn && this != RuleOp.notIn;
  bool get needsValueList => this == RuleOp.isIn || this == RuleOp.notIn;
  bool get needsMinMax => isNumeric;
  bool get isRangeOnly => this == RuleOp.between;

  static RuleOp fromWire(String wire) => switch (wire) {
    'EQUALS' => RuleOp.equals,
    'NOT_EQUALS' => RuleOp.notEquals,
    'CONTAINS' => RuleOp.contains,
    'NOT_CONTAINS' => RuleOp.notContains,
    'STARTS_WITH' => RuleOp.startsWith,
    'ENDS_WITH' => RuleOp.endsWith,
    'IN' => RuleOp.isIn,
    'NOT_IN' => RuleOp.notIn,
    'GT' => RuleOp.gt,
    'GTE' => RuleOp.gte,
    'LT' => RuleOp.lt,
    'LTE' => RuleOp.lte,
    'BETWEEN' => RuleOp.between,
    _ => throw ArgumentError('Unknown RuleOp wire value: $wire'),
  };

  /// The ops offered for a given field in the sentence-builder pickers.
  static List<RuleOp> forField(RuleField field) => field.isNumeric
      ? const [RuleOp.gt, RuleOp.gte, RuleOp.lt, RuleOp.lte, RuleOp.between]
      : const [
          RuleOp.equals, RuleOp.notEquals, RuleOp.contains, RuleOp.notContains,
          RuleOp.startsWith, RuleOp.endsWith, RuleOp.isIn, RuleOp.notIn,
        ];
}

enum RuleMatchType { all, any }

extension RuleMatchTypeWire on RuleMatchType {
  String get wire => this == RuleMatchType.all ? 'ALL' : 'ANY';

  static RuleMatchType fromWire(String wire) => wire == 'ANY' ? RuleMatchType.any : RuleMatchType.all;
}

class ConditionLeaf {
  final RuleField field;
  final RuleOp op;
  final String? value;
  final List<String>? values;
  final double? min;
  final double? max;

  const ConditionLeaf({required this.field, required this.op, this.value, this.values, this.min, this.max});

  ConditionLeaf copyWith({
    RuleField? field, RuleOp? op,
    String? Function()? value, List<String>? Function()? values,
    double? Function()? min, double? Function()? max,
  }) => ConditionLeaf(
    field: field ?? this.field,
    op: op ?? this.op,
    value: value != null ? value() : this.value,
    values: values != null ? values() : this.values,
    min: min != null ? min() : this.min,
    max: max != null ? max() : this.max,
  );

  factory ConditionLeaf.fromJson(Map<String, dynamic> json) => ConditionLeaf(
    field: RuleFieldWire.fromWire(json['field'] as String),
    op: RuleOpWire.fromWire(json['op'] as String),
    value: json['value'] as String?,
    values: (json['values'] as List?)?.map((e) => e as String).toList(),
    min: (json['min'] as num?)?.toDouble(),
    max: (json['max'] as num?)?.toDouble(),
  );

  Map<String, dynamic> toJson() => {
    'field': field.wire,
    'op': op.wire,
    if (value != null) 'value': value,
    if (values != null) 'values': values,
    if (min != null) 'min': min,
    if (max != null) 'max': max,
  };

  /// True once this leaf has whatever the op requires (a value, a list, or
  /// a min/max pair) — used to gate the editor's Save button.
  bool get isComplete {
    if (op.needsValueList) return values != null && values!.isNotEmpty;
    if (op.isRangeOnly) return min != null && max != null && min! <= max!;
    if (op.needsMinMax) return min != null;
    return value != null && value!.trim().isNotEmpty;
  }
}

class RuleCondition {
  final int v;
  final RuleMatchType match;
  final List<ConditionLeaf> conditions;

  const RuleCondition({this.v = 1, this.match = RuleMatchType.all, required this.conditions});

  factory RuleCondition.fromJson(Map<String, dynamic> json) => RuleCondition(
    v: json['v'] as int? ?? 1,
    match: RuleMatchTypeWire.fromWire(json['match'] as String? ?? 'ALL'),
    conditions: (json['conditions'] as List).map((e) => ConditionLeaf.fromJson(e as Map<String, dynamic>)).toList(),
  );

  Map<String, dynamic> toJson() => {
    'v': v,
    'match': match.wire,
    'conditions': conditions.map((c) => c.toJson()).toList(),
  };
}

class RuleActions {
  final String setCategory;
  final bool? setSadaqah;

  const RuleActions({required this.setCategory, this.setSadaqah});

  factory RuleActions.fromJson(Map<String, dynamic> json) => RuleActions(
    setCategory: json['setCategory'] as String,
    setSadaqah: json['setSadaqah'] as bool?,
  );

  Map<String, dynamic> toJson() => {
    'setCategory': setCategory,
    if (setSadaqah != null) 'setSadaqah': setSadaqah,
  };
}

class Rule {
  final String id;
  final String name;
  final int priority;
  final bool enabled;
  final RuleCondition condition;
  final RuleActions actions;

  const Rule({
    required this.id,
    required this.name,
    required this.priority,
    required this.enabled,
    required this.condition,
    required this.actions,
  });

  factory Rule.fromJson(Map<String, dynamic> json) => Rule(
    id: json['id'] as String,
    name: json['name'] as String,
    priority: json['priority'] as int,
    enabled: json['enabled'] as bool,
    condition: RuleCondition.fromJson(json['condition'] as Map<String, dynamic>),
    actions: RuleActions.fromJson(json['actions'] as Map<String, dynamic>),
  );
}
