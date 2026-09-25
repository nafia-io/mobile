import 'package:flutter/foundation.dart' show visibleForTesting;

/// Where a "new account available" push wants the Wallet screen to auto-open
/// Plaid's Update Mode with Account Select for, stashed the moment the push
/// is tapped (`PushRouter.handleTap`) so `WalletScreen` can consume it once
/// it's actually mounted — a plain `deeplink` alone can only pick a route, not
/// hand it a parameter, and `NewAccountsAvailableNotifications`' push carries
/// `connectionExternalId`/`institutionName` specifically so the tap can skip
/// straight past the bank picker the manual "Connect a bank" flow shows (see
/// `connect_bank_sheet.dart`) — the bank is already known, there's nothing
/// left to ask.
///
/// A plain static holder, mirroring `PendingDeepLink`: session-scoped,
/// one-shot state, not worth persisting.
class PendingAddAccountLink {
  PendingAddAccountLink._();

  static ({String connectionExternalId, String? institutionName})? _value;

  static void set(String connectionExternalId, String? institutionName) =>
      _value = (
        connectionExternalId: connectionExternalId,
        institutionName: institutionName,
      );

  /// Returns and clears the stashed value in one call, so a second reader
  /// (e.g. a stray rebuild) never replays the same auto-open twice.
  static ({String connectionExternalId, String? institutionName})? consume() {
    final value = _value;
    _value = null;
    return value;
  }

  static void clear() => _value = null;

  @visibleForTesting
  static ({String connectionExternalId, String? institutionName})?
  get debugValue => _value;
}
