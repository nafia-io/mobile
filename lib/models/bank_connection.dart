import 'account_class.dart';
import 'link_quota.dart';

/// One APR tier on a card — Plaid reports these per *kind* of balance
/// (`purchase_apr`, `cash_apr`, `balance_transfer_apr`, `special`), each with
/// the balance it applies to and the interest it actually charged last cycle.
/// [aprType] is kept as the raw wire string rather than an enum: an
/// unrecognised tier from a newer Plaid still renders (see `aprTypeLabel`)
/// instead of failing to parse the whole card.
class CreditCardApr {
  final String aprType;
  final double? aprPercentage;
  final double? balanceSubjectToApr;
  final double? interestChargeAmount;

  const CreditCardApr({
    required this.aprType,
    this.aprPercentage,
    this.balanceSubjectToApr,
    this.interestChargeAmount,
  });

  factory CreditCardApr.fromJson(Map<String, dynamic> json) => CreditCardApr(
    aprType: json['aprType'] as String? ?? '',
    aprPercentage: (json['aprPercentage'] as num?)?.toDouble(),
    balanceSubjectToApr: (json['balanceSubjectToApr'] as num?)?.toDouble(),
    interestChargeAmount: (json['interestChargeAmount'] as num?)?.toDouble(),
  );
}

/// Statement/due-date details for a credit account — `GET /finances/connections`'s
/// `creditDetails`, null for a cash account. Mirrors the backend's
/// `io.nafia.domain.CreditCardDetails`.
class CreditCardDetails {
  final double? lastStatementBalance;
  final DateTime? lastStatementIssueDate;
  final DateTime? nextPaymentDueDate;
  final double? minimumPaymentAmount;
  final double? lastPaymentAmount;
  final DateTime? lastPaymentDate;
  final bool? isOverdue;

  /// Empty when the issuer reports no APR tiers — never null, so a caller can
  /// fold over it without a guard.
  final List<CreditCardApr> aprs;

  const CreditCardDetails({
    this.lastStatementBalance,
    this.lastStatementIssueDate,
    this.nextPaymentDueDate,
    this.minimumPaymentAmount,
    this.lastPaymentAmount,
    this.lastPaymentDate,
    this.isOverdue,
    this.aprs = const [],
  });

  factory CreditCardDetails.fromJson(
    Map<String, dynamic> json,
  ) => CreditCardDetails(
    lastStatementBalance: (json['lastStatementBalance'] as num?)?.toDouble(),
    lastStatementIssueDate: (json['lastStatementIssueDate'] as String?) == null
        ? null
        : DateTime.tryParse(json['lastStatementIssueDate'] as String),
    nextPaymentDueDate: (json['nextPaymentDueDate'] as String?) == null
        ? null
        : DateTime.tryParse(json['nextPaymentDueDate'] as String),
    minimumPaymentAmount: (json['minimumPaymentAmount'] as num?)?.toDouble(),
    lastPaymentAmount: (json['lastPaymentAmount'] as num?)?.toDouble(),
    lastPaymentDate: (json['lastPaymentDate'] as String?) == null
        ? null
        : DateTime.tryParse(json['lastPaymentDate'] as String),
    isOverdue: json['isOverdue'] as bool?,
    aprs: (json['aprs'] as List<dynamic>? ?? [])
        .map((e) => CreditCardApr.fromJson(e as Map<String, dynamic>))
        .toList(),
  );
}

/// One account within a [BankConnection] — `GET /finances/connections`'s
/// `accounts[]`.
class ConnectionAccount {
  final String externalId;
  final String name;
  final String? mask;
  final AccountClass accountClass;
  final bool isLiability;
  final double? currentBalance;
  final double? availableBalance;
  final double? creditLimit;
  final String? currencyCode;
  final DateTime? balanceUpdatedAt;
  final CreditCardDetails? creditDetails;

