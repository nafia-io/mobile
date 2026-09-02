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
  });

  double get monthlyAmount {
    switch (frequency) {
      case 'WEEKLY':
        return lastAmount * 52.0 / 12.0;
      case 'BIWEEKLY':
        return lastAmount * 26.0 / 12.0;
      case 'SEMI_MONTHLY':
        return lastAmount * 2.0;
      default:
        return lastAmount;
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
    );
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
