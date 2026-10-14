import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The single [ProviderContainer] backing the app, created explicitly
/// (instead of implicitly by [ProviderScope]) and handed to the app via
/// [UncontrolledProviderScope] in `main.dart`. This lets non-widget code —
/// the HTTP layer's session-expiry handling, in [SessionExpiryService] —
/// read and invalidate providers the same way a widget's `ref` would.
final rootContainer = ProviderContainer();

/// The container for work that may finish after its widget is gone, such as a save that lands
/// after its sheet closed. While [context] is mounted that is its own scope's container, and
/// afterwards it is the app's. They are the same object in a running app (`main.dart` hands
/// [rootContainer] to the whole tree), so a widget gets the right one without importing the
/// global. Call it before the first `await`, while [context] is still mounted.
ProviderContainer containerFor(BuildContext context) =>
    context.mounted
        ? ProviderScope.containerOf(context, listen: false)
        : rootContainer;
