import 'dart:async';

import 'package:flutter/foundation.dart';

import '../providers/subscription_provider.dart';
import '../router/app_router.dart';
import 'root_container.dart';
import 'subscription_ended_prompt.dart';

const kSubscriptionEndedMessage =
    'Your subscription has ended. Resubscribe to make changes.';

/// Fired by [ApiService]'s write helpers when a request comes back **402 with
/// `code: subscription_required`** — the user's subscription lapsed mid-session.
///
/// Deliberately *not* a logout (that's [SessionExpiryService]'s job for 401/403).
/// A lapsed subscriber stays signed in and keeps read access; this just refreshes
/// the local subscription state and points them at the resubscribe screen.
///
/// A screen firing several writes in a burst produces several 402s; [_debounce]
/// collapses that into one toast.
class SubscriptionExpiryService {
  SubscriptionExpiryService._();

  static DateTime? _lastShown;
  static const _debounce = Duration(seconds: 3);
  static Future<void> Function() _onRequired = _defaultOnRequired;

  static Future<void> handlePaymentRequired() async {
    final now = DateTime.now();
    if (_lastShown != null && now.difference(_lastShown!) < _debounce) return;
    _lastShown = now;
    await _onRequired();
  }

  static Future<void> _defaultOnRequired() async {
    await rootContainer.read(subscriptionProvider.notifier).refresh();
    final context = goRouter.routerDelegate.navigatorKey.currentContext;
    if (context != null && context.mounted) {
      // A blocked write nudges the user straight to the renewal screen rather than
      // leaving a toast to be missed. Debounced by [handlePaymentRequired] so a screen
      // firing several writes opens it once.
      await SubscriptionEndedPrompt.open(context);
    }
  }

  @visibleForTesting
  static void debugOverrideOnRequired(Future<void> Function()? fn) {
    _onRequired = fn ?? _defaultOnRequired;
    _lastShown = null;
  }

  @visibleForTesting
  static void debugReset() {
    _lastShown = null;
    _onRequired = _defaultOnRequired;
  }
}
