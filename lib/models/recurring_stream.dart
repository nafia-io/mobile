class RecurringStream {
  final String streamId;
  final String merchantName;
  final String description;
  final String? category;
  final String frequency;
  final double lastAmount;
  final double averageAmount;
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
    switch (frequency) {
      case 'WEEKLY':
        return lastDate.add(const Duration(days: 7));
      case 'BIWEEKLY':
        return lastDate.add(const Duration(days: 14));
      case 'SEMI_MONTHLY':
        return lastDate.add(const Duration(days: 15));
      case 'MONTHLY':
        return DateTime(lastDate.year, lastDate.month + 1, lastDate.day);
      default:
        return lastDate.add(const Duration(days: 30));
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
  final double totalMonthlyOutflow;

  const RecurringStreamsDto({
    required this.outflowStreams,
    required this.inflowStreams,
    required this.totalMonthlyOutflow,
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
    );
  }
}