  /// Set when this account was hidden within a still-connected institution
  /// (Phase 4) — distinct from the *connection's* own [BankConnection.disconnectedAt].
  /// Excluded from net worth from this instant onward; still listed, in its
  /// own Hidden section.
  final DateTime? hiddenAt;

  const ConnectionAccount({
    required this.externalId,
    required this.name,
    this.mask,
    required this.accountClass,
    required this.isLiability,
    this.currentBalance,
    this.availableBalance,
    this.creditLimit,
    this.currencyCode,
    this.balanceUpdatedAt,
    this.creditDetails,
    this.hiddenAt,
  });

  factory ConnectionAccount.fromJson(Map<String, dynamic> json) =>
      ConnectionAccount(
        externalId: json['externalId'] as String,
        name: json['name'] as String,
        mask: json['mask'] as String?,
        accountClass: AccountClass.fromWire(json['accountClass'] as String?),
        isLiability: json['isLiability'] as bool? ?? false,
        currentBalance: (json['currentBalance'] as num?)?.toDouble(),
        availableBalance: (json['availableBalance'] as num?)?.toDouble(),
        creditLimit: (json['creditLimit'] as num?)?.toDouble(),
        currencyCode: json['currencyCode'] as String?,
        balanceUpdatedAt: (json['balanceUpdatedAt'] as String?) == null
            ? null
            : DateTime.tryParse(json['balanceUpdatedAt'] as String),
        creditDetails: json['creditDetails'] == null
            ? null
            : CreditCardDetails.fromJson(
                json['creditDetails'] as Map<String, dynamic>,
              ),
        hiddenAt: (json['hiddenAt'] as String?) == null
            ? null
            : DateTime.tryParse(json['hiddenAt'] as String),
      );
}

enum ConnectionStatus {
  active,
  syncing,

  /// A Plaid ITEM error is on file (Phase 6) — bad credentials, an MFA
  /// re-verification, expiring consent. Fixed via update-mode Link
  /// ([BankConnection.errorCode] names the reason), never a disconnect.
  needsAttention,
  disconnected;

  static ConnectionStatus fromWire(String? raw) {
    switch (raw) {
      case 'SYNCING':
        return ConnectionStatus.syncing;
      case 'NEEDS_ATTENTION':
        return ConnectionStatus.needsAttention;
      case 'DISCONNECTED':
        return ConnectionStatus.disconnected;
      default:
        return ConnectionStatus.active;
    }
  }
}

/// One bank connection — `GET /finances/connections`'s `connections[]`.
class BankConnection {
  final String externalId;
  final String? institutionId;
  final String? institutionName;
  final ConnectionStatus status;
  final DateTime linkedAt;
  final DateTime? lastSyncedAt;
  final DateTime? disconnectedAt;
  final List<ConnectionAccount> accounts;

  /// The Plaid ITEM error code on file (Phase 6) — non-null exactly when
  /// [status] is [ConnectionStatus.needsAttention].
  final String? errorCode;

  /// The bank's own website — cached server-side alongside [institutionName]
  /// (`io.nafia.service.InstitutionService`), null until resolved.
  final String? institutionUrl;

  /// The bank's brand accent, e.g. `#117ACA` — used to tint [displayName]'s
  /// initial when there's no [institutionLogo] to show instead.
  final String? institutionPrimaryColor;

  /// Plaid's own base64-encoded PNG logo, as-is (never a data: URI) — decode
  /// with `base64Decode` before handing to `Image.memory`. Null until the
  /// server has resolved one, or if Plaid has none on file for this bank.
  final String? institutionLogo;

  const BankConnection({
    required this.externalId,
    this.institutionId,
    this.institutionName,
    required this.status,
    required this.linkedAt,
    this.lastSyncedAt,
    this.disconnectedAt,
    required this.accounts,
    this.errorCode,
    this.institutionUrl,
    this.institutionPrimaryColor,
    this.institutionLogo,
  });

  /// A real bank name when the server has resolved one, else a generic
  /// placeholder — never the raw Plaid institution id.
  String get displayName => institutionName ?? 'Bank';

