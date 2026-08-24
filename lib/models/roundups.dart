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

  factory RoundUpsConnectedAccount.fromJson(Map<String, dynamic> json) =>
      RoundUpsConnectedAccount(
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

  const RoundUpsAllocation({
    required this.fundId,
    required this.fundLabel,
    required this.organizationId,
    required this.organizationName,
    required this.percent,
  });

  factory RoundUpsAllocation.fromJson(Map<String, dynamic> json) =>
      RoundUpsAllocation(
        fundId: (json['fundId'] as num).toInt(),
        fundLabel: json['fundLabel'] as String,
        organizationId: (json['organizationId'] as num).toInt(),
        organizationName: json['organizationName'] as String,
        percent: (json['percent'] as num).toDouble(),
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
  });

  factory RoundUpsHistoryEntry.fromJson(Map<String, dynamic> json) =>
      RoundUpsHistoryEntry(
        transactionId: json['transactionId'] as String,
        merchant: json['merchant'] as String,
        accountId: json['accountId'] as String,
        accountName: json['accountName'] as String,
        spentAmountCents: (json['spentAmountCents'] as num).toInt(),
        roundUpAmountCents: (json['roundUpAmountCents'] as num).toInt(),
        occurredAt: (json['occurredAt'] as num).toInt(),
        status: json['status'] as String? ?? 'PENDING',
        categoryIconUrl: json['categoryIconUrl'] as String?,
      );

  DateTime get occurredAtDate =>
      DateTime.fromMillisecondsSinceEpoch(occurredAt);

  String centsToCurrency(int cents) =>
      '\$${(cents / 100.0).toStringAsFixed(2)}';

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

  const RoundUpsTransferHistoryEntry({
    required this.id,
    required this.attemptedOn,
    required this.totalCents,
    required this.status,
    this.failureReason,
  });

  factory RoundUpsTransferHistoryEntry.fromJson(Map<String, dynamic> json) =>
      RoundUpsTransferHistoryEntry(
        id: json['id'] as String,
        attemptedOn: json['attemptedOn'] as String,
        totalCents: (json['totalCents'] as num).toInt(),
        status: json['status'] as String,
        failureReason: json['failureReason'] as String?,
      );

  String get totalLabel => '\$${(totalCents / 100.0).toStringAsFixed(2)}';

  bool get isSkippedBelowMinimum => status == 'SKIPPED_BELOW_MINIMUM';

  bool get isSucceeded => status == 'SUCCEEDED';
}

class RoundUpsOverview {
  final bool hasSetup;
  final int accumulatedTotalCents;
  final int minimumTransferCents;
  final int? nextReminderAt;
  final int? nextChargeAt;
  final bool skipNextCharge;
  final List<RoundUpsAllocation> allocations;
  final List<RoundUpsConnectedAccount> connectedAccounts;
  final List<RoundUpsConnectedAccount> selectedAccounts;
  final List<RoundUpsHistoryEntry> history;
  final List<RoundUpsTransferHistoryEntry> transferHistory;

  const RoundUpsOverview({
    required this.hasSetup,
    required this.accumulatedTotalCents,
    this.minimumTransferCents = 500,
    this.nextReminderAt,
    this.nextChargeAt,
    this.skipNextCharge = false,
    this.allocations = const [],
    this.connectedAccounts = const [],
    this.selectedAccounts = const [],
    this.history = const [],
    this.transferHistory = const [],
  });

  factory RoundUpsOverview.fromJson(Map<String, dynamic> json) {
    return RoundUpsOverview(
      hasSetup: json['hasSetup'] as bool? ?? false,
      accumulatedTotalCents:
          (json['accumulatedTotalCents'] as num?)?.toInt() ?? 0,
      minimumTransferCents:
          (json['minimumTransferCents'] as num?)?.toInt() ?? 500,
      nextReminderAt: (json['nextReminderAt'] as num?)?.toInt(),
      nextChargeAt: (json['nextChargeAt'] as num?)?.toInt(),
      skipNextCharge: json['skipNextCharge'] as bool? ?? false,
      allocations: ((json['allocations'] as List<dynamic>?) ?? [])
          .map((e) => RoundUpsAllocation.fromJson(e as Map<String, dynamic>))
          .toList(),
      connectedAccounts: ((json['connectedAccounts'] as List<dynamic>?) ?? [])
          .map(
            (e) => RoundUpsConnectedAccount.fromJson(e as Map<String, dynamic>),
          )
          .toList(),
      selectedAccounts: ((json['selectedAccounts'] as List<dynamic>?) ?? [])
          .map(
            (e) => RoundUpsConnectedAccount.fromJson(e as Map<String, dynamic>),
          )
          .toList(),
      history: ((json['history'] as List<dynamic>?) ?? [])
          .map((e) => RoundUpsHistoryEntry.fromJson(e as Map<String, dynamic>))
          .toList(),
      transferHistory: ((json['transferHistory'] as List<dynamic>?) ?? [])
          .map((e) =>
              RoundUpsTransferHistoryEntry.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }

  String get accumulatedLabel =>
      '\$${(accumulatedTotalCents / 100.0).toStringAsFixed(2)}';

  String get minimumTransferLabel =>
      '\$${(minimumTransferCents / 100.0).toStringAsFixed(2)}';

  bool get isBelowMinimum => accumulatedTotalCents < minimumTransferCents;

  DateTime? get nextChargeDate => nextChargeAt == null
      ? null
      : DateTime.fromMillisecondsSinceEpoch(nextChargeAt!);

  DateTime? get nextReminderDate => nextReminderAt == null
      ? null
      : DateTime.fromMillisecondsSinceEpoch(nextReminderAt!);
}
