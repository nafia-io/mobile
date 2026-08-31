import '../models/category.dart';

/// Resolves a stored `categoryId` against the user's current category list,
/// live — mirrors the rule behind `resolveCategoryDisplayName`
/// (`utils/transaction_display.dart`, for transaction rows), applied here to
/// budgets: a budget stores a categoryId/categoryName snapshot from whenever
/// it was created, which goes stale the moment the category is renamed,
/// recolored, or re-iconed. Falls back to a synthetic [Category] built from
/// [categoryId]/[fallbackName] when the id no longer resolves (the category
/// was deleted, or this is a pre-migration row).
Category resolveBudgetCategory(
  List<Category> categories,
  String categoryId,
  String fallbackName,
) {
  for (final c in categories) {
    if (c.id == categoryId) return c;
  }
  return Category(id: categoryId, name: fallbackName);
}
