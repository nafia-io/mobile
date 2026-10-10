// A categorization rule as the user sees it — mirrors the backend's
// RuleDto (GET/POST/PATCH /api/rules). Rules run in `priority` order
// (ascending); the first enabled rule whose condition matches wins.
// See CategoryResolver.matchRules / service/rules/RuleDsl.kt server-side.
//
// A condition is a flat list of leaves combined with ALL/ANY. Each leaf looks
// at one field:
//   - text        → merchant name OR raw description (either), substring match
//   - amount       → the transaction's own-currency absolute value, over/under/between
//   - account      → the linked account the transaction belongs to, is / is not
//   - category     → where the transaction would land if no rule matched, is / is not

/// What a condition leaf looks at.
///
/// [text] is the only text field. It matches the merchant name **or** the raw
/// description — a user can't know which of the two their bank filled in — and
/// is labelled "Description or merchant". `MERCHANT`/`DESCRIPTION` were single-source
/// variants that were merged into it; [RuleFieldWire.fromWire] folds both, so a
/// stored rule or an older server payload still parses.
enum RuleField { text, amount, account, category }

/// Groups fields that share an operand shape, so the editor knows when a
/// type-change means the current operand must be cleared.
enum RuleFieldKind { text, amount, account, category }

extension RuleFieldWire on RuleField {
  String get wire => switch (this) {
    RuleField.text => 'TEXT',
    RuleField.amount => 'AMOUNT',
    RuleField.account => 'ACCOUNT',
    RuleField.category => 'CATEGORY',
  };

  /// User-facing label for the picker and the plain-English rule summary.
  String get label => switch (this) {
    RuleField.text => 'Description or merchant',
    RuleField.amount => 'Amount',
    RuleField.account => 'Account',
    RuleField.category => 'Category',
  };

  RuleFieldKind get kind => switch (this) {
    RuleField.text => RuleFieldKind.text,
    RuleField.amount => RuleFieldKind.amount,
    RuleField.account => RuleFieldKind.account,
    RuleField.category => RuleFieldKind.category,
  };

  /// Anything unrecognized folds to [RuleField.text] rather than throwing — a
  /// stale payload (a newer server sending a field this build doesn't know)
  /// must never crash the Rules screen. The server normalises on read.
  static RuleField fromWire(String wire) => switch (wire) {
    'TEXT' || 'MERCHANT' || 'DESCRIPTION' => RuleField.text,
    'AMOUNT' => RuleField.amount,
    'ACCOUNT' => RuleField.account,
    'CATEGORY' => RuleField.category,
    _ => RuleField.text,
  };
}

enum RuleOp {
  contains,
  notContains,
  greaterThan,
  lessThan,
  between,
  equals,
  notEquals,
}

extension RuleOpWire on RuleOp {
  String get wire => switch (this) {
    RuleOp.contains => 'CONTAINS',
    RuleOp.notContains => 'NOT_CONTAINS',
    RuleOp.greaterThan => 'GREATER_THAN',
    RuleOp.lessThan => 'LESS_THAN',
    RuleOp.between => 'BETWEEN',
    RuleOp.equals => 'EQUALS',
    RuleOp.notEquals => 'NOT_EQUALS',
  };

  String get label => switch (this) {
    RuleOp.contains => 'contains',
    RuleOp.notContains => 'does not contain',
    RuleOp.greaterThan => 'is over',
    RuleOp.lessThan => 'is under',
    RuleOp.between => 'is between',
    RuleOp.equals => 'is',
    RuleOp.notEquals => 'is not',
  };

  static RuleOp fromWire(String wire) => switch (wire) {
    'CONTAINS' => RuleOp.contains,
    'NOT_CONTAINS' => RuleOp.notContains,
    'GREATER_THAN' => RuleOp.greaterThan,
    'LESS_THAN' => RuleOp.lessThan,
    'BETWEEN' => RuleOp.between,
    'EQUALS' => RuleOp.equals,
    'NOT_EQUALS' => RuleOp.notEquals,
    _ => RuleOp.contains,
  };
}

/// One human phrase that fixes **both** the field and the operator — the
/// opening of a sentence, e.g. "Description or merchant contains …", "Amount is over …".
class ConditionType {
  final RuleField field;
  final RuleOp op;
  final String label;

  const ConditionType({
    required this.field,
    required this.op,
    required this.label,
  });

  bool matches(ConditionLeaf leaf) => leaf.field == field && leaf.op == op;

  ConditionLeaf toLeaf() => ConditionLeaf(field: field, op: op);
}

