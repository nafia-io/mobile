import '../models/account_deletion.dart';
import '../models/tax_receipt.dart';
import '../models/currency_change_preview.dart';
import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:http/http.dart' as http;
import '../config/app_config.dart';
import '../models/amanah.dart';
import '../models/bank_connection.dart';
import '../models/budget.dart';
import '../models/net_worth_history.dart';
import '../models/category.dart';
import '../models/charity_organization.dart';
import '../models/goal.dart';
import '../models/set_aside.dart';
import '../models/goal_contribution.dart';
import '../models/goal_outlook.dart';
import '../models/goal_preview.dart';
import '../models/account_earmark.dart';
import '../models/goal_monthly_contribution.dart';
import '../models/donation.dart';
import '../models/linked_item_dto.dart';
import '../models/donation_quote.dart';
import '../models/roundups.dart';
import '../models/rule.dart';
import '../models/tag.dart';
import '../models/subcategory.dart';
import '../models/sync_status.dart';
import '../models/sadaqah_feed_item.dart';
import '../models/spending_breakdown.dart';
import '../models/spending_series.dart';
import '../models/date_range.dart';
import '../models/report_query.dart';
import '../models/report_summary.dart';
import '../models/report_transactions.dart';
import '../models/report_breakdown.dart';
import '../models/report_flow.dart';
import '../models/monthly_snapshot.dart';
import '../models/app_notification.dart';
import '../models/notification_preferences.dart';
import '../models/recurring_stream.dart';
import '../models/review.dart';
import '../models/stripe_setup_session.dart';
import '../models/transaction.dart';
import '../models/transaction_filter.dart';
import '../models/transactions_dto.dart';
import '../models/user_asset.dart';
import '../models/net_worth_breakdown.dart';
import '../providers/monthly_summary_provider.dart' show MonthlySummary;
import '../utils/calendar_date.dart' show formatIsoDate;
import 'api_exception.dart';
import 'auth_service.dart';
import 'session_expiry_detection.dart';
import 'session_expiry_service.dart';
import 'subscription_expiry_service.dart';
import '../models/subscription.dart';
import 'timezone_service.dart';
import '../utils/calendar_date.dart';

part 'api/auth_api.dart';
part 'api/categories_api.dart';
part 'api/tags_api.dart';
part 'api/rules_api.dart';
part 'api/bank_connections_api.dart';
part 'api/transactions_api.dart';
part 'api/assets_api.dart';
part 'api/review_api.dart';
part 'api/spending_api.dart';
part 'api/reports_api.dart';
part 'api/budgets_api.dart';
part 'api/sadaqah_api.dart';
part 'api/tax_receipts_api.dart';
part 'api/round_ups_api.dart';
part 'api/charities_api.dart';
part 'api/summary_api.dart';
part 'api/goals_api.dart';
part 'api/amanah_api.dart';
part 'api/recurring_api.dart';
part 'api/subscription_api.dart';
part 'api/notifications_api.dart';

// ── HomeSummary ───────────────────────────────────────────────────────────────

/// One swipeable Home-hero slide. The client requests exactly one per view so the
/// server never computes all three at once.
enum HomePeriod {
  month,
  year,
  all;

  String get wire => name; // 'month' | 'year' | 'all'

  static HomePeriod fromWire(String? s) => switch (s) {
    'year' => HomePeriod.year,
    'all' => HomePeriod.all,
    _ => HomePeriod.month,
  };

  /// Slide order in the pager: month (left), year (centre), all (right).
  int get page => switch (this) {
    HomePeriod.month => 0,
    HomePeriod.year => 1,
    HomePeriod.all => 2,
  };

  static HomePeriod forPage(int i) => switch (i) {
    1 => HomePeriod.year,
    2 => HomePeriod.all,
    _ => HomePeriod.month,
  };
}

class HomeSummary {
  /// The currency every figure here is in (the user's primary currency).
  final String currency;
  final double netWorth;

  /// Raw per-currency account totals, before conversion — for the disclosure line.
  final Map<String, double> netWorthByCurrency;

  /// Currencies the rate source can't convert; excluded from [netWorth], shown separately.
  final Map<String, double> netWorthUnconvertible;
  final int accountCount;

  /// True once at least one response has come back — until then [netWorth] is a
  /// placeholder 0 and the hero shows a skeleton rather than "$0.00".
  final bool hasNetWorth;

