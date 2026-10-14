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

/// Thrown by [ApiService.createLinkToken]/[ApiService.exchangePublicToken] when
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

/// `POST /finances/link-precheck`'s response — see [ApiService.linkPrecheck].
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

class ApiService {
  // ── Auth ───────────────────────────────────────────────────────────────────

  /// Logs in with any credentials → returns (token, userId).
  static Future<(String token, String userId)> login(
    String email,
    String password,
  ) async {
    final res = await _post(
      Uri.parse('${AppConfig.baseUrl}/api/auth/login'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'email': email, 'password': password}),
    );
    if (res.statusCode != 200) throw ApiException.fromResponse(res, 'login failed');
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    return (body['token'] as String, body['userId'] as String);
  }

  /// Validates the stored token with the backend.
  /// Returns (userId, categoryNames, revisions) on success, or null if expired/invalid.
  /// The versioned category *list* itself now comes from [fetchCategories]
  /// via ConfigSyncService, driven by the `revisions` map returned here —
  /// see CategoriesNotifier / AuthNotifier.
  ///
  /// Deliberately calls the raw `http.get` here, not the `_get` wrapper: this
  /// endpoint's whole job is finding out whether the token is still valid, so
  /// a 401/403 here is an expected outcome AuthNotifier._checkSession already
  /// handles on its own (clearing the token and settling into
  /// AuthStatus.unauthenticated) — not a surprise mid-session expiry that
  /// SessionExpiryService should also react to. Routing it through `_get`
  /// would race AuthNotifier's own in-flight state update against
  /// SessionExpiryService.handleUnauthorized's, including during the very
  /// first session check on cold start, where nothing was "expired
  /// mid-use" at all.
  ///
  /// [knownCategoriesVersion] is whatever this device currently has cached.
  /// The server inlines the whole category config when that version is stale
  /// **or absent**, so a reinstall or a first sign-in on a new device is handed
  /// the user's own customised config immediately rather than sitting on the
  /// shipped defaults — and a stale splash costs one round trip instead of two.
  /// Passing null means "I hold nothing", which is exactly that case.
  static Future<
    (
      String userId,
      Map<String, String> categoryNames,
      Map<String, int> revisions,
      String primaryCurrency,
      List<String> supportedCurrencies,
      bool primaryCurrencySupported,
      CategoryConfigPayload? categoryConfig,
      SubscriptionSummary? subscription,
      bool hasLinkedAccounts,
      ReviewMode reviewMode,
      String? displayName,
      String? avatarUrl,
    )?
  >
  validateSession({int? knownCategoriesVersion}) async {
    final query = knownCategoriesVersion == null
        ? ''
        : '?categoriesVersion=$knownCategoriesVersion';
    final res = await http
        .get(
          Uri.parse('${AppConfig.baseUrl}/api/auth/me$query'),
          headers: await _authHeaders(),
        )
        .timeout(const Duration(seconds: 10));
    if (res.statusCode == 401 || res.statusCode == 403) return null;
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'validateSession failed');
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    final userId = body['userId'] as String;
    final namesRaw = body['categoryNames'] as Map<String, dynamic>? ?? {};
    final names = namesRaw.map((k, v) => MapEntry(k, v as String));
    final revisions = _parseRevisions(body['revisions']);
    final primaryCurrency = body['primaryCurrency'] as String? ?? 'USD';
    final supported =
        (body['supportedCurrencies'] as List<dynamic>? ?? const [])
            .map((e) => e as String)
            .toList();
    // Absent on an older server ⇒ assume supported (don't nag existing users).
    final primaryCurrencySupported =
        body['primaryCurrencySupported'] as bool? ?? true;
    // Absent on an older server, and absent by design when this device is
    // already current — both mean "keep what you have".
    final config = CategoryConfigPayload.tryFrom(body['categoryConfig']);
    // Both absent on an older server / with subscriptions disabled: subscription stays
    // null (block nothing) and hasLinkedAccounts defaults false.
    final subscription = SubscriptionSummary.tryFrom(body['subscription']);
    final hasLinkedAccounts = body['hasLinkedAccounts'] as bool? ?? false;
    // Absent on an older server ⇒ off, which is also the default for everyone.
    final reviewMode = ReviewMode.fromWire(body['reviewMode']);
    // Authoritative over the JWT's `name` claim, which is only as fresh as the
    // last sign-in or rename. Null (or blank) means the user hasn't given one —
    // also what an older server reports, which is why the caller falls back to the
    // token rather than treating null as "clear it".
    final rawName = (body['displayName'] as String?)?.trim();
    final displayName = (rawName == null || rawName.isEmpty) ? null : rawName;
    return (
      userId,
      names,
      revisions,
      primaryCurrency,
      supported,
      primaryCurrencySupported,
      config,
      subscription,
      hasLinkedAccounts,
      reviewMode,
      displayName,
      // Absent for password accounts and on an older server.
      body['avatarUrl'] as String?,
    );
  }

  /// PATCH /api/auth/me/name — sets the user's full name. Returns the name as the
  /// server stored it (trimmed, whitespace collapsed — show this, not what was
  /// typed) and a fresh session token carrying it, which the caller must save: the
  /// app reads identity from the token whenever `/auth/me` is unreachable, so
  /// without the new one a rename would revert offline.
  static Future<({String displayName, String token})> updateDisplayName(
    String name,
  ) async {
    final res = await _patch(
      Uri.parse('${AppConfig.baseUrl}/api/auth/me/name'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({'displayName': name}),
    );
    if (res.statusCode != 200) {
      throw ApiException.fromResponse(res, 'updateDisplayName');
    }
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    return (
      displayName: body['displayName'] as String,
      token: body['token'] as String,
    );
  }

  /// GET /api/auth/me/primary-currency/preview — what changing to [code] would do
  /// to the user's typed goal targets and budget limits, so they can confirm before
  /// anything moves. A pure read; nothing is written.
  static Future<CurrencyChangePreview> previewPrimaryCurrency(
    String code,
  ) async {
    final res = await _get(
      Uri.parse(
        '${AppConfig.baseUrl}/api/auth/me/primary-currency/preview?to=$code',
      ),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'previewPrimaryCurrency');
    return CurrencyChangePreview.fromJson(
      jsonDecode(res.body) as Map<String, dynamic>,
    );
  }

  /// PATCH /api/auth/me/primary-currency — changes the user's reporting currency.
  /// Returns the server-normalised code (uppercase).
  ///
  /// [convert] rewrites the user's goal targets and budget limits at today's rate;
  /// false keeps the digits and simply re-labels them. Historical rows (manual goal
  /// spends, amanah) are untouched either way.
  ///
  /// [expectedCurrentCurrency] is the currency the preview was computed against —
  /// the server rejects the change with 409 if another device moved it since, rather
  /// than applying that preview's rate to a base the user never saw.
  static Future<String> setPrimaryCurrency(
    String code, {
    bool convert = false,
    String? expectedCurrentCurrency,
  }) async {
    final res = await _patch(
      Uri.parse('${AppConfig.baseUrl}/api/auth/me/primary-currency'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({
        'primaryCurrency': code,
        'typedAmounts': convert ? 'CONVERT' : 'KEEP',
        if (expectedCurrentCurrency != null)
          'expectedCurrentCurrency': expectedCurrentCurrency,
      }),
    );
    if (res.statusCode == 409) throw CurrencyChangedElsewhereException();
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'setPrimaryCurrency');
    return (jsonDecode(res.body) as Map<String, dynamic>)['primaryCurrency']
        as String;
  }

  static Map<String, int> _parseRevisions(dynamic raw) {
    if (raw is! Map<String, dynamic>) return {};
    return raw.map((k, v) => MapEntry(k, v as int));
  }

  /// The user's effective category list (built-ins with any override
  /// applied, plus custom categories), its current version, and a
  /// DETAILED_CODE -> categoryId map. See CategoriesNotifier for how this
  /// feeds the versioned local cache.
  static Future<(int version, List<Category> categories)>
  fetchCategories() async {
    final res = await _get(
      Uri.parse('${AppConfig.baseUrl}/api/categories'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'fetchCategories failed');
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    final version = body['version'] as int;
    final categories = (body['categories'] as List)
        .map((e) => Category.fromJson(e as Map<String, dynamic>))
        .toList();
    return (version, categories);
  }

  /// [subcategoryIds] moves those subcategories into the new category in the
  /// same write — one request, one version bump, no window where an empty
  /// category exists.
  static Future<Category> createCategory({
    required String name,
    String? color,
    List<String> subcategoryIds = const [],
  }) async {
    final res = await _post(
      Uri.parse('${AppConfig.baseUrl}/api/categories'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({
        'name': name,
        'color': color,
        'subcategoryIds': subcategoryIds,
      }),
    );
    if (res.statusCode != 201) throw ApiException.fromResponse(res, 'createCategory failed');
    return Category.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  /// GET /api/subcategories — every shipped subcategory with its *effective*
  /// parent for this user. One fetch backs all three surfaces: the category
  /// detail list, the create-category picker, and the flat browse screen.
  static Future<(int version, List<Subcategory> subcategories)>
  fetchSubcategories() async {
    final res = await _get(
      Uri.parse('${AppConfig.baseUrl}/api/subcategories'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'fetchSubcategories failed');
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    return (
      body['version'] as int,
      _decodeSubcategories(body['subcategories']),
    );
  }

  /// PUT /api/subcategories/assignments — bulk re-parent.
  ///
  /// A null value in [assignments] clears that subcategory back to its shipped
  /// default. Bulk on purpose: re-homing several subcategories is one user
  /// action and should cost one request, not one per row.
  static Future<(int version, List<Subcategory> subcategories)>
  putSubcategoryAssignments(Map<String, String?> assignments) async {
    final res = await _put(
      Uri.parse('${AppConfig.baseUrl}/api/subcategories/assignments'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({
        'assignments': assignments.entries
            .map((e) => {'subcategoryId': e.key, 'categoryId': e.value})
            .toList(),
      }),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'putSubcategoryAssignments failed');
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    return (
      body['version'] as int,
      _decodeSubcategories(body['subcategories']),
    );
  }

  static List<Subcategory> _decodeSubcategories(dynamic raw) =>
      (raw as List? ?? const [])
          .map((e) => Subcategory.fromJson(e as Map<String, dynamic>))
          .toList();

  static Future<Category> updateCategory(
    String id, {
    String? name,
    String? color,
  }) async {
    final res = await _patch(
      Uri.parse('${AppConfig.baseUrl}/api/categories/$id'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({
        if (name != null) 'name': name,
        if (color != null) 'color': color,
      }),
    );
    if (res.statusCode != 200) throw ApiException.fromResponse(res, 'updateCategory failed');
    return Category.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  static Future<void> deleteCategory(String id) async {
    final res = await _delete(
      Uri.parse('${AppConfig.baseUrl}/api/categories/$id'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 204)
      throw ApiException.fromResponse(res, 'deleteCategory failed');
  }

  static Future<void> reorderCategories(List<String> orderedIds) async {
    final res = await _post(
      Uri.parse('${AppConfig.baseUrl}/api/categories/reorder'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({'ids': orderedIds}),
    );
    if (res.statusCode != 204)
      throw ApiException.fromResponse(res, 'reorderCategories failed');
  }

  // ── Tags ───────────────────────────────────────────────────────────────
  // Filter-only, never on the money path — see models/tag.dart.

  static Future<List<Tag>> fetchTags() async {
    final res = await _get(
      Uri.parse('${AppConfig.baseUrl}/api/tags'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200) throw ApiException.fromResponse(res, 'fetchTags failed');
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    return (body['tags'] as List)
        .map((e) => Tag.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  static Future<Tag> createTag({required String name, String? color}) async {
    final res = await _post(
      Uri.parse('${AppConfig.baseUrl}/api/tags'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({'name': name, if (color != null) 'color': color}),
    );
    if (res.statusCode != 201)
      throw ApiException.fromResponse(res, 'createTag failed');
    return Tag.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  static Future<Tag> updateTag(String id, {String? name, String? color}) async {
    final res = await _patch(
      Uri.parse('${AppConfig.baseUrl}/api/tags/$id'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({
        if (name != null) 'name': name,
        if (color != null) 'color': color,
      }),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'updateTag failed');
    return Tag.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  static Future<void> deleteTag(String id) async {
    final res = await _delete(
      Uri.parse('${AppConfig.baseUrl}/api/tags/$id'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 204) throw ApiException.fromResponse(res, 'deleteTag failed');
  }

  /// A full replace of the transaction's **manual** tags — the client holds the
  /// whole chip row, so sending the end state is one request that cannot drift
  /// from what the user is looking at. Rule-applied tags are untouched.
  static Future<List<String>> setTransactionTags(
    String externalId,
    List<String> tagIds,
  ) async {
    final res = await _put(
      Uri.parse('${AppConfig.baseUrl}/api/transactions/$externalId/tags'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({'tagIds': tagIds}),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'setTransactionTags failed');
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    return (body['tagIds'] as List).cast<String>();
  }

  static Future<List<Rule>> fetchRules() async {
    final res = await _get(
      Uri.parse('${AppConfig.baseUrl}/api/rules'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200) throw ApiException.fromResponse(res, 'fetchRules failed');
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    return (body['rules'] as List)
        .map((e) => Rule.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  static Future<Rule> createRule({
    required String name,
    required RuleCondition condition,
    required RuleActions actions,
    bool enabled = true,

    /// true → re-resolve the user's whole history (async); false → only
    /// categorize matching transactions from here on.
    bool reapplyAll = false,
  }) async {
    final res = await _post(
      Uri.parse('${AppConfig.baseUrl}/api/rules'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({
        'name': name,
        'condition': condition.toJson(),
        'actions': actions.toJson(),
        'enabled': enabled,
        'reapply': reapplyAll ? 'ALL_HISTORY' : 'UPCOMING_ONLY',
      }),
    );
    if (res.statusCode != 201)
      throw ApiException.fromResponse(res, 'createRule failed');
    return Rule.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  static Future<Rule> updateRule(
    String id, {
    String? name,
    RuleCondition? condition,
    RuleActions? actions,
    bool? enabled,
    bool reapplyAll = false,
  }) async {
    final res = await _patch(
      Uri.parse('${AppConfig.baseUrl}/api/rules/$id'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({
        if (name != null) 'name': name,
        if (condition != null) 'condition': condition.toJson(),
        if (actions != null) 'actions': actions.toJson(),
        if (enabled != null) 'enabled': enabled,
        'reapply': reapplyAll ? 'ALL_HISTORY' : 'UPCOMING_ONLY',
      }),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'updateRule failed');
    return Rule.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  static Future<void> deleteRule(String id) async {
    final res = await _delete(
      Uri.parse('${AppConfig.baseUrl}/api/rules/$id'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 204) throw ApiException.fromResponse(res, 'deleteRule failed');
  }

  static Future<void> reorderRules(List<String> orderedIds) async {
    final res = await _post(
      Uri.parse('${AppConfig.baseUrl}/api/rules/reorder'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({'ids': orderedIds}),
    );
    if (res.statusCode != 204)
      throw ApiException.fromResponse(res, 'reorderRules failed');
  }

  /// Manually files one transaction ("applyTo: one"). The category and the
  /// subcategory are separate choices: each is sent only when given and neither
  /// moves the other. [resetSubcategory] hands the subcategory back to what the
  /// bank (or a rule) says. Returns where it now is.
  static Future<FilingResult> setTransactionCategory(
    String externalId, {
    String? categoryId,
    String? subcategoryId,
    bool resetSubcategory = false,
  }) async {
    final res = await _patch(
      Uri.parse(
        '${AppConfig.baseUrl}/api/finances/transactions/$externalId/category',
      ),
      headers: await _authHeaders(json: true),
      body: jsonEncode({
        if (categoryId != null) 'categoryId': categoryId,
        if (subcategoryId != null) 'subcategoryId': subcategoryId,
        if (resetSubcategory) 'resetSubcategory': true,
      }),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'setTransactionCategory failed');
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    return FilingResult(
      categoryId: body['categoryId'] as String,
      subcategoryId: body['subcategoryId'] as String?,
      subcategoryManual: body['subcategoryManual'] as bool? ?? false,
    );
  }

  /// Polled by categorizationStatusProvider while a re-apply job may be running.
  static Future<CategorizationStatus> fetchCategorizationStatus() async {
    final res = await _get(
      Uri.parse('${AppConfig.baseUrl}/api/categorization/status'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'fetchCategorizationStatus failed');
    return CategorizationStatus.fromJson(
      jsonDecode(res.body) as Map<String, dynamic>,
    );
  }

  /// What deleting the account would erase, and whether a subscription would
  /// go on billing (a store one only the store can cancel).
  static Future<DeletionPreview> fetchDeletionPreview() async {
    final res = await _get(
      Uri.parse('${AppConfig.baseUrl}/api/auth/account/deletion-preview'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200) {
      throw ApiException.fromResponse(res, 'fetchDeletionPreview failed');
    }
    return DeletionPreview.fromJson(
      jsonDecode(res.body) as Map<String, dynamic>,
    );
  }

  /// Deletes the account. [reasons] and [comment] are the optional "why",
  /// kept by the server without anything that ties them to the person.
  static Future<void> deleteAccount({
    Set<DeletionReason> reasons = const {},
    String? comment,
  }) async {
    final res = await _delete(
      Uri.parse('${AppConfig.baseUrl}/api/auth/account'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({
        'reasons': [for (final r in reasons) r.wire],
        if (comment != null && comment.trim().isNotEmpty)
          'comment': comment.trim(),
      }),
    );
    if (res.statusCode != 204) throw ApiException.fromResponse(res, 'deleteAccount failed');
  }

  // ── Finance ────────────────────────────────────────────────────────────────

  static Future<String> createLinkToken() async {
    final res = await _post(
      Uri.parse('${AppConfig.baseUrl}/api/finances/create-link-token'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({'clientName': 'Nafia App'}),
    );
    _throwIfLinkLimitReached(res);
    if (res.statusCode != 200) throw ApiException.fromResponse(res, 'createLinkToken failed');
    return (jsonDecode(res.body) as Map<String, dynamic>)['linkToken']
        as String;
  }

  static Future<String> exchangePublicToken(String publicToken) async {
    final res = await _post(
      Uri.parse('${AppConfig.baseUrl}/api/finances/exchange-public-token'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({'publicToken': publicToken}),
    );
    _throwIfLinkLimitReached(res);
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'exchangePublicToken failed');
    return (jsonDecode(res.body) as Map<String, dynamic>)['externalId']
        as String;
  }

  /// Update-mode Link (Phase 6) — repairs a NEEDS_ATTENTION connection in place rather than
  /// disconnecting and relinking from scratch, which would create a brand-new Plaid Item
  /// and lose the old one's sync cursor and account ids. Deliberately never subject to the
  /// link-limit 409: this repairs an Item that's already linked and billed.
  static Future<String> createUpdateLinkToken(
    String connectionExternalId,
  ) async {
    final res = await _post(
      Uri.parse(
        '${AppConfig.baseUrl}/api/finances/connections/$connectionExternalId/update-link-token',
      ),
      headers: await _authHeaders(json: true),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'createUpdateLinkToken failed');
    return (jsonDecode(res.body) as Map<String, dynamic>)['linkToken']
        as String;
  }

  /// Confirms update-mode Link completed successfully — the access token itself never
  /// changes in update mode, so there is no public token to exchange; this just clears the
  /// connection's error status server-side and kicks off an immediate sync.
  static Future<void> confirmUpdateLink(String connectionExternalId) async {
    final res = await _post(
      Uri.parse(
        '${AppConfig.baseUrl}/api/finances/connections/$connectionExternalId/confirm-update',
      ),
      headers: await _authHeaders(json: true),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'confirmUpdateLink failed');
  }

  /// Free (no Item, no bill) duplicate check on Plaid Link's `onSuccess` metadata, called
  /// before [exchangePublicToken] — mirrors `FinanceService.precheckLink`. [accounts] is
  /// `LinkSuccessMetadata.accounts` reduced to `(mask, type, subtype)`; deliberately never
  /// `name` (Plaid's own duplicate-items guidance: users rename accounts, so name-matching
  /// produces false negatives without adding real precision over mask/type/subtype).
  static Future<LinkPrecheckResult> linkPrecheck({
    String? institutionId,
    required List<Map<String, String?>> accounts,
  }) async {
    final res = await _post(
      Uri.parse('${AppConfig.baseUrl}/api/finances/link-precheck'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({'institutionId': institutionId, 'accounts': accounts}),
    );
    if (res.statusCode != 200) throw ApiException.fromResponse(res, 'linkPrecheck failed');
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    return LinkPrecheckResult(
      status: body['status'] as String,
      duplicateCount: body['duplicateCount'] as int,
      totalCount: body['totalCount'] as int,
    );
  }

  /// Update mode with Account Select (Plaid's "add an account without a new Item") — the
  /// same access token, a fresh Link session that lets the user pick additional accounts
  /// at a bank they've already connected, so a second checking account never becomes a
  /// second billed Item. Deliberately never subject to the link-limit 409, same rationale
  /// as [createUpdateLinkToken].
  static Future<String> createAddAccountLinkToken(
    String connectionExternalId,
  ) async {
    final res = await _post(
      Uri.parse(
        '${AppConfig.baseUrl}/api/finances/connections/$connectionExternalId/add-account-link-token',
      ),
      headers: await _authHeaders(json: true),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'createAddAccountLinkToken failed');
    return (jsonDecode(res.body) as Map<String, dynamic>)['linkToken']
        as String;
  }

  /// Confirms an add-account Link session completed — like [confirmUpdateLink], no public
  /// token to exchange; refetches the connection's accounts and kicks off a sync for
  /// whatever the user just added.
  static Future<void> confirmAddAccountLink(String connectionExternalId) async {
    final res = await _post(
      Uri.parse(
        '${AppConfig.baseUrl}/api/finances/connections/$connectionExternalId/confirm-add-account',
      ),
      headers: await _authHeaders(json: true),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'confirmAddAccountLink failed');
  }

  static Future<List<LinkedItemDto>> fetchLinkedItems() async {
    final res = await _get(
      Uri.parse('${AppConfig.baseUrl}/api/finances/accounts'),
      headers: await _authHeaders(),
    );
    if (res.statusCode == 404) return [];
    if (res.statusCode != 200) throw ApiException.fromResponse(res, 'fetchLinkedItems failed');
    return (jsonDecode(res.body) as List<dynamic>)
        .map((e) => LinkedItemDto.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  /// `GET /finances/sync-status` — whether bank data is still arriving, and a revision that
  /// moves when a sync run has committed new data. One indexed read server-side, so it is the
  /// thing to poll; `/accounts` and `/connections` compute balances and net worth and are not.
  static Future<SyncStatus> fetchSyncStatus() async {
    final res = await _get(
      Uri.parse('${AppConfig.baseUrl}/api/finances/sync-status'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200) throw ApiException.fromResponse(res, 'fetchSyncStatus failed');
    return SyncStatus.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  /// `POST /finances/sync` — asks the server to sync every connection that is not already
  /// syncing. The "Retry" behind a failed sync.
  static Future<void> requestSync() async {
    final res = await _post(
      Uri.parse('${AppConfig.baseUrl}/api/finances/sync'),
      headers: await _authHeaders(json: true),
    );
    if (res.statusCode != 200 && res.statusCode != 202) {
      throw ApiException.fromResponse(res, 'requestSync failed');
    }
  }

  /// `GET /finances/connections` — the redesigned Accounts screen's single fetch
  /// (net worth + every connection's accounts, live or disconnected).
  static Future<ConnectionsSummary> fetchConnections() async {
    final res = await _get(
      Uri.parse('${AppConfig.baseUrl}/api/finances/connections'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200) throw ApiException.fromResponse(res, 'fetchConnections failed');
    return ConnectionsSummary.fromJson(
      jsonDecode(res.body) as Map<String, dynamic>,
    );
  }

  /// `GET /finances/net-worth/history` — the redesigned Accounts screen's chart.
  static Future<NetWorthHistory> fetchNetWorthHistory(
    NetWorthRange range,
  ) async {
    final res = await _get(
      Uri.parse(
        '${AppConfig.baseUrl}/api/finances/net-worth/history',
      ).replace(queryParameters: {'range': range.wire}),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'fetchNetWorthHistory failed');
    return NetWorthHistory.fromJson(
      jsonDecode(res.body) as Map<String, dynamic>,
    );
  }

  /// Disconnects a bank — removes the Plaid Item (stops its billing) and, when
  /// [purgeHistory] is true, also queues a background delete of everything
  /// derived from it. Returns whether a purge was actually queued.
  static Future<bool> disconnectConnection(
    String externalId, {
    bool purgeHistory = false,
  }) async {
    final uri = Uri.parse(
      '${AppConfig.baseUrl}/api/finances/connections/$externalId',
    ).replace(queryParameters: purgeHistory ? {'purgeHistory': 'true'} : null);
    final res = await _delete(uri, headers: await _authHeaders());
    if (res.statusCode != 202)
      throw ApiException.fromResponse(res, 'disconnectConnection failed');
    return (jsonDecode(res.body) as Map<String, dynamic>)['purgeQueued']
            as bool? ??
        false;
  }

  /// Hides a single account within a still-connected institution (Phase 4) —
  /// distinct from [disconnectConnection], which disconnects the whole
  /// institution. `purgeHistory` also queues a background delete of just that
  /// account's data. Returns whether a purge was actually queued.
  static Future<bool> hideAccount(
    String accountExternalId, {
    bool purgeHistory = false,
  }) async {
    final uri = Uri.parse(
      '${AppConfig.baseUrl}/api/finances/accounts/$accountExternalId',
    ).replace(queryParameters: purgeHistory ? {'purgeHistory': 'true'} : null);
    final res = await _delete(uri, headers: await _authHeaders());
    if (res.statusCode != 202) throw ApiException.fromResponse(res, 'hideAccount failed');
    return (jsonDecode(res.body) as Map<String, dynamic>)['purgeQueued']
            as bool? ??
        false;
  }

  /// Gives an account the user's own name; a blank [name] puts the bank's back.
  /// Returns the name now shown.
  static Future<String> renameAccount(
    String accountExternalId,
    String name,
  ) async {
    final res = await _patch(
      Uri.parse(
        '${AppConfig.baseUrl}/api/finances/accounts/${Uri.encodeComponent(accountExternalId)}',
      ),
      headers: await _authHeaders(json: true),
      body: jsonEncode({'name': name.trim().isEmpty ? null : name.trim()}),
    );
    if (res.statusCode != 200) throw ApiException.fromResponse(res, 'renameAccount');
    return (jsonDecode(res.body) as Map<String, dynamic>)['name'] as String;
  }

  static Future<TransactionsDto?> fetchTransactions({
    int page = 0,
    int pageSize = kTransactionPageSize,
    TransactionFilter? filter,

    /// Off by default — the batched tag query this triggers server-side
    /// (`FinanceService.getTransactions`'s own `includeTags`) is real,
    /// avoidable backend work that only the Wallet transactions tab actually
    /// renders; every other caller of this method (e.g. category detail)
    /// should leave it off.
    bool includeTags = false,
  }) async {
    final f = filter ?? const TransactionFilter();
    final params = <String, String>{
      'page': '$page',
      'pageSize': '$pageSize',
      if (f.search?.isNotEmpty == true) 'q': f.search!,
      if (f.category != null) 'category': f.category!,
      if (f.type != null) 'type': f.type!,
      if (f.sortBy != 'newest') 'sortBy': f.sortBy,
      if (f.month != null) 'month': '${f.month}',
      if (f.year != null) 'year': '${f.year}',
      if (f.sinceMonth != null) 'since_month': '${f.sinceMonth}',
      if (f.sinceYear != null) 'since_year': '${f.sinceYear}',
      if (f.accountId != null) 'accountId': f.accountId!,
      if (f.tagIds.isNotEmpty) 'tagIds': f.tagIds.join(','),
      if (f.status != null) 'status': f.status!,
      if (f.seen != null) 'seen': f.seen!,
      if (f.sadaqah != null) 'sadaqah': f.sadaqah!,
      if (f.note != null) 'note': f.note!,
      if (includeTags) 'includeTags': 'true',
    };
    final uri = Uri.parse(
      '${AppConfig.baseUrl}/api/finances/transactions',
    ).replace(queryParameters: params);
    final res = await _get(uri, headers: await _authHeaders());
    if (res.statusCode == 404) return null;
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'fetchTransactions failed');
    return TransactionsDto.fromJson(
      jsonDecode(res.body) as Map<String, dynamic>,
    );
  }

  /// The SVG a row draws when it has no merchant logo, read straight from the
  /// public `assets` bucket (`<assets>/categories/{subcategoryId}.svg`), not
  /// through the API: it is the same file for everyone and needs no session.
  /// Null when no icon is published for that id (404), which is an answer, not
  /// a failure; anything else throws so the caller can tell "there is no icon"
  /// from "I couldn't reach one".
  ///
  /// [version] is the icon-set version the file belongs to — the number
  /// `revisions.icons` reports, written onto the object when the assets repo
  /// synced it and returned by the store as `x-amz-meta-icon-set-version`. Null when a
  /// proxy stripped it — the cache then trusts the version it already holds.
  static Future<({String svg, int? version})?> fetchCategoryIcon(
    String subcategoryId,
  ) async {
    // Plain `http.get`: nothing here is the user's, so no token goes with it
    // and a 401 elsewhere is not this request's business.
    final res = await http.get(
      Uri.parse(
        '${AppConfig.assetsBaseUrl}/categories/'
        '${Uri.encodeComponent(subcategoryId)}.svg',
      ),
    );
    if (res.statusCode == 404) return null;
    if (res.statusCode != 200) {
      throw ApiException.fromResponse(res, 'fetchCategoryIcon failed');
    }
    return (
      // Decoded as bytes: `res.body` would read an `image/*` body as Latin-1.
      svg: utf8.decode(res.bodyBytes),
      version: int.tryParse(res.headers['x-amz-meta-icon-set-version'] ?? ''),
    );
  }

  static Future<Transaction> fetchTransaction(
    String externalId, {
    bool markSeen = true,
  }) async {
    final encoded = Uri.encodeComponent(externalId);
    final uri = Uri.parse(
      '${AppConfig.baseUrl}/api/finances/transactions/$encoded',
    );
    final res = await _get(
      // Omitted rather than always sent as `true`: the server defaults to
      // marking seen, and this only needs to say something when opting out
      // (see FinanceService.getTransactionDetail).
      markSeen ? uri : uri.replace(queryParameters: {'markSeen': 'false'}),
      headers: await _authHeaders(),
    );
    if (res.statusCode == 404) throw const ApiException('Transaction not found', statusCode: 404);
    if (res.statusCode != 200) throw ApiException.fromResponse(res, 'fetchTransaction failed');
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    final accountName = body['accountName'] as String? ?? '';
    return Transaction.fromJson(
      body,
    ).withAccount(account: accountName, itemId: '');
  }

  /// Says what a transaction is — normal, a transfer between the user's own
  /// accounts, a refund of an earlier purchase, a split, or ignored (left out
  /// of income and spending) — paired with
  /// [counterpartExternalId] when given (a transfer's other half, or the
  /// purchase a refund gives back). A split names either [splitShare] (what the
  /// person's share was) or [splitPaymentIds] (the credits that paid back the
  /// rest) — exactly one. A person's answer is final: no later sync
  /// re-classifies it. The server refreshes every figure the change moved
  /// before answering, and answers with the transaction's full detail (its
  /// counterpart included) and, in [KindChange.related], every *other* row the
  /// change moved — the other half a transfer was let go of, the purchase a
  /// refund now points at or no longer does, the payments a split connected or
  /// let go of — each as it now stands. Throws on failure.
  static Future<KindChange> setTransactionKind(
    String externalId,
    TransactionKind kind, {
    String? counterpartExternalId,
    double? splitShare,
    List<String>? splitPaymentIds,
  }) async {
    final encoded = Uri.encodeComponent(externalId);
    final res = await _put(
      Uri.parse('${AppConfig.baseUrl}/api/finances/transactions/$encoded/kind'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({
        'kind': kind.wire,
        if (counterpartExternalId != null)
          'counterpartExternalId': counterpartExternalId,
        if (splitShare != null) 'shareAmount': splitShare,
        if (splitPaymentIds != null && splitPaymentIds.isNotEmpty)
          'paymentExternalIds': splitPaymentIds,
      }),
    );
    if (res.statusCode != 200) {
      throw ApiException.fromResponse(res, 'setTransactionKind');
    }
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    Transaction parse(Map<String, dynamic> row) => Transaction.fromJson(
      row,
    ).withAccount(account: row['accountName'] as String? ?? '', itemId: '');
    return KindChange(parse(body), [
      for (final r in body['related'] as List<dynamic>? ?? const [])
        parse(r as Map<String, dynamic>),
    ]);
  }

  /// What [externalId] could be paired with if it were [kind], most likely
  /// first — equal-and-opposite rows on the user's other accounts for a
  /// transfer, earlier purchases (the same merchant first) for a refund, and
  /// for a split purchase the credits that may have paid part of it back
  /// (peer payments and even shares first). For a split, [query] (words and/or
  /// an amount, `25` finds 25.00–25.99) and [widen] reach further than the
  /// default window around the purchase. List-row shape. Throws on failure.
  static Future<List<Transaction>> fetchKindCandidates(
    String externalId,
    TransactionKind kind, {
    String? query,
    bool widen = false,
  }) async {
    final encoded = Uri.encodeComponent(externalId);
    final res = await _get(
      Uri.parse(
        '${AppConfig.baseUrl}/api/finances/transactions/$encoded/kind-candidates',
      ).replace(
        queryParameters: {
          'kind': kind.wire,
          if (query != null && query.trim().isNotEmpty) 'q': query.trim(),
          if (widen) 'widen': 'true',
        },
      ),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200) {
      throw ApiException.fromResponse(res, 'fetchKindCandidates');
    }
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    // Purchase id → how much has already come back for it, so a further partial
    // refund can be picked knowing what is left. Attached like the list's.
    final refunded = (body['refunded'] as Map<String, dynamic>? ?? const {})
        .map((k, v) => MapEntry(k, (v as num).toDouble()));
    return (body['candidates'] as List<dynamic>? ?? const [])
        .map((e) => Transaction.fromJson(e as Map<String, dynamic>))
        .map(
          (t) => refunded[t.id] == null ? t : t.withRefunded(refunded[t.id]!),
        )
        .toList();
  }

  // ── Transaction review ──────────────────────────────────────────────────

  /// One page of the review queue, newest first. [cursor] is the previous
  /// page's `nextCursor`. The server answers with an empty page when review is
  /// off, so a caller never has to check the mode first.
  static Future<ReviewQueuePage> fetchReviewQueue({
    int? cursor,
    int limit = kReviewPageSize,
  }) async {
    final uri = Uri.parse('${AppConfig.baseUrl}/api/review/queue').replace(
      queryParameters: {
        'limit': '$limit',
        if (cursor != null) 'cursor': '$cursor',
      },
    );
    final res = await _get(uri, headers: await _authHeaders());
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'fetchReviewQueue');
    return ReviewQueuePage.fromJson(
      jsonDecode(res.body) as Map<String, dynamic>,
    );
  }

  /// Marks transactions seen (or back to unseen, which puts them in the review
  /// queue again). Returns how many are still waiting. Throws on failure.
  static Future<int> setTransactionsSeen(
    List<String> externalIds, {
    required bool seen,
  }) async {
    final res = await _post(
      Uri.parse('${AppConfig.baseUrl}/api/review/seen'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({'externalIds': externalIds, 'seen': seen}),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'setTransactionsSeen');
    return ((jsonDecode(res.body) as Map<String, dynamic>)['remaining'] as num?)
            ?.toInt() ??
        0;
  }

  /// Marks every currently-waiting transaction seen in one call — the deck's
  /// "acknowledge all" action. Distinct from [setReviewMode]: the mode itself
  /// is untouched, so future syncs keep queuing for review; this only clears
  /// what has already piled up. Returns the new `remaining` count (always 0
  /// on success). Throws on failure.
  static Future<int> acknowledgeAllReview() async {
    final res = await _post(
      Uri.parse('${AppConfig.baseUrl}/api/review/acknowledge-all'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'acknowledgeAllReview');
    return ((jsonDecode(res.body) as Map<String, dynamic>)['remaining'] as num?)
            ?.toInt() ??
        0;
  }

  /// Sets what the user reviews. Turning it on (from off) marks everything
  /// already synced as seen server-side — the deck starts from now.
  static Future<ReviewMode> setReviewMode(ReviewMode mode) async {
    final res = await _put(
      Uri.parse('${AppConfig.baseUrl}/api/review/settings'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({'mode': mode.wire}),
    );
    if (res.statusCode != 200) throw ApiException.fromResponse(res, 'setReviewMode');
    return ReviewMode.fromWire(
      (jsonDecode(res.body) as Map<String, dynamic>)['mode'],
    );
  }

  /// Links (or unlinks, when [goalId] is null) a transaction to a goal. Throws on failure.
  static Future<void> setTransactionGoalLink(
    String externalId,
    String? goalId,
  ) async {
    final encoded = Uri.encodeComponent(externalId);
    final res = await _patch(
      Uri.parse('${AppConfig.baseUrl}/api/finances/transactions/$encoded/goal'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({'goalId': goalId}),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'setTransactionGoalLink');
  }

  /// Sets (or clears, when [note] is null/blank) a transaction's note. Throws on failure.
  static Future<void> setTransactionNote(
    String externalId,
    String? note,
  ) async {
    final encoded = Uri.encodeComponent(externalId);
    final res = await _patch(
      Uri.parse(
        '${AppConfig.baseUrl}/api/finances/transactions/$encoded/notes',
      ),
      headers: await _authHeaders(json: true),
      body: jsonEncode({'note': note}),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'setTransactionNote');
  }

  // ── Spending ───────────────────────────────────────────────────────────────

  /// [tagIds] scopes every figure to transactions carrying **any** of those
  /// tags (see [InsightsTagScope]). Empty omits the parameter entirely rather
  /// than sending a blank one — an unscoped read is the server's pre-aggregated
  /// path, and it should stay a cache-identical request.
  static Future<SpendingBreakdown> fetchSpendingBreakdown({
    required int year,
    required int month,
    List<String> tagIds = const [],
  }) async {
    final uri = Uri.parse('${AppConfig.baseUrl}/api/insights/spending').replace(
      queryParameters: {
        'year': '$year',
        'month': '$month',
        if (tagIds.isNotEmpty) 'tags': tagIds.join(','),
      },
    );
    final res = await _get(uri, headers: await _authHeaders());
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'fetchSpendingBreakdown failed');
    return SpendingBreakdown.fromJson(
      jsonDecode(res.body) as Map<String, dynamic>,
    );
  }

  /// Dense multi-month per-category spend series ending at ([year], [month]).
  /// Backs the budgets screen's row trend sparkline and amount suggestions.
  static Future<SpendingSeries> fetchSpendingSeries({
    required int year,
    required int month,
    int months = 6,
    String? categoryId,
  }) async {
    final params = {
      'year': '$year',
      'month': '$month',
      'months': '$months',
      if (categoryId != null) 'categoryId': categoryId,
    };
    final uri = Uri.parse(
      '${AppConfig.baseUrl}/api/insights/spending/series',
    ).replace(queryParameters: params);
    final res = await _get(uri, headers: await _authHeaders());
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'Failed to fetch spending series');
    return SpendingSeries.fromJson(
      jsonDecode(res.body) as Map<String, dynamic>,
    );
  }

  /// Per-day spend for one month. Backs the budgets screen's burn-up chart.
  static Future<DailySpending> fetchDailySpending({
    required int year,
    required int month,
    String? categoryId,
  }) async {
    final params = {
      'year': '$year',
      'month': '$month',
      if (categoryId != null) 'categoryId': categoryId,
    };
    final uri = Uri.parse(
      '${AppConfig.baseUrl}/api/insights/spending/daily',
    ).replace(queryParameters: params);
    final res = await _get(uri, headers: await _authHeaders());
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'Failed to fetch daily spending');
    return DailySpending.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  // ── Reports ────────────────────────────────────────────────────────────────

  /// [tagIds] scopes to transactions carrying **any** of those tags (same
  /// ANY semantics as [fetchSpendingBreakdown]'s `tagIds`) — empty omits the
  /// parameter entirely, [limit] omits when null (server defaults to 12).
  static Future<ReportBreakdown> fetchReportBreakdown({
    required DateRange range,
    ReportFlowType flow = ReportFlowType.expense,
    ReportGroupBy groupBy = ReportGroupBy.category,
    List<String> tagIds = const [],
    int? limit,
  }) async {
    final uri = Uri.parse('${AppConfig.baseUrl}/api/reports/breakdown').replace(
      queryParameters: {
        'from': range.fromParam,
        'to': range.toParam,
        'flow': flow.value,
        'groupBy': groupBy.value,
        if (tagIds.isNotEmpty) 'tags': tagIds.join(','),
        if (limit != null) 'limit': '$limit',
      },
    );
    final res = await _get(uri, headers: await _authHeaders());
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'Failed to fetch report breakdown');
    return ReportBreakdown.fromJson(
      jsonDecode(res.body) as Map<String, dynamic>,
    );
  }

  /// Backs the Summary under the Reports pie. [bucketId] is a slice id from
  /// [fetchReportBreakdown] (a category id, a merchant key, or `other`); null
  /// summarizes the whole flow. Same `flow`/`groupBy`/`tagIds` as the breakdown it
  /// sits under, so "Other" names the same tail in both. [subcategoryId] (a piece id from
  /// [fetchReportSubcategories]) narrows further, to that piece of the slice — it needs
  /// [bucketId] and a category pie.
  static Future<ReportSummary> fetchReportSummary({
    required DateRange range,
    ReportFlowType flow = ReportFlowType.expense,
    ReportGroupBy groupBy = ReportGroupBy.category,
    List<String> tagIds = const [],
    String? bucketId,
    String? subcategoryId,
  }) async {
    final uri = Uri.parse('${AppConfig.baseUrl}/api/reports/summary').replace(
      queryParameters: {
        'from': range.fromParam,
        'to': range.toParam,
        'flow': flow.value,
        'groupBy': groupBy.value,
        if (tagIds.isNotEmpty) 'tags': tagIds.join(','),
        'bucketId': ?bucketId,
        'subcategoryId': ?subcategoryId,
      },
    );
    final res = await _get(uri, headers: await _authHeaders());
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'Failed to fetch report summary');
    return ReportSummary.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  /// One page of the transactions [fetchReportSummary] counts for the same arguments — the whole
  /// flow, the slice [bucketId] or its subcategory piece [subcategoryId] — newest first. Pass the
  /// same `groupBy` as the pie, and a `limit` only where the pie itself sent one, so `other` names
  /// the same tail. The page's `total` is the Summary's own transaction count.
  static Future<ReportTransactionsPage> fetchReportTransactions({
    required DateRange range,
    ReportFlowType flow = ReportFlowType.expense,
    ReportGroupBy groupBy = ReportGroupBy.category,
    List<String> tagIds = const [],
    String? bucketId,
    String? subcategoryId,
    int page = 0,
    int pageSize = 10,
  }) async {
    final uri = Uri.parse('${AppConfig.baseUrl}/api/reports/transactions')
        .replace(
          queryParameters: {
            'from': range.fromParam,
            'to': range.toParam,
            'flow': flow.value,
            'groupBy': groupBy.value,
            if (tagIds.isNotEmpty) 'tags': tagIds.join(','),
            'bucketId': ?bucketId,
            'subcategoryId': ?subcategoryId,
            'page': '$page',
            'pageSize': '$pageSize',
          },
        );
    final res = await _get(uri, headers: await _authHeaders());
    if (res.statusCode != 200) {
      throw ApiException.fromResponse(res, 'Failed to fetch report transactions');
    }
    return ReportTransactionsPage.fromJson(
      jsonDecode(res.body) as Map<String, dynamic>,
    );
  }

  /// What one slice of the *category* pie breaks into, by subcategory — the pieces drawn
  /// inside the selected slice and the list under the Summary. [bucketId] is a slice id from
  /// [fetchReportBreakdown] (a category id, or `other`). Same response shape as the
  /// breakdown, but each bucket's `percentage` is its share of the *slice*, not of the flow.
  /// Category-only, so there is no `groupBy`: a merchant has no subcategory. Pass the same [limit]
  /// as the breakdown/flow the slice came from, so `other` names the same tail (the pies use the
  /// server default and send none; the fullscreen Cash Flow diagram's flow is fetched with a higher
  /// one).
  static Future<ReportBreakdown> fetchReportSubcategories({
    required DateRange range,
    required String bucketId,
    ReportFlowType flow = ReportFlowType.expense,
    List<String> tagIds = const [],
    int? limit,
  }) async {
    final uri = Uri.parse('${AppConfig.baseUrl}/api/reports/subcategories')
        .replace(
          queryParameters: {
            'from': range.fromParam,
            'to': range.toParam,
            'flow': flow.value,
            'bucketId': bucketId,
            if (tagIds.isNotEmpty) 'tags': tagIds.join(','),
            'limit': ?limit?.toString(),
          },
        );
    final res = await _get(uri, headers: await _authHeaders());
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'Failed to fetch report subcategories');
    return ReportBreakdown.fromJson(
      jsonDecode(res.body) as Map<String, dynamic>,
    );
  }

  /// Backs the Sankey cash-flow chart: income -> hub -> expense category.
  static Future<ReportFlowResult> fetchReportFlow({
    required DateRange range,
    List<String> tagIds = const [],
    int? limit,
  }) async {
    final uri = Uri.parse('${AppConfig.baseUrl}/api/reports/flow').replace(
      queryParameters: {
        'from': range.fromParam,
        'to': range.toParam,
        if (tagIds.isNotEmpty) 'tags': tagIds.join(','),
        if (limit != null) 'limit': '$limit',
      },
    );
    final res = await _get(uri, headers: await _authHeaders());
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'Failed to fetch report flow');
    return ReportFlowResult.fromJson(
      jsonDecode(res.body) as Map<String, dynamic>,
    );
  }

  // ── Budgets ────────────────────────────────────────────────────────────────

  static Future<BudgetOverview> fetchBudgets({int? year, int? month}) async {
    final now = DateTime.now();
    final params = {
      'year': '${year ?? now.year}',
      'month': '${month ?? now.month}',
    };
    final uri = Uri.parse(
      '${AppConfig.baseUrl}/api/budgets',
    ).replace(queryParameters: params);
    final res = await _get(uri, headers: await _authHeaders());
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'Failed to fetch budgets');
    return BudgetOverview.fromJson(
      jsonDecode(res.body) as Map<String, dynamic>,
    );
  }

  /// Totals cover every budget; the [BudgetOverview.budgets] list is bounded
  /// to the top [limit] budgets by percent of monthly limit spent.
  static Future<BudgetOverview> fetchTopBudgets({
    int? year,
    int? month,
    int limit = 5,
  }) async {
    final now = DateTime.now();
    final params = {
      'year': '${year ?? now.year}',
      'month': '${month ?? now.month}',
      'limit': '$limit',
    };
    final uri = Uri.parse(
      '${AppConfig.baseUrl}/api/budgets/top',
    ).replace(queryParameters: params);
    final res = await _get(uri, headers: await _authHeaders());
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'Failed to fetch top budgets');
    return BudgetOverview.fromJson(
      jsonDecode(res.body) as Map<String, dynamic>,
    );
  }

  static Future<BudgetWithSpending> createBudget(
    String categoryId,
    double monthlyLimit,
    int year,
    int month, {
    String? subcategoryId,
  }) async {
    final res = await _post(
      Uri.parse('${AppConfig.baseUrl}/api/budgets'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({
        'categoryId': categoryId,
        if (subcategoryId != null) 'subcategoryId': subcategoryId,
        'monthlyLimit': monthlyLimit,
        'year': year,
        'month': month,
      }),
    );
    if (res.statusCode != 201)
      throw ApiException.fromResponse(res, 'Failed to create budget');
    return BudgetWithSpending.fromJson(
      jsonDecode(res.body) as Map<String, dynamic>,
    );
  }

  static Future<BudgetWithSpending> updateSubcategoryBudget(
    String subcategoryId,
    double monthlyLimit, {
    required int year,
    required int month,
  }) async {
    final res = await _patch(
      Uri.parse('${AppConfig.baseUrl}/api/budgets/subcategories/$subcategoryId'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({
        'monthlyLimit': monthlyLimit,
        'year': year,
        'month': month,
      }),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'Failed to update budget');
    return BudgetWithSpending.fromJson(
      jsonDecode(res.body) as Map<String, dynamic>,
    );
  }

  static Future<void> deleteSubcategoryBudget(
    String subcategoryId, {
    required int year,
    required int month,
  }) async {
    final uri = Uri.parse(
      '${AppConfig.baseUrl}/api/budgets/subcategories/$subcategoryId',
    ).replace(queryParameters: {'year': '$year', 'month': '$month'});
    final res = await _delete(uri, headers: await _authHeaders());
    if (res.statusCode != 204)
      throw ApiException.fromResponse(res, 'Failed to delete budget');
  }

  static Future<BudgetWithSpending> updateBudget(
    String categoryId,
    double monthlyLimit, {
    required int year,
    required int month,
  }) async {
    final res = await _patch(
      Uri.parse('${AppConfig.baseUrl}/api/budgets/$categoryId'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({
        'monthlyLimit': monthlyLimit,
        'year': year,
        'month': month,
      }),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'Failed to update budget');
    return BudgetWithSpending.fromJson(
      jsonDecode(res.body) as Map<String, dynamic>,
    );
  }

  static Future<void> deleteBudget(
    String categoryId, {
    required int year,
    required int month,
  }) async {
    final uri = Uri.parse(
      '${AppConfig.baseUrl}/api/budgets/$categoryId',
    ).replace(queryParameters: {'year': '$year', 'month': '$month'});
    final res = await _delete(uri, headers: await _authHeaders());
    if (res.statusCode != 204)
      throw ApiException.fromResponse(res, 'Failed to delete budget');
  }

  // ── Sadaqah ────────────────────────────────────────────────────────────────

  /// [month] is the calendar month to total — the Sadaqah tab filters by a single
  /// chosen month now, the same month-picker Insights/Budget/Reports use, rather
  /// than the old preset chips ("This Month"/"Last 3mo"/"This Year"/"All Time").
  static Future<SadaqahTotal> fetchSadaqahTotal(DateTime month) async {
    final uri = Uri.parse('${AppConfig.baseUrl}/api/sadaqah/total').replace(
      queryParameters: {'year': '${month.year}', 'month': '${month.month}'},
    );
    final res = await _get(uri, headers: await _authHeaders());
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'fetchSadaqahTotal failed');
    return SadaqahTotal.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  /// The unified Sadaqah tab feed: Stripe donations (manual/recurring/round-up)
  /// merged with flagged Plaid transactions the backend hasn't linked to one.
  static Future<SadaqahFeedPage> fetchSadaqahFeed({
    required DateTime month,
    int page = 0,
  }) async {
    final uri = Uri.parse('${AppConfig.baseUrl}/api/sadaqah/feed').replace(
      queryParameters: {
        'year': '${month.year}',
        'month': '${month.month}',
        'page': '$page',
      },
    );
    final res = await _get(uri, headers: await _authHeaders());
    if (res.statusCode != 200) throw ApiException.fromResponse(res, 'fetchSadaqahFeed failed');
    return SadaqahFeedPage.fromJson(
      jsonDecode(res.body) as Map<String, dynamic>,
    );
  }

  static Future<StripeSetupSession> setupStripePayment() async {
    final res = await _post(
      Uri.parse('${AppConfig.baseUrl}/api/sadaqah/setup'),
      headers: await _authHeaders(json: true),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'setupStripePayment failed');
    return StripeSetupSession.fromJson(
      jsonDecode(res.body) as Map<String, dynamic>,
    );
  }

  static Future<void> confirmStripeSetup(String setupIntentId) async {
    final res = await _post(
      Uri.parse('${AppConfig.baseUrl}/api/sadaqah/confirm-setup'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({'setupIntentId': setupIntentId}),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'confirmStripeSetup failed');
  }

  static Future<DonationResponse> createDonation({
    required int amount,
    String currency = 'usd',
    String? paymentMethodId,
    int? charityOrganizationId,
    int? fundId,
    String? fundLabel,
  }) async {
    final res = await _post(
      Uri.parse('${AppConfig.baseUrl}/api/sadaqah/donate'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({
        'amount': amount,
        'currency': currency,
        if (paymentMethodId != null) 'paymentMethodId': paymentMethodId,
        if (charityOrganizationId != null)
          'charityOrganizationId': charityOrganizationId,
        if (fundId != null) 'fundId': fundId,
        if (fundLabel != null) 'fundLabel': fundLabel,
      }),
    );
    if (res.statusCode != 201) throw ApiException.fromResponse(res, 'createDonation failed');
    return DonationResponse.fromJson(
      jsonDecode(res.body) as Map<String, dynamic>,
    );
  }

  static Future<StripePaymentIntentSession> createPaymentIntent({
    required int amount,
    String currency = 'usd',
    int? charityOrganizationId,
    int? fundId,
    String? fundLabel,
    required bool savePaymentMethod,
  }) async {
    final res = await _post(
      Uri.parse('${AppConfig.baseUrl}/api/sadaqah/payment-intent'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({
        'amount': amount,
        'currency': currency,
        if (charityOrganizationId != null)
          'charityOrganizationId': charityOrganizationId,
        if (fundId != null) 'fundId': fundId,
        if (fundLabel != null) 'fundLabel': fundLabel,
        'savePaymentMethod': savePaymentMethod,
      }),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'createPaymentIntent failed');
    return StripePaymentIntentSession.fromJson(
      jsonDecode(res.body) as Map<String, dynamic>,
    );
  }

  static Future<DonationResponse> confirmPaymentIntent(
    String paymentIntentId,
  ) async {
    final res = await _post(
      Uri.parse('${AppConfig.baseUrl}/api/sadaqah/confirm-payment-intent'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({'paymentIntentId': paymentIntentId}),
    );
    if (res.statusCode != 201)
      throw ApiException.fromResponse(res, 'confirmPaymentIntent failed');
    return DonationResponse.fromJson(
      jsonDecode(res.body) as Map<String, dynamic>,
    );
  }

  static Future<List<SavedPaymentMethod>> fetchPaymentMethods() async {
    final res = await _get(
      Uri.parse('${AppConfig.baseUrl}/api/sadaqah/payment-methods'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'fetchPaymentMethods failed');
    return (jsonDecode(res.body) as List<dynamic>)
        .map((e) => SavedPaymentMethod.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  /// DELETE /api/sadaqah/payment-methods/{id}. Ungated — works while locked out.
  static Future<void> deletePaymentMethod(String paymentMethodId) async {
    final res = await _delete(
      Uri.parse(
        '${AppConfig.baseUrl}/api/sadaqah/payment-methods/$paymentMethodId',
      ),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 204 && res.statusCode != 200) {
      throw ApiException.fromResponse(res, 'deletePaymentMethod');
    }
  }

  static Future<List<DonationResponse>> fetchDonations() async {
    final res = await _get(
      Uri.parse('${AppConfig.baseUrl}/api/sadaqah'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200) throw ApiException.fromResponse(res, 'fetchDonations failed');
    return (jsonDecode(res.body) as List<dynamic>)
        .map((e) => DonationResponse.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  static Future<List<RecurringDonation>> fetchRecurringDonations() async {
    final res = await _get(
      Uri.parse('${AppConfig.baseUrl}/api/sadaqah/recurring'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'fetchRecurringDonations failed');
    return (jsonDecode(res.body) as List<dynamic>)
        .map((e) => RecurringDonation.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  static Future<RecurringDonation> createRecurringDonation({
    required int amount,
    required String interval,
    int? weeklyDay,
    String? monthlyTiming,
    required String masjidName,
    required String fundName,
    required String paymentMethodId,
    String currency = 'usd',
    int? charityOrganizationId,
    int? fundId,
  }) async {
    final res = await _post(
      Uri.parse('${AppConfig.baseUrl}/api/sadaqah/recurring'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({
        'amount': amount,
        'currency': currency,
        'interval': interval,
        if (weeklyDay != null) 'weeklyDay': weeklyDay,
        if (monthlyTiming != null) 'monthlyTiming': monthlyTiming,
        'masjidName': masjidName,
        'fundName': fundName,
        'paymentMethodId': paymentMethodId,
        if (charityOrganizationId != null)
          'charityOrganizationId': charityOrganizationId,
        if (fundId != null) 'fundId': fundId,
      }),
    );
    if (res.statusCode != 201)
      throw ApiException.fromResponse(res, 'createRecurringDonation failed');
    return RecurringDonation.fromJson(
      jsonDecode(res.body) as Map<String, dynamic>,
    );
  }

  static Future<RecurringDonation> updateRecurringDonation(
    String id, {
    int? amount,
    String? paymentMethodId,
  }) async {
    final body = <String, dynamic>{};
    if (amount != null) body['amount'] = amount;
    if (paymentMethodId != null) body['paymentMethodId'] = paymentMethodId;
    final res = await _patch(
      Uri.parse('${AppConfig.baseUrl}/api/sadaqah/recurring/$id'),
      headers: await _authHeaders(json: true),
      body: jsonEncode(body),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'updateRecurringDonation failed');
    return RecurringDonation.fromJson(
      jsonDecode(res.body) as Map<String, dynamic>,
    );
  }

  static Future<void> cancelRecurringDonation(String id) async {
    final res = await _delete(
      Uri.parse('${AppConfig.baseUrl}/api/sadaqah/recurring/$id'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 204)
      throw ApiException.fromResponse(res, 'cancelRecurringDonation failed');
  }

  // ── Tax receipts and the donor's legal details ─────────────────────────────

  /// `GET /tax-receipts[?year=]` — the caller's receipts for [year] (default: the latest with any).
  static Future<TaxReceiptsPage> fetchTaxReceipts({int? year}) async {
    final res = await _get(
      Uri.parse('${AppConfig.baseUrl}/api/tax-receipts${year == null ? '' : '?year=$year'}'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200) throw ApiException.fromResponse(res, 'fetchTaxReceipts');
    return TaxReceiptsPage.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  /// `GET /tax-receipts/{id}/download` — a short-lived link to the PDF.
  static Future<TaxReceiptDownload> fetchTaxReceiptDownload(String id) async {
    final res = await _get(
      Uri.parse('${AppConfig.baseUrl}/api/tax-receipts/$id/download'),
      headers: await _authHeaders(),
    );
    if (res.statusCode == 503) throw ReceiptsUnavailableException(_apiError(res, 'Receipts are not available right now.'));
    if (res.statusCode == 409) throw ApiException.fromResponse(res, 'Your receipt is still being prepared. Try again in a moment.');
    if (res.statusCode != 200) throw ApiException.fromResponse(res, 'fetchTaxReceiptDownload');
    return TaxReceiptDownload.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  /// Fetches the file behind a download link. Sends **no** Nafia credentials: the link is the
  /// credential, and a presigned URL must not be handed an `Authorization` header it did not sign.
  static Future<List<int>> fetchSignedFile(String url) async {
    final res = await http.get(Uri.parse(url));
    if (res.statusCode != 200) throw ApiException('Could not download the receipt (${res.statusCode}).', statusCode: res.statusCode);
    return res.bodyBytes;
  }

  static Future<DonorProfileResponse> fetchDonorProfile() async {
    final res = await _get(Uri.parse('${AppConfig.baseUrl}/api/donor-profile'), headers: await _authHeaders());
    if (res.statusCode != 200) throw ApiException.fromResponse(res, 'fetchDonorProfile');
    return DonorProfileResponse.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  static Future<DonorProfile> saveDonorProfile({
    required String firstName,
    String? middleInitial,
    required String lastName,
    required PostalAddress address,
    bool confirmNoUnit = false,
    bool confirmAsEntered = false,
  }) async {
    final res = await _put(
      Uri.parse('${AppConfig.baseUrl}/api/donor-profile'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({
        'firstName': firstName,
        if (middleInitial != null && middleInitial.trim().isNotEmpty) 'middleInitial': middleInitial.trim(),
        'lastName': lastName,
        'addressLine1': address.addressLine1,
        if (address.addressLine2 != null && address.addressLine2!.trim().isNotEmpty) 'addressLine2': address.addressLine2,
        'city': address.city,
        'region': address.region,
        'postalCode': address.postalCode,
        'country': address.country,
        if (address.placeId != null) 'placeId': address.placeId,
        'confirmNoUnit': confirmNoUnit,
        if (confirmAsEntered) 'confirmAsEntered': true,
      }),
    );
    if (res.statusCode == 503) throw ReceiptsUnavailableException(_apiError(res, 'We can\'t verify addresses right now.'));
    if (res.statusCode != 200) throw ApiException.fromResponse(res, 'saveDonorProfile');
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    return DonorProfile.fromJson(body['profile'] as Map<String, dynamic>);
  }

  static Future<List<AddressSuggestion>> suggestAddresses({
    required String query,
    required String session,
    String? country,
  }) async {
    final uri = Uri.parse('${AppConfig.baseUrl}/api/address/suggest').replace(
      queryParameters: {'q': query, 'session': session, if (country != null) 'country': country},
    );
    final res = await _get(uri, headers: await _authHeaders());
    if (res.statusCode == 503) throw ReceiptsUnavailableException(_apiError(res, 'Address search is unavailable right now.'));
    if (res.statusCode != 200) throw ApiException.fromResponse(res, 'suggestAddresses');
    return ((jsonDecode(res.body) as Map<String, dynamic>)['suggestions'] as List<dynamic>)
        .map((e) => AddressSuggestion.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  static Future<PostalAddress> addressDetails({required String id, required String session}) async {
    final uri = Uri.parse('${AppConfig.baseUrl}/api/address/details/${Uri.encodeComponent(id)}')
        .replace(queryParameters: {'session': session});
    final res = await _get(uri, headers: await _authHeaders());
    if (res.statusCode == 503) throw ReceiptsUnavailableException(_apiError(res, 'Address search is unavailable right now.'));
    if (res.statusCode != 200) throw ApiException.fromResponse(res, 'addressDetails');
    return PostalAddress.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  static Future<AddressCheck> validateAddress(PostalAddress address) async {
    final res = await _post(
      Uri.parse('${AppConfig.baseUrl}/api/address/validate'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({
        'addressLine1': address.addressLine1,
        if (address.addressLine2 != null && address.addressLine2!.trim().isNotEmpty) 'addressLine2': address.addressLine2,
        'city': address.city,
        'region': address.region,
        'postalCode': address.postalCode,
        'country': address.country,
        if (address.placeId != null) 'placeId': address.placeId,
      }),
    );
    if (res.statusCode == 503) throw ReceiptsUnavailableException(_apiError(res, 'Address checking is unavailable right now.'));
    if (res.statusCode != 200) throw ApiException.fromResponse(res, 'validateAddress');
    return AddressCheck.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  // ── Round Ups ──────────────────────────────────────────────────────────────

  /// What a donation will cost and where every cent goes, before the donor confirms.
  ///
  /// [amountMinorUnits] is in [currency] — the donor's own money. Omit [currency] to
  /// let the server use their `primary_currency`.
  static Future<DonationQuote> quoteDonation({
    required int fundId,
    required int amountMinorUnits,
    String? currency,

    /// When true, [amountMinorUnits] is what the masjid should *receive*, and the
    /// server grosses the charge up so the fees come out of the donor's pocket.
    bool coverFees = false,
  }) async {
    final res = await _post(
      Uri.parse('${AppConfig.baseUrl}/api/sadaqah/quote'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({
        'fundId': fundId,
        'amount': amountMinorUnits,
        'currency': ?currency,
        'coverFees': coverFees,
      }),
    );
    if (res.statusCode != 200) throw ApiException.fromResponse(res, 'quoteDonation failed');
    return DonationQuote.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  static Future<RoundUpsOverview> fetchRoundUpsOverview() async {
    final res = await _get(
      Uri.parse('${AppConfig.baseUrl}/api/roundups/overview'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'fetchRoundUpsOverview failed');
    return RoundUpsOverview.fromJson(
      jsonDecode(res.body) as Map<String, dynamic>,
    );
  }

  static Future<List<RoundUpsConnectedAccount>>
  fetchRoundUpsConnectedAccounts() async {
    final res = await _get(
      Uri.parse('${AppConfig.baseUrl}/api/roundups/accounts'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'fetchRoundUpsConnectedAccounts failed');
    return (jsonDecode(res.body) as List<dynamic>)
        .map(
          (e) => RoundUpsConnectedAccount.fromJson(e as Map<String, dynamic>),
        )
        .toList();
  }

  static Future<void> configureRoundUps({
    required List<String> accountIds,
    required List<({int fundId, double percent})> allocations,
    required String paymentMethodId,
  }) async {
    final res = await _post(
      Uri.parse('${AppConfig.baseUrl}/api/roundups/setup'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({
        'accountIds': accountIds,
        'allocations': allocations
            .map((a) => {'fundId': a.fundId, 'percent': a.percent})
            .toList(),
        'paymentMethodId': paymentMethodId,
      }),
    );
    if (res.statusCode != 204)
      throw ApiException.fromResponse(res, 'configureRoundUps failed');
  }

  static Future<void> skipNextRoundUpCharge({bool skip = true}) async {
    final res = await _post(
      Uri.parse('${AppConfig.baseUrl}/api/roundups/skip-next'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({'skip': skip}),
    );
    if (res.statusCode != 204)
      throw ApiException.fromResponse(res, 'skipNextRoundUpCharge failed');
  }

  static Future<void> deactivateRoundUps() async {
    final res = await _post(
      Uri.parse('${AppConfig.baseUrl}/api/roundups/deactivate'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 204)
      throw ApiException.fromResponse(res, 'deactivateRoundUps failed');
  }

  /// Retries the last declined round-up charge now. Answers `SUCCEEDED`,
  /// `FAILED`, `CHANGE_CARD` (this card has no retries left) or `NOTHING_TO_RETRY`.
  static Future<String> retryRoundUpCharge() async {
    final res = await _post(
      Uri.parse('${AppConfig.baseUrl}/api/roundups/retry'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'retryRoundUpCharge failed');
    return (jsonDecode(res.body) as Map<String, dynamic>)['result'] as String;
  }

  // ── Charity Organizations ─────────────────────────────────────────────────

  static Future<List<CharityOrganization>> fetchCharityOrganizations({
    String? search,
    double? lat,
    double? lng,
    int limit = 50,
    int offset = 0,
  }) async {
    final params = <String, String>{
      'limit': '$limit',
      if (offset > 0) 'offset': '$offset',
      if (search?.isNotEmpty == true) 'search': search!,
      if (lat != null) 'lat': '$lat',
      if (lng != null) 'lng': '$lng',
    };
    final uri = Uri.parse(
      '${AppConfig.baseUrl}/api/charity-organizations',
    ).replace(queryParameters: params);
    final res = await _get(uri, headers: await _authHeaders());
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'fetchCharityOrganizations failed');
    return (jsonDecode(res.body) as List<dynamic>)
        .map((e) => CharityOrganization.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  /// The single-org "profile" fetch — banner photo + description, which the
  /// list endpoint above deliberately omits (see the backend's `findById`).
  /// Used by the Fund step's masjid profile header, fetched lazily once an
  /// org is selected rather than for every row in the picker list.
  static Future<CharityOrganization> fetchCharityOrganization(int id) async {
    final uri = Uri.parse('${AppConfig.baseUrl}/api/charity-organizations/$id');
    final res = await _get(uri, headers: await _authHeaders());
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'fetchCharityOrganization failed');
    return CharityOrganization.fromJson(
      jsonDecode(res.body) as Map<String, dynamic>,
    );
  }

  // ── Home Summary ───────────────────────────────────────────────────────────

  static Future<HomeSummary> fetchHomeSummary({
    int? year,
    int? month,
    HomePeriod period = HomePeriod.month,
  }) async {
    final now = DateTime.now();
    final uri = Uri.parse('${AppConfig.baseUrl}/api/home/summary').replace(
      queryParameters: {
        'year': '${year ?? now.year}',
        'month': '${month ?? now.month}',
        'period': period.wire,
      },
    );
    final res = await _get(uri, headers: await _authHeaders());
    if (res.statusCode != 200) throw ApiException.fromResponse(res, 'fetchHomeSummary failed');
    return HomeSummary.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  // ── Monthly Summary ────────────────────────────────────────────────────────

  static Future<MonthlySummary> fetchMonthlySummary(int year, int month) async {
    final res = await _get(
      Uri.parse(
        '${AppConfig.baseUrl}/api/insights/summary?year=$year&month=$month',
      ),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'fetchMonthlySummary');
    return MonthlySummary.fromJson(
      jsonDecode(res.body) as Map<String, dynamic>,
    );
  }

  /// Both months take [tagIds], server-side — a scoped current month against an
  /// unscoped previous one would render a "vs last mo." change describing
  /// nothing.
  static Future<MonthlySnapshot> fetchMonthlySnapshot({
    required int year,
    required int month,
    List<String> tagIds = const [],
  }) async {
    final uri = Uri.parse('${AppConfig.baseUrl}/api/insights/snapshot').replace(
      queryParameters: {
        'year': '$year',
        'month': '$month',
        if (tagIds.isNotEmpty) 'tags': tagIds.join(','),
      },
    );
    final res = await _get(uri, headers: await _authHeaders());
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'fetchMonthlySnapshot failed');
    return MonthlySnapshot.fromJson(
      jsonDecode(res.body) as Map<String, dynamic>,
    );
  }

  static Future<RecurringFetch<RecurringStreamsDto>>
  fetchRecurringStreams() async {
    final res = await _get(
      Uri.parse('${AppConfig.baseUrl}/api/insights/recurring'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'fetchRecurringStreams failed');
    final json = jsonDecode(res.body) as Map<String, dynamic>;
    if (json['status'] == 'syncing') return const RecurringSyncing();
    return RecurringReady(RecurringStreamsDto.fromJson(json));
  }

  static Future<RecurringFetch<UpcomingBillsDto>> fetchUpcomingBills() async {
    final res = await _get(
      Uri.parse('${AppConfig.baseUrl}/api/insights/recurring/upcoming'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'fetchUpcomingBills failed');
    final json = jsonDecode(res.body) as Map<String, dynamic>;
    if (json['status'] == 'syncing') return const RecurringSyncing();
    return RecurringReady(UpcomingBillsDto.fromJson(json));
  }

  /// `GET /api/insights/recurring/{streamId}/transactions?page=&pageSize=` — one
  /// page of the charges behind a recurring stream, newest first, in the
  /// transaction-list row shape. [RecurringTransactionsPage.total] is the whole
  /// stream's, whatever page was asked for.
  static Future<RecurringFetch<RecurringTransactionsPage>>
  fetchRecurringStreamTransactions(
    String streamId, {
    int page = 0,
    int pageSize = 20,
  }) async {
    final uri = Uri.parse(
      '${AppConfig.baseUrl}/api/insights/recurring/'
      '${Uri.encodeComponent(streamId)}/transactions',
    ).replace(queryParameters: {'page': '$page', 'pageSize': '$pageSize'});
    final res = await _get(uri, headers: await _authHeaders());
    if (res.statusCode != 200) {
      throw ApiException.fromResponse(res, 'fetchRecurringStreamTransactions failed');
    }
    final json = jsonDecode(res.body) as Map<String, dynamic>;
    if (json['status'] == 'syncing') return const RecurringSyncing();
    return RecurringReady(
      RecurringTransactionsPage(
        transactions: (json['transactions'] as List<dynamic>)
            .map((e) => Transaction.fromJson(e as Map<String, dynamic>))
            .toList(),
        total: (json['total'] as num?)?.toInt() ?? 0,
      ),
    );
  }

  // ── Goals ──────────────────────────────────────────────────────────────────

  static Future<List<Goal>> fetchGoals() async {
    final res = await _get(
      Uri.parse('${AppConfig.baseUrl}/api/goals'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200) throw ApiException.fromResponse(res, 'fetchGoals');
    return (jsonDecode(res.body) as List<dynamic>)
        .map((e) => Goal.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  /// Creates a goal. A savings goal needs [targetAmount]; a pay-down goal ([type] paydown) takes
  /// its target and date from the debt, named by [amanahId] or created alongside as [newDebt].
  static Future<Goal> createGoal({
    required String name,
    String? emoji,
    double targetAmount = 0,
    double allocationPercent = 0,
    double initialAmount = 0,
    int? priority,
    DateTime? targetDate,
    GoalType type = GoalType.save,
    String? icon,
    List<String>? accountScope,
    List<GoalFundingLine> funding = const [],
    String? amanahId,
    NewDebtDraft? newDebt,
    String? currency,
  }) async {
    final res = await _post(
      Uri.parse('${AppConfig.baseUrl}/api/goals'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({
        'name': name,
        if (emoji != null) 'emoji': emoji,
        'targetAmount': targetAmount,
        if (currency != null) 'currency': currency,
        'allocationPercent': allocationPercent,
        'initialAmount': initialAmount,
        if (priority != null) 'priority': priority,
        if (targetDate != null) 'targetDate': formatIsoDate(targetDate),
        'type': type.wire,
        if (icon != null) 'icon': icon,
        if (accountScope != null) 'accountScope': accountScope,
        if (funding.isNotEmpty) 'funding': funding.map((f) => f.toJson()).toList(),
        if (amanahId != null) 'amanahId': amanahId,
        if (newDebt != null)
          'newDebt': {
            if (newDebt.description != null) 'description': newDebt.description,
            'counterparty': newDebt.counterparty,
            'amount': newDebt.amount,
            if (newDebt.currency != null) 'currency': newDebt.currency,
            if (newDebt.dueDate != null) 'dueDate': formatIsoDate(newDebt.dueDate!),
          },
      }),
    );
    if (res.statusCode != 201) throw ApiException.fromResponse(res, 'createGoal');
    return Goal.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  /// `GET /api/goals/{id}/outlook` — this month's portion and how it is going, the months ahead,
  /// and when the goal is projected to land.
  static Future<GoalOutlook> fetchGoalOutlook(String goalId) async {
    final res = await _get(
      Uri.parse('${AppConfig.baseUrl}/api/goals/${Uri.encodeComponent(goalId)}/outlook'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200) throw ApiException.fromResponse(res, 'fetchGoalOutlook');
    return GoalOutlook.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  /// `GET /api/goals/{id}/outlook/upcoming` — a page of the months coming up (page 0 is the first page
  /// that ships with the outlook). A page past the end is empty.
  static Future<OutlookUpcomingPage> fetchGoalUpcoming(String goalId, {required int page, int pageSize = kUpcomingPageSize}) async {
    final res = await _get(
      Uri.parse('${AppConfig.baseUrl}/api/goals/${Uri.encodeComponent(goalId)}/outlook/upcoming')
          .replace(queryParameters: {'page': '$page', 'pageSize': '$pageSize'}),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200) throw ApiException.fromResponse(res, 'fetchGoalUpcoming');
    return OutlookUpcomingPage.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  /// `POST /api/goals/preview` — "can I afford this?" for a goal that does not exist yet. Writes nothing.
  static Future<GoalPreview> previewGoal(GoalPreviewRequest request) async {
    final res = await _post(
      Uri.parse('${AppConfig.baseUrl}/api/goals/preview'),
      headers: await _authHeaders(json: true),
      body: jsonEncode(request.toJson()),
    );
    if (res.statusCode != 200) throw ApiException.fromResponse(res, 'previewGoal');
    return GoalPreview.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  /// `GET /api/goals/earmarks` — each account's balance, what live goals have claimed from it, and
  /// what is free to put toward a new goal.
  static Future<List<AccountEarmark>> fetchAccountEarmarks() async {
    final res = await _get(
      Uri.parse('${AppConfig.baseUrl}/api/goals/earmarks'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200) throw ApiException.fromResponse(res, 'fetchAccountEarmarks');
    return (jsonDecode(res.body) as List<dynamic>)
        .map((e) => AccountEarmark.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  /// `GET /api/goals/set-aside` — what goals and debts reserve out of a month, and what is safe to
  /// spend after it. Defaults to the current month.
  static Future<SetAside> fetchSetAside({int? year, int? month}) async {
    final q = <String, String>{
      if (year != null) 'year': '$year',
      if (month != null) 'month': '$month',
    };
    final res = await _get(
      Uri.parse('${AppConfig.baseUrl}/api/goals/set-aside').replace(queryParameters: q.isEmpty ? null : q),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200) throw ApiException.fromResponse(res, 'fetchSetAside');
    return SetAside.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  /// Sparse PATCH — omitted fields are left alone. In particular, omitting
  /// [completed] never reopens a completed goal.
  static Future<Goal> updateGoal(
    String id, {
    String? name,
    String? emoji,
    double? targetAmount,
    double? allocationPercent,
    double? initialAmount,
    int? priority,
    bool? completed,
    DateTime? targetDate,
    bool clearTargetDate = false,
    String? icon,
    List<String>? accountScope,
    bool clearAccountScope = false,
  }) async {
    final body = <String, dynamic>{};
    if (name != null) body['name'] = name;
    if (emoji != null) body['emoji'] = emoji;
    if (icon != null) body['icon'] = icon;
    if (accountScope != null) body['accountScope'] = accountScope;
    if (clearAccountScope) body['clearAccountScope'] = true;
    if (targetAmount != null) body['targetAmount'] = targetAmount;
    if (allocationPercent != null)
      body['allocationPercent'] = allocationPercent;
    if (initialAmount != null) body['initialAmount'] = initialAmount;
    if (priority != null) body['priority'] = priority;
    if (completed != null) body['completed'] = completed;
    if (targetDate != null) body['targetDate'] = formatIsoDate(targetDate);
    if (clearTargetDate) body['clearTargetDate'] = true;
    final res = await _patch(
      Uri.parse('${AppConfig.baseUrl}/api/goals/$id'),
      headers: await _authHeaders(json: true),
      body: jsonEncode(body),
    );
    if (res.statusCode != 200) throw ApiException.fromResponse(res, 'updateGoal');
    return Goal.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  static Future<void> deleteGoal(String id) async {
    final res = await _delete(
      Uri.parse('${AppConfig.baseUrl}/api/goals/$id'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 204) throw ApiException.fromResponse(res, 'deleteGoal');
  }

  static Future<List<GoalMonthlyContribution>> fetchGoalHistory(
    String goalId, {
    int page = 0,
    int pageSize = kGoalHistoryPageSize,
  }) async {
    final res = await _get(
      Uri.parse(
        '${AppConfig.baseUrl}/api/goals/$goalId/history?page=$page&pageSize=$pageSize',
      ),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'fetchGoalHistory');
    return (jsonDecode(res.body) as List<dynamic>)
        .map((e) => GoalMonthlyContribution.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  /// Records money paid toward a goal from outside any linked account.
  ///
  /// This only ever moves the goal's *spent* total — never its saved progress, and
  /// never the transaction ledger, insights, or budgets.
  static Future<GoalLinkedTransaction> createGoalSpend(
    String goalId, {
    required String name,
    required double amount,
    required DateTime date,
  }) async {
    final res = await _post(
      Uri.parse('${AppConfig.baseUrl}/api/goals/$goalId/spends'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({
        'name': name,
        'amount': amount,
        'date': formatIsoDate(date),
      }),
    );
    if (res.statusCode != 201)
      throw ApiException.fromResponse(res, 'createGoalSpend');
    return GoalLinkedTransaction.fromJson(
      jsonDecode(res.body) as Map<String, dynamic>,
    );
  }

  static Future<void> deleteGoalSpend(String goalId, String spendId) async {
    final res = await _delete(
      Uri.parse(
        '${AppConfig.baseUrl}/api/goals/$goalId/spends/${Uri.encodeComponent(spendId)}',
      ),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 204)
      throw ApiException.fromResponse(res, 'deleteGoalSpend');
  }

  // ── Amanah ─────────────────────────────────────────────────────────────────

  static Future<List<AmanahRecord>> fetchAmanah() async {
    final res = await _get(
      Uri.parse('${AppConfig.baseUrl}/api/amanah'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200) throw ApiException.fromResponse(res, 'fetchAmanah failed');
    return (jsonDecode(res.body) as List<dynamic>)
        .map((e) => AmanahRecord.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  /// `GET /api/amanah/summary` — the net position Home's Amana tile shows, computed
  /// and converted into the reporting currency on the server.
  static Future<AmanahSummary> fetchAmanahSummary() async {
    final res = await _get(
      Uri.parse('${AppConfig.baseUrl}/api/amanah/summary'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200) {
      throw ApiException.fromResponse(res, 'fetchAmanahSummary failed');
    }
    return AmanahSummary.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  static Future<AmanahRecord> createAmanah({
    required String type,
    required String description,
    required double amount,
    required String counterparty,
    String? dueDate,
    String? notes,
    String? currency,
    bool createGoal = false,
    String? goalIcon,
  }) async {
    final res = await _post(
      Uri.parse('${AppConfig.baseUrl}/api/amanah'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({
        'type': type,
        'description': description,
        'amount': amount,
        'counterparty': counterparty,
        if (dueDate != null) 'dueDate': dueDate,
        if (notes != null && notes.isNotEmpty) 'notes': notes,
        if (currency != null && currency.isNotEmpty) 'currency': currency,
        // The debt and its pay-down goal are made together; the server refuses both or neither.
        if (createGoal) 'createGoal': {if (goalIcon != null) 'icon': goalIcon},
      }),
    );
    if (res.statusCode != 201)
      throw ApiException.fromResponse(res, 'createAmanah failed');
    return AmanahRecord.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  /// `POST /api/amanah/{id}/goal` — a pay-down goal for a debt that already exists.
  static Future<Goal> createGoalForDebt(String amanahId, {String? icon, DateTime? targetDate}) async {
    final res = await _post(
      Uri.parse('${AppConfig.baseUrl}/api/amanah/$amanahId/goal'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({
        if (icon != null) 'icon': icon,
        if (targetDate != null) 'targetDate': formatIsoDate(targetDate),
      }),
    );
    if (res.statusCode != 201) throw ApiException.fromResponse(res, 'createGoalForDebt');
    return Goal.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  /// `GET /api/amanah/{id}/payments` — what has been paid toward a debt, oldest first.
  static Future<List<AmanahPayment>> fetchAmanahPayments(String amanahId) async {
    final res = await _get(
      Uri.parse('${AppConfig.baseUrl}/api/amanah/$amanahId/payments'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200) throw ApiException.fromResponse(res, 'fetchAmanahPayments');
    return (jsonDecode(res.body) as List<dynamic>)
        .map((e) => AmanahPayment.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  static Future<AmanahRecord> updateAmanah(
    String id, {
    required String description,
    required double amount,
    required String counterparty,
    String? dueDate,
    String? notes,
  }) async {
    final res = await _patch(
      Uri.parse('${AppConfig.baseUrl}/api/amanah/$id'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({
        'description': description,
        'amount': amount,
        'counterparty': counterparty,
        'dueDate': dueDate,
        if (notes != null && notes.isNotEmpty) 'notes': notes,
      }),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'updateAmanah failed');
    return AmanahRecord.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  static Future<AmanahRecord> markAmanahPaid(String id) async {
    final res = await _post(
      Uri.parse('${AppConfig.baseUrl}/api/amanah/$id/mark-paid'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'markAmanahPaid failed');
    return AmanahRecord.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  /// Reverses [markAmanahPaid] — moves a settled debt/loan back to outstanding.
  static Future<AmanahRecord> markAmanahUnpaid(String id) async {
    final res = await _post(
      Uri.parse('${AppConfig.baseUrl}/api/amanah/$id/mark-unpaid'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'markAmanahUnpaid failed');
    return AmanahRecord.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  /// Records a payment toward a debt. [paidOn] is the day it was made (today or earlier); absent
  /// means today.
  static Future<AmanahRecord> contributeAmanah(String id, double amount, {DateTime? paidOn}) async {
    final res = await _post(
      Uri.parse('${AppConfig.baseUrl}/api/amanah/$id/contribute'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({'amount': amount, if (paidOn != null) 'paidOn': formatIsoDate(paidOn)}),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'contributeAmanah failed');
    return AmanahRecord.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  /// Takes back a payment that was typed in. A linked transaction's is taken back by unlinking it.
  static Future<void> deleteAmanahPayment(String amanahId, String paymentId) async {
    final res = await _delete(
      Uri.parse('${AppConfig.baseUrl}/api/amanah/$amanahId/payments/${Uri.encodeComponent(paymentId)}'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 204) throw ApiException.fromResponse(res, 'deleteAmanahPayment');
  }

  /// `GET /api/goals/{id}/contributions` — everything that went into a goal, newest first, a page at a time.
  /// A savings goal: what it started with, what the system added each month, what the user added. A
  /// pay-down goal: the payments to the person, and what each month set aside to hand over (not a payment).
  static Future<GoalContributionsPage> fetchGoalContributions(String goalId, {int page = 0, int pageSize = kTransactionPageSize}) async {
    final res = await _get(
      Uri.parse('${AppConfig.baseUrl}/api/goals/${Uri.encodeComponent(goalId)}/contributions')
          .replace(queryParameters: {'page': '$page', 'pageSize': '$pageSize'}),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200) throw ApiException.fromResponse(res, 'fetchGoalContributions');
    return GoalContributionsPage.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  /// `POST /api/goals/{id}/contributions` — money the user put toward a savings goal by hand. [date] is
  /// today or earlier; absent means today.
  static Future<GoalContribution> addGoalContribution(String goalId, double amount, {DateTime? date, String? note}) async {
    final res = await _post(
      Uri.parse('${AppConfig.baseUrl}/api/goals/${Uri.encodeComponent(goalId)}/contributions'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({'amount': amount, if (date != null) 'date': formatIsoDate(date), if (note != null) 'note': note}),
    );
    if (res.statusCode != 201) throw ApiException.fromResponse(res, 'addGoalContribution');
    return GoalContribution.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  static Future<void> deleteGoalContribution(String goalId, String contributionId) async {
    final res = await _delete(
      Uri.parse('${AppConfig.baseUrl}/api/goals/${Uri.encodeComponent(goalId)}/contributions/${Uri.encodeComponent(contributionId)}'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 204) throw ApiException.fromResponse(res, 'deleteGoalContribution');
  }

  /// Whether the optional goal emails are on, read off `/auth/me` (on when the server doesn't say).
  static Future<bool> fetchGoalEmailsEnabled() async {
    final res = await http
        .get(Uri.parse('${AppConfig.baseUrl}/api/auth/me?categoriesVersion=0'), headers: await _authHeaders())
        .timeout(const Duration(seconds: 10));
    if (res.statusCode != 200) throw ApiException.fromResponse(res, 'fetchGoalEmailsEnabled');
    return (jsonDecode(res.body) as Map<String, dynamic>)['goalEmailsEnabled'] as bool? ?? true;
  }

  /// `PUT /api/auth/me/goal-emails` — switches the optional goal emails (the monthly summary) on or off.
  static Future<bool> setGoalEmailsEnabled(bool enabled) async {
    final res = await _put(
      Uri.parse('${AppConfig.baseUrl}/api/auth/me/goal-emails'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({'enabled': enabled}),
    );
    if (res.statusCode != 200) throw ApiException.fromResponse(res, 'setGoalEmailsEnabled');
    return (jsonDecode(res.body) as Map<String, dynamic>)['enabled'] as bool? ?? enabled;
  }

  static Future<void> deleteAmanah(String id) async {
    final res = await _delete(
      Uri.parse('${AppConfig.baseUrl}/api/amanah/$id'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 204)
      throw ApiException.fromResponse(res, 'deleteAmanah failed');
  }

  // ── Manual assets ────────────────────────────────────────────────────────

  /// The type catalog — only fetched when the user opens "Add an asset", not
  /// eagerly at app start, so a rarely-used sheet doesn't cost a request on
  /// every launch.
  static Future<List<AssetTypeOption>> fetchAssetTypes() async {
    final res = await _get(
      Uri.parse('${AppConfig.baseUrl}/api/assets/types'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'fetchAssetTypes failed');
    return (jsonDecode(res.body) as List<dynamic>)
        .map((e) => AssetTypeOption.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  static Future<List<UserAsset>> fetchUserAssets({
    bool includeDisposed = false,
  }) async {
    final uri = Uri.parse('${AppConfig.baseUrl}/api/assets').replace(
      queryParameters: includeDisposed ? {'includeDisposed': 'true'} : null,
    );
    final res = await _get(uri, headers: await _authHeaders());
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'fetchUserAssets failed');
    return (jsonDecode(res.body) as List<dynamic>)
        .map((e) => UserAsset.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  static Future<UserAsset> createUserAsset({
    required AssetType assetType,
    String? label,
    required double value,
    DateTime? purchaseDate,
    String? currency,
  }) async {
    final res = await _post(
      Uri.parse('${AppConfig.baseUrl}/api/assets'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({
        'assetType': assetType.wire,
        if (label != null && label.isNotEmpty) 'label': label,
        'value': value,
        if (purchaseDate != null) 'purchaseDate': formatIsoDate(purchaseDate),
        if (currency != null && currency.isNotEmpty) 'currency': currency,
      }),
    );
    if (res.statusCode != 201)
      throw ApiException.fromResponse(res, 'createUserAsset failed');
    return UserAsset.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  static Future<UserAsset> updateUserAsset(
    String id, {
    required AssetType assetType,
    String? label,
    required double value,
    DateTime? purchaseDate,
  }) async {
    final res = await _patch(
      Uri.parse('${AppConfig.baseUrl}/api/assets/$id'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({
        'assetType': assetType.wire,
        if (label != null && label.isNotEmpty) 'label': label,
        'value': value,
        if (purchaseDate != null) 'purchaseDate': formatIsoDate(purchaseDate),
      }),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'updateUserAsset failed');
    return UserAsset.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  /// The "sold" outcome — [disposedOn] defaults server-side to today, and
  /// [soldValue]/[soldCurrency] default server-side to the asset's own
  /// recorded value/currency. Keeps contributing to net worth *history* up to
  /// and including that date; drops out of the current total immediately.
  static Future<UserAsset> disposeUserAsset(
    String id, {
    DateTime? disposedOn,
    double? soldValue,
    String? soldCurrency,
  }) async {
    final res = await _post(
      Uri.parse('${AppConfig.baseUrl}/api/assets/$id/dispose'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({
        if (disposedOn != null) 'disposedOn': formatIsoDate(disposedOn),
        if (soldValue != null) 'soldValue': soldValue,
        if (soldCurrency != null) 'soldCurrency': soldCurrency,
      }),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'disposeUserAsset failed');
    return UserAsset.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  /// The "delete" outcome — purges the row; nothing about it survives in history.
  static Future<void> deleteUserAsset(String id) async {
    final res = await _delete(
      Uri.parse('${AppConfig.baseUrl}/api/assets/$id'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 204)
      throw ApiException.fromResponse(res, 'deleteUserAsset failed');
  }

  /// `GET /finances/net-worth/breakdown` — Home's tappable net worth hero.
  static Future<NetWorthBreakdown> fetchNetWorthBreakdown() async {
    final res = await _get(
      Uri.parse('${AppConfig.baseUrl}/api/finances/net-worth/breakdown'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'fetchNetWorthBreakdown failed');
    return NetWorthBreakdown.fromJson(
      jsonDecode(res.body) as Map<String, dynamic>,
    );
  }

  // ── Subscription ───────────────────────────────────────────────────────────

  /// GET /api/subscriptions/offering — public config projection the paywall renders from.
  /// [platform] (`ios` / `android`) lets the server answer with that platform's store.
  static Future<Offering> fetchOffering({String? platform}) async {
    final res = await _get(
      Uri.parse('${AppConfig.baseUrl}/api/subscriptions/offering').replace(
        queryParameters: platform == null ? null : {'platform': platform},
      ),
    );
    if (res.statusCode != 200) throw ApiException.fromResponse(res, 'fetchOffering');
    return Offering.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  static Future<SubscriptionState> fetchSubscriptionStatus() async {
    final res = await _get(
      Uri.parse('${AppConfig.baseUrl}/api/subscriptions/status'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'fetchSubscriptionStatus');
    return SubscriptionState.fromStatusJson(
      jsonDecode(res.body) as Map<String, dynamic>,
    );
  }

  /// POST /api/subscriptions/purchase. With no [provider] it is the mock
  /// "payment succeeded" path; with a store's [provider] (`APPLE` / `GOOGLE`) the
  /// [token] is what the server verifies with that store.
  static Future<SubscriptionState> purchaseSubscription({
    String? provider,
    String? token,
  }) async {
    final res = await _post(
      Uri.parse('${AppConfig.baseUrl}/api/subscriptions/purchase'),
      headers: await _authHeaders(json: provider != null),
      body: provider == null
          ? null
          : jsonEncode({'provider': provider, 'token': token}),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'purchaseSubscription');
    return SubscriptionState.fromStatusJson(
      jsonDecode(res.body) as Map<String, dynamic>,
    );
  }

  static Future<SubscriptionState> cancelSubscription() async {
    final res = await _post(
      Uri.parse('${AppConfig.baseUrl}/api/subscriptions/cancel'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'cancelSubscription');
    return SubscriptionState.fromStatusJson(
      jsonDecode(res.body) as Map<String, dynamic>,
    );
  }

  static Future<void> retrySubscriptionPayment() async {
    final res = await _post(
      Uri.parse('${AppConfig.baseUrl}/api/subscriptions/retry-payment'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'retrySubscriptionPayment');
  }

  // ── Notifications ──────────────────────────────────────────────────────────

  static Future<void> registerDevice({
    required String token,
    required String platform,
    required String deviceId,
    String? appVersion,
    String? locale,
  }) async {
    final res = await _post(
      Uri.parse('${AppConfig.baseUrl}/api/notifications/devices'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({
        'token': token,
        'platform': platform,
        'deviceId': deviceId,
        if (appVersion != null) 'appVersion': appVersion,
        if (locale != null) 'locale': locale,
      }),
    );
    if (res.statusCode != 204)
      throw ApiException.fromResponse(res, 'registerDevice failed');
  }

  static Future<void> unregisterDevice(String deviceId) async {
    final res = await _delete(
      Uri.parse('${AppConfig.baseUrl}/api/notifications/devices/$deviceId'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 204)
      throw ApiException.fromResponse(res, 'unregisterDevice failed');
  }

  static Future<NotificationPreferences> fetchNotificationPreferences() async {
    final res = await _get(
      Uri.parse('${AppConfig.baseUrl}/api/notifications/preferences'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'fetchNotificationPreferences failed');
    return NotificationPreferences.fromJson(
      jsonDecode(res.body) as Map<String, dynamic>,
    );
  }

  static Future<void> updateNotificationPreferences(
    NotificationPreferences prefs,
  ) async {
    final res = await _put(
      Uri.parse('${AppConfig.baseUrl}/api/notifications/preferences'),
      headers: await _authHeaders(json: true),
      body: jsonEncode(prefs.toJson()),
    );
    if (res.statusCode != 204)
      throw ApiException.fromResponse(res, 'updateNotificationPreferences failed');
  }

  /// What the server has decided to say to this user right now: not dismissed, not
  /// expired, highest priority first. The app renders it — it does not decide when
  /// any of it is due.
  static Future<NotificationFeedDto> fetchNotificationFeed() async {
    final res = await _get(
      Uri.parse('${AppConfig.baseUrl}/api/notifications/feed'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'fetchNotificationFeed failed');
    return NotificationFeedDto.fromJson(
      jsonDecode(res.body) as Map<String, dynamic>,
    );
  }

  /// One page of the whole notification history, newest first — what the
  /// notifications screen lists. Unlike the feed this keeps everything: a card
  /// dismissed off the home deck is still something the app said, and so is one
  /// past its expiry, which only ever governed how long a *card* was worth drawing.
  static Future<NotificationHistoryDto> fetchNotificationHistory({
    int page = 0,
    int pageSize = kNotificationPageSize,
  }) async {
    final res = await _get(
      Uri.parse(
        '${AppConfig.baseUrl}/api/notifications/history?page=$page&pageSize=$pageSize',
      ),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'fetchNotificationHistory failed');
    return NotificationHistoryDto.fromJson(
      jsonDecode(res.body) as Map<String, dynamic>,
    );
  }

  /// Marks everything unread as seen — what opening the notifications screen means.
  /// Idempotent server-side, and `read_at` is first-seen, so calling it twice is free.
  static Future<void> markNotificationsRead() async {
    final res = await _post(
      Uri.parse('${AppConfig.baseUrl}/api/notifications/read'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 204) {
      throw ApiException.fromResponse(res, 'markNotificationsRead failed');
    }
  }

  /// Dismisses one notification for good. 404 means it was already gone (dismissed
  /// on another device, or expired between the fetch and the tap), which is the
  /// outcome the caller wanted anyway — so it is not treated as a failure.
  static Future<void> dismissNotification(String id) async {
    final res = await _post(
      Uri.parse('${AppConfig.baseUrl}/api/notifications/$id/dismiss'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 204 && res.statusCode != 404) {
      throw ApiException.fromResponse(res, 'dismissNotification failed');
    }
  }

  /// Marks one notification read without dismissing it — what tapping its push
  /// means: the user engaged with *that* card specifically, so its share of the
  /// unread badge clears, but it can still have more to say (a review deck that
  /// isn't empty yet) and stays on the home deck. 404 means it was already read
  /// or gone, which a push tap treats the same as success — see [PushRouter].
  static Future<void> markNotificationRead(String id) async {
    final res = await _post(
      Uri.parse('${AppConfig.baseUrl}/api/notifications/$id/read'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 204 && res.statusCode != 404) {
      throw ApiException.fromResponse(res, 'markNotificationRead failed');
    }
  }

  /// Dev-only — see api's NOTIFICATIONS_TEST_ENDPOINT_ENABLED. Sends a test
  /// push to every device registered to the current user.
  static Future<int> sendTestNotification() async {
    final res = await _post(
      Uri.parse('${AppConfig.baseUrl}/api/notifications/test'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'sendTestNotification failed');
    return (jsonDecode(res.body) as Map<String, dynamic>)['delivered'] as int;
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
