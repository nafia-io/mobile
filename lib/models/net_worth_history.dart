/// The redesigned Accounts screen's chart range selector — mirrors the
/// backend's `io.nafia.domain.NetWorthRange`.
enum NetWorthRange {
  oneMonth,
  threeMonths,
  sixMonths,
  oneYear,
  all;

  String get wire => switch (this) {
    NetWorthRange.oneMonth => '1M',
    NetWorthRange.threeMonths => '3M',
    NetWorthRange.sixMonths => '6M',
    NetWorthRange.oneYear => '1Y',
    NetWorthRange.all => 'ALL',
  };

  String get label => switch (this) {
    NetWorthRange.oneMonth => '1M',
    NetWorthRange.threeMonths => '3M',
    NetWorthRange.sixMonths => '6M',
    NetWorthRange.oneYear => '1Y',
    NetWorthRange.all => 'All',
  };
}

/// One point on the chart — already converted into the reporting currency.
class NetWorthPoint {
  final DateTime date;
  final double netWorth;
  final double assets;
  final double liabilities;

  /// The Amanah net that day (open loans given − open debts), signed. Already
  /// part of [netWorth]; `0` from a server that predates it.
  final double amanah;

  /// True when this day's balance had to be reconstructed from transaction
  /// deltas rather than read from a real snapshot — the chart renders this
  /// segment dashed, since balance recording only started recently and most
  /// of a long history is, for now, estimated.
  final bool estimated;

  /// True when a currency this point needed couldn't be converted — the
  /// chart should render `—`/skip rather than a misleadingly low number.
  final bool incomplete;

  const NetWorthPoint({
    required this.date,
    required this.netWorth,
    required this.assets,
    required this.liabilities,
    this.amanah = 0,
    required this.estimated,
    required this.incomplete,
  });

  /// What you have: linked and declared assets plus Amanah owed to you.
  double get have => assets + (amanah > 0 ? amanah : 0);

  /// What you owe: liabilities plus Amanah you owe (the net is what is counted).
  double get owe => liabilities + (amanah < 0 ? -amanah : 0);

  factory NetWorthPoint.fromJson(Map<String, dynamic> json) => NetWorthPoint(
    date: DateTime.parse(json['date'] as String),
    netWorth: (json['netWorth'] as num).toDouble(),
    assets: (json['assets'] as num).toDouble(),
    liabilities: (json['liabilities'] as num).toDouble(),
    amanah: (json['amanah'] as num?)?.toDouble() ?? 0.0,
    estimated: json['estimated'] as bool? ?? false,
    incomplete: json['incomplete'] as bool? ?? false,
  );
}

/// `GET /finances/net-worth/history`'s whole response.
class NetWorthHistory {
  final String currency;
  final String granularity;
  final List<NetWorthPoint> points;
  final double? change;

  const NetWorthHistory({
    required this.currency,
    required this.granularity,
    required this.points,
    required this.change,
  });

  factory NetWorthHistory.fromJson(Map<String, dynamic> json) =>
      NetWorthHistory(
        currency: json['currency'] as String? ?? 'USD',
        granularity: json['granularity'] as String? ?? 'DAILY',
        points: (json['points'] as List<dynamic>? ?? [])
            .map((e) => NetWorthPoint.fromJson(e as Map<String, dynamic>))
            .toList(),
        change: (json['change'] as num?)?.toDouble(),
      );

  static NetWorthHistory empty() => const NetWorthHistory(
    currency: 'USD',
    granularity: 'DAILY',
    points: [],
    change: null,
  );
}