  /// income / spent / sadaqah per hero slide. Null until that slide is fetched
  /// (the client loads them lazily, one per swipe), which is what the hero
  /// renders skeletons for.
  final HomePeriodTotals? month;
  final HomePeriodTotals? year;
  final HomePeriodTotals? allTime;

  /// Debt (owed + change vs. that period's start) per slide — `change` is
  /// computed server-side against the *requested* period, so it must be
  /// threaded alongside [month]/[year]/[allTime] rather than kept as one
  /// top-level value; otherwise swiping to a slide the server hasn't
  /// answered for yet would show a stale period's change under the wrong
  /// label. `owed` itself happens to be period-independent (the current
  /// balance), but the server sends the same shape either way.
  final DebtSummary? debtMonth;
  final DebtSummary? debtYear;
  final DebtSummary? debtAllTime;

  /// Sadaqah for the current month, sent with every slide — the tools row shows
  /// "given this month" whichever slide the hero is on, so it can't depend on
  /// the month slide having been swiped to. Null on an older server (the row then
  /// falls back to [month]).
  final MonthSadaqah? monthSadaqah;

  const HomeSummary({
    this.currency = 'USD',
    required this.netWorth,
    this.netWorthByCurrency = const {},
    this.netWorthUnconvertible = const {},
    required this.accountCount,
    this.hasNetWorth = false,
    this.month,
    this.year,
    this.allTime,
    this.debtMonth,
    this.debtYear,
    this.debtAllTime,
    this.monthSadaqah,
  });

  DebtSummary? debtFor(HomePeriod p) => switch (p) {
    HomePeriod.month => debtMonth,
    HomePeriod.year => debtYear,
    HomePeriod.all => debtAllTime,
  };

  HomePeriodTotals? totalsFor(HomePeriod p) => switch (p) {
    HomePeriod.month => month,
    HomePeriod.year => year,
    HomePeriod.all => allTime,
  };

  /// True when balances span more than one currency (or one that couldn't be converted).
  bool get isMultiCurrency =>
      netWorthByCurrency.length > 1 || netWorthUnconvertible.isNotEmpty;

  static Map<String, double> _rateMap(Object? v) =>
      (v as Map<String, dynamic>? ?? const {}).map(
        (k, val) => MapEntry(k, (val as num).toDouble()),
      );

  /// Parses one `GET /home/summary?period=…` response, which carries the net-worth
  /// block plus exactly one period's [totals].
  factory HomeSummary.fromJson(Map<String, dynamic> j) {
    final period = HomePeriod.fromWire(j['period'] as String?);
    final debt = j['debt'] is Map
        ? DebtSummary.fromJson(j['debt'] as Map<String, dynamic>)
        : DebtSummary.zero;
    final t = j['totals'] is Map
        ? HomePeriodTotals.fromJson(j['totals'] as Map<String, dynamic>)
        // Back-compat: an older server sent flat income/expenses/sadaqah.
        : HomePeriodTotals.fromJson({
            'income': j['income'],
            'expenses': j['expenses'],
            'sadaqah': j['sadaqah'],
          });
    return HomeSummary(
      currency: j['currency'] as String? ?? 'USD',
      netWorth: (j['netWorth'] as num).toDouble(),
      netWorthByCurrency: _rateMap(j['netWorthByCurrency']),
      netWorthUnconvertible: _rateMap(j['netWorthUnconvertible']),
      accountCount: (j['accountCount'] as num).toInt(),
      hasNetWorth: true,
      month: period == HomePeriod.month ? t : null,
      year: period == HomePeriod.year ? t : null,
      allTime: period == HomePeriod.all ? t : null,
      debtMonth: period == HomePeriod.month ? debt : null,
      debtYear: period == HomePeriod.year ? debt : null,
      debtAllTime: period == HomePeriod.all ? debt : null,
      monthSadaqah: j['monthSadaqah'] is Map
          ? MonthSadaqah.fromJson(j['monthSadaqah'] as Map<String, dynamic>)
          : null,
    );
  }

