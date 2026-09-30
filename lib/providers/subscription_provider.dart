import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/subscription_ended_prompt.dart';

import '../models/subscription.dart';
import '../services/api_service.dart';
import 'clock_provider.dart';

class SubscriptionNotifier extends Notifier<SubscriptionState> {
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
      state = (await ApiService.fetchSubscriptionStatus()).copyWith(
        isLoading: false,
      );
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e);
    }
  }

  Future<void> purchase() async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      state = (await ApiService.purchaseSubscription()).copyWith(
        isLoading: false,
      );
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e);
      rethrow;
    }
  }

  Future<void> cancel() async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      state = (await ApiService.cancelSubscription()).copyWith(
        isLoading: false,
      );
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e);
      rethrow;
    }
  }

  Future<void> retryPayment() async {
    await ApiService.retrySubscriptionPayment();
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
  (ref) => ApiService.fetchOffering(),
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
