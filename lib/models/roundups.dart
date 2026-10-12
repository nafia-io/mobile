import 'tax_receipt.dart';
import '../utils/currency_format.dart';

class RoundUpsConnectedAccount {
  final String accountId;
  final String name;
  final String? officialName;
  final String? mask;
  final String type;
  final bool selected;

  const RoundUpsConnectedAccount({
    required this.accountId,
    required this.name,
    this.officialName,
    this.mask,
    required this.type,
    required this.selected,
  });

  factory RoundUpsConnectedAccount.fromJson(Map<String, dynamic> json) => RoundUpsConnectedAccount(
    accountId: json['accountId'] as String,
    name: json['name'] as String,
    officialName: json['officialName'] as String?,
    mask: json['mask'] as String?,
    type: json['type'] as String,
    selected: json['selected'] as bool? ?? false,
  );
}

class RoundUpsAllocation {
  final int fundId;
  final String fundLabel;
  final int organizationId;
  final String organizationName;
  final double percent;

  /// Whether this fund's charity gives tax receipts, and for which country. Null from a server
  /// that predates them.
  final TaxReceiptInfo? taxReceipts;

  const RoundUpsAllocation({
    required this.fundId,
    required this.fundLabel,
    required this.organizationId,
    required this.organizationName,
    required this.percent,
    this.taxReceipts,
  });

  factory RoundUpsAllocation.fromJson(Map<String, dynamic> json) => RoundUpsAllocation(
    fundId: (json['fundId'] as num).toInt(),
    fundLabel: json['fundLabel'] as String,
    organizationId: (json['organizationId'] as num).toInt(),
    organizationName: json['organizationName'] as String,
    percent: (json['percent'] as num).toDouble(),
    taxReceipts: json['taxReceipts'] == null
        ? null
        : TaxReceiptInfo.fromJson(json['taxReceipts'] as Map<String, dynamic>),
  );
}

class RoundUpsHistoryEntry {
  final String transactionId;
  final String merchant;
  final String accountId;
  final String accountName;
  final int spentAmountCents;
  final int roundUpAmountCents;
  final int occurredAt;
  final String status; // 'PENDING' | 'COLLECTED'
  final String? categoryIconUrl;

  /// The purchase's own currency — not necessarily what the round-up is charged in.
  final String currency;

  const RoundUpsHistoryEntry({
    required this.transactionId,
    required this.merchant,
    required this.accountId,
    required this.accountName,
    required this.spentAmountCents,
    required this.roundUpAmountCents,
    required this.occurredAt,
    required this.status,
    this.categoryIconUrl,
    this.currency = kDefaultCurrency,
  });

  factory RoundUpsHistoryEntry.fromJson(Map<String, dynamic> json) => RoundUpsHistoryEntry(
    transactionId: json['transactionId'] as String,
    merchant: json['merchant'] as String,
    accountId: json['accountId'] as String,
    accountName: json['accountName'] as String,
    spentAmountCents: (json['spentAmountCents'] as num).toInt(),
    roundUpAmountCents: (json['roundUpAmountCents'] as num).toInt(),
    occurredAt: (json['occurredAt'] as num).toInt(),
    status: json['status'] as String? ?? 'PENDING',
    categoryIconUrl: json['categoryIconUrl'] as String?,
    currency: json['currency'] as String? ?? kDefaultCurrency,
  );

  DateTime get occurredAtDate => DateTime.fromMillisecondsSinceEpoch(occurredAt);

  String centsToCurrency(int cents) => formatMinorUnits(cents, currency);

  String get spentLabel => centsToCurrency(spentAmountCents);

  String get roundUpLabel => centsToCurrency(roundUpAmountCents);

  bool get isCollected => status == 'COLLECTED';
}

class RoundUpsTransferHistoryEntry {
  final String id;
  final String attemptedOn; // ISO local date, e.g. "2026-08-04"
  final int totalCents;
  final String status; // SUCCEEDED | FAILED | SKIPPED_BELOW_MINIMUM
  final String? failureReason;

  /// What [totalCents] was charged in.
  final String currency;

  const RoundUpsTransferHistoryEntry({
    required this.id,
    required this.attemptedOn,
    required this.totalCents,
    required this.status,
    this.failureReason,
    this.currency = kDefaultCurrency,
  });