  /// Folds a freshly-fetched single-period [fresh] into this one: the net-worth
  /// block is replaced, and whichever bucket [fresh] carries overwrites ours
  /// while the other two are kept.
  HomeSummary mergedWith(HomeSummary fresh) => HomeSummary(
    currency: fresh.currency,
    netWorth: fresh.netWorth,
    netWorthByCurrency: fresh.netWorthByCurrency,
    netWorthUnconvertible: fresh.netWorthUnconvertible,
    accountCount: fresh.accountCount,
    hasNetWorth: true,
    month: fresh.month ?? month,
    year: fresh.year ?? year,
    allTime: fresh.allTime ?? allTime,
    debtMonth: fresh.debtMonth ?? debtMonth,
    debtYear: fresh.debtYear ?? debtYear,
    debtAllTime: fresh.debtAllTime ?? debtAllTime,
    monthSadaqah: fresh.monthSadaqah ?? monthSadaqah,
  );

  /// This month's sadaqah for the tools row: the dedicated figure the server
  /// sends, else the month slide's own total (an older server), else null — not
  /// loaded yet, which the row shows as "—", never as a made-up zero.
  MonthSadaqah? get sadaqahThisMonth =>
      monthSadaqah ??
      (month == null
          ? null
          : MonthSadaqah(
              amount: month!.sadaqah,
              incomplete: month!.incomplete,
            ));

  static const zero = HomeSummary(netWorth: 0, accountCount: 0);
}

/// Sadaqah given in the current month, in the summary's currency. [incomplete]
/// means a conversion it needed failed, so [amount] understates — show "—".
class MonthSadaqah {
  final double amount;
  final bool incomplete;

  const MonthSadaqah({required this.amount, this.incomplete = false});

  factory MonthSadaqah.fromJson(Map<String, dynamic> j) => MonthSadaqah(
    amount: (j['amount'] as num?)?.toDouble() ?? 0,
    incomplete: j['incomplete'] as bool? ?? false,
  );
}

/// The Home hero's Debt chip — `HomeSummary.debt`. [change] is null when the
/// server has no balance snapshot far enough back to compare against (a new
/// account, or the ALL_TIME period, which has no fixed start).
class DebtSummary {
  final double owed;
  final double? change;
  final bool incomplete;

  const DebtSummary({this.owed = 0, this.change, this.incomplete = false});

  /// The Debt chip only makes sense to show once there is something owed —
  /// but [incomplete] also counts: it means [owed] itself is understated (a
  /// liability account's currency the server couldn't convert, e.g. the FX
  /// rate source is down), which can silently zero out [owed] even though the
  /// user genuinely has debt. Hiding the chip in that case would make the
  /// debt look like it vanished instead of surfacing it as "—".
  bool get hasDebt => owed > 0 || incomplete;

  factory DebtSummary.fromJson(Map<String, dynamic> j) => DebtSummary(
    owed: (j['owed'] as num?)?.toDouble() ?? 0,
    change: (j['change'] as num?)?.toDouble(),
    incomplete: j['incomplete'] as bool? ?? false,
  );

  static const zero = DebtSummary();
}

/// income / spent / sadaqah for one time span, all in the summary's currency.
class HomePeriodTotals {
  final double income;
  final double spent;
  final double sadaqah;

  /// The server couldn't convert one or more currencies into the reporting
  /// currency (rate source down, or a currency it doesn't cover), so the figures
  /// understate reality — the hero shows "—" rather than a misleading number.
  final bool incomplete;

  const HomePeriodTotals({
    this.income = 0,
    this.spent = 0,
    this.sadaqah = 0,
    this.incomplete = false,
  });

  double get net => income - spent;

  factory HomePeriodTotals.fromJson(Map<String, dynamic> j) => HomePeriodTotals(
    income: (j['income'] as num?)?.toDouble() ?? 0,
    spent: (j['expenses'] as num?)?.toDouble() ?? 0,
    sadaqah: (j['sadaqah'] as num?)?.toDouble() ?? 0,
    incomplete: j['incomplete'] as bool? ?? false,
  );

  static const zero = HomePeriodTotals();
}

// ── CategorizationStatus ─────────────────────────────────────────────────────

/// GET /api/categorization/status — polled by categorizationStatusProvider
/// while a category/mapping edit's re-apply may still be running in the
/// background (small edits run inline and never show up here as pending).
class CategorizationStatus {
  final String state; // "idle" | "running" | "failed"
  final int? rowsUpdated;
  final String? lastError;

  const CategorizationStatus({
    required this.state,
    this.rowsUpdated,
    this.lastError,
  });

