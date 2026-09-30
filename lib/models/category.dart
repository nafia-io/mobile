/// A category as the user sees it: a built-in with any override applied, or
/// a custom category they created. Mirrors the backend's CategoryDto
/// (GET /api/categories) — see CategoryResolver.EffectiveCategory server-side.
class Category {
  final String id;
  final String name;
  final String? icon;
  final String? color;
  final bool builtin;
  final bool sadaqah;

  /// Transactions filed here are ignored by default (see `TransactionKind.ignored`).
  /// The wire and storage name is still `excludeFromSpending`.
  final bool ignored;
  final int sortOrder;

  const Category({
    required this.id,
    required this.name,
    this.icon,
    this.color,
    this.builtin = true,
    this.sadaqah = false,
    this.ignored = false,
    this.sortOrder = 0,
  });

  factory Category.fromJson(Map<String, dynamic> json) => Category(
    id: json['id'] as String,
    name: json['name'] as String,
    icon: json['icon'] as String?,
    color: json['color'] as String?,
    builtin: json['builtin'] as bool? ?? true,
    sadaqah: json['sadaqah'] as bool? ?? false,
    ignored: json['excludeFromSpending'] as bool? ?? false,
    sortOrder: json['sortOrder'] as int? ?? 0,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'icon': icon,
    'color': color,
    'builtin': builtin,
    'sadaqah': sadaqah,
    'excludeFromSpending': ignored,
    'sortOrder': sortOrder,
  };
}
