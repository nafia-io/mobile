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

class RoundUpsSchedule {
  final String interval;
  final int? weeklyDay;
  final String? monthlyTiming;

  const RoundUpsSchedule({
    required this.interval,
    this.weeklyDay,
    this.monthlyTiming,
  });

  factory RoundUpsSchedule.fromJson(Map<String, dynamic> json) =>
      RoundUpsSchedule(
        interval: json['interval'] as String,
        weeklyDay: (json['weeklyDay'] as num?)?.toInt(),
        monthlyTiming: json['monthlyTiming'] as String?,
      );

  String get label {
    if (interval == 'weekly') {
      const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
      final day = weeklyDay != null
          ? days[(weeklyDay! - 1).clamp(0, 6)]
          : 'week';
      return 'Weekly · $day';
    }
    if (monthlyTiming == 'beginning') return 'Monthly · 1st';
    return 'Monthly · End';
  }
}

class RoundUpsHistoryEntry {
  final String transactionId;
  final String merchant;
  final String accountId;
  final String accountName;
  final int spentAmountCents;
  final int roundUpAmountCents;
  final int occurredAt;

  const RoundUpsHistoryEntry({
    required this.transactionId,
    required this.merchant,
    required this.accountId,
    required this.accountName,
    required this.spentAmountCents,
    required this.roundUpAmountCents,
    required this.occurredAt,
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
      );

  DateTime get occurredAtDate =>
      DateTime.fromMillisecondsSinceEpoch(occurredAt);

  String centsToCurrency(int cents) =>
      '\$${(cents / 100.0).toStringAsFixed(2)}';

  String get spentLabel => centsToCurrency(spentAmountCents);

  String get roundUpLabel => centsToCurrency(roundUpAmountCents);
}

class RoundUpsOverview {
  final bool hasSetup;
  final int accumulatedTotalCents;
  final int? nextChargeAt;
  final RoundUpsSchedule? schedule;
  final List<RoundUpsConnectedAccount> connectedAccounts;
  final List<RoundUpsConnectedAccount> selectedAccounts;
  final Map<String, int> accumulationsByAccountCents;
  final List<RoundUpsHistoryEntry> history;

  const RoundUpsOverview({
    required this.hasSetup,
    required this.accumulatedTotalCents,
    this.nextChargeAt,
    this.schedule,
    this.connectedAccounts = const [],
    this.selectedAccounts = const [],
    this.accumulationsByAccountCents = const {},
    this.history = const [],
  });

  factory RoundUpsOverview.fromJson(Map<String, dynamic> json) {
    final rawMap =
        (json['accumulationsByAccountCents'] as Map<String, dynamic>?);
    return RoundUpsOverview(
      hasSetup: json['hasSetup'] as bool? ?? false,
      accumulatedTotalCents:
          (json['accumulatedTotalCents'] as num?)?.toInt() ?? 0,
      nextChargeAt: (json['nextChargeAt'] as num?)?.toInt(),
      schedule: json['schedule'] == null
          ? null
          : RoundUpsSchedule.fromJson(json['schedule'] as Map<String, dynamic>),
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
      accumulationsByAccountCents: {
        for (final entry in (rawMap ?? {}).entries)
          entry.key: (entry.value as num).toInt(),
      },
      history: ((json['history'] as List<dynamic>?) ?? [])
          .map((e) => RoundUpsHistoryEntry.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }

  String get accumulatedLabel =>
      '\$${(accumulatedTotalCents / 100.0).toStringAsFixed(2)}';

  DateTime? get nextChargeDate => nextChargeAt == null
      ? null
      : DateTime.fromMillisecondsSinceEpoch(nextChargeAt!);
}