  factory CategorizationStatus.fromJson(Map<String, dynamic> j) =>
      CategorizationStatus(
        state: j['state'] as String,
        rowsUpdated: j['rowsUpdated'] as int?,
        lastError: j['lastError'] as String?,
      );

  bool get isActive => state == 'running';
}

/// Where `PATCH /finances/transactions/{id}/category` filed a transaction.
class FilingResult {
  final String categoryId;
  final String? subcategoryId;
  final bool subcategoryManual;

  const FilingResult({
    required this.categoryId,
    this.subcategoryId,
    this.subcategoryManual = false,
  });
}

// ── RecurringFetch ───────────────────────────────────────────────────────────

/// Wraps any `/insights/recurring*` response: the backend may still be pulling
/// fresh data from Plaid, in which case it replies with `status: "syncing"`
/// instead of blocking. Callers should surface a retry affordance for that case.
sealed class RecurringFetch<T> {
  const RecurringFetch();
}

class RecurringReady<T> extends RecurringFetch<T> {
  final T data;
  const RecurringReady(this.data);
}

/// One page of a recurring stream's charges.
class RecurringTransactionsPage {
  final List<Transaction> transactions;

  /// Every settled charge of the stream, not just this page.
  final int total;

  const RecurringTransactionsPage({
    required this.transactions,
    required this.total,
  });
}

class RecurringSyncing<T> extends RecurringFetch<T> {
  const RecurringSyncing();
}

// ── UpcomingBill ─────────────────────────────────────────────────────────────

class UpcomingBill {
  final String merchantName;
  final String? category;
  final double amount;
  final DateTime nextDueDate;

  /// Currency of [amount] (Plaid / the charging account). Null on a stream cached
  /// before this was captured — the row renders it natively, so fall back to the
  /// reporting currency's symbol at the call site.
  final String? isoCurrencyCode;

  /// The merchant's own logo; null when Plaid has none (the row then shows initials).
  final String? logoUrl;

  const UpcomingBill({
    required this.merchantName,
    required this.category,
    required this.amount,
    required this.nextDueDate,
    this.isoCurrencyCode,
    this.logoUrl,
  });

  factory UpcomingBill.fromJson(Map<String, dynamic> j) => UpcomingBill(
    merchantName: j['merchantName'] as String,
    category: j['category'] as String?,
    amount: (j['amount'] as num).toDouble(),
    nextDueDate: DateTime.parse(j['nextDueDate'] as String),
    isoCurrencyCode: j['isoCurrencyCode'] as String?,
    logoUrl: j['logoUrl'] as String?,
  );

  /// Plaid sometimes can't name a stream (a blank merchant name); never draw
  /// an empty row title for it.
  String get displayName =>
      merchantName.trim().isEmpty ? 'Recurring charge' : merchantName.trim();
}

/// `GET /api/insights/recurring/upcoming` — bills due soon.
///
/// Per-row amounts stay native (each [UpcomingBill] keeps its own
/// `isoCurrencyCode`); [totalAmount] is the sum of those amounts converted
/// server-side into [currency] (the user's reporting currency). [totalIncomplete]
/// is true when a bill's currency couldn't be converted, so [totalAmount] is
/// understated and the client shows "—" — the same contract as recurring
/// subscriptions / budgets / goals.
class UpcomingBillsDto {
  final List<UpcomingBill> bills;

  /// Converted total, or null on an older server that doesn't send it — the
  /// caller then falls back to summing the (possibly mixed-currency) native rows.
  final double? totalAmount;
  final String? currency;
  final bool totalIncomplete;

  /// Every bill due in the window — [bills] is capped by the request's limit, so
  /// this (not `bills.length`) is the number to show. Null on an older server.
  final int? count;

  /// The look-ahead window the server counted, in days. Null on an older server.
  final int? windowDays;

  const UpcomingBillsDto({
    required this.bills,
    this.totalAmount,
    this.currency,
    this.totalIncomplete = false,
    this.count,
    this.windowDays,
  });

  factory UpcomingBillsDto.fromJson(Map<String, dynamic> j) => UpcomingBillsDto(
    bills: (j['bills'] as List<dynamic>)
        .map((e) => UpcomingBill.fromJson(e as Map<String, dynamic>))
        .toList(),
    totalAmount: (j['totalAmount'] as num?)?.toDouble(),
    currency: j['currency'] as String?,
    totalIncomplete: j['totalIncomplete'] as bool? ?? false,
    count: (j['count'] as num?)?.toInt(),
    windowDays: (j['windowDays'] as num?)?.toInt(),
  );
}

