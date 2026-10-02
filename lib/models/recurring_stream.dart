import '../utils/calendar_date.dart';
import '../utils/currency_format.dart';

class RecurringStream {
  final String streamId;
  final String merchantName;
  final String description;
  final String? category;
  final String frequency;
  final double lastAmount;
  final double averageAmount;

  /// Currency of [lastAmount] / [averageAmount] (Plaid). Null on a stream cached
  /// before this was captured — rows render it natively, so fall back to the
  /// reporting currency's symbol at the call site.
  final String? isoCurrencyCode;
  final bool isActive;
  final String status;
  final DateTime lastDate;
  final DateTime firstDate;
  final String accountId;

  /// `SUBSCRIPTION` or `BILL`, decided server-side from the charge's category.
  /// An older server doesn't send it — everything is then a subscription,
  /// which is what the screen showed before the split existed.
  final String kind;

  /// The merchant's own logo, taken from the user's synced transactions. Null
  /// when Plaid has none for it — [MerchantLogo] then draws initials.
  final String? logoUrl;

  /// Everything paid to this stream so far, in [isoCurrencyCode]. Null when
  /// Plaid listed no charges to total (unknown — not zero).
  final double? totalSpent;

  /// How many charges [totalSpent] covers.
  final int chargeCount;

  /// [lastAmount] converted server-side into the response's reporting
  /// currency; null when that currency can't be converted (or an older
  /// server). Read it through [amountIn], never directly.
  final double? lastAmountConverted;

  const RecurringStream({
    required this.streamId,
    required this.merchantName,
    required this.description,
    this.category,
    required this.frequency,
    required this.lastAmount,
    required this.averageAmount,
    this.isoCurrencyCode,
    required this.isActive,
    required this.status,
    required this.lastDate,
    required this.firstDate,
    required this.accountId,
    this.kind = 'SUBSCRIPTION',
    this.logoUrl,
    this.totalSpent,
    this.chargeCount = 0,
    this.lastAmountConverted,
  });

  bool get isBill => kind == 'BILL';

  /// What to call this charge. Plaid sometimes can't name a stream at all
  /// (blank merchant *and* description), so fall through to [fallback] — the
  /// caller's category label — rather than draw an empty row title.
  String displayName([String? fallback]) {
    final merchant = merchantName.trim();
    if (merchant.isNotEmpty) return merchant;
    final desc = description.trim();
    if (desc.isNotEmpty) return desc;
    final f = fallback?.trim();
    return (f != null && f.isNotEmpty) ? f : 'Recurring charge';
  }

  /// [lastAmount] in [reportingCurrency], or null when it can't be expressed
  /// there. Same-currency (or an older server with no conversion) needs none,
  /// so those never come back null.
  double? amountIn(String? reportingCurrency) {
    final converted = lastAmountConverted;
    if (converted != null) return converted;
    final iso = isoCurrencyCode;
    if (iso == null ||
        reportingCurrency == null ||
        normalizeCurrencyCode(iso) ==
            normalizeCurrencyCode(reportingCurrency)) {
      return lastAmount;
    }
    return null;
  }

  /// Per-month figure for [amountIn] — null on the same terms.
  double? monthlyIn(String? reportingCurrency) {
    final a = amountIn(reportingCurrency);
    return a == null ? null : _monthlyOf(a, frequency);
  }

  /// Days between consecutive charges, as [nextExpectedDate] steps them.
  int get periodDays {
    switch (frequency) {
      case 'WEEKLY':
        return 7;
      case 'BIWEEKLY':
        return 14;
      case 'SEMI_MONTHLY':
        return 15;
      default:
        return 30;
    }
  }

  /// Whole calendar days from [today] to the next expected charge; negative
  /// once it's past. [today] is passed in (a local-midnight date) so the
  /// whole screen agrees on one "now".
  int daysUntilNext(DateTime today) =>
      calendarDaysBetween(today, nextExpectedDate);

  /// Active, still-detected — what the screen lists. A tombstoned stream is
  /// one Plaid has stopped seeing charges for.
  bool get isLive => isActive && status != 'TOMBSTONED';

  /// The next charge lands within [days] days (inclusive), today included.
  bool isDueWithin(DateTime today, int days) {
    final d = daysUntilNext(today);
    return d >= 0 && d <= days;
  }

  /// The latest charge posted within the last [days] days (inclusive).
  bool paidWithin(DateTime today, int days) {
    final ago = calendarDaysBetween(lastDate, today);
    return ago >= 0 && ago <= days;
  }

  /// This billing period's charge has already come in: the last one is
  /// younger than one period. A charge that's overdue by Plaid's schedule
  /// isn't "paid" — it may simply not have posted yet.
  bool isPaidThisCycle(DateTime today) {
    final ago = calendarDaysBetween(lastDate, today);
    return ago >= 0 && ago < periodDays;
  }

  /// Whole months from [firstDate] to [today], for "1 yr 2 mo".
  int tenureMonths(DateTime today) {
    var m = (today.year - firstDate.year) * 12 + today.month - firstDate.month;
    if (today.day < firstDate.day) m -= 1;
    return m < 0 ? 0 : m;
  }

  double get monthlyAmount => _monthlyOf(lastAmount, frequency);

  static double _monthlyOf(double amount, String frequency) {
    switch (frequency) {
      case 'WEEKLY':
        return amount * 52.0 / 12.0;
      case 'BIWEEKLY':
        return amount * 26.0 / 12.0;
      case 'SEMI_MONTHLY':
        return amount * 2.0;
      default:
        return amount;
    }
  }

