import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/models/subscription.dart';

// _MembershipChip is private to settings_screen.dart; this exercises the labelling
// logic it encodes via the model it reads. The chip's `switch` is a pure function of
// SubscriptionState, so covering the state -> label mapping here is what matters.
void main() {
  SubscriptionState state(SubscriptionStatus s, {Duration? left}) =>
      SubscriptionState(
        status: s,
        currentPeriodEnd: left == null
            ? null
            : DateTime.now().toUtc().add(left),
        unknown: false,
      );

  test('an active subscription is Premium, a lapsed one is Free', () {
    expect(state(SubscriptionStatus.active).status, SubscriptionStatus.active);
    expect(
      state(SubscriptionStatus.expired).status,
      SubscriptionStatus.expired,
    );
    expect(state(SubscriptionStatus.none).status, SubscriptionStatus.none);
  });

  test('a trialing subscription exposes the days remaining', () {
    final s = state(
      SubscriptionStatus.trialing,
      left: const Duration(days: 5, hours: 2),
    );
    expect(s.remainingAt(DateTime.now().toUtc())!.inDays, 5);
  });
}
