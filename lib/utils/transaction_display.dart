import '../models/category.dart';
import '../models/transaction.dart';
import 'currency_format.dart';

/// The merchant's own logo from a transaction's `categoryIconUrl` field, or
/// null when there isn't one worth drawing.
///
/// That field carries whatever image Plaid had for the row — the merchant's
/// logo when it knows it, otherwise its stock category disc
/// (`plaid-category-icons.plaid.com`): a white circle of black line art, the
/// same for every transaction in a category. We drew our own category icons to
/// replace that disc, so it counts as *no logo*: every surface that shows a
/// transaction's image goes through here, and a null falls through to the
/// subcategory's own icon (`CategoryGlyph`).
String? merchantLogoUrl(String? url) {
  if (url == null || url.trim().isEmpty) return null;
  return Uri.tryParse(url)?.host == 'plaid-category-icons.plaid.com'
      ? null
      : url;
}

/// Whether a transaction's raw description line should render beneath its
/// merchant name in the detail sheet — only when it adds information beyond
/// the merchant (e.g. "SQ *STARBUCKS 4412 LONDON" under "Starbucks"), never
/// when they're effectively the same string.
bool shouldShowDescription(String merchant, String? description) {
  final trimmed = description?.trim();
  if (trimmed == null || trimmed.isEmpty) return false;
  return trimmed.toLowerCase() != merchant.trim().toLowerCase();
}

/// The hero's "≈ £X" line under the detail sheet's native amount, or null
/// when there's nothing to approximate — same native-row/converted-
/// equivalent contract as `_LinkedTxAmount` (goal history) and Amanah: the
/// native amount is never touched, this is purely a secondary approximation
/// for a user who reports in a different currency.
///
/// Null when [Transaction.reportingCurrency] itself is null (an older
/// server, or the detail endpoint's conversion was skipped) or when the
/// transaction's own currency already **is** the reporting one — nothing to
/// show. A null [Transaction.isoCurrencyCode] means USD (Plaid's
/// convention, honoured everywhere else that column is read) and is
/// resolved before comparing, never treated as "already the reporting
/// currency" without actually checking — a USD transaction must still show
/// its approximation for a GBP/EUR/... reporter.
///
/// Non-null [Transaction.reportingCurrency] but a null
/// [Transaction.reportingAmount] means the FX source couldn't cover the
/// native currency — returns `'rate unavailable'` rather than hiding the
/// line outright, so the reader knows an approximation was attempted rather
/// than concluding there's nothing to convert.
String? approxReportingAmountLabel(Transaction tx) {
  final reportingCurrency = tx.reportingCurrency;
  if (reportingCurrency == null) return null;
  final nativeCurrency = (tx.isoCurrencyCode ?? 'USD').toUpperCase();
  if (nativeCurrency == reportingCurrency.toUpperCase()) return null;

  final amount = tx.reportingAmount;
  return amount != null
      ? '≈ ${formatAmount(amount.abs(), reportingCurrency)}'
      : 'rate unavailable';
}

/// The category name to display for a transaction, resolved live against
/// the user's current category list rather than the name string the
/// transaction was fetched with. `tx.category` is a snapshot from whenever
/// the transaction list was last fetched, so it goes stale the moment a
/// category is renamed — `categoryId` is the stable, indexed key that stays
/// correct, since [categories] (`categoriesConfigProvider`) already updates
/// itself immediately after any edit.
///
/// When there's no `categoryId` (a row synced/materialized before that field
/// existed, or before category resolution populated it) or the id no longer
/// resolves (the category was deleted since), it falls back — but **never
/// straight to the raw string**. `tx.categoryName` is `bank_transactions.category`,
/// the permanent, never-overwritten raw Plaid detailed code
/// (`TRANSFER_OUT_TRANSFER_OUT_FROM_APPS`), which must never reach the UI.
/// [codeNames] (`categoryNamesProvider` — the server's raw-code → display-name
/// map from `/auth/me`) turns that into a readable "Transfers" first; only if
/// that misses too (cold start before `/auth/me` lands, or a code this binary's
/// map doesn't know) does the raw string show, same as before.
String resolveCategoryDisplayName(
  List<Category> categories,
  Transaction tx, {
  Map<String, String>? codeNames,
}) {
  final id = tx.categoryId;
  if (id != null) {
    for (final c in categories) {
      if (c.id == id) return c.name;
    }
  }
  final raw = tx.categoryName;
  return codeNames?[raw] ?? raw;
}
