// A categorization rule as the user sees it — mirrors the backend's
// RuleDto (GET/POST/PATCH /api/rules). Rules run in `priority` order
// (ascending); the first enabled rule whose condition matches wins.
// See CategoryResolver.matchRules / service/rules/RuleDsl.kt server-side.
//
// The DSL was reduced to a single kind of condition: match the merchant name
// or description against a substring. Everything else (amount, category,
// account, currency, the other string ops) was removed backend and frontend.

/// The only field a condition can look at. Kept as an enum (rather than dropped
/// entirely) so the wire mapping and the sentence-builder plumbing stay
/// structurally the same.
enum RuleField { text }

extension RuleFieldWire on RuleField {
  String get wire => 'TEXT';

  /// User-facing label for the picker and the plain-English rule summary.
  String get label => 'Merchant';

  /// Anything unrecognized folds to [RuleField.text] rather than throwing — a
  /// stale payload (an older server that hasn't migrated a stored rule yet)
  /// must never crash the Rules screen. The server normalises on read.
  static RuleField fromWire(String wire) => RuleField.text;
}

enum RuleOp { contains, notContains }

extension RuleOpWire on RuleOp {
  String get wire => switch (this) {
    RuleOp.contains => 'CONTAINS',
    RuleOp.notContains => 'NOT_CONTAINS',
  };

  String get label => switch (this) {
    RuleOp.contains => 'contains',
    RuleOp.notContains => 'does not contain',
  };

  static RuleOp fromWire(String wire) => wire == 'NOT_CONTAINS' ? RuleOp.notContains : RuleOp.contains;
}

/// One human phrase that fixes **both** the field and the operator. With the
/// DSL reduced there are only two, but the type is kept so the editor's picker
/// and `conditionTypeOf` fallback stay unchanged.
class ConditionType {
  final RuleField field;
  final RuleOp op;

  /// Reads as the opening of a sentence: "Merchant contains …".
  final String label;

  const ConditionType({required this.field, required this.op, required this.label});

  bool matches(ConditionLeaf leaf) => leaf.field == field && leaf.op == op;

  ConditionLeaf toLeaf() => ConditionLeaf(field: field, op: op);
}

/// Every condition the editor offers.
const kConditionTypes = <ConditionType>[
  ConditionType(field: RuleField.text, op: RuleOp.contains, label: 'Merchant contains'),
  ConditionType(field: RuleField.text, op: RuleOp.notContains, label: 'Merchant does not contain'),
];

/// The type describing [leaf]. Falls back to a synthesised phrase for a leaf
/// not in [kConditionTypes] — a rule authored through the API with an op the
/// editor no longer shows still opens and displays honestly.
ConditionType conditionTypeOf(ConditionLeaf leaf) {
  for (final t in kConditionTypes) {
    if (t.matches(leaf)) return t;
  }
  return ConditionType(
    field: leaf.field,
    op: leaf.op,
    label: '${leaf.field.label} ${leaf.op.label}',
  );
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

  /// Retained only so a leaf serialized by an older client/server round-trips
  /// without losing keys. Nothing in the reduced DSL reads them.
  final List<String>? values;
  final double? min;
  final double? max;

  const ConditionLeaf({required this.field, required this.op, this.value, this.values, this.min, this.max});

  ConditionLeaf copyWith({
    RuleField? field,
    RuleOp? op,
    String? Function()? value,
  }) => ConditionLeaf(
    field: field ?? this.field,
    op: op ?? this.op,
    value: value != null ? value() : this.value,
    values: values,
    min: min,
    max: max,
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

  /// True once the leaf has a non-blank value — used to gate the editor's Save.
  bool get isComplete => value != null && value!.trim().isNotEmpty;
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

/// Every action is optional and each resolves independently server-side: the
/// category comes from the first matching rule that sets one, the sadaqah flag
/// from the first that sets one. So a rule that only marks sadaqah no longer
/// blocks a lower-priority rule from choosing the category.
///
/// [setSadaqah] is three-state: null = leave it to the category's own default,
/// true = always count, false = never count (overrides a sadaqah-eligible
/// category). At least one action must be set — [isEmpty] is what the editor
/// gates Save on.
class RuleActions {
  final String? setCategory;
  final bool? setSadaqah;

  /// Tags this rule applies. Unlike the scalar actions, **every** matching rule
  /// contributes — the result is the union, so two rules both tagging a
  /// transaction is agreement rather than a conflict to arbitrate.
  final List<String> addTags;

  const RuleActions({this.setCategory, this.setSadaqah, this.addTags = const []});

  bool get isEmpty => setCategory == null && setSadaqah == null && addTags.isEmpty;

  factory RuleActions.fromJson(Map<String, dynamic> json) => RuleActions(
    setCategory: json['setCategory'] as String?,
    setSadaqah: json['setSadaqah'] as bool?,
    addTags: (json['addTags'] as List?)?.cast<String>() ?? const [],
  );

  Map<String, dynamic> toJson() => {
    if (setCategory != null) 'setCategory': setCategory,
    if (setSadaqah != null) 'setSadaqah': setSadaqah,
    if (addTags.isNotEmpty) 'addTags': addTags,
  };

  RuleActions copyWith({
    String? setCategory,
    bool? setSadaqah,
    List<String>? addTags,
    bool clearCategory = false,
    bool clearSadaqah = false,
  }) => RuleActions(
    setCategory: clearCategory ? null : (setCategory ?? this.setCategory),
    setSadaqah: clearSadaqah ? null : (setSadaqah ?? this.setSadaqah),
    addTags: addTags ?? this.addTags,
  );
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
