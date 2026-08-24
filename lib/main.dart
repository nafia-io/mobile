import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_stripe/flutter_stripe.dart';
import 'config/app_config.dart';
import 'config/theme.dart';
import 'providers/theme_provider.dart';
import 'router/app_router.dart';
import 'services/root_container.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  Stripe.publishableKey = AppConfig.stripePublishableKey;
  Stripe.urlScheme = 'nafia';
  await Stripe.instance.applySettings();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  // Uses the explicitly-created rootContainer (rather than the implicit one
  // ProviderScope would create) so SessionExpiryService can read/invalidate
  // providers from the HTTP layer, outside the widget tree.
  runApp(UncontrolledProviderScope(container: rootContainer, child: const NafiaApp()));
}

class NafiaApp extends ConsumerWidget {
  const NafiaApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(themeProvider);
    return MaterialApp.router(
      title: 'Nafia',
      debugShowCheckedModeBanner: false,
      theme: NafiaTheme.light,
      darkTheme: NafiaTheme.dark,
      themeMode: themeMode,
      routerConfig: goRouter,
    );
  }
}
