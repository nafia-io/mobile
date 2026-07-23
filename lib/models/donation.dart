import '../utils/currency_format.dart';

class SavedPaymentMethod {
  final String paymentMethodId;
  final String brand; // 'visa', 'mastercard', etc.
  final String last4;
  final int expMonth;
  final int expYear;

  const SavedPaymentMethod({
    required this.paymentMethodId,
    required this.brand,
    required this.last4,
    required this.expMonth,
    required this.expYear,
  });

  factory SavedPaymentMethod.fromJson(Map<String, dynamic> json) =>
      SavedPaymentMethod(
        paymentMethodId: json['paymentMethodId'] as String,
        brand: json['brand'] as String,
        last4: json['last4'] as String,
        expMonth: (json['expMonth'] as num).toInt(),
        expYear: (json['expYear'] as num).toInt(),
      );

  /// e.g. "Visa"
  String get brandLabel {
    switch (brand.toLowerCase()) {
      case 'visa':
        return 'Visa';
      case 'mastercard':
        return 'Mastercard';
      case 'amex':
        return 'Amex';
      case 'discover':
        return 'Discover';
      default:
        return brand[0].toUpperCase() + brand.substring(1);
    }
  }
}

class RecurringDonation {
  final String id;
  final int amount; // cents
  final String currency;
  final String interval; // 'weekly' | 'monthly'
  final int? weeklyDay; // 1=Mon … 7=Sun
  final String? monthlyTiming; // 'beginning' | 'end'
  final String masjidName;
  final String fundName;
  final String paymentMethodId;
  final bool active;
  final int createdAt; // epoch millis

  const RecurringDonation({
    required this.id,
    required this.amount,
    required this.currency,
    required this.interval,
    this.weeklyDay,
    this.monthlyTiming,
    required this.masjidName,
    required this.fundName,
    required this.paymentMethodId,
    required this.active,
    required this.createdAt,
  });

  factory RecurringDonation.fromJson(Map<String, dynamic> json) =>
      RecurringDonation(
        id: json['id'] as String,
        amount: (json['amount'] as num).toInt(),
        currency: json['currency'] as String,
        interval: json['interval'] as String,
        weeklyDay: json['weeklyDay'] as int?,
        monthlyTiming: json['monthlyTiming'] as String?,
        masjidName: json['masjidName'] as String,
        fundName: json['fundName'] as String,
        paymentMethodId: json['paymentMethodId'] as String,
        active: json['active'] as bool,
        createdAt: (json['createdAt'] as num).toInt(),
      );

  String get formattedAmount => formatMinorUnits(amount, currency);

  String get intervalLabel {
    if (interval == 'weekly') {
      const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
      final day = weeklyDay != null
          ? days[(weeklyDay! - 1).clamp(0, 6)]
          : 'weekly';
      return 'Every $day';
    } else {
      if (monthlyTiming == 'beginning') return 'Monthly · 1st';
      if (monthlyTiming == 'end') return 'Monthly · Last day';
      return 'Monthly';
    }
  }

  RecurringDonation copyWith({int? amount, String? paymentMethodId}) =>
      RecurringDonation(
        id: id,
        amount: amount ?? this.amount,
        currency: currency,
        interval: interval,
        weeklyDay: weeklyDay,
        monthlyTiming: monthlyTiming,
        masjidName: masjidName,
        fundName: fundName,
        paymentMethodId: paymentMethodId ?? this.paymentMethodId,
        active: active,
        createdAt: createdAt,
      );
}

class DonationResponse {
  final String id;
  final int? charityOrganizationId;
  final int? fundId;
  final String? fundLabel;
  final int amount; // cents
  final String currency;
  final String status;
  final int? createdAt; // epoch millis

  const DonationResponse({
    required this.id,
    this.charityOrganizationId,
    this.fundId,
    this.fundLabel,
    required this.amount,
    required this.currency,
    required this.status,
    this.createdAt,
  });

  factory DonationResponse.fromJson(Map<String, dynamic> json) =>
      DonationResponse(
        id: json['id'] as String,
        charityOrganizationId: (json['charityOrganizationId'] as num?)?.toInt(),
        fundId: (json['fundId'] as num?)?.toInt(),
        fundLabel: json['fundLabel'] as String?,
        amount: (json['amount'] as num).toInt(),
        currency: json['currency'] as String,
        status: json['status'] as String,
        createdAt: (json['createdAt'] as num?)?.toInt(),
      );

  String get formattedAmount => formatMinorUnits(amount, currency);

  DateTime? get createdAtDate => createdAt != null
      ? DateTime.fromMillisecondsSinceEpoch(createdAt!)
      : null;
}
