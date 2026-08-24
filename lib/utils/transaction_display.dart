import '../models/category.dart';
import '../models/transaction.dart';

/// Whether a transaction's raw description line should render beneath its
/// merchant name in the detail sheet — only when it adds information beyond
/// the merchant (e.g. "SQ *STARBUCKS 4412 LONDON" under "Starbucks"), never
/// when they're effectively the same string.
bool shouldShowDescription(String merchant, String? description) {
  final trimmed = description?.trim();
  if (trimmed == null || trimmed.isEmpty) return false;
  return trimmed.toLowerCase() != merchant.trim().toLowerCase();
}

/// The category name to display for a transaction, resolved live against
/// the user's current category list rather than the name string the
/// transaction was fetched with. `tx.category` is a snapshot from whenever
/// the transaction list was last fetched, so it goes stale the moment a
/// category is renamed — `categoryId` is the stable, indexed key that stays
/// correct, since [categories] (`categoriesConfigProvider`) already updates
/// itself immediately after any edit. Falls back to the snapshot string when
/// there's no `categoryId` (a row synced before that field existed) or the
/// id no longer resolves (the category was deleted since).
String resolveCategoryDisplayName(List<Category> categories, Transaction tx) {
  final id = tx.categoryId;
  if (id == null) return tx.categoryName;
  for (final c in categories) {
    if (c.id == id) return c.name;
  }
  return tx.categoryName;
}
