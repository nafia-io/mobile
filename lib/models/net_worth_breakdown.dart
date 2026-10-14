/// `GET /finances/net-worth/breakdown`'s response — Home's tappable net worth
/// hero. Mirrors the backend's `NetWorthBreakdownResult`.
class NetWorthBreakdownItem {
  final String id;
  final String kind; // "account" | "asset"
  final String name;
  final String? subtitle;
  final double amount;
  final String currency;
  final bool isLiability;

  const NetWorthBreakdownItem({
    required this.id,
    required this.kind,
    required this.name,
    this.subtitle,
    required this.amount,
    required this.currency,
    required this.isLiability,
  });

  factory NetWorthBreakdownItem.fromJson(Map<String, dynamic> json) =>
      NetWorthBreakdownItem(
        id: json['id'] as String,
        kind: json['kind'] as String? ?? 'account',
        name: json['name'] as String,
        subtitle: json['subtitle'] as String?,
        amount: (json['amount'] as num).toDouble(),
        currency: json['currency'] as String? ?? 'USD',
        isLiability: json['isLiability'] as bool? ?? false,
      );
}

class NetWorthBreakdownGroup {
  final String key;
  final String label;
  final double subtotal;
  final bool incomplete;
  final List<NetWorthBreakdownItem> items;

  const NetWorthBreakdownGroup({
    required this.key,
    required this.label,
    required this.subtotal,
    required this.incomplete,
    required this.items,
  });

  factory NetWorthBreakdownGroup.fromJson(Map<String, dynamic> json) =>
      NetWorthBreakdownGroup(
        key: json['key'] as String,
        label: json['label'] as String,
        subtotal: (json['subtotal'] as num?)?.toDouble() ?? 0.0,
        incomplete: json['incomplete'] as bool? ?? false,
        items: (json['items'] as List<dynamic>? ?? [])
            .map(
              (e) => NetWorthBreakdownItem.fromJson(e as Map<String, dynamic>),
            )
            .toList(),
      );
}

class NetWorthBreakdown {
  final String currency;
  final double netWorth;
  final double assets;
  final double liabilities;

  /// The Amanah net (open loans given − open debts), signed — the `AMANAH` group's
  /// subtotal and the part of [netWorth] that is neither [assets] nor [liabilities].
  final double amanah;
  final bool incomplete;
  final List<NetWorthBreakdownGroup> groups;

  const NetWorthBreakdown({
    required this.currency,
    required this.netWorth,
    required this.assets,
    required this.liabilities,
    this.amanah = 0,
    required this.incomplete,
    required this.groups,
  });

  factory NetWorthBreakdown.fromJson(Map<String, dynamic> json) =>
      NetWorthBreakdown(
        currency: json['currency'] as String? ?? 'USD',
        netWorth: (json['netWorth'] as num?)?.toDouble() ?? 0.0,
        assets: (json['assets'] as num?)?.toDouble() ?? 0.0,
        liabilities: (json['liabilities'] as num?)?.toDouble() ?? 0.0,
        amanah: (json['amanah'] as num?)?.toDouble() ?? 0.0,
        incomplete: json['incomplete'] as bool? ?? false,
        groups: (json['groups'] as List<dynamic>? ?? [])
            .map(
              (e) => NetWorthBreakdownGroup.fromJson(e as Map<String, dynamic>),
            )
            .toList(),
      );

  static NetWorthBreakdown empty() => const NetWorthBreakdown(
    currency: 'USD',
    netWorth: 0,
    assets: 0,
    liabilities: 0,
    amanah: 0,
    incomplete: false,
    groups: [],
  );

  /// Splits [assets] into the two halves the breakdown sheet shows beside the
  /// liabilities and Amanah: "Bank accounts" — everything that isn't a
  /// manually-declared asset (bank/depository, investment, and the catch-all
  /// "Other" group) — and "Assets" — just the `MANUAL_ASSET` group (gold,
  /// property, vehicles, …). These two always sum back to exactly [assets]
  /// since every non-liability group falls into one bucket or the other, with
  /// no group double-counted or dropped; with [liabilities] and [amanah] they
  /// add up to [netWorth].
  double get bankSubtotal => groups
      .where(
        (g) => g.key == 'CASH' || g.key == 'INVESTMENT' || g.key == 'OTHER',
      )
      .fold(0.0, (sum, g) => sum + g.subtotal);

  double get manualAssetSubtotal => groups
      .where((g) => g.key == 'MANUAL_ASSET')
      .fold(0.0, (sum, g) => sum + g.subtotal);
}
