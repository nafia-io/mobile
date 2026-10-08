/// One account as the goal Funding step sees it, in the reporting currency: what it holds, what
/// live goals have already claimed from it, and what is left to put toward a new goal.
///
/// [available] and [free] are null for a liability (a card or loan balance is not money to set
/// aside), and when the balance is unknown or its currency cannot be converted.
class AccountEarmark {
  final String accountId;
  final String name;
  final String? mask;
  final bool liability;

  /// The account's own balance and currency, as the bank reports them.
  final double? balance;
  final String balanceCurrency;
  final String currency;
  final double? available;
  final double earmarked;
  final double? free;

  const AccountEarmark({
    required this.accountId,
    required this.name,
    this.mask,
    this.liability = false,
    this.balance,
    required this.balanceCurrency,
    required this.currency,
    this.available,
    this.earmarked = 0,
    this.free,
  });

  /// "•••• 4821", or empty when the bank gave no mask.
  String get maskLabel => (mask == null || mask!.isEmpty) ? '' : '•••• $mask';

  factory AccountEarmark.fromJson(Map<String, dynamic> json) => AccountEarmark(
    accountId: json['accountId'] as String,
    name: json['name'] as String,
    mask: json['mask'] as String?,
    liability: json['liability'] as bool? ?? false,
    balance: (json['balance'] as num?)?.toDouble(),
    balanceCurrency: json['balanceCurrency'] as String? ?? 'USD',
    currency: json['currency'] as String? ?? 'USD',
    available: (json['available'] as num?)?.toDouble(),
    earmarked: (json['earmarked'] as num?)?.toDouble() ?? 0,
    free: (json['free'] as num?)?.toDouble(),
  );
}
