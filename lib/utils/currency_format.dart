import 'dart:math' as math;

import 'package:intl/intl.dart';

/// The one place money is turned into text.
///
/// Users can link accounts in different currencies, so an amount is only correct
/// paired with the currency it is denominated in. Never `NumberFormat.currency(symbol: r'$')`
/// (asserts USD for everyone) and never `NumberFormat.simpleCurrency()` with no `name`
/// (takes the symbol from the *device* locale, so a EUR-locale user sees € on a USD
/// balance). Both come from here, with the currency threaded through.

/// The `null` / empty currency fallback. Matches the server convention
/// (`bank_transactions.iso_currency_code` NULL ⇒ USD), so a row that predates
/// currency capture still renders sensibly.
const String kDefaultCurrency = 'USD';

String _normalize(String? code) => (code == null || code.trim().isEmpty)
    ? kDefaultCurrency
    : code.trim().toUpperCase();

/// The normalized (uppercased, USD-defaulted) form of a currency code — the
/// canonical string every "is this row's currency the same as that one" check
/// in the app should compare against, e.g. deciding whether [currencyCodeLabel]
/// has anything to show.
String normalizeCurrencyCode(String? code) => _normalize(code);

/// `NumberFormat` construction parses a pattern and builds a symbol table, which is
/// wasteful to redo for every transaction row scrolling into view — so instances are
/// memoised per (currency, decimalDigits). The set of currencies a user holds is tiny.
final Map<String, NumberFormat> _cache = {};

/// Every dollar-denominated currency (USD, CAD, AUD, …) renders with the bare
/// `$` CLDR gives it in the root locale — deliberately, not an oversight. A
/// prefix like "CA$" disambiguates but reads as noise on every single amount
/// in the app, most of which aren't ambiguous at all (a user's reporting
/// currency is always one fixed currency; only a minority hold a
/// foreign-currency account). Where two dollar amounts really could sit side
/// by side — an account row, a transaction in a non-primary currency — call
/// [currencyCodeLabel] and show the ISO code once, near the amount, instead
/// of baking a symbol variant into every render of `$`.
NumberFormat _formatFor(String? currencyCode, int? decimalDigits) {
  final code = _normalize(currencyCode);
  return _cache.putIfAbsent(
    '$code/${decimalDigits ?? ''}',
    () => NumberFormat.simpleCurrency(name: code, decimalDigits: decimalDigits),
  );
}

/// Formats a major-unit amount (dollars, euros — not cents) in [currencyCode].
/// [decimalDigits] defaults to the currency's own convention (2 for USD, 0 for JPY).
String formatAmount(
  double amount,
  String? currencyCode, {
  int? decimalDigits,
}) => _formatFor(currencyCode, decimalDigits).format(amount);

/// The memoised `NumberFormat` itself, for a call site that formats many values and
/// wants to hold onto one instance. Prefer [formatAmount] for a single value.
NumberFormat currencyFormatFor(String? currencyCode, {int? decimalDigits}) =>
    _formatFor(currencyCode, decimalDigits);

/// A signed amount with an explicit leading `+` / `−` (for a transaction row, a delta).
String formatSignedAmount(double amount, String? currencyCode) {
  final sign = amount < 0 ? '−' : '+';
  return '$sign${formatAmount(amount.abs(), currencyCode)}';
}

/// Digits in a currency's minor unit. Two is only the *common* case: JPY and KRW
/// have none (a yen is already whole), and KWD/BHD/JOD/OMR/TND have three. Mirrors
/// the server's `MinorUnits.exponentOf`, which reads ISO-4217 from the JDK — `intl`
/// exposes no equivalent lookup, so the exceptions are listed and everything else
/// falls back to 2.
const Map<String, int> _minorUnitExponents = {
  'BIF': 0,
  'CLP': 0,
  'DJF': 0,
  'GNF': 0,
  'ISK': 0,
  'JPY': 0,
  'KMF': 0,
  'KRW': 0,
  'PYG': 0,
  'RWF': 0,
  'UGX': 0,
  'UYI': 0,
  'VND': 0,
  'VUV': 0,
  'XAF': 0,
  'XOF': 0,
  'XPF': 0,
  'BHD': 3,
  'IQD': 3,
  'JOD': 3,
  'KWD': 3,
  'LYD': 3,
  'OMR': 3,
  'TND': 3,
};

