import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/subscription.dart';
import '../screens/renew_subscription_screen.dart';

/// Shows [RenewSubscriptionScreen] **once per lapse** — the first time the app opens
/// after a subscription has ended. Keyed by the period-end so a fresh lapse (a new
/// `currentPeriodEnd`) prompts again, but re-opening the app while already lapsed does
/// not nag.
///
/// After the first automatic show it is only reachable by tapping the Home
/// "Your subscription has ended" banner.
class SubscriptionEndedPrompt {
  SubscriptionEndedPrompt._();

  static const _prefix = 'subscription_ended_prompt_shown_';
  static bool _handledThisSession = false;

  /// Call from a screen the user actually lands on (Home). No-op unless the
  /// subscription is genuinely ended and we have not shown the prompt for this period.
  static Future<void> maybeShow(
    BuildContext context,
    SubscriptionState sub,
  ) async {
    if (_handledThisSession) return;
    if (sub.unknown) return;
    final end = sub.currentPeriodEnd;
    // Ended = we have a period end and it is in the past.
    if (end == null || DateTime.now().toUtc().isBefore(end)) return;

    final key = '$_prefix${end.millisecondsSinceEpoch}';
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(key) ?? false) {
      _handledThisSession = true;
      return;
    }
    await prefs.setBool(key, true);
    _handledThisSession = true;

    if (!context.mounted) return;
    await Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => const RenewSubscriptionScreen(),
      ),
    );
  }

  /// The banner's "open it again" path — always shows, no marker check.
  static Future<void> open(BuildContext context) => Navigator.of(
        context,
        rootNavigator: true,
      ).push(
        MaterialPageRoute(
          fullscreenDialog: true,
          builder: (_) => const RenewSubscriptionScreen(),
        ),
      );

  /// Test seam.
  @visibleForTesting
  static void resetSessionFlag() => _handledThisSession = false;
}
