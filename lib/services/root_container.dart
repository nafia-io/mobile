import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The single [ProviderContainer] backing the app, created explicitly
/// (instead of implicitly by [ProviderScope]) and handed to the app via
/// [UncontrolledProviderScope] in `main.dart`. This lets non-widget code —
/// the HTTP layer's session-expiry handling, in [SessionExpiryService] —
/// read and invalidate providers the same way a widget's `ref` would.
final rootContainer = ProviderContainer();