int minorUnitExponentFor(String? currencyCode) =>
    _minorUnitExponents[_normalize(currencyCode)] ?? 2;

/// A major-unit amount (dollars, whole yen) as minor units of [currencyCode].
/// Mirrors the server's `MinorUnits.toMinor` — `* 100` is wrong for JPY and KWD.
int toMinorUnits(double amount, String? currencyCode) =>
    (amount * math.pow(10, minorUnitExponentFor(currencyCode))).round();

/// Formats a minor-unit amount (cents, whole yen, fils) in [currencyCode].
///
/// Scaled by that currency's own exponent — dividing by a hardcoded 100 rendered a
/// ¥1,200 round-up as ¥12 and a 4.250 KWD one as 42.500 KWD.
String formatMinorUnits(int amountMinorUnits, String? currencyCode) {
  final exponent = minorUnitExponentFor(currencyCode);
  final divisor = math.pow(10, exponent).toDouble();
  return formatAmount(
    amountMinorUnits / divisor,
    currencyCode,
    decimalDigits: exponent,
  );
}

/// Just the symbol (e.g. `$`, `€`) for [currencyCode] — for composing an amount live
/// in an entry field rather than formatting a finished string.
String currencySymbolFor(String? currencyCode) =>
    _formatFor(currencyCode, null).currencySymbol;

/// The ISO code to show next to an amount when it's actually ambiguous —
/// [currencyCode] differs from [referenceCurrencyCode] (a user's reporting
/// currency, or the currency every other account in the same list is in) —
/// and `null` otherwise. Pair with a small muted label near the amount (an
/// account row's balance, a transaction in a non-primary currency) rather
/// than a symbol prefix baked into every `$`, which stays plain everywhere
/// nothing is actually ambiguous.
String? currencyCodeLabel(String? currencyCode, String? referenceCurrencyCode) {
  final code = _normalize(currencyCode);
  return code == _normalize(referenceCurrencyCode) ? null : code;
}

/// A short form for a tight fixed-width space (a stat chip), sized so the result
/// never runs past ~6 characters: roughly three significant digits, which is what
/// actually fits — `€25.7K`, not `€25.71K` (which ellipsised), and `€412`, not
/// `€412.67`.
///
///  * under 100 — full precision (`€99.50`); cents still matter at that scale.
///  * 100–999 — whole units (`€412`).
///  * 1,000+ — K/M/B at three significant digits (`€2.33K`, `€25.7K`, `€412K`),
///    trailing zeros trimmed (`€12K`, not `€12.00K`).
///
/// Rounding carries into the next unit rather than overflowing it: 999,600 is
/// `€1M`, never `€1000K`.
String formatCompactAmount(double amount, String? currencyCode) {
  final abs = amount.abs();
  if (abs < 100) {
    return formatAmount(amount, currencyCode);
  }
  if (abs.roundToDouble() < 1000) {
    return formatAmount(amount, currencyCode, decimalDigits: 0);
  }

  const suffixes = ['K', 'M', 'B'];
  var unit = 0; // index into suffixes
  var scaled = abs / 1e3;
  while (unit < suffixes.length - 1 && scaled >= 1000) {
    scaled /= 1e3;
    unit++;
  }

  String threeSignificant(double v) {
    final fixed = v < 10
        ? v.toStringAsFixed(2)
        : v < 100
        ? v.toStringAsFixed(1)
        : v.toStringAsFixed(0);
    return fixed.contains('.')
        ? fixed
              .replaceFirst(RegExp(r'0+$'), '')
              .replaceFirst(RegExp(r'\.$'), '')
        : fixed;
  }

  var digits = threeSignificant(scaled);
  // 999.6K rounds to "1000" — promote it instead of printing 1000K.
  if (double.parse(digits) >= 1000 && unit < suffixes.length - 1) {
    scaled /= 1e3;
    unit++;
    digits = threeSignificant(scaled);
  }
  final sign = amount < 0 ? '-' : '';
  return '$sign${currencySymbolFor(currencyCode)}$digits${suffixes[unit]}';
}
