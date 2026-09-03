/// One shipped subcategory and the category it currently resolves to for this
/// user.
///
/// Subcategories are the app's *stable, provider-agnostic* atom: the server
/// owns the list and users never create or delete one — they only move it
/// between categories. That is the whole reason the rule editor can offer a
/// readable picker instead of raw Plaid codes, and why a "move Gas out of
/// Transportation" is one row rather than a rule.
///
/// Do not confuse with [Category] (the bucket money is counted in, which the
/// user does create and delete) or with `Transaction.category` (the raw
/// provider code string).
class Subcategory {
  final String id;
  final String name;

  /// The category this subcategory resolves to right now — the user's
  /// assignment if they made one, otherwise [defaultCategoryId].
  final String categoryId;

  /// Where the shipped taxonomy puts it. Clearing an assignment returns it here.
  final String defaultCategoryId;

  /// True when the user has moved this off its shipped default. Distinct from
  /// `categoryId != defaultCategoryId` only in the edge case where someone
  /// explicitly assigns a subcategory to the category it already defaulted to —
  /// the server stores that rather than pruning it, so a later change to the
  /// shipped parenting doesn't quietly move it.
  final bool assigned;

  const Subcategory({
    required this.id,
    required this.name,
    required this.categoryId,
    required this.defaultCategoryId,
    required this.assigned,
  });

  factory Subcategory.fromJson(Map<String, dynamic> json) => Subcategory(
    id: json['id'] as String,
    name: json['name'] as String,
    categoryId: json['categoryId'] as String,
    defaultCategoryId: json['defaultCategoryId'] as String,
    assigned: json['assigned'] as bool? ?? false,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'categoryId': categoryId,
    'defaultCategoryId': defaultCategoryId,
    'assigned': assigned,
  };

  Subcategory copyWith({String? categoryId, bool? assigned}) => Subcategory(
    id: id,
    name: name,
    categoryId: categoryId ?? this.categoryId,
    defaultCategoryId: defaultCategoryId,
    assigned: assigned ?? this.assigned,
  );
}
