import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import '../config/theme.dart';
import '../providers/auth_provider.dart';
import '../providers/notifications_provider.dart';
import '../providers/review_provider.dart';
import '../providers/onboarding_flow.dart';
import '../providers/subscription_provider.dart';
import '../router/app_router.dart';
import '../services/onboarding_service.dart';
import '../services/push/pending_deep_link.dart';
import '../widgets/nafia_mark.dart';

class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen>
    with SingleTickerProviderStateMixin {
  // If auth resolution is still pending after this long, the user is almost
  // certainly stuck on a bad connection rather than a fast/normal check —
  // surface that instead of breathing at them indefinitely.
  static const _watchdogDuration = Duration(seconds: 8);

  late final AnimationController _breathController;
  Timer? _watchdog;
  bool _connectionTrouble = false;
  bool _retrying = false;

  @override
  void initState() {
    super.initState();
    _breathController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat(reverse: true);
    _armWatchdog();
  }

  void _armWatchdog() {
    _watchdog?.cancel();
    _watchdog = Timer(_watchdogDuration, () {
      if (!mounted) return;
      setState(() {
        _connectionTrouble = true;
        _retrying = false;
      });
    });
  }

  void _retry() {
    if (_retrying) return;
    setState(() => _retrying = true);
    _armWatchdog();
    ref.invalidate(authProvider);
  }

  void _applyPendingDeepLink() {
    final pending = PendingDeepLink.consume();
    if (pending == null) return;
    // After the frame that builds Home, so `/review` has Home to pop back to.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (pending == '/review') {
        goRouter.push(pending);
      } else {
        goRouter.go(pending);
      }
    });
  }

  Future<void> _routeAuthenticated(AuthState session) async {
    final step = resolveOnboardingStep(
      hasSeenTour: true,
      isAuthenticated: true,
      entitled: ref.read(isEntitledProvider),
      hasLinkedAccounts: session.hasLinkedAccounts,
    );
    // Only the connect step needs to know; nothing else waits on the read.
    final answered =
        step == OnboardingStep.accounts &&
        await OnboardingService.hasAnsweredConnectStep(session.userId);
    if (!mounted) return;
    final target =
        routerRedirectFor(step, connectAnswered: answered) ?? '/home';
    context.go(target);
    // A push tapped while we were still booting was stashed rather
    // than navigated (it would have been wiped by the `go` above).
    // Apply it now, on top of Home. Only when we did land on Home —
    // an unfinished onboarding step must not be skipped past.
    if (target == '/home') _applyPendingDeepLink();
  }

  Future<void> _routeUnauthenticated() async {
    final hasSeenOnboarding = await OnboardingService.hasSeenOnboarding();
    if (!mounted) return;
    context.go(hasSeenOnboarding ? '/login' : '/onboarding');
  }

  @override
  void dispose() {
    _watchdog?.cancel();
    _breathController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Listen (not watch) so navigation only fires on state transitions.
    ref.listen<AsyncValue<AuthState>>(authProvider, (_, next) {
      switch (next) {
        case AsyncData(:final value):
          _watchdog?.cancel();
          switch (value.status) {
            case AuthStatus.authenticated:
              // Deliberately not awaited, and deliberately before the navigation
              // rather than after it: the feed is warm by the time Home paints,
              // and nothing on this path ever waits for it. A notification is
              // never worth a frame of splash.
              unawaited(ref.read(notificationsProvider.notifier).warmUp());
              // Same discipline for the review queue: never awaited, so the
              // splash never waits on it; Home opens the deck once it lands if
              // it holds something this device hasn't shown yet.
              unawaited(ref.read(reviewQueueProvider.notifier).warmUp());
              // Resume the onboarding flow at the right step. authenticated ⇒ past
              // the tour; entitlement + linked-accounts come from the session we
              // just resolved.
              _routeAuthenticated(value);
            case AuthStatus.unauthenticated:
              _routeUnauthenticated();
            case AuthStatus.connectionError:
            case AuthStatus.unknown:
              if (mounted) {
                setState(() {
                  _connectionTrouble = true;
                  _retrying = false;
                });
              }
          }
        case AsyncError():
          // Unexpected failure resolving the session — treat the same as a
          // connectivity problem rather than guessing and booting to login.
          _watchdog?.cancel();
          if (mounted) {
            setState(() {
              _connectionTrouble = true;
              _retrying = false;
            });
          }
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
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 40),
              child: _connectionTrouble
                  ? _ConnectionTrouble(onRetry: _retry, retrying: _retrying)
                  : RepaintBoundary(
                      child: AnimatedBuilder(
                        animation: _breathController,
                        builder: (context, child) {
                          final t = Curves.easeInOut.transform(
                            _breathController.value,
                          );
                          return Opacity(
                            opacity: 0.35 + (0.65 * t),
                            child: child,
                          );
                        },
                        child: const NafiaMark(height: 64),
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ConnectionTrouble extends StatelessWidget {
  final VoidCallback onRetry;
  final bool retrying;

  const _ConnectionTrouble({required this.onRetry, required this.retrying});

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 56,
          height: 56,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.12),
            shape: BoxShape.circle,
          ),
          child: Icon(
            Icons.wifi_off_rounded,
            size: 26,
            color: Colors.white.withValues(alpha: 0.85),
          ),
        ),
        const SizedBox(height: 20),
        Text(
          "Can't reach Nafia right now",
          textAlign: TextAlign.center,
          style: GoogleFonts.plusJakartaSans(
            fontSize: 17,
            fontWeight: FontWeight.w600,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          "Might be your connection, might be barakah testing our sabr. "
          "Check your wifi or data and try again, inshaAllah.",
          textAlign: TextAlign.center,
          style: GoogleFonts.plusJakartaSans(
            fontSize: 14,
            color: Colors.white.withValues(alpha: 0.75),
            height: 1.5,
          ),
        ),
        const SizedBox(height: 28),
        _RetryButton(onRetry: onRetry, retrying: retrying),
      ],
    );
  }
}

class _RetryButton extends StatefulWidget {
  final VoidCallback onRetry;
  final bool retrying;

  const _RetryButton({required this.onRetry, required this.retrying});

  @override
  State<_RetryButton> createState() => _RetryButtonState();
}

class _RetryButtonState extends State<_RetryButton> {
  bool _isPressed = false;

  @override
  Widget build(BuildContext context) {
    final disabled = widget.retrying;
    return GestureDetector(
      onTapDown: disabled ? null : (_) => setState(() => _isPressed = true),
      onTapUp: disabled
          ? null
          : (_) {
              setState(() => _isPressed = false);
              widget.onRetry();
            },
      onTapCancel: disabled ? null : () => setState(() => _isPressed = false),
      child: AnimatedScale(
        scale: _isPressed ? 0.97 : 1.0,
        duration: const Duration(milliseconds: 140),
        curve: Curves.easeOutCubic,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: disabled ? 0.7 : 1.0),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: disabled
                ? [
                    SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        color: NafiaColors.brand,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      'Trying again…',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: NafiaColors.brand,
                      ),
                    ),
                  ]
                : [
                    Icon(
                      Icons.refresh_rounded,
                      size: 18,
                      color: NafiaColors.brand,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Try again',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: NafiaColors.brand,
                      ),
                    ),
                  ],
          ),
        ),
      ),
    );
  }
}
