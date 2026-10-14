import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// The three sections of the Deen screen, in header order.
enum DeenSection { amanah, sadaqah, zakat }

/// A one-shot "open Deen on this section" request.
///
/// A route alone can't carry it: Deen is a shell branch that is built the
/// first time it is visited and then kept alive, so the screen may be mounted
/// already (a query parameter would never reach `initState` again, and would
/// replay on every later branch switch) or not mounted at all. `DeenScreen`
/// reads the pending request when it mounts and listens for one while it is
/// up; either way it clears the request once it has acted on it, so a later
/// visit by the nav bar opens wherever the user left it.
class DeenTabRequestNotifier extends Notifier<DeenSection?> {
  @override
  DeenSection? build() => null;

  void request(DeenSection section) => state = section;

  void clear() => state = null;
}

final deenTabRequestProvider =
    NotifierProvider<DeenTabRequestNotifier, DeenSection?>(
      DeenTabRequestNotifier.new,
    );

/// Goes to the Deen tab and asks it to show [section].
void openDeen(BuildContext context, DeenSection section) {
  ProviderScope.containerOf(
    context,
    listen: false,
  ).read(deenTabRequestProvider.notifier).request(section);
  context.go('/deen');
}