  factory RoundUpsTransferHistoryEntry.fromJson(Map<String, dynamic> json) => RoundUpsTransferHistoryEntry(
    id: json['id'] as String,
    attemptedOn: json['attemptedOn'] as String,
    totalCents: (json['totalCents'] as num).toInt(),
    status: json['status'] as String,
    failureReason: json['failureReason'] as String?,
    currency: json['currency'] as String? ?? kDefaultCurrency,
  );

  String get totalLabel => formatMinorUnits(totalCents, currency);

  bool get isSkippedBelowMinimum => status == 'SKIPPED_BELOW_MINIMUM';

  bool get isSucceeded => status == 'SUCCEEDED';
}

/// One account's contribution to the pending round-up pile.
///
/// Round-ups accrue natively and are never converted on the sync path, so this is
/// what each account actually put in, in its own currency. [chargeMinorUnits] is
/// that amount in the currency we will charge — null when the rate source can't
/// cover it, in which case the money is carried over rather than guessed at.
class RoundUpAccountAccrual {
  const RoundUpAccountAccrual({
    required this.accountId,
    required this.accountName,
    required this.currency,
    required this.minorUnits,
    this.mask,
    this.chargeMinorUnits,
  });

  final String accountId;
  final String accountName;
  final String? mask;
  final String currency;
  final int minorUnits;
  final int? chargeMinorUnits;

  bool get unconvertible => chargeMinorUnits == null;

  /// `Checking ·· 4021` — the mask only when we have one.
  String get label => mask == null || mask!.isEmpty ? accountName : '$accountName ·· $mask';

  factory RoundUpAccountAccrual.fromJson(Map<String, dynamic> json) => RoundUpAccountAccrual(
    accountId: json['accountId'] as String? ?? '',
    accountName: json['accountName'] as String? ?? '',
    mask: json['mask'] as String?,
    currency: json['currency'] as String? ?? kDefaultCurrency,
    minorUnits: (json['minorUnits'] as num?)?.toInt() ?? 0,
    chargeMinorUnits: (json['chargeMinorUnits'] as num?)?.toInt(),
  );
}

const _monthNames = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

class RoundUpsOverview {
  final bool hasSetup;

  /// The *estimated* charge, in [currency], at the server's latest rates — never the
  /// exact amount that will be taken, since the charge re-reads rates on charge day.
  final int accumulatedTotalCents;

  /// What round-ups are charged in. Always USD: the platform is charged, then splits.
  final String currency;

  /// Raw accrual per currency, each in its own minor units.
  final Map<String, int> accumulatedByCurrency;

  /// ISO date of the first of the month [accumulatedTotalCents] covers, in the
  /// *user's* own zone (the server derives it from the request timezone). Null
  /// from a server that predates the month-scoped accrual.
  final String? accrualPeriodStart;

  /// What the charge on [nextChargeDate] will actually take: everything accrued
  /// before that charge's month.
  ///
  /// Not the same figure as [accumulatedTotalCents], and the difference is the
  /// point. From the 4th onward they agree — this month's pile is exactly what
  /// next month's charge takes. On the 1st through the 3rd they diverge: the
  /// headline has already reset to the new month while last month's closed book
  /// is still sitting there waiting for the 4th. Showing only one of the two is
  /// what made $30.20 look like a single month's spare change.
  final int nextChargeTotalCents;

  /// [nextChargeTotalCents] before conversion, per currency.
  final Map<String, int> nextChargeByCurrency;

  /// Whether [nextChargeTotalCents] is settled or still moving.
  ///
  /// It settles only once that charge's own month has begun — before then every
  /// purchase still to come joins it, so the figure would be wrong by the time it
  /// was taken. The date is shown either way; the **amount** only when this is
  /// true. Defaults true for a server that predates the flag, which is exactly
  /// the old behaviour.
  final bool nextChargeFinalized;

  /// Money from closed months that no charge collected — a failed charge, or one
  /// that never cleared the minimum. Reported apart from the accruing month
  /// because a single larger figure with nothing to explain it reads as a bug in
  /// the app rather than as a charge that did not go through.
  final int carriedOverTotalCents;
  final Map<String, int> carriedOverByCurrency;

