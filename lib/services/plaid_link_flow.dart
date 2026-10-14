import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:plaid_flutter/plaid_flutter.dart';

import '../models/bank_connection.dart';
import '../providers/accounts_provider.dart';
import '../providers/home_summary_provider.dart';
import '../providers/sync_status_provider.dart';
import 'api_service.dart';

/// Result of one Plaid link attempt.
enum PlaidLinkOutcome {
  linked,
  cancelled,
  error,
  limitReached,

  /// Link's `onSuccess` metadata showed the user picked a bank they already
  /// have a live connection to — the public token was discarded (never
  /// exchanged, so never billed) and accounts were added to the *existing*
  /// connection via update-mode Link instead. See [startPlaidLink].
  addedToExistingBank,
}

/// Runs the Plaid link handshake and, on success, tells [SyncStatusNotifier] a sync is
/// on its way.
///
/// This is the sequence `accounts_screen` and `wallet_screen` both hand-roll:
/// create a link token, open Plaid, exchange the public token, refetch accounts,
/// `expectSync()`. Callers that just need "link a bank and start syncing" — the
/// onboarding account-setup slide especially — should use this rather than a fourth
/// copy. A caller never waits for the sync: it returns as soon as the bank is linked, and
/// the Home indicator and the app-wide refresh take it from there.
///
/// Returns a [PlaidLinkOutcome]; on [PlaidLinkOutcome.error] the [errorMessage] is
/// non-null. The caller owns any UI (spinners, toasts) — this function shows none.
Future<({PlaidLinkOutcome outcome, String? errorMessage})> startPlaidLink(
  WidgetRef ref,
) async {
  final completer =
      Completer<({PlaidLinkOutcome outcome, String? errorMessage})>();

  late final StreamSubscription<LinkSuccess> onSuccess;
  late final StreamSubscription<LinkExit> onExit;

  Future<void> finish(
    ({PlaidLinkOutcome outcome, String? errorMessage}) result,
  ) async {
    await onSuccess.cancel();
    await onExit.cancel();
    if (!completer.isCompleted) completer.complete(result);
  }

  onSuccess = PlaidLink.onSuccess.listen((event) async {
    try {
      // The free, pre-billing duplicate check (`FinanceService.precheckLink`) — run on
      // Link's own `onSuccess` metadata, before the public token is exchanged, which is
      // the point Plaid actually creates (and starts billing) an Item. Deliberately built
      // from mask/type/subtype only, never the account `name` — Plaid's own duplicate-items
      // guidance: users rename accounts, so name-matching only adds false negatives.
      final institutionId = event.metadata.institution?.id;
      LinkPrecheckResult? precheck;
      try {
        precheck = await BankConnectionsApi.linkPrecheck(
          institutionId: institutionId,
          accounts: event.metadata.accounts
              .map(
                (a) => {'mask': a.mask, 'type': a.type, 'subtype': a.subtype},
              )
              .toList(),
        );
      } catch (_) {
        // Precheck is a pure optimization — if it fails for any reason, fall through to
        // the normal exchange rather than block linking entirely on it.
      }

      BankConnection? alreadyConnected;
      if (institutionId != null &&
          precheck != null &&
          (precheck.isFullDuplicate || precheck.isPartialOverlap)) {
        for (final c
            in ref.read(accountsProvider).connections?.connections ??
                const []) {
          if (c.institutionId == institutionId &&
              c.status != ConnectionStatus.disconnected) {
            alreadyConnected = c;
            break;
          }
        }
      }

      if (alreadyConnected != null) {
        // Already have a live connection to this bank — exchanging would mint a second,
        // separately-billed Item for accounts that can be added to the existing one
        // instead. Discard this public token (it's never exchanged, so never billed) and
        // redirect into update-mode Link with Account Select on the existing connection.
        final addResult = await startAddAccountLink(
          ref,
          alreadyConnected.externalId,
        );
        switch (addResult.outcome) {
          case AddAccountLinkOutcome.added:
            await finish((
              outcome: PlaidLinkOutcome.addedToExistingBank,
              errorMessage: null,
            ));
          case AddAccountLinkOutcome.cancelled:
            await finish((
              outcome: PlaidLinkOutcome.cancelled,
              errorMessage: null,
            ));
          case AddAccountLinkOutcome.error:
            await finish((
              outcome: PlaidLinkOutcome.error,
              errorMessage: addResult.errorMessage,
            ));
        }
        return;
      }

      await BankConnectionsApi.exchangePublicToken(event.publicToken);
      await ref.read(accountsProvider.notifier).fetch();
      ref.read(syncStatusProvider.notifier).expectSync();
      // Net worth (and, for a card, the Home Debt figure) just changed —
      // Home's own demand-driven provider has no other reason to refetch.
      unawaited(ref.read(homeSummaryProvider.notifier).fetch());
      await finish((outcome: PlaidLinkOutcome.linked, errorMessage: null));
    } on LinkLimitReachedException catch (e) {
      // The race path: two links completed in Plaid before either finished
      // exchanging — the server admits the first and refuses the second here.
      await finish((
        outcome: PlaidLinkOutcome.limitReached,
        errorMessage: e.message,
      ));
    } catch (e) {
      await finish((outcome: PlaidLinkOutcome.error, errorMessage: '$e'));
    }
  });

  onExit = PlaidLink.onExit.listen((event) async {
    await finish((
      outcome: event.error != null
          ? PlaidLinkOutcome.error
          : PlaidLinkOutcome.cancelled,
      errorMessage: event.error?.message,
    ));
  });

  try {
    final linkToken = await BankConnectionsApi.createLinkToken();
    await PlaidLink.create(
      configuration: LinkTokenConfiguration(token: linkToken),
    );
    await PlaidLink.open();
  } on LinkLimitReachedException catch (e) {
    await finish((
      outcome: PlaidLinkOutcome.limitReached,
      errorMessage: e.message,
    ));
  } catch (e) {
    await finish((outcome: PlaidLinkOutcome.error, errorMessage: '$e'));
  }

  return completer.future;
}

