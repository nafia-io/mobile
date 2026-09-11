/// Client mirror of the server's subscription state.
///
/// The rule the server follows, and this must too: **entitlement is a timestamp
/// comparison, never a stored boolean.** A [SubscriptionState] that has sat in memory
/// across its own [currentPeriodEnd] must stop granting access on the very next read —
/// which is why [entitledAt] takes `now` rather than caching a bool at construction.
library;

enum SubscriptionStatus {
  none,
  trialing,
  active,
  pastDue,
  canceled,
  expired;

  static SubscriptionStatus fromWire(String? s) {
    switch (s?.toUpperCase()) {
      case 'TRIALING':
        return SubscriptionStatus.trialing;
      case 'ACTIVE':
        return SubscriptionStatus.active;
      case 'PAST_DUE':
        return SubscriptionStatus.pastDue;
      case 'CANCELED':
        return SubscriptionStatus.canceled;
      case 'EXPIRED':
        return SubscriptionStatus.expired;
      default:
        return SubscriptionStatus.none;
    }
  }
}

/// The compact block inlined on `/auth/me` and every sign-in response.
class SubscriptionSummary {
  final SubscriptionStatus status;
  final bool entitled;
  final DateTime? currentPeriodEnd; // UTC
  final DateTime? trialEnd; // UTC
  final bool cancelAtPeriodEnd;
  final bool billingIssue;

  const SubscriptionSummary({
    required this.status,
    required this.entitled,
    this.currentPeriodEnd,
    this.trialEnd,
    this.cancelAtPeriodEnd = false,
    this.billingIssue = false,
  });

  /// Returns null when the server didn't inline anything (older server, or
  /// `subscription.enabled = false`): the caller then leaves entitlement unknown
  /// and simply never blocks anything, which is the safe degrade.
  static SubscriptionSummary? tryFrom(dynamic raw) {
    if (raw is! Map<String, dynamic>) return null;
    return SubscriptionSummary(
      status: SubscriptionStatus.fromWire(raw['status'] as String?),
      entitled: raw['entitled'] as bool? ?? true,
      currentPeriodEnd: _epochMs(raw['currentPeriodEnd']),
      trialEnd: _epochMs(raw['trialEnd']),
      cancelAtPeriodEnd: raw['cancelAtPeriodEnd'] as bool? ?? false,
      billingIssue: raw['billingIssue'] as bool? ?? false,
    );
  }
}

/// The authenticated `GET /subscriptions/status` response — a superset of the summary.
class SubscriptionState {
  final SubscriptionStatus status;
  final DateTime? currentPeriodEnd; // UTC
  final DateTime? trialEnd; // UTC
  final bool cancelAtPeriodEnd;
  final bool trialAvailable;
  final bool billingIssue;
  final String? paymentManagementUrl;

  /// True only until the server has told us anything at all. Distinct from
  /// `status == none`, which is a real answer ("never subscribed").
  final bool unknown;

  final bool isLoading;
  final Object? error;

  const SubscriptionState({
    this.status = SubscriptionStatus.none,
    this.currentPeriodEnd,
    this.trialEnd,
    this.cancelAtPeriodEnd = false,
    this.trialAvailable = false,
    this.billingIssue = false,
    this.paymentManagementUrl,
    this.unknown = true,
    this.isLoading = false,
    this.error,
  });

  static const SubscriptionState initial = SubscriptionState();

  SubscriptionState copyWith({
    SubscriptionStatus? status,
    DateTime? currentPeriodEnd,
    DateTime? trialEnd,
    bool? cancelAtPeriodEnd,
    bool? trialAvailable,
    bool? billingIssue,
    String? paymentManagementUrl,
    bool? unknown,
    bool? isLoading,
    Object? error,
    bool clearError = false,
  }) =>
      SubscriptionState(
        status: status ?? this.status,
        currentPeriodEnd: currentPeriodEnd ?? this.currentPeriodEnd,
        trialEnd: trialEnd ?? this.trialEnd,
        cancelAtPeriodEnd: cancelAtPeriodEnd ?? this.cancelAtPeriodEnd,
        trialAvailable: trialAvailable ?? this.trialAvailable,
        billingIssue: billingIssue ?? this.billingIssue,
        paymentManagementUrl: paymentManagementUrl ?? this.paymentManagementUrl,
        unknown: unknown ?? this.unknown,
        isLoading: isLoading ?? this.isLoading,
        error: clearError ? null : (error ?? this.error),
      );

  factory SubscriptionState.fromStatusJson(Map<String, dynamic> j) => SubscriptionState(
        status: SubscriptionStatus.fromWire(j['status'] as String?),
        currentPeriodEnd: _epochMs(j['currentPeriodEnd']),
        trialEnd: _epochMs(j['trialEnd']),
        cancelAtPeriodEnd: j['cancelAtPeriodEnd'] as bool? ?? false,
        trialAvailable: j['trialAvailable'] as bool? ?? false,
        billingIssue: j['billingIssue'] as bool? ?? false,
        paymentManagementUrl: j['paymentManagementUrl'] as String?,
        unknown: false,
      );

  SubscriptionState mergeSummary(SubscriptionSummary s) => copyWith(
        status: s.status,
        currentPeriodEnd: s.currentPeriodEnd,
        trialEnd: s.trialEnd,
        cancelAtPeriodEnd: s.cancelAtPeriodEnd,
        billingIssue: s.billingIssue,
        unknown: false,
      );

  /// Mirrors the server exactly — the timestamp is the fact, the [status] label is not.
  bool entitledAt(DateTime nowUtc) =>
      currentPeriodEnd != null && nowUtc.isBefore(currentPeriodEnd!);

  bool inTrialAt(DateTime nowUtc) => trialEnd != null && nowUtc.isBefore(trialEnd!);

  Duration? remainingAt(DateTime nowUtc) =>
      currentPeriodEnd == null ? null : currentPeriodEnd!.difference(nowUtc);
}

/// `GET /subscriptions/offering` — the config the paywall renders from. Fetched only
/// when a paywall is about to show; a subscribed user never touches it.
class Offering {
  final String planId;
  final int priceCents;
  final String currency;
  final int periodDays;
  final bool trialEnabled;
  final int trialDays;
  final String provider;
  final String? productId;
  final bool mock;

  const Offering({
    required this.planId,
    required this.priceCents,
    required this.currency,
    required this.periodDays,
    required this.trialEnabled,
    required this.trialDays,
    required this.provider,
    this.productId,
    required this.mock,
  });

  factory Offering.fromJson(Map<String, dynamic> j) => Offering(
        planId: j['planId'] as String? ?? 'nafia_monthly',
        priceCents: (j['priceCents'] as num?)?.toInt() ?? 0,
        currency: j['currency'] as String? ?? 'USD',
        periodDays: (j['periodDays'] as num?)?.toInt() ?? 30,
        trialEnabled: j['trialEnabled'] as bool? ?? false,
        trialDays: (j['trialDays'] as num?)?.toInt() ?? 0,
        provider: j['provider'] as String? ?? 'mock',
        productId: j['productId'] as String?,
        mock: j['mock'] as bool? ?? true,
      );
}

DateTime? _epochMs(dynamic v) {
  if (v is num) return DateTime.fromMillisecondsSinceEpoch(v.toInt(), isUtc: true);
  return null;
}
