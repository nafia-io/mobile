/// What a reporting-currency change would do to the amounts the user typed.
///
/// Goal targets and budget limits are forward-looking *intentions* — numbers the
/// user chose, not measurements — so the server rewrites them once, on an explicit
/// change, rather than converting them on every read (which would make a target
/// drift with the daily rate). This is the before/after the user confirms first.
///
/// Historical facts — manual goal spends, amanah records — are never rewritten;
/// they carry their own currency and convert at read like any transaction.
library;

/// One before/after line: a goal target or a budget limit.
class CurrencyChangeItem {
  const CurrencyChangeItem({
    required this.id,
    required this.label,
    required this.fromAmount,
    this.toAmount,
  });

  final String id;

  /// Goal name, or the resolved category name for a budget.
  final String label;

  final double fromAmount;

  /// Null when [CurrencyChangePreview.rate] is null — the server never quotes a
  /// converted figure it has no real rate for.
  final double? toAmount;

  factory CurrencyChangeItem.fromJson(Map<String, dynamic> json) =>
      CurrencyChangeItem(
        id: json['id'] as String? ?? '',
        label: json['label'] as String? ?? '',
        fromAmount: (json['fromAmount'] as num?)?.toDouble() ?? 0,
        toAmount: (json['toAmount'] as num?)?.toDouble(),
      );
}

class CurrencyChangePreview {
  const CurrencyChangePreview({
    required this.from,
    required this.to,
    this.rate,
    this.goals = const [],
    this.budgets = const [],
    this.nothingToConvert = false,
  });

  final String from;
  final String to;

  /// `from -> to` multiplier, or null when the FX source can't cover the pair right
  /// now. A null rate means converting isn't on offer — only keeping the numbers.
  final double? rate;

  final List<CurrencyChangeItem> goals;
  final List<CurrencyChangeItem> budgets;

  /// True when a rewrite would touch nothing — no goals, no budgets, or the same
  /// currency. The caller skips the confirmation sheet rather than showing an empty one.
  final bool nothingToConvert;

  /// True when the user actually has a choice to make: something to convert, and a
  /// real rate to convert it with.
  bool get canConvert => !nothingToConvert && rate != null;

  factory CurrencyChangePreview.fromJson(Map<String, dynamic> json) =>
      CurrencyChangePreview(
        from: json['from'] as String? ?? 'USD',
        to: json['to'] as String? ?? 'USD',
        rate: (json['rate'] as num?)?.toDouble(),
        goals: ((json['goals'] as List<dynamic>?) ?? const [])
            .map((e) => CurrencyChangeItem.fromJson(e as Map<String, dynamic>))
            .toList(),
        budgets: ((json['budgets'] as List<dynamic>?) ?? const [])
            .map((e) => CurrencyChangeItem.fromJson(e as Map<String, dynamic>))
            .toList(),
        nothingToConvert: json['nothingToConvert'] as bool? ?? false,
      );
}
