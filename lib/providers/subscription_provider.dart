import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/store_billing.dart';
import '../services/subscription_ended_prompt.dart';

import '../models/subscription.dart';
import '../services/api_service.dart';
import 'auth_provider.dart';
import 'clock_provider.dart';

/// `ios` / `android` — which store the server should offer; null elsewhere (tests, desktop).
String? get currentStorePlatform => Platform.isIOS
    ? 'ios'
    : Platform.isAndroid
    ? 'android'
    : null;

class SubscriptionNotifier extends Notifier<SubscriptionState> {
  /// Test seams over [ApiService]; production goes to the server.
  @visibleForTesting
  Future<Offering> Function() offeringApi = () =>
      SubscriptionApi.fetchOffering(platform: currentStorePlatform);
  @visibleForTesting
  Future<SubscriptionState> Function({String? provider, String? token})
  purchaseApi = SubscriptionApi.purchaseSubscription;

  @override
  SubscriptionState build() => SubscriptionState.initial;

  /// Called by [AuthNotifier] after every `/auth/me` — cheap, off a request already made.
  void applyFromSession(SubscriptionSummary? summary) {
    if (summary == null)
      return; // older server / feature disabled: stay unknown, block nothing
    state = state.mergeSummary(summary);
  }

  /// Full read — only worth doing on the subscription screen and the paywall.
  Future<void> refresh() async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      state = (await SubscriptionApi.fetchSubscriptionStatus()).copyWith(
        isLoading: false,
      );
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e);
    }
  }

  /// Subscribes. Under the mock provider the server simply grants it; when the
  /// offering names a store, the store sells it first and the server verifies
  /// what the store returned. Throws [StorePurchaseCanceled] when the person
  /// closes the store's sheet — callers say nothing for that.
  Future<void> purchase() async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final offering = await offeringApi();
      final productId = offering.productId;
      if (offering.mock || productId == null || productId.isEmpty) {
        state = (await purchaseApi()).copyWith(isLoading: false);
        return;
      }
      final userId = ref.read(authProvider).value?.userId ?? '';
      final store = ref.read(storeBillingProvider);
      final receipt = await store.buy(productId: productId, userId: userId);
      state = (await purchaseApi(
        provider: receipt.provider,
        token: receipt.token,
      )).copyWith(isLoading: false);
      // Only once the server has it: an unfinished purchase is redelivered.
      await store.finish(receipt);
    } on StorePurchaseCanceled {
      state = state.copyWith(isLoading: false);
      rethrow;
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e);
      rethrow;
    }
  }

  /// "Restore purchases": hands the server every subscription this Apple ID /
  /// Google account already owns. Returns whether anything was restored.
  Future<bool> restore() async {
    final offering = await offeringApi();
    final productId = offering.productId;
    if (offering.mock || productId == null || productId.isEmpty) {
      await refresh();
      return false;
    }
    final userId = ref.read(authProvider).value?.userId ?? '';
    final store = ref.read(storeBillingProvider);
    final receipts = await store.restore(productId: productId, userId: userId);
    for (final r in receipts) {
      state = (await purchaseApi(provider: r.provider, token: r.token))
          .copyWith(isLoading: false);
      await store.finish(r);
    }
    return receipts.isNotEmpty;
  }

  Future<void> cancel() async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      state = (await SubscriptionApi.cancelSubscription()).copyWith(
        isLoading: false,
      );
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e);
      rethrow;
    }
  }

  Future<void> retryPayment() async {
    await SubscriptionApi.retrySubscriptionPayment();
    await refresh();
  }
}

final subscriptionProvider =
    NotifierProvider<SubscriptionNotifier, SubscriptionState>(
      SubscriptionNotifier.new,
    );

/// The one thing the rest of the app reads to decide "may this user act?".
///
/// Watches [clockDayProvider] so the boundary is re-evaluated when the app sits open
/// across it. While the server has told us nothing ([SubscriptionState.unknown]) this is
/// `true` — an unknown subscription never blocks the app; the backend 402 is the real gate.
final isEntitledProvider = Provider<bool>((ref) {
  ref.watch(clockDayProvider);
  final s = ref.watch(subscriptionProvider);
  if (s.unknown) return true;
  return s.entitledAt(DateTime.now().toUtc());
});

final isReadOnlyProvider = Provider<bool>(
  (ref) => !ref.watch(isEntitledProvider),
);

/// Lazy — fetched only when a paywall is about to render.
final offeringProvider = FutureProvider<Offering>(
  (ref) => SubscriptionApi.fetchOffering(platform: currentStorePlatform),
);

@visibleForTesting
SubscriptionState debugEntitledState({
  Duration validFor = const Duration(days: 5),
}) => SubscriptionState(
  status: SubscriptionStatus.active,
  currentPeriodEnd: DateTime.now().toUtc().add(validFor),
  unknown: false,
);

/// Wraps a write action so a lapsed user is sent to the renewal screen instead.
///
/// Use at call sites that fire a mutation — a "Set Budget" button, a "Donate" tap.
/// Read-only surfaces that only navigate to a *view* don't need this; and every
/// unguarded write still falls through to the backend 402 → the renewal screen via
/// [SubscriptionExpiryService].
VoidCallback guardedWrite(
  WidgetRef ref,
  BuildContext context,
  VoidCallback action,
) {
  return () {
    if (ref.read(isReadOnlyProvider)) {
      SubscriptionEndedPrompt.open(context);
      return;
    }
    action();
  };
}
