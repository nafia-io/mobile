import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import '../config/theme.dart';
import '../providers/auth_provider.dart';
import '../services/onboarding_service.dart';
import '../widgets/nafia_mark.dart';

class SplashScreen extends ConsumerWidget {
  const SplashScreen({super.key});

  Future<void> _routeUnauthenticated(BuildContext context) async {
    final hasSeenOnboarding = await OnboardingService.hasSeenOnboarding();
    if (!context.mounted) return;
    context.go(hasSeenOnboarding ? '/login' : '/onboarding');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Listen (not watch) so navigation only fires on state transitions.
    ref.listen<AsyncValue<AuthState>>(authProvider, (_, next) {
      switch (next) {
        case AsyncData(:final value):
          if (value.isAuthenticated) {
            context.go('/home');
          } else {
            _routeUnauthenticated(context);
          }
        case AsyncError():
          _routeUnauthenticated(context);
        default:
          break; // still loading — stay on splash
      }
    });

    final isDark = Theme.of(context).brightness == Brightness.dark;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        body: Container(
          decoration: BoxDecoration(
            gradient: isDark ? NafiaGradients.brandDark : NafiaGradients.brand,
          ),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const NafiaMark(height: 64),
                const SizedBox(height: 20),
                Text(
                  'nafia',
                  style: GoogleFonts.fraunces(
                    fontSize: 28,
                    fontWeight: FontWeight.w600,
                    fontStyle: FontStyle.italic,
                    color: Colors.white,
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(height: 48),
                SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    color: Colors.white.withValues(alpha: 0.7),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