/// Result of one update-mode Link attempt (Phase 6).
enum UpdateModeLinkOutcome { fixed, cancelled, error }

/// Repairs a NEEDS_ATTENTION connection via Plaid's update-mode Link — the "Fix connection"
/// action — rather than [startPlaidLink]'s disconnect-and-relink, which would create a
/// brand-new Item and lose the old one's sync cursor and account ids.
///
/// The access token never changes in update mode, so unlike [startPlaidLink] there is no
/// public token to exchange on success — [BankConnectionsApi.confirmUpdateLink] just clears the
/// connection's error status and kicks off a sync.
Future<({UpdateModeLinkOutcome outcome, String? errorMessage})>
startUpdateModeLink(WidgetRef ref, String connectionExternalId) async {
  final completer =
      Completer<({UpdateModeLinkOutcome outcome, String? errorMessage})>();

  late final StreamSubscription<LinkSuccess> onSuccess;
  late final StreamSubscription<LinkExit> onExit;

  Future<void> finish(
    ({UpdateModeLinkOutcome outcome, String? errorMessage}) result,
  ) async {
    await onSuccess.cancel();
    await onExit.cancel();
    if (!completer.isCompleted) completer.complete(result);
  }

  onSuccess = PlaidLink.onSuccess.listen((event) async {
    try {
      await BankConnectionsApi.confirmUpdateLink(connectionExternalId);
      await ref.read(accountsProvider.notifier).fetch();
      ref.read(syncStatusProvider.notifier).expectSync();
      unawaited(ref.read(homeSummaryProvider.notifier).fetch());
      await finish((outcome: UpdateModeLinkOutcome.fixed, errorMessage: null));
    } catch (e) {
      await finish((outcome: UpdateModeLinkOutcome.error, errorMessage: '$e'));
    }
  });

  onExit = PlaidLink.onExit.listen((event) async {
    await finish((
      outcome: event.error != null
          ? UpdateModeLinkOutcome.error
          : UpdateModeLinkOutcome.cancelled,
      errorMessage: event.error?.message,
    ));
  });

  try {
    final linkToken = await BankConnectionsApi.createUpdateLinkToken(
      connectionExternalId,
    );
    await PlaidLink.create(
      configuration: LinkTokenConfiguration(token: linkToken),
    );
    await PlaidLink.open();
  } catch (e) {
    await finish((outcome: UpdateModeLinkOutcome.error, errorMessage: '$e'));
  }

  return completer.future;
}

/// Result of one add-account Link attempt.
enum AddAccountLinkOutcome { added, cancelled, error }

/// Adds an account to an already-linked bank via Plaid's Update Mode with Account Select
/// — reused by two callers: [startPlaidLink]'s automatic redirect (the user picked a bank
/// they already have a live connection to) and the "+" FAB's explicit "Add an account"
/// choice (the user deliberately wants a second/third account at a bank already in their
/// Wallet). Either way, the point is the same one as [startUpdateModeLink]: the *existing*
/// access token is reused, so a new account never mints a second, separately-billed Item.
///
/// Like [startUpdateModeLink], there is no public token to exchange on success —
/// [BankConnectionsApi.confirmAddAccountLink] just refetches the connection's accounts and kicks
/// off a sync for whatever the user just added.
Future<({AddAccountLinkOutcome outcome, String? errorMessage})>
startAddAccountLink(WidgetRef ref, String connectionExternalId) async {
  final completer =
      Completer<({AddAccountLinkOutcome outcome, String? errorMessage})>();

  late final StreamSubscription<LinkSuccess> onSuccess;
  late final StreamSubscription<LinkExit> onExit;

  Future<void> finish(
    ({AddAccountLinkOutcome outcome, String? errorMessage}) result,
  ) async {
    await onSuccess.cancel();
    await onExit.cancel();
    if (!completer.isCompleted) completer.complete(result);
  }

  onSuccess = PlaidLink.onSuccess.listen((event) async {
    try {
      await BankConnectionsApi.confirmAddAccountLink(connectionExternalId);
      await ref.read(accountsProvider.notifier).fetch();
      ref.read(syncStatusProvider.notifier).expectSync();
      unawaited(ref.read(homeSummaryProvider.notifier).fetch());
      await finish((outcome: AddAccountLinkOutcome.added, errorMessage: null));
    } catch (e) {
      await finish((outcome: AddAccountLinkOutcome.error, errorMessage: '$e'));
    }
  });

  onExit = PlaidLink.onExit.listen((event) async {
    await finish((
      outcome: event.error != null
          ? AddAccountLinkOutcome.error
          : AddAccountLinkOutcome.cancelled,
      errorMessage: event.error?.message,
    ));
  });

  try {
    final linkToken = await BankConnectionsApi.createAddAccountLinkToken(
      connectionExternalId,
    );
    await PlaidLink.create(
      configuration: LinkTokenConfiguration(token: linkToken),
    );
    await PlaidLink.open();
  } catch (e) {
    await finish((outcome: AddAccountLinkOutcome.error, errorMessage: '$e'));
  }

  return completer.future;
}