/// Every condition phrase the editor offers, in picker order.
const kConditionTypes = <ConditionType>[
  ConditionType(
    field: RuleField.text,
    op: RuleOp.contains,
    label: 'Description or merchant contains',
  ),
  ConditionType(
    field: RuleField.text,
    op: RuleOp.notContains,
    label: 'Description or merchant does not contain',
  ),
  ConditionType(
    field: RuleField.amount,
    op: RuleOp.greaterThan,
    label: 'Amount is over',
  ),
  ConditionType(
    field: RuleField.amount,
    op: RuleOp.lessThan,
    label: 'Amount is under',
  ),
  ConditionType(
    field: RuleField.amount,
    op: RuleOp.between,
    label: 'Amount is between',
  ),
  ConditionType(
    field: RuleField.account,
    op: RuleOp.equals,
    label: 'Account is',
  ),
  ConditionType(
    field: RuleField.account,
    op: RuleOp.notEquals,
    label: 'Account is not',
  ),
  ConditionType(
    field: RuleField.category,
    op: RuleOp.equals,
    label: 'Category is',
  ),
  ConditionType(
    field: RuleField.category,
    op: RuleOp.notEquals,
    label: 'Category is not',
  ),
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

  static RuleMatchType fromWire(String wire) =>
      wire == 'ANY' ? RuleMatchType.any : RuleMatchType.all;
}

class ConditionLeaf {
  final RuleField field;
  final RuleOp op;

  /// The substring for a text field, or the account external id for
  /// [RuleField.account].
  final String? value;

  /// The numeric operand(s) for [RuleField.amount]: [min] for `is over`,
  /// [max] for `is under`, both for `is between`.
  final double? min;
  final double? max;

  /// Retained only so a leaf serialized by an older client/server round-trips
  /// without losing keys. Nothing reads it.
  final List<String>? values;

  const ConditionLeaf({
    required this.field,
    required this.op,
    this.value,
    this.min,
    this.max,
    this.values,
  });

  ConditionLeaf copyWith({
    RuleField? field,
    RuleOp? op,
    String? Function()? value,
    double? Function()? min,
    double? Function()? max,
  }) => ConditionLeaf(
    field: field ?? this.field,
    op: op ?? this.op,
    value: value != null ? value() : this.value,
    min: min != null ? min() : this.min,
    max: max != null ? max() : this.max,
    values: values,
  );

  factory ConditionLeaf.fromJson(Map<String, dynamic> json) => ConditionLeaf(
    field: RuleFieldWire.fromWire(json['field'] as String),
    op: RuleOpWire.fromWire(json['op'] as String),
    value: json['value'] as String?,
    min: (json['min'] as num?)?.toDouble(),
    max: (json['max'] as num?)?.toDouble(),
    values: (json['values'] as List?)?.map((e) => e as String).toList(),
  );

  Map<String, dynamic> toJson() => {
    'field': field.wire,
    'op': op.wire,
    if (value != null) 'value': value,
    if (min != null) 'min': min,
    if (max != null) 'max': max,
    if (values != null) 'values': values,
  };

  /// True once the leaf has the operand(s) its field/op needs — gates the
  /// editor's Save.
  bool get isComplete {
    switch (field) {
      case RuleField.text:
      case RuleField.account:
      case RuleField.category:
        return value != null && value!.trim().isNotEmpty;
      case RuleField.amount:
        switch (op) {
          case RuleOp.greaterThan:
            return min != null;
          case RuleOp.lessThan:
            return max != null;
          case RuleOp.between:
            return min != null && max != null && max! > min!;
          default:
            return false;
        }
    }
  }
}

class RuleCondition {
  final int v;
  final RuleMatchType match;
  final List<ConditionLeaf> conditions;

  const RuleCondition({
    this.v = 1,
    this.match = RuleMatchType.all,
    required this.conditions,
  });

