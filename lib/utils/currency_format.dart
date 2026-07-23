import 'package:intl/intl.dart';

/// Formats a minor-unit amount (e.g. cents) in [currencyCode] (ISO 4217, e.g.
/// 'usd', 'eur'). The currency always comes from the server (the selected
/// fund's currency, or the confirmed donation's currency) — never hardcoded.
String formatMinorUnits(int amountMinorUnits, String currencyCode) {
  final format = NumberFormat.simpleCurrency(name: currencyCode.toUpperCase());
  return format.format(amountMinorUnits / 100.0);
}

/// Just the symbol (e.g. '\$', '€') for [currencyCode] — for composing an
/// amount live (an entry field) rather than formatting a finished string.
String currencySymbolFor(String currencyCode) =>
    NumberFormat.simpleCurrency(name: currencyCode.toUpperCase()).currencySymbol;
