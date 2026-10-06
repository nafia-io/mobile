import 'package:flutter/material.dart';

/// Why someone is leaving — the delete screen's checkboxes. Wire names match
/// the API's `DeletionReason`; the order here is the order they are offered.
enum DeletionReason {
  tooExpensive('TOO_EXPENSIVE', 'It costs too much', Icons.sell_outlined),
  missingFeature(
    'MISSING_FEATURE',
    "It's missing something I need",
    Icons.extension_outlined,
  ),
  bankConnection(
    'BANK_CONNECTION',
    "My bank didn't connect properly",
    Icons.account_balance_outlined,
  ),
  privacy('PRIVACY', "I'm worried about my privacy", Icons.lock_outline),
  anotherApp('ANOTHER_APP', "I'm using another app", Icons.swap_horiz_rounded),
  notUseful('NOT_USEFUL', "It wasn't useful for me", Icons.do_not_disturb_alt),
  takingABreak(
    'TAKING_A_BREAK',
    "I'm just taking a break",
    Icons.self_improvement_rounded,
  ),
  other('OTHER', 'Something else', Icons.more_horiz_rounded);

  const DeletionReason(this.wire, this.label, this.icon);

  final String wire;
  final String label;
  final IconData icon;
}

/// Who bills an active subscription.
enum DeletionBilling { appStore, googlePlay, nafia }

class DeletionSubscription {
  const DeletionSubscription({
    required this.billing,
    required this.renews,
    required this.continuesAfterDeletion,
  });

  final DeletionBilling billing;
  final bool renews;

  /// Deleting the account will not stop the charges: a store subscription.
  /// Only the store can cancel it, so the screen says how.
  final bool continuesAfterDeletion;

  factory DeletionSubscription.fromJson(Map<String, dynamic> j) =>
      DeletionSubscription(
        billing: switch (j['billing']) {
          'APP_STORE' => DeletionBilling.appStore,
          'GOOGLE_PLAY' => DeletionBilling.googlePlay,
          _ => DeletionBilling.nafia,
        },
        renews: j['renews'] as bool? ?? false,
        continuesAfterDeletion: j['continuesAfterDeletion'] as bool? ?? false,
      );
}

/// What the delete flow needs before the deletion
/// (`GET /auth/account/deletion-preview`): only whether a subscription would go
/// on billing. No counts — the screen speaks in general terms.
class DeletionPreview {
  const DeletionPreview({this.subscription});

  final DeletionSubscription? subscription;

  factory DeletionPreview.fromJson(Map<String, dynamic> j) => DeletionPreview(
    subscription: j['subscription'] is Map<String, dynamic>
        ? DeletionSubscription.fromJson(j['subscription'] as Map<String, dynamic>)
        : null,
  );
}