// ── SadaqahTotal ─────────────────────────────────────────────────────────────

/// `GET /api/sadaqah/total` — the Sadaqah tab's headline figure, currency-resolved.
///
/// Gifts span currencies (donations in each fund's currency, flagged transactions
/// in each bank account's), so the server converts every bucket into the user's
/// primary [currency] and sums what it can. [byCurrency] is the raw native
/// breakdown behind [total]; [unconvertible] holds anything with no available
/// rate — accrued, shown separately, never folded into [total].
class SadaqahTotal {
  final double total;
  final String currency;
  final Map<String, double> byCurrency;
  final Map<String, double> unconvertible;

  const SadaqahTotal({
    required this.total,
    this.currency = 'USD',
    this.byCurrency = const {},
    this.unconvertible = const {},
  });

  /// True when gifts span more than one currency, or one couldn't be converted —
  /// the only case where the breakdown sheet is worth offering.
  bool get isMultiCurrency => byCurrency.length > 1 || unconvertible.isNotEmpty;

  static Map<String, double> _map(Object? v) =>
      (v as Map<String, dynamic>? ?? const {}).map(
        (k, val) => MapEntry(k, (val as num).toDouble()),
      );

  /// Tolerates an older server that returned only `{"total": n}`: [currency]
  /// falls back to USD and the maps to empty.
  factory SadaqahTotal.fromJson(Map<String, dynamic> j) => SadaqahTotal(
    total: (j['total'] as num?)?.toDouble() ?? 0,
    currency: j['currency'] as String? ?? 'USD',
    byCurrency: _map(j['byCurrency']),
    unconvertible: _map(j['unconvertible']),
  );

  static const zero = SadaqahTotal(total: 0);
}

// ── Shared helpers ────────────────────────────────────────────────────────────

/// Extracts the `error` field from a backend JSON error body, falling back to [fallback].
String _apiError(http.Response res, String fallback) =>
    ApiException.fromResponse(res, fallback).message;

Future<Map<String, String>> _authHeaders({bool json = false}) async {
  final token = await AuthService.getToken();
  // X-Timezone is attached here, the one choke point every request already passes
  // through, so no call site has to remember it. The server decides month/day
  // boundaries in this zone; omitting it falls back to the last zone this user
  // declared, then UTC. Served from an in-memory cache — never a channel round-trip.
  final timeZone = TimeZoneService.current;
  return {
    if (json) 'Content-Type': 'application/json',
    if (token != null) 'Authorization': 'Bearer $token',
    if (timeZone != null) 'X-Timezone': timeZone,
  };
}

// ── HTTP wrappers ─────────────────────────────────────────────────────────────
//
// Every request in this file goes through these instead of calling
// package:http's top-level get/post/put/patch/delete directly, so a 401/403
// on any authenticated call is caught in exactly one place. See
// isSessionExpiredResponse for what distinguishes "this session's token
// expired mid-use" from an ordinary auth failure on a public endpoint (e.g.
// a wrong-password login, which never attaches an Authorization header in
// the first place and so is left for its own call site to handle).
void _watchForSessionExpiry(http.Response res, Map<String, String>? headers) {
  if (isSessionExpiredResponse(res.statusCode, headers)) {
    unawaited(SessionExpiryService.handleUnauthorized());
  }
}

/// Thrown by a write helper when the server answers 402 with
/// `code: subscription_required`. Every existing call site's
/// `if (res.statusCode != 200) throw Exception(...)` line is never reached, so no
/// call site needs editing — the behaviour is bought for the whole file here.
class SubscriptionRequiredException implements Exception {
  final String message;
  const SubscriptionRequiredException([
    this.message = 'Your subscription has ended.',
  ]);
  @override
  String toString() => 'SubscriptionRequiredException: $message';
}

/// Thrown by [BankConnectionsApi.createLinkToken]/[BankConnectionsApi.exchangePublicToken] when
/// the server refuses a new bank connection for the month — see
/// `_throwIfLinkLimitReached`. [message] is pre-built server copy, shown
/// verbatim in a snackbar.
class LinkLimitReachedException implements Exception {
  final String message;
  const LinkLimitReachedException(this.message);
  @override
  String toString() => 'LinkLimitReachedException: $message';
}