  /// `FAILED` or `SKIPPED_BELOW_MINIMUM` — why it is still here. Null when
  /// nothing carried over.
  final String? carriedOverReason;

  /// ISO date of the attempt that left it behind, so the month can be named.
  final String? carriedOverSince;

  /// Buckets in the next charge with no rate today — carried over, not guessed.
  final Map<String, int> nextChargeUnconvertible;

  /// The rates behind [accumulatedTotalCents].
  final Map<String, double> estimatedRates;

  /// Accrued in a currency the server can't convert; carried over, not charged yet.
  final Map<String, int> unconvertible;
  final int minimumTransferCents;
  final int? nextReminderAt;
  final int? nextChargeAt;

  /// Where the pending pile came from, per account, natively denominated.
  final List<RoundUpAccountAccrual> accrualByAccount;

  /// The user's reporting currency and the accumulated total expressed in it.
  ///
  /// Informational only — the charge is debited in [currency], which the allocations
  /// decide. Null when the pair has no rate; show nothing rather than a guess.
  final String? reportingCurrency;
  final int? accumulatedReportingCents;

  /// True when the charge currency differs from what the user reports in, i.e. the
  /// only case where an "≈" equivalent tells them anything.
  bool get showsReportingEquivalent =>
      reportingCurrency != null && reportingCurrency!.toUpperCase() != currency.toUpperCase();

  /// `≈ ₹2,120`, or null when there is no rate to say it with.
  String? get accumulatedReportingLabel {
    if (!showsReportingEquivalent) return null;
    final cents = accumulatedReportingCents;
    if (cents == null) return null;
    return '≈ ${formatMinorUnits(cents, reportingCurrency)}';
  }

  final bool skipNextCharge;

  /// Round-ups were set up and then turned off. The setup is kept on the server,
  /// so setting up again starts from it.
  final bool turnedOff;

  /// Retries left on the current card after a declined charge; null when the
  /// last charge did not fail. Zero means only a new card can try again.
  final int? retriesRemaining;
  final int maxRetries;

  /// The last charge was declined and there is still money waiting for it.
  bool get chargeFailed => hasCarryOver && carriedOverReason == 'FAILED';

  bool get canRetry => chargeFailed && (retriesRemaining ?? 0) > 0;

  final List<RoundUpsAllocation> allocations;
  final List<RoundUpsConnectedAccount> connectedAccounts;
  final List<RoundUpsConnectedAccount> selectedAccounts;
  final List<RoundUpsHistoryEntry> history;
  final List<RoundUpsTransferHistoryEntry> transferHistory;

  const RoundUpsOverview({
    required this.hasSetup,
    required this.accumulatedTotalCents,
    this.currency = kDefaultCurrency,
    this.accumulatedByCurrency = const {},
    this.accrualPeriodStart,
    this.nextChargeTotalCents = 0,
    this.nextChargeByCurrency = const {},
    this.nextChargeFinalized = true,
    this.carriedOverTotalCents = 0,
    this.carriedOverByCurrency = const {},
    this.carriedOverReason,
    this.carriedOverSince,
    this.nextChargeUnconvertible = const {},
    this.estimatedRates = const {},
    this.unconvertible = const {},
    this.minimumTransferCents = 500,
    this.nextReminderAt,
    this.nextChargeAt,
    this.accrualByAccount = const [],
    this.reportingCurrency,
    this.accumulatedReportingCents,
    this.skipNextCharge = false,
    this.turnedOff = false,
    this.retriesRemaining,
    this.maxRetries = 3,
    this.allocations = const [],
    this.connectedAccounts = const [],
    this.selectedAccounts = const [],
    this.history = const [],
    this.transferHistory = const [],
  });