  factory RuleCondition.fromJson(Map<String, dynamic> json) => RuleCondition(
    v: json['v'] as int? ?? 1,
    match: RuleMatchTypeWire.fromWire(json['match'] as String? ?? 'ALL'),
    conditions: (json['conditions'] as List)
        .map((e) => ConditionLeaf.fromJson(e as Map<String, dynamic>))
        .toList(),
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
/// [linkGoal] counts a matching expense as money spent toward a goal. It is the
/// one action that only ever *adds*: it fills a transaction that has no goal
/// and never moves or removes one, so deleting the rule (or the goal
/// completing) leaves everything already attributed exactly where it is. It
/// can only name an *active* goal — when that goal is completed or deleted the
/// server strips it from the rule, and deletes a rule that did nothing else.
///
/// [setSadaqah] is three-state: null = leave it to the category's own default,
/// true = always count, false = never count (overrides a sadaqah-eligible
/// category). [ignored] is the same shape, for the transaction's type: null =
/// the category's own default, true = always make it Ignored (left out of income
/// and spending), false = always count it as normal even if its category is
/// itself ignored. (Its wire name is still `excludeFromSpending`: rules are
/// stored in a strict-decoded document.) At least one action must be set — [isEmpty] is what the editor gates Save on.
class RuleActions {
  final String? setCategory;

  /// Files a matching transaction under this subcategory — and so under the
  /// category it belongs to (it follows a later move). Takes the place of
  /// [setCategory]; a rule sets one or the other.
  final String? setSubcategory;
  final bool? setSadaqah;

  /// Tags this rule applies. Unlike the scalar actions, **every** matching rule
  /// contributes — the result is the union, so two rules both tagging a
  /// transaction is agreement rather than a conflict to arbitrate.
  final List<String> addTags;

  final bool? ignored;

  /// The id of the goal a matching expense is counted toward, or null.
  final String? linkGoal;

  /// Whether a matching transaction goes into the review deck. Three-state
  /// like [setSadaqah]: null follows the user's review setting, true flags it
  /// (the only way anything is reviewed under "Only ones my rules flag"),
  /// false leaves it out of "Every new transaction". Applied once, when a
  /// transaction first syncs — never to history.
  final bool? flagForReview;

  const RuleActions({
    this.setCategory,
    this.setSubcategory,
    this.setSadaqah,
    this.addTags = const [],
    this.ignored,
    this.linkGoal,
    this.flagForReview,
  });

  bool get isEmpty =>
      setCategory == null &&
      setSubcategory == null &&
      setSadaqah == null &&
      addTags.isEmpty &&
      ignored == null &&
      linkGoal == null &&
      flagForReview == null;

  factory RuleActions.fromJson(Map<String, dynamic> json) => RuleActions(
    setCategory: json['setCategory'] as String?,
    setSubcategory: json['setSubcategory'] as String?,
    setSadaqah: json['setSadaqah'] as bool?,
    addTags: (json['addTags'] as List?)?.cast<String>() ?? const [],
    ignored: json['excludeFromSpending'] as bool?,
    linkGoal: json['linkGoal'] as String?,
    flagForReview: json['flagForReview'] as bool?,
  );

  Map<String, dynamic> toJson() => {
    if (setCategory != null) 'setCategory': setCategory,
    if (setSubcategory != null) 'setSubcategory': setSubcategory,
    if (setSadaqah != null) 'setSadaqah': setSadaqah,
    if (addTags.isNotEmpty) 'addTags': addTags,
    if (ignored != null) 'excludeFromSpending': ignored,
    if (linkGoal != null) 'linkGoal': linkGoal,
    if (flagForReview != null) 'flagForReview': flagForReview,
  };

  RuleActions copyWith({
    String? setCategory,
    String? setSubcategory,
    bool? setSadaqah,
    List<String>? addTags,
    bool? ignored,
    String? linkGoal,
    bool? flagForReview,
    bool clearCategory = false,
    bool clearSubcategory = false,
    bool clearSadaqah = false,
    bool clearIgnored = false,
    bool clearGoal = false,
    bool clearFlagForReview = false,
  }) => RuleActions(
    setCategory: clearCategory ? null : (setCategory ?? this.setCategory),
    setSubcategory: clearSubcategory
        ? null
        : (setSubcategory ?? this.setSubcategory),
    setSadaqah: clearSadaqah ? null : (setSadaqah ?? this.setSadaqah),
    addTags: addTags ?? this.addTags,
    ignored: clearIgnored ? null : (ignored ?? this.ignored),
    linkGoal: clearGoal ? null : (linkGoal ?? this.linkGoal),
    flagForReview: clearFlagForReview
        ? null
        : (flagForReview ?? this.flagForReview),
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

  Rule copyWith({
    String? name,
    int? priority,
    bool? enabled,
    RuleCondition? condition,
    RuleActions? actions,
  }) => Rule(
    id: id,
    name: name ?? this.name,
    priority: priority ?? this.priority,
    enabled: enabled ?? this.enabled,
    condition: condition ?? this.condition,
    actions: actions ?? this.actions,
  );

  factory Rule.fromJson(Map<String, dynamic> json) => Rule(
    id: json['id'] as String,
    name: json['name'] as String,
    priority: json['priority'] as int,
    enabled: json['enabled'] as bool,
    condition: RuleCondition.fromJson(
      json['condition'] as Map<String, dynamic>,
    ),
    actions: RuleActions.fromJson(json['actions'] as Map<String, dynamic>),
  );
}
