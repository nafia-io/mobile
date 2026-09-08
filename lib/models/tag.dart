/// A user-defined label, deliberately **off the money path** — nothing in
/// insights, budgets, goals or round-ups reads one.
///
/// That is exactly why a transaction may carry many tags while it still has
/// exactly one [Category]: there is no amount to divide between them, so there
/// is nothing to arbitrate. Do not reach for a tag to express something that
/// should change a total; that is what a category is for.
class Tag {
  final String id;
  final String name;
  final String? color;
  final int sortOrder;

  const Tag({
    required this.id,
    required this.name,
    this.color,
    this.sortOrder = 0,
  });

  factory Tag.fromJson(Map<String, dynamic> json) => Tag(
    id: json['id'] as String,
    name: json['name'] as String,
    color: json['color'] as String?,
    sortOrder: (json['sortOrder'] as num?)?.toInt() ?? 0,
  );

  /// Round-trips through the `categories` ConfigStore entry, which is what
  /// lets a tag's colour survive a cold start with no network — the
  /// transaction list's tag ids have something to resolve against on the
  /// first frame rather than after a request.
  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        if (color != null) 'color': color,
        'sortOrder': sortOrder,
      };

  Tag copyWith({String? name, String? color}) => Tag(
    id: id,
    name: name ?? this.name,
    color: color ?? this.color,
    sortOrder: sortOrder,
  );
}
