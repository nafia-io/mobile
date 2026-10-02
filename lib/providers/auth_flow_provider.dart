import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../services/auth_flow.dart';
import '../services/push/pending_deep_link.dart';
import 'auth_provider.dart';
import 'onboarding_flow.dart';
import 'subscription_provider.dart';

/// The one [AuthFlow] the screens share; overridden in tests.
final authFlowProvider = Provider<AuthFlow>(
  (ref) => AuthFlow(
    refreshSession: () => ref.read(authProvider.notifier).onSessionRefresh(),
  ),
);

/// Where to send the user right after a successful sign-in: a push tapped while
/// logged out beats the ordinary onboarding-resume destination, since the user
/// asked for it explicitly and it would otherwise be lost the moment GoRouter's
/// auth redirect bounced them here. Pure and one-shot (consumes the stash), so
/// the decision itself is unit-testable without booting the whole screen.
String? consumePostAuthRedirect() {
  final pending = PendingDeepLink.consume();
  return pending == '/review' ? pending : null;
}

/// Carries on after a successful sign-in or sign-up. A stashed push destination
/// wins (`push`, matching `PushRouter`'s own convention for `/review`, which sits
/// on the root navigator outside every shell branch); otherwise [postAuthStep]
/// picks: a **new** account goes on to connect a bank (via the paywall when not
/// entitled), a returning one resumes. `go`, not push — this ends the sign-in
/// flow, and onboarding re-entry is the same code path a cold start takes.
void continueAfterAuth(
  BuildContext context,
  WidgetRef ref, {
  required bool newAccount,
}) {
  final pending = consumePostAuthRedirect();
  if (pending != null) {
    context.push(pending);
    return;
  }
  final step = postAuthStep(
    registering: newAccount,
    entitled: ref.read(isEntitledProvider),
    hasLinkedAccounts: ref.read(authProvider).value?.hasLinkedAccounts ?? false,
  );
  context.go(locationForPostAuthStep(step));
}