  factory BankConnection.fromJson(Map<String, dynamic> json) => BankConnection(
    externalId: json['externalId'] as String,
    institutionId: json['institutionId'] as String?,
    institutionName: json['institutionName'] as String?,
    status: ConnectionStatus.fromWire(json['status'] as String?),
    linkedAt:
        DateTime.tryParse(json['linkedAt'] as String? ?? '') ?? DateTime.now(),
    lastSyncedAt: (json['lastSyncedAt'] as String?) == null
        ? null
        : DateTime.tryParse(json['lastSyncedAt'] as String),
    disconnectedAt: (json['disconnectedAt'] as String?) == null
        ? null
        : DateTime.tryParse(json['disconnectedAt'] as String),
    accounts: (json['accounts'] as List<dynamic>? ?? [])
        .map((e) => ConnectionAccount.fromJson(e as Map<String, dynamic>))
        .toList(),
    errorCode: json['errorCode'] as String?,
    institutionUrl: json['institutionUrl'] as String?,
    institutionPrimaryColor: json['institutionPrimaryColor'] as String?,
    institutionLogo: json['institutionLogo'] as String?,
  );
}

/// `GET /finances/connections`'s whole response — the redesigned Accounts
/// screen's single fetch.
class ConnectionsSummary {
  final String currency;
  final double netWorth;
  final double assets;
  final double liabilities;

  /// The Amanah net — open loans given minus open debts, signed. It is the part of
  /// [netWorth] that is neither [assets] nor [liabilities], so the Accounts screen's four
  /// tiles add up to the headline. Zero from a server that predates it.
  final double amanah;

  /// [assets] split in two for that screen: what is linked through the bank provider
  /// (chequing, savings, investments) and what the user declared by hand. They sum to
  /// [assets]. An older server sends neither, in which case everything is bank accounts.
  final double bankAccounts;
  final double manualAssets;

  /// The spendable part of [bankAccounts] — chequing and savings only, never
  /// investments — which is what the cash runway divides by monthly spending.
  /// Null from a server that predates it (the tile then does not appear).
  final double? cashAccounts;
  final bool incomplete;
  final List<BankConnection> connections;

  /// Null from a server that predates the connection cap's visibility.
  final LinkQuota? linkQuota;

  const ConnectionsSummary({
    required this.currency,
    required this.netWorth,
    required this.assets,
    required this.liabilities,
    this.amanah = 0,
    double? bankAccounts,
    this.manualAssets = 0,
    this.cashAccounts,
    required this.incomplete,
    required this.connections,
    this.linkQuota,
  }) : bankAccounts = bankAccounts ?? assets - manualAssets;

  factory ConnectionsSummary.fromJson(Map<String, dynamic> json) =>
      ConnectionsSummary(
        currency: json['currency'] as String? ?? 'USD',
        netWorth: (json['netWorth'] as num?)?.toDouble() ?? 0.0,
        assets: (json['assets'] as num?)?.toDouble() ?? 0.0,
        liabilities: (json['liabilities'] as num?)?.toDouble() ?? 0.0,
        amanah: (json['amanah'] as num?)?.toDouble() ?? 0.0,
        bankAccounts: (json['bankAccounts'] as num?)?.toDouble(),
        manualAssets: (json['manualAssets'] as num?)?.toDouble() ?? 0.0,
        cashAccounts: (json['cashAccounts'] as num?)?.toDouble(),
        incomplete: json['incomplete'] as bool? ?? false,
        connections: (json['connections'] as List<dynamic>? ?? [])
            .map((e) => BankConnection.fromJson(e as Map<String, dynamic>))
            .toList(),
        linkQuota: json['linkQuota'] == null
            ? null
            : LinkQuota.fromJson(json['linkQuota'] as Map<String, dynamic>),
      );

  static ConnectionsSummary empty() => const ConnectionsSummary(
    currency: 'USD',
    netWorth: 0,
    assets: 0,
    liabilities: 0,
    incomplete: false,
    connections: [],
  );
}