  factory RoundUpsOverview.fromJson(Map<String, dynamic> json) {
    return RoundUpsOverview(
      hasSetup: json['hasSetup'] as bool? ?? false,
      accumulatedTotalCents: (json['accumulatedTotalCents'] as num?)?.toInt() ?? 0,
      currency: json['currency'] as String? ?? kDefaultCurrency,
      accumulatedByCurrency: _minorUnitMap(json['accumulatedByCurrency']),
      accrualPeriodStart: json['accrualPeriodStart'] as String?,
      // Falls back to the accumulated total for a server that doesn't send this
      // yet: before the split those were the same number by definition.
      nextChargeTotalCents:
          (json['nextChargeTotalCents'] as num?)?.toInt() ?? (json['accumulatedTotalCents'] as num?)?.toInt() ?? 0,
      nextChargeByCurrency: _minorUnitMap(json['nextChargeByCurrency']),
      // Absent means an older server, which never withheld the figure.
      nextChargeFinalized: json['nextChargeFinalized'] as bool? ?? true,
      carriedOverTotalCents: (json['carriedOverTotalCents'] as num?)?.toInt() ?? 0,
      carriedOverByCurrency: _minorUnitMap(json['carriedOverByCurrency']),
      carriedOverReason: json['carriedOverReason'] as String?,
      carriedOverSince: json['carriedOverSince'] as String?,
      nextChargeUnconvertible: _minorUnitMap(json['nextChargeUnconvertible']),
      estimatedRates: _rateMap(json['estimatedRates']),
      unconvertible: _minorUnitMap(json['unconvertible']),
      minimumTransferCents: (json['minimumTransferCents'] as num?)?.toInt() ?? 500,
      nextReminderAt: (json['nextReminderAt'] as num?)?.toInt(),
      nextChargeAt: (json['nextChargeAt'] as num?)?.toInt(),
      accrualByAccount: ((json['accrualByAccount'] as List<dynamic>?) ?? const [])
          .map((e) => RoundUpAccountAccrual.fromJson(e as Map<String, dynamic>))
          .toList(),
      reportingCurrency: json['reportingCurrency'] as String?,
      accumulatedReportingCents: (json['accumulatedReportingCents'] as num?)?.toInt(),
      skipNextCharge: json['skipNextCharge'] as bool? ?? false,
      turnedOff: json['turnedOff'] as bool? ?? false,
      retriesRemaining: (json['retriesRemaining'] as num?)?.toInt(),
      maxRetries: (json['maxRetries'] as num?)?.toInt() ?? 3,
      allocations: ((json['allocations'] as List<dynamic>?) ?? [])
          .map((e) => RoundUpsAllocation.fromJson(e as Map<String, dynamic>))
          .toList(),
      connectedAccounts: ((json['connectedAccounts'] as List<dynamic>?) ?? [])
          .map((e) => RoundUpsConnectedAccount.fromJson(e as Map<String, dynamic>))
          .toList(),
      selectedAccounts: ((json['selectedAccounts'] as List<dynamic>?) ?? [])
          .map((e) => RoundUpsConnectedAccount.fromJson(e as Map<String, dynamic>))
          .toList(),
      history: ((json['history'] as List<dynamic>?) ?? [])
          .map((e) => RoundUpsHistoryEntry.fromJson(e as Map<String, dynamic>))
          .toList(),
      transferHistory: ((json['transferHistory'] as List<dynamic>?) ?? [])
          .map((e) => RoundUpsTransferHistoryEntry.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }

  String get accumulatedLabel => formatMinorUnits(accumulatedTotalCents, currency);

  String get nextChargeLabel => formatMinorUnits(nextChargeTotalCents, currency);

  String get minimumTransferLabel => formatMinorUnits(minimumTransferCents, currency);

  /// `Since Sep 1` — what the accumulated figure is scoped to. Null when the
  /// server didn't say, in which case the card falls back to a bare label.
  DateTime? get accrualPeriodStartDate {
    final raw = accrualPeriodStart;
    if (raw == null) return null;
    return DateTime.tryParse(raw);
  }

  /// True once the closed book waiting on the next charge is a *different*
  /// number from what is still accruing — i.e. the 1st through the 3rd, with
  /// last month unbilled. Everywhere else the two agree and repeating the
  /// figure twice on one card would just be noise.
  bool get nextChargeDiffersFromAccrual => nextChargeTotalCents != accumulatedTotalCents;

  /// Whether to print the next charge's **amount** at all. The date always shows;
  /// the amount waits until the month it covers has closed, because until then
  /// every further purchase changes it.
  bool get showsNextChargeAmount => nextChargeFinalized && nextChargeTotalCents > 0;

  bool get hasCarryOver => carriedOverTotalCents > 0;

  String get carriedOverLabel => formatMinorUnits(carriedOverTotalCents, currency);

  /// The month the stalled charge was attempted in — `August`, or null when the
  /// server sent no date to name it by.
  String? get carriedOverMonthLabel {
    final raw = carriedOverSince;
    if (raw == null) return null;
    final attempted = DateTime.tryParse(raw);
    if (attempted == null) return null;
    // The attempt on the 4th settles the month *before* it, which is the month
    // worth naming — "carried over from August", not "from September".
    final covered = DateTime(attempted.year, attempted.month - 1);
    return _monthNames[covered.month - 1];
  }

  /// One plain line explaining why money is still waiting. Deliberately never
  /// surfaces the stored Stripe failure text, which is written for us, not for
  /// the donor — and deliberately does **not** name the month, because whatever
  /// renders this already does ("Carried over from August"), and saying it twice
  /// in two lines reads as a copy bug.
  String? get carryOverExplanation {
    if (!hasCarryOver) return null;
    return switch (carriedOverReason) {
      'FAILED' => "That charge didn't go through, so it joins the next one.",
      'SKIPPED_BELOW_MINIMUM' => 'It was under the minimum, so it rolls into the next charge.',
      _ => 'It hasn’t been collected yet, so it joins the next charge.',
    };
  }

  /// True when the accrual spans more than one currency, or holds money we can't yet
  /// convert — the only cases where a single total needs explaining.
  bool get hasMixedCurrency => accumulatedByCurrency.length > 1 || unconvertible.isNotEmpty;

  /// Each accrued bucket rendered in its own currency, e.g. `[$12.30, £4.10]`.
  List<String> get accruedByCurrencyLabels {
    final entries = accumulatedByCurrency.entries.toList()..sort((a, b) => a.key.compareTo(b.key));
    return [for (final e in entries) formatMinorUnits(e.value, e.key)];
  }

  /// `1 GBP ≈ $1.2500` per converted bucket, so the estimate is inspectable rather
  /// than a number the user has to take on trust. The charge currency is excluded —
  /// its rate is always 1.
  List<String> get rateLabels {
    final entries = estimatedRates.entries.where((e) => e.key.toUpperCase() != currency.toUpperCase()).toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    return [for (final e in entries) '1 ${e.key.toUpperCase()} ≈ ${formatAmount(e.value, currency, decimalDigits: 4)}'];
  }

  List<String> get unconvertibleLabels {
    final entries = unconvertible.entries.toList()..sort((a, b) => a.key.compareTo(b.key));
    return [for (final e in entries) formatMinorUnits(e.value, e.key)];
  }

  /// Judged on what the next charge would actually take, never on what is still
  /// accruing — on the 2nd those are different piles, and warning about a
  /// shortfall in the one that is not being charged is simply wrong.
  /// Judged on the charge, never on what is still accruing — and only once that
  /// charge is settled. Warning about a shortfall in a figure that is still
  /// growing is a warning that may be wrong by the time it is read.
  bool get isBelowMinimum => nextChargeFinalized && nextChargeTotalCents < minimumTransferCents;

  /// The charge lands on the 4th **in the user's own timezone** — that is how
  /// `RoundUpTransferScheduler` picks who is due — and the server anchors
  /// [nextChargeAt] to midnight in that zone accordingly. So this must stay a
  /// *local* conversion: rendering the instant in UTC would put it back a day for
  /// anyone west of UTC, which is the bug that had the card reading "Sep 3" under a
  /// header saying "Charged on the 4th of each month".
  DateTime? get nextChargeDate => nextChargeAt == null ? null : DateTime.fromMillisecondsSinceEpoch(nextChargeAt!);

  DateTime? get nextReminderDate =>
      nextReminderAt == null ? null : DateTime.fromMillisecondsSinceEpoch(nextReminderAt!);
}

Map<String, int> _minorUnitMap(dynamic raw) {
  if (raw is! Map) return const {};
  return {
    for (final e in raw.entries)
      if (e.value is num) e.key as String: (e.value as num).toInt(),
  };
}

Map<String, double> _rateMap(dynamic raw) {
  if (raw is! Map) return const {};
  return {
    for (final e in raw.entries)
      if (e.value is num) e.key as String: (e.value as num).toDouble(),
  };
}
