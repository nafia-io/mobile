import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_stripe/flutter_stripe.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'config/app_config.dart';
import 'config/theme.dart';
import 'providers/theme_provider.dart';
import 'router/app_router.dart';
import 'services/persistent_http_client.dart';
import 'services/root_container.dart';
import 'services/startup_prefetch.dart';
import 'services/timezone_service.dart';
import 'services/home_hero_page_pref.dart';
import 'services/home_bento_order_pref.dart';
import 'services/home_stat_visibility_pref.dart';
import 'providers/clock_provider.dart';
import 'services/push/push_service.dart';
import 'firebase_options.dart';

/// Must be a top-level function (not a class method or closure) — FCM
/// invokes it in a separate background isolate that has no access to any
/// app state, `main()`'s local variables included. Deliberately empty: v1
/// has no background *data* processing to do, only foreground/tap display,
/// which `PushService` handles separately. FCM still requires this handler
/// to be registered for background/terminated delivery to work at all.
@pragma('vm:entry-point')
Future<void> _firebaseBackgroundHandler(RemoteMessage message) async {}

/// Every request in the app goes through one client with connection reuse and a timeout; see
/// [PersistentHttpClient]. The zone it is installed in must be the one that calls `runApp`.
final _httpClient = PersistentHttpClient();

Future<void> main() => http.runWithClient(_main, () => _httpClient);

Future<void> _main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // A Firebase init failure (missing config, no network on first launch)
  // must never brick app startup — push notifications are additive, not a
  // hard dependency for the rest of the app to function.
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    FirebaseMessaging.onBackgroundMessage(_firebaseBackgroundHandler);
    await PushService.init();
  } catch (_) {
    // Swallowed deliberately — see comment above.
  }

  // Resolve the device timezone before the first request goes out, so every call
  // carries X-Timezone and the server buckets months on the user's calendar rather
  // than falling back to UTC. Awaited (it is a fast platform channel) and never
  // throws — a device that cannot report a zone simply omits the header.
  await TimeZoneService.refresh();

  // Restore which Home-hero slide the user last had open.
  await HomeHeroPagePref.prime();

  // Restore the user's drag-to-reorder of the Home overview tiles.
  await HomeBentoOrderPref.prime();

  // Restore which Home-hero stat chips (Sadaqah, Debt) the user has hidden.
  await HomeStatVisibilityPref.prime();

  Stripe.publishableKey = AppConfig.stripePublishableKey;
  Stripe.urlScheme = 'nafia';
  await Stripe.instance.applySettings();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  // Uses the explicitly-created rootContainer (rather than the implicit one
  // ProviderScope would create) so SessionExpiryService can read/invalidate
  // providers from the HTTP layer, outside the widget tree.
  runApp(
    UncontrolledProviderScope(
      container: rootContainer,
      child: const NafiaApp(),
    ),
  );
}

class NafiaApp extends ConsumerWidget {
  const NafiaApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(themeProvider);
    // Mounts the warm (non-blocking) startup request lane — see StartupPrefetch.
    ref.watch(startupPrefetchProvider);
    // Keeps the shared midnight timer alive so month-scoped screens roll over.
    ref.watch(clockDayProvider);
    return MaterialApp.router(
      title: 'Nafia',
      debugShowCheckedModeBanner: false,
      theme: NafiaTheme.light,
      darkTheme: NafiaTheme.dark,
      themeMode: themeMode,
      routerConfig: goRouter,
      // Respect the OS accessibility text-size setting everywhere (no widget
      // opts out of the ambient MediaQuery.textScaler), but clamp it rather
      // than pass it through raw. This app's layouts are built around exact
      // pixel widths in many places (fixed-diameter badges, chips whose width
      // is asserted never to change, segmented pills) — Android/iOS allow up
      // to ~2–3.5x text scale, which would overflow or clip those well before
      // reaching the OS max. 1.3x still gives a real, visible readability
      // boost to anyone who has turned the setting up, without the app
      // breaking under the most extreme settings it can't have been built
      // against everywhere.
      builder: (context, child) => MediaQuery.withClampedTextScaling(
        minScaleFactor: 1.0,
        maxScaleFactor: 1.3,
        child: child!,
      ),
    );
  }
}
