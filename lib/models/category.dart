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
  final bool excludeFromSpending;
  final int sortOrder;

  const Category({
    required this.id,
    required this.name,
    this.icon,
    this.color,
    this.builtin = true,
    this.sadaqah = false,
    this.excludeFromSpending = false,
    this.sortOrder = 0,
  });

  factory Category.fromJson(Map<String, dynamic> json) => Category(
    id: json['id'] as String,
    name: json['name'] as String,
    icon: json['icon'] as String?,
    color: json['color'] as String?,
    builtin: json['builtin'] as bool? ?? true,
    sadaqah: json['sadaqah'] as bool? ?? false,
    excludeFromSpending: json['excludeFromSpending'] as bool? ?? false,
    sortOrder: json['sortOrder'] as int? ?? 0,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'icon': icon,
    'color': color,
    'builtin': builtin,
    'sadaqah': sadaqah,
    'excludeFromSpending': excludeFromSpending,
    'sortOrder': sortOrder,
  };
}

enum MappingScope { code, group }

class CategoryMapping {
  final MappingScope scope;
  final String sourceKey;
  final String categoryId;

  const CategoryMapping({required this.scope, required this.sourceKey, required this.categoryId});

  factory CategoryMapping.fromJson(Map<String, dynamic> json) => CategoryMapping(
    scope: (json['scope'] as String).toUpperCase() == 'CODE' ? MappingScope.code : MappingScope.group,
    sourceKey: json['sourceKey'] as String,
    categoryId: json['categoryId'] as String,
  );

  Map<String, dynamic> toJson() => {
    'scope': scope == MappingScope.code ? 'CODE' : 'GROUP',
    'sourceKey': sourceKey,
    'categoryId': categoryId,
  };
}
