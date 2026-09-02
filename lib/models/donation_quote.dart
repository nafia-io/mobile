import '../utils/currency_format.dart';

/// What a donation will cost and where every cent of it goes, quoted by the server
/// before the donor confirms.
///
/// A donation is charged in the **fund's** currency where the platform can hold it, so
/// the masjid receives its own currency with nothing converted and only Nafia's cut ever
/// crosses a currency. That means a donor giving in some other currency needs the
/// converted figure and the rate up front rather than meeting them on their statement.
/// Fee figures come from the server too — the screen used to apply a hardcoded 3.5%,
/// which could silently drift from what was actually taken.
class DonationQuote {
  /// What the donor typed, in [enteredCurrency]'s minor units.
  final int enteredAmount;
  final String enteredCurrency;

  /// What will actually be charged, in [chargeCurrency] minor units.
  final int chargeAmount;
  final String chargeCurrency;

  /// [enteredCurrency] → [chargeCurrency]. Null when no conversion was needed.
  final double? exchangeRate;

  /// Stripe's fee — shown whether or not the donation is what pays it.
  final int processingFeeAmount;

  /// Nafia's cut for running the platform.
  final int platformFeeAmount;

  /// What lands in the masjid's account.
  final int fundReceivesAmount;

  /// True when Nafia absorbs [processingFeeAmount] rather than the donation paying it.
  final bool processingFeeCoveredByPlatform;

  /// What the donor added on top so the masjid receives the full donation. Zero unless
  /// they asked to cover the fee — and zero even then when nothing is being deducted.
  final int coveredFeeAmount;

  const DonationQuote({
    required this.enteredAmount,
    required this.enteredCurrency,
    required this.chargeAmount,
    required this.chargeCurrency,
    this.exchangeRate,
    required this.processingFeeAmount,
    required this.platformFeeAmount,
    required this.fundReceivesAmount,
    required this.processingFeeCoveredByPlatform,
    this.coveredFeeAmount = 0,
  });

  factory DonationQuote.fromJson(Map<String, dynamic> json) => DonationQuote(
        enteredAmount: (json['enteredAmount'] as num).toInt(),
        enteredCurrency: json['enteredCurrency'] as String? ?? kDefaultCurrency,
        chargeAmount: (json['chargeAmount'] as num).toInt(),
        chargeCurrency: json['chargeCurrency'] as String? ?? kDefaultCurrency,
        exchangeRate: (json['exchangeRate'] as num?)?.toDouble(),
        processingFeeAmount: (json['processingFeeAmount'] as num?)?.toInt() ?? 0,
        platformFeeAmount: (json['platformFeeAmount'] as num?)?.toInt() ?? 0,
        fundReceivesAmount: (json['fundReceivesAmount'] as num?)?.toInt() ?? 0,
        processingFeeCoveredByPlatform:
            json['processingFeeCoveredByPlatform'] as bool? ?? true,
        coveredFeeAmount: (json['coveredFeeAmount'] as num?)?.toInt() ?? 0,
      );

  /// True when the donor's money is converted before we charge it.
  bool get isConverted => exchangeRate != null;

  String get enteredLabel => formatMinorUnits(enteredAmount, enteredCurrency);
  String get chargeLabel => formatMinorUnits(chargeAmount, chargeCurrency);
  String get processingFeeLabel =>
      formatMinorUnits(processingFeeAmount, chargeCurrency);
  String get platformFeeLabel =>
      formatMinorUnits(platformFeeAmount, chargeCurrency);
  String get fundReceivesLabel =>
      formatMinorUnits(fundReceivesAmount, chargeCurrency);

  /// Everything taken out of the charge, however it is split.
  int get totalFeeAmount => processingFeeAmount + platformFeeAmount;

  String get totalFeeLabel => formatMinorUnits(totalFeeAmount, chargeCurrency);

  /// `1 <entered> ≈ X <charge>`, for showing the rate rather than only its result.
  String? get rateLabel {
    final rate = exchangeRate;
    if (rate == null) return null;
    return '1 ${enteredCurrency.toUpperCase()} ≈ '
        '${formatAmount(rate, chargeCurrency, decimalDigits: 4)}';
  }

  String get coveredFeeLabel =>
      formatMinorUnits(coveredFeeAmount, chargeCurrency);

  /// The fee as a fraction of the charge. Informational only — the amount a donor adds
  /// to cover it is [coveredFeeAmount], which is larger, because grossing up divides by
  /// `1 - rate` rather than multiplying by it.
  double get feeRate => chargeAmount <= 0 ? 0 : totalFeeAmount / chargeAmount;
}