  DateTime get nextExpectedDate {
    // Calendar-part construction, never lastDate.add(Duration(days: n)): a Duration is
    // absolute-time arithmetic, so across a DST boundary "+7 days" lands on 23:00 or
    // 01:00 of an adjacent day rather than the same wall-clock date. lastDate is a
    // naive local-midnight parse of a server LocalDate, and this value is only ever
    // shown as a date, so day-count stepping through the constructor is what's meant.
    final d = lastDate;
    switch (frequency) {
      case 'WEEKLY':
        return DateTime(d.year, d.month, d.day + 7);
      case 'BIWEEKLY':
        return DateTime(d.year, d.month, d.day + 14);
      case 'SEMI_MONTHLY':
        return DateTime(d.year, d.month, d.day + 15);
      case 'MONTHLY':
        return DateTime(d.year, d.month + 1, d.day);
      default:
        return DateTime(d.year, d.month, d.day + 30);
    }
  }

  String get frequencyLabel {
    switch (frequency) {
      case 'WEEKLY':
        return 'Weekly';
      case 'BIWEEKLY':
        return 'Biweekly';
      case 'SEMI_MONTHLY':
        return 'Twice monthly';
      case 'MONTHLY':
        return 'Monthly';
      default:
        return 'Recurring';
    }
  }

  factory RecurringStream.fromJson(Map<String, dynamic> json) {
    return RecurringStream(
      streamId: json['streamId'] as String,
      merchantName: json['merchantName'] as String,
      description: json['description'] as String,
      category: json['category'] as String?,
      frequency: json['frequency'] as String,
      lastAmount: (json['lastAmount'] as num).toDouble(),
      averageAmount: (json['averageAmount'] as num).toDouble(),
      isoCurrencyCode: json['isoCurrencyCode'] as String?,
      isActive: json['isActive'] as bool,
      status: json['status'] as String,
      lastDate: DateTime.parse(json['lastDate'] as String),
      firstDate: DateTime.parse(json['firstDate'] as String),
      accountId: json['accountId'] as String,
      kind: json['kind'] as String? ?? 'SUBSCRIPTION',
      logoUrl: (json['logoUrl'] as String?)?.trim().isEmpty ?? true
          ? null
          : json['logoUrl'] as String,
      totalSpent: (json['totalSpent'] as num?)?.toDouble(),
      chargeCount: (json['chargeCount'] as num?)?.toInt() ?? 0,
      lastAmountConverted: (json['lastAmountConverted'] as num?)?.toDouble(),
    );
  }
}

/// A sum over some streams, in the reporting currency. [incomplete] is true
/// when a stream couldn't be converted, so [amount] is understated and the UI
/// shows "—" — the contract every aggregate in the app follows.
class RecurringSum {
  final double amount;
  final bool incomplete;

  const RecurringSum(this.amount, {this.incomplete = false});

  /// Per-month total of [streams] (each normalised by its own frequency).
  factory RecurringSum.monthly(
    Iterable<RecurringStream> streams,
    String? reportingCurrency,
  ) => _fold(streams, (s) => s.monthlyIn(reportingCurrency));

  /// What [streams] cost on their next charge each — not normalised, since a
  /// "due this week" total is about the charges themselves.
  factory RecurringSum.charges(
    Iterable<RecurringStream> streams,
    String? reportingCurrency,
  ) => _fold(streams, (s) => s.amountIn(reportingCurrency));

  static RecurringSum _fold(
    Iterable<RecurringStream> streams,
    double? Function(RecurringStream) value,
  ) {
    var total = 0.0;
    var incomplete = false;
    for (final s in streams) {
      final v = value(s);
      if (v == null) {
        if (s.lastAmount != 0) incomplete = true;
      } else {
        total += v;
      }
    }
    return RecurringSum(total, incomplete: incomplete);
  }
}

class RecurringStreamsDto {
  final List<RecurringStream> outflowStreams;
  final List<RecurringStream> inflowStreams;

  /// Active-subscription monthly total, converted server-side into [currency]
  /// (the user's reporting currency).
  final double totalMonthlyOutflow;

  /// The reporting currency [totalMonthlyOutflow] is in; null on an older server.
  final String? currency;

  /// True when a subscription's currency couldn't be converted, so
  /// [totalMonthlyOutflow] is understated — the screen shows "—" for it.
  final bool totalOutflowIncomplete;

  const RecurringStreamsDto({
    required this.outflowStreams,
    required this.inflowStreams,
    required this.totalMonthlyOutflow,
    this.currency,
    this.totalOutflowIncomplete = false,
  });

  factory RecurringStreamsDto.fromJson(Map<String, dynamic> json) {
    return RecurringStreamsDto(
      outflowStreams: (json['outflowStreams'] as List)
          .map((e) => RecurringStream.fromJson(e as Map<String, dynamic>))
          .toList(),
      inflowStreams: (json['inflowStreams'] as List)
          .map((e) => RecurringStream.fromJson(e as Map<String, dynamic>))
          .toList(),
      totalMonthlyOutflow: (json['totalMonthlyOutflow'] as num).toDouble(),
      currency: json['currency'] as String?,
      totalOutflowIncomplete: json['totalOutflowIncomplete'] as bool? ?? false,
    );
  }
}