/// A donation or round-up setup answered 428: the donor has not given the legal name and mailing
/// address a tax receipt carries. The app answers it by opening the donor-details screen.
class DonorProfileRequiredException implements Exception {
  final String message;
  const DonorProfileRequiredException([this.message = 'Add your legal name and mailing address to give.']);
  @override
  String toString() => message;
}

/// Receipts, address lookups or storage are not available right now (503). Retryable; says so.
class ReceiptsUnavailableException implements Exception {
  final String message;
  const ReceiptsUnavailableException(this.message);
  @override
  String toString() => message;
}

/// `POST /finances/link-precheck`'s response — see [BankConnectionsApi.linkPrecheck].
/// [status] is one of `NEW` / `PARTIAL_OVERLAP` / `FULL_DUPLICATE`, mirroring
/// `FinanceService.LinkPrecheckStatus` server-side.
class LinkPrecheckResult {
  final String status;
  final int duplicateCount;
  final int totalCount;
  const LinkPrecheckResult({
    required this.status,
    required this.duplicateCount,
    required this.totalCount,
  });

  bool get isFullDuplicate => status == 'FULL_DUPLICATE';
  bool get isPartialOverlap => status == 'PARTIAL_OVERLAP';
}

/// A 402 means two different things in this API: `SadaqahService` returns a bare 402
/// for "no payment method on file", and the subscription gate returns 402 with
/// `code: subscription_required`. The code check is what tells them apart — without it
/// a donating user with no saved card would be sent to the paywall.
///
/// Called from the write helpers only. A 402 on a GET is a server bug and is left to
/// surface as an ordinary error at the call site.
void _watchForSubscriptionRequired(http.Response res) {
  if (res.statusCode != 402) return;
  String? code;
  try {
    code = (jsonDecode(res.body) as Map<String, dynamic>)['code'] as String?;
  } catch (_) {}
  if (code != 'subscription_required') return;
  unawaited(SubscriptionExpiryService.handlePaymentRequired());
  throw const SubscriptionRequiredException();
}

/// 428 with `code: donor_profile_required` — see [DonorProfileRequiredException]. Called from the
/// write helpers, so every way of giving (a saved card, a new card, a standing order, round-up
/// setup) gets the same typed answer without each call site knowing about it.
void _throwIfDonorProfileRequired(http.Response res) {
  if (res.statusCode != 428) return;
  String? code;
  String? message;
  try {
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    code = body['code'] as String?;
    message = body['error'] as String?;
  } catch (_) {}
  if (code != 'donor_profile_required') return;
  throw DonorProfileRequiredException(message ?? 'Add your legal name and mailing address to give.');
}

/// `createLinkToken`/`exchangePublicToken` both 409 with `code: LINK_LIMIT_REACHED`
/// when the monthly bank-connection cap is hit — [LinkQuotaService] server-side.
/// The `error` field is pre-built, user-facing copy meant to be shown verbatim.
void _throwIfLinkLimitReached(http.Response res) {
  if (res.statusCode != 409) return;
  try {
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    if (body['code'] == 'LINK_LIMIT_REACHED') {
      throw LinkLimitReachedException(
        body['error'] as String? ??
            'You have reached this month\'s bank connection limit.',
      );
    }
  } on LinkLimitReachedException {
    rethrow;
  } catch (_) {
    // Not a LINK_LIMIT_REACHED body — fall through to the caller's own
    // statusCode != 200 check, same as any other unrecognised 409.
  }
}

/// Every body this class sends is `jsonEncode`d, but `_authHeaders` only sets
/// `Content-Type` when asked (`json: true`). Forgetting it makes the `http` package
/// default to `text/plain`, which Ktor's ContentNegotiation rejects with **415** — a
/// failure that reads like a missing route rather than a malformed request. Filling it
/// in here means a call site can't get it wrong.
@visibleForTesting
Map<String, String>? withJsonContentTypeForTest(
  Map<String, String>? headers,
  Object? body,
) => _withJsonContentType(headers, body);

Map<String, String>? _withJsonContentType(
  Map<String, String>? headers,
  Object? body,
) {
  if (body == null) return headers;
  final merged = {...?headers};
  merged.putIfAbsent('Content-Type', () => 'application/json');
  return merged;
}

