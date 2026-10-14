/// Which metal the nisab threshold is measured against.
enum NisabBasis { gold, silver }

/// What the Zakat tab shows: where the hawl (the lunar year a person's wealth
/// must stay above nisab) stands, and today's nisab thresholds.
///
/// There is no backend for this yet — [ZakatOverview.sample] is a placeholder
/// the tab renders until one exists. Nothing here is computed from the user's
/// accounts; the shape is what the screen needs, so a real response can replace
/// the sample without touching the widgets.
class ZakatOverview {
  /// The month of the hawl the user is in (1-based), out of [hawlMonths].
  final int hawlMonth;
  final int hawlMonths;

  /// Whether the user's zakatable wealth is currently at or above nisab.
  final bool aboveNisab;

  /// The date zakat falls due, already written in the Hijri calendar.
  final String dueHijri;

  /// The currency [goldValue] and [silverValue] are expressed in.
  final String currency;

  /// Grams of gold / silver that make up the nisab.
  final int goldGrams;
  final int silverGrams;

  /// Today's value of those grams, in [currency].
  final double goldValue;
  final double silverValue;

  /// When the spot prices were last refreshed, as the label to show.
  final String updatedLabel;

  /// The metal Nafia applies; the other is shown for transparency.
  final NisabBasis basis;

  const ZakatOverview({
    required this.hawlMonth,
    required this.hawlMonths,
    required this.aboveNisab,
    required this.dueHijri,
    required this.currency,
    required this.goldGrams,
    required this.silverGrams,
    required this.goldValue,
    required this.silverValue,
    required this.updatedLabel,
    required this.basis,
  });

  int get monthsRemaining =>
      (hawlMonths - hawlMonth).clamp(0, hawlMonths).toInt();

  /// Placeholder data for the design — see the class comment.
  static const ZakatOverview sample = ZakatOverview(
    hawlMonth: 7,
    hawlMonths: 12,
    aboveNisab: true,
    dueHijri: '18 Jumada I 1448',
    currency: 'USD',
    goldGrams: 85,
    silverGrams: 595,
    goldValue: 12000,
    silverValue: 1650,
    updatedLabel: '9:42 AM',
    basis: NisabBasis.silver,
  );
}
