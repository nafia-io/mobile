import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:plaid_flutter/plaid_flutter.dart';

import '../providers/accounts_provider.dart';
import '../providers/sync_poller_provider.dart';
import 'api_service.dart';

/// Result of one Plaid link attempt.
enum PlaidLinkOutcome { linked, cancelled, error }

/// Runs the Plaid link handshake and, on success, kicks off the sync poller.
///
/// This is the sequence `accounts_screen` and `wallet_screen` both hand-roll:
/// create a link token, open Plaid, exchange the public token, refetch accounts,
/// `startPolling()`. Callers that just need "link a bank and start syncing" — the
/// onboarding account-setup slide especially — should use this rather than a fourth
/// copy.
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
      ({PlaidLinkOutcome outcome, String? errorMessage}) result) async {
    await onSuccess.cancel();
    await onExit.cancel();
    if (!completer.isCompleted) completer.complete(result);
  }

  onSuccess = PlaidLink.onSuccess.listen((event) async {
    try {
      await ApiService.exchangePublicToken(event.publicToken);
      await ref.read(accountsProvider.notifier).fetch();
      ref.read(syncPollerProvider.notifier).startPolling();
      await finish((outcome: PlaidLinkOutcome.linked, errorMessage: null));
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
    final linkToken = await ApiService.createLinkToken();
    await PlaidLink.create(configuration: LinkTokenConfiguration(token: linkToken));
    await PlaidLink.open();
  } catch (e) {
    await finish((outcome: PlaidLinkOutcome.error, errorMessage: '$e'));
  }

  return completer.future;
}