Future<http.Response> _get(Uri url, {Map<String, String>? headers}) async {
  final res = await http.get(url, headers: headers);
  _watchForSessionExpiry(res, headers);
  return res;
}

Future<http.Response> _post(
  Uri url, {
  Map<String, String>? headers,
  Object? body,
  Encoding? encoding,
}) async {
  final res = await http.post(
    url,
    headers: _withJsonContentType(headers, body),
    body: body,
    encoding: encoding,
  );
  _watchForSessionExpiry(res, headers);
  _watchForSubscriptionRequired(res);
  _throwIfDonorProfileRequired(res);
  return res;
}

Future<http.Response> _put(
  Uri url, {
  Map<String, String>? headers,
  Object? body,
  Encoding? encoding,
}) async {
  final res = await http.put(
    url,
    headers: _withJsonContentType(headers, body),
    body: body,
    encoding: encoding,
  );
  _watchForSessionExpiry(res, headers);
  _watchForSubscriptionRequired(res);
  _throwIfDonorProfileRequired(res);
  return res;
}

Future<http.Response> _patch(
  Uri url, {
  Map<String, String>? headers,
  Object? body,
  Encoding? encoding,
}) async {
  final res = await http.patch(
    url,
    headers: _withJsonContentType(headers, body),
    body: body,
    encoding: encoding,
  );
  _watchForSessionExpiry(res, headers);
  _watchForSubscriptionRequired(res);
  return res;
}

Future<http.Response> _delete(
  Uri url, {
  Map<String, String>? headers,
  Object? body,
  Encoding? encoding,
}) async {
  final res = await http.delete(
    url,
    headers: headers,
    body: body,
    encoding: encoding,
  );
  _watchForSessionExpiry(res, headers);
  _watchForSubscriptionRequired(res);
  return res;
}

// ── ApiService ────────────────────────────────────────────────────────────────

/// The whole category config, as the server inlines it on `/auth/me` and on
/// every sign-in response.
///
/// Present when this device's cached version is stale **or absent** — absent
/// meaning a reinstall or a first sign-in, where the account may already carry
/// a customised config this device has never seen. Null means "what you hold is
/// current"; keep the cache and make no follow-up request.
class CategoryConfigPayload {
  final int version;
  final List<Category> categories;
  final List<Subcategory> subcategories;
  final Map<String, String> codeMap;

  /// Tags ride this payload rather than costing a request of their own — they
  /// share the `categories` version server-side, so the response that carries
  /// a fresh category list is already the response that must carry fresh tags.
  /// That is what keeps a cold start at one round trip even though the
  /// transaction list now needs tag colours to render.
  ///
  /// Empty for an older server that doesn't send them; `ConfigSyncService`'s
  /// fallback path then fetches them separately.
  final List<Tag> tags;

  const CategoryConfigPayload({
    required this.version,
    required this.categories,
    required this.subcategories,
    required this.codeMap,
    this.tags = const [],
  });

  /// Null for both an absent key and an explicit null — an older server that
  /// never inlines and a current server saying "you are up to date" are handled
  /// identically by the caller, which keeps its cache either way.
  static CategoryConfigPayload? tryFrom(dynamic raw) {
    if (raw is! Map<String, dynamic>) return null;
    return CategoryConfigPayload(
      version: raw['version'] as int,
      categories: (raw['categories'] as List? ?? const [])
          .map((e) => Category.fromJson(e as Map<String, dynamic>))
          .toList(),
      subcategories: (raw['subcategories'] as List? ?? const [])
          .map((e) => Subcategory.fromJson(e as Map<String, dynamic>))
          .toList(),
      codeMap: (raw['codeMap'] as Map<String, dynamic>? ?? const {}).map(
        (k, v) => MapEntry(k, v as String),
      ),
      tags: (raw['tags'] as List? ?? const [])
          .map((e) => Tag.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}


/// The reporting currency was changed on another device between the preview and the
/// confirmation, so the rate the user saw no longer applies to the amounts on record.
class CurrencyChangedElsewhereException implements Exception {
  @override
  String toString() => 'CurrencyChangedElsewhereException';
}

/// What `PUT .../kind` answered: the row as it now stands, and every other row
/// the change moved (each as it now stands), so every holder of any of them can
/// take the server's word instead of predicting its release rules.
class KindChange {
  final Transaction transaction;
  final List<Transaction> related;

  const KindChange(this.transaction, [this.related = const []]);
}
