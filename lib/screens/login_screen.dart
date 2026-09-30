import 'dart:convert';
import 'dart:io';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:google_sign_in/google_sign_in.dart';
import '../config/app_config.dart';
import '../config/theme.dart';
import '../providers/auth_provider.dart';
import '../providers/onboarding_flow.dart';
import '../providers/subscription_provider.dart';
import '../services/auth_service.dart';
import '../services/google_sign_in_service.dart';
import '../services/push/pending_deep_link.dart';
import '../widgets/nafia_mark.dart';

/// The device locale as a BCP-47 tag (e.g. `en-US`). The backend maps it to a base
/// currency at registration (Currency.getInstance(Locale)); harmless on login.
String _deviceLanguageTag() =>
    WidgetsBinding.instance.platformDispatcher.locale.toLanguageTag();

/// Where to send the user right after a successful sign-in: a push tapped while
/// logged out beats the ordinary onboarding-resume destination, since the user
/// asked for it explicitly and it would otherwise be lost the moment GoRouter's
/// auth redirect bounced them here. Pure and one-shot (consumes the stash), so
/// the decision itself is unit-testable without booting the whole screen.
String? consumePostAuthRedirect() {
  final pending = PendingDeepLink.consume();
  return pending == '/review' ? pending : null;
}

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _nameController = TextEditingController();
  bool _obscurePassword = true;
  bool _isLoading = false;
  bool _isSignUp = false;

  final GoogleSignIn _googleSignIn = GoogleSignIn.instance;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _nameController.dispose();
    super.dispose();
  }

  String get _authBaseUrl => '${AppConfig.baseUrl}/api/auth';

  /// After a successful sign-in, resume the onboarding flow at the right step
  /// rather than always jumping to /home. `go` (not push) so re-entering the
  /// onboarding screen at the paywall is the same code path a cold start takes.
  void _resumeOnboarding() {
    final auth = ref.read(authProvider).value;
    final step = resolveOnboardingStep(
      hasSeenTour: true,
      isAuthenticated: true,
      entitled: ref.read(isEntitledProvider),
      hasLinkedAccounts: auth?.hasLinkedAccounts ?? false,
    );
    context.go(routerRedirectFor(step) ?? '/home');
  }

  /// A stashed push destination (see `PendingDeepLink`) wins over the ordinary
  /// onboarding-resume route. `push`, matching `PushRouter`'s own convention
  /// for `/review` — it sits on the root navigator, outside every shell branch.
  void _postAuthRedirect() {
    final pending = consumePostAuthRedirect();
    if (pending != null) {
      context.push(pending);
    } else {
      _resumeOnboarding();
    }
  }

  Future<void> _handleLogin() async {
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    if (email.isEmpty || password.isEmpty) {
      _showError('Please enter your email and password');
      return;
    }
    setState(() => _isLoading = true);
    try {
      final response = await http.post(
        Uri.parse('$_authBaseUrl/login'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'email': email, 'password': password}),
      );
      if (response.statusCode == 200) {
        final body = jsonDecode(response.body) as Map<String, dynamic>;
        await AuthService.saveToken(body['token'] as String);
        await ref.read(authProvider.notifier).onSessionRefresh();
        if (mounted) _postAuthRedirect();
      } else if (response.statusCode == 401 || response.statusCode == 403) {
        _showError('Invalid email or password');
      } else {
        _showError("Couldn't connect to the server. Please try again.");
      }
    } on SocketException catch (_) {
      _showError('No internet connection. Please check your network.');
    } on TimeoutException catch (_) {
      _showError('Connection timed out. Please try again.');
    } catch (e) {
      _showError("Something went wrong. Please try again.");
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _handleRegister() async {
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    final name = _nameController.text.trim();
    if (email.isEmpty || password.isEmpty) {
      _showError('Please enter your email and password');
      return;
    }
    if (password.length < 8) {
      _showError('Password must be at least 8 characters');
      return;
    }
    setState(() => _isLoading = true);
    try {
      final response = await http.post(
        Uri.parse('$_authBaseUrl/register'),
        headers: {
          'Content-Type': 'application/json',
          'Accept-Language': _deviceLanguageTag(),
        },
        body: jsonEncode({
          'email': email,
          'password': password,
          if (name.isNotEmpty) 'displayName': name,
        }),
      );
      if (response.statusCode == 201) {
        final body = jsonDecode(response.body) as Map<String, dynamic>;
        await AuthService.saveToken(body['token'] as String);
        await ref.read(authProvider.notifier).onSessionRefresh();
        if (mounted) _postAuthRedirect();
      } else if (response.statusCode == 409) {
        _showError('An account with this email already exists');
      } else if (response.statusCode == 400) {
        _showError('Password must be at least 8 characters');
      } else {
        _showError('Registration failed. Please try again');
      }
    } on SocketException catch (_) {
      _showError('No internet connection. Please check your network.');
    } on TimeoutException catch (_) {
      _showError('Connection timed out. Please try again.');
    } catch (e) {
      _showError('Something went wrong. Please try again.');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _handleGoogleSignIn() async {
    setState(() => _isLoading = true);
    try {
      await GoogleSignInService.ensureInitialized();
      // Try the silent, no-picker path first (fast path for a user who is
      // still authorized from a previous sign-in on this device); only fall
      // back to the full interactive picker if that doesn't resolve. Doing
      // this here, on tap, rather than automatically on screen load, means
      // nothing signs the user in without them asking for it — important
      // since logging out must not immediately resume the same session.
      GoogleSignInAccount? account = await _googleSignIn
          .attemptLightweightAuthentication();
      if (account == null) {
        try {
          account = await _googleSignIn.authenticate();
        } on GoogleSignInException catch (e) {
          // The user cancelling the flow surfaces as a `canceled` exception
          // rather than a null return value; treat it as a silent no-op like
          // the old signIn()-returns-null case did.
          if (e.code == GoogleSignInExceptionCode.canceled) {
            if (mounted) setState(() => _isLoading = false);
            return;
          }
          rethrow;
        }
      }
      await _completeGoogleSignIn(account);
    } on SocketException catch (_) {
      _showError('No internet connection. Please check your network.');
    } on TimeoutException catch (_) {
      _showError('Connection timed out. Please try again.');
    } catch (e) {
      _showError('Google sign in failed. Please try again.');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  /// Exchanges an authenticated [GoogleSignInAccount]'s ID token for a Nafia
  /// session. Shared by the button-triggered `authenticate()` flow and the
  /// silent `attemptLightweightAuthentication()` flow run on screen init.
  Future<void> _completeGoogleSignIn(GoogleSignInAccount account) async {
    setState(() => _isLoading = true);
    try {
      final idToken = account.authentication.idToken;
      if (idToken == null) {
        _showError('Google sign in failed: could not retrieve ID token');
        return;
      }
      final response = await http.post(
        Uri.parse('$_authBaseUrl/google'),
        headers: {
          'Content-Type': 'application/json',
          'Accept-Language': _deviceLanguageTag(),
        },
        body: jsonEncode({'idToken': idToken}),
      );
      if (response.statusCode == 200) {
        final body = jsonDecode(response.body) as Map<String, dynamic>;
        await AuthService.saveToken(body['token'] as String);
        await ref.read(authProvider.notifier).onSessionRefresh();
        if (mounted) _postAuthRedirect();
      } else if (response.statusCode == 409) {
        _showError(
          'This email is registered with a password. Please sign in with your password',
        );
      } else {
        _showError('Google sign in failed. Please try again');
      }
    } on SocketException catch (_) {
      _showError('No internet connection. Please check your network.');
    } on TimeoutException catch (_) {
      _showError('Connection timed out. Please try again.');
    } catch (e) {
      _showError('Google sign in failed. Please try again.');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final screenHeight = MediaQuery.of(context).size.height;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: NafiaColors.brand,
        body: Stack(
          fit: StackFit.expand,
          children: [
            // ── Gradient fills whole screen behind everything ─────────────
            Positioned.fill(
              child: Container(
                decoration: const BoxDecoration(gradient: NafiaGradients.brand),
              ),
            ),

            // Decorative translucent circles in hero
            Positioned(top: -80, right: -60, child: _circle(240, 0.12)),
            Positioned(top: 60, left: -80, child: _circle(180, 0.08)),
            Positioned(top: 160, right: 20, child: _circle(80, 0.07)),
            Positioned(top: -30, left: 40, child: _circle(90, 0.06)),
            Positioned(top: 220, left: -20, child: _circle(60, 0.05)),

            // ── Card panel ────────────────────────────────────────────────
            Positioned(
              top: screenHeight * 0.48,
              left: 0,
              right: 0,
              bottom: 0,
              child: Container(
                decoration: BoxDecoration(
                  color: context.nc.surface,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(36),
                  ),
                ),
              ),
            ),

            // ── Logo & wordmark in hero ───────────────────────────────────
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: screenHeight * 0.50,
              child: SafeArea(
                bottom: false,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const NafiaMark(height: 56),
                    const SizedBox(height: 18),
                    const Text(
                      'nafia',
                      style: TextStyle(
                        fontSize: 30,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                        letterSpacing: -1.2,
                      ),
                    ),
                    const SizedBox(height: 10),
                    // Tagline pill
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.20),
                          width: 1,
                        ),
                      ),
                      child: Text(
                        'Financial clarity, simplified.',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: Colors.white.withValues(alpha: 0.85),
                          letterSpacing: 0.2,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextButton.icon(
                      onPressed: () => context.push('/onboarding'),
                      style: TextButton.styleFrom(
                        foregroundColor: Colors.white.withValues(alpha: 0.8),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                      ),
                      icon: const Icon(
                        Icons.play_circle_outline_rounded,
                        size: 16,
                      ),
                      label: const Text(
                        'Take the tour',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // ── Form on white card ────────────────────────────────────────
            Positioned(
              top: screenHeight * 0.48,
              left: 0,
              right: 0,
              bottom: 0,
              child: SafeArea(
                top: false,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(24, 20, 24, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Name (sign-up only)
                      if (_isSignUp) ...[
                        _Field(
                          controller: _nameController,
                          hint: 'Full name (optional)',
                          icon: Icons.person_outline_rounded,
                          autocorrect: false,
                        ),
                        const SizedBox(height: 12),
                      ],

                      // Email
                      _Field(
                        controller: _emailController,
                        hint: 'Email address',
                        icon: Icons.mail_outline_rounded,
                        keyboardType: TextInputType.emailAddress,
                        autocorrect: false,
                      ),
                      const SizedBox(height: 12),

                      // Password
                      _Field(
                        controller: _passwordController,
                        hint: _isSignUp
                            ? 'Password (min. 8 characters)'
                            : 'Password',
                        icon: Icons.lock_outline_rounded,
                        obscureText: _obscurePassword,
                        suffixIcon: IconButton(
                          icon: Icon(
                            _obscurePassword
                                ? Icons.visibility_off_outlined
                                : Icons.visibility_outlined,
                            size: 20,
                            color: context.nc.textMuted,
                          ),
                          onPressed: () => setState(
                            () => _obscurePassword = !_obscurePassword,
                          ),
                        ),
                      ),

                      // Forgot password (sign-in only)
                      if (!_isSignUp)
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton(
                            onPressed: () {},
                            style: TextButton.styleFrom(
                              foregroundColor: NafiaColors.brand,
                              padding: const EdgeInsets.symmetric(
                                vertical: 8,
                                horizontal: 4,
                              ),
                            ),
                            child: const Text(
                              'Forgot password?',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      const SizedBox(height: 6),

                      // Primary action button
                      _GradientButton(
                        onPressed: _isLoading
                            ? null
                            : (_isSignUp ? _handleRegister : _handleLogin),
                        isLoading: _isLoading,
                        label: _isSignUp ? 'Create Account' : 'Sign In',
                      ),
                      const SizedBox(height: 16),

                      // Divider
                      Row(
                        children: [
                          Expanded(child: Divider(color: context.nc.border)),
                          Padding(
                            padding: EdgeInsets.symmetric(horizontal: 16),
                            child: Text(
                              'or',
                              style: TextStyle(
                                fontSize: 13,
                                color: context.nc.textMuted,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                          Expanded(child: Divider(color: context.nc.border)),
                        ],
                      ),
                      const SizedBox(height: 14),

                      // Google
                      OutlinedButton(
                        onPressed: _isLoading ? null : _handleGoogleSignIn,
                        style: OutlinedButton.styleFrom(
                          backgroundColor: Colors.white,
                          side: BorderSide(
                            color: context.nc.border,
                            width: 1.5,
                          ),
                          minimumSize: const Size(double.infinity, 54),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 14,
                          ),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Image.asset(
                              'assets/images/google_logo.png',
                              height: 20,
                              width: 20,
                            ),
                            const SizedBox(width: 12),
                            const Text(
                              'Continue with Google',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                // Fixed dark text, not context.nc.textPrimary: the
                                // button itself stays white in both themes (the
                                // colored "G" logo needs a light surface), so its
                                // label must stay dark rather than flipping to
                                // near-white and disappearing in dark mode.
                                color: NafiaColors.textPrimary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),

                      // Toggle sign-in / sign-up
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            _isSignUp
                                ? 'Already have an account?'
                                : "Don't have an account?",
                            style: TextStyle(
                              color: context.nc.textSecondary,
                              fontSize: 14,
                            ),
                          ),
                          TextButton(
                            onPressed: _isLoading
                                ? null
                                : () => setState(() {
                                    _isSignUp = !_isSignUp;
                                    _nameController.clear();
                                    _emailController.clear();
                                    _passwordController.clear();
                                  }),
                            style: TextButton.styleFrom(
                              foregroundColor: NafiaColors.brand,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                              ),
                            ),
                            child: Text(
                              _isSignUp ? 'Sign In' : 'Sign Up',
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 14,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _circle(double size, double opacity) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: Colors.white.withValues(alpha: opacity),
    ),
  );
}

// ── Text field ───────────────────────────────────────────────────────────────
class _Field extends StatelessWidget {
  final TextEditingController controller;
  final String hint;
  final IconData icon;
  final TextInputType keyboardType;
  final bool autocorrect;
  final bool obscureText;
  final Widget? suffixIcon;

  const _Field({
    required this.controller,
    required this.hint,
    required this.icon,
    this.keyboardType = TextInputType.text,
    this.autocorrect = true,
    this.obscureText = false,
    this.suffixIcon,
  });

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      keyboardType: keyboardType,
      autocorrect: autocorrect,
      obscureText: obscureText,
      style: TextStyle(
        color: context.nc.textPrimary,
        fontSize: 15,
        fontWeight: FontWeight.w500,
      ),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(
          color: context.nc.textMuted,
          fontSize: 15,
          fontWeight: FontWeight.w400,
        ),
        prefixIcon: Icon(icon, size: 20, color: context.nc.textMuted),
        suffixIcon: suffixIcon,
        filled: true,
        fillColor: context.nc.muted,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: NafiaColors.brand, width: 1.5),
        ),
        contentPadding: const EdgeInsets.symmetric(
          vertical: 16,
          horizontal: 16,
        ),
      ),
    );
  }
}

class _GradientButton extends StatelessWidget {
  final VoidCallback? onPressed;
  final bool isLoading;
  final String label;

  const _GradientButton({
    required this.onPressed,
    required this.isLoading,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onPressed,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        height: 52,
        decoration: BoxDecoration(
          gradient: onPressed == null
              ? const LinearGradient(
                  colors: [Color(0xFF9CA3AF), Color(0xFF9CA3AF)],
                )
              : NafiaGradients.brand,
          borderRadius: BorderRadius.circular(14),
          boxShadow: onPressed == null ? [] : NafiaShadows.brandGlow(),
        ),
        child: Center(
          child: isLoading
              ? const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    color: Colors.white,
                  ),
                )
              : Text(
                  label,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                    letterSpacing: -0.2,
                  ),
                ),
        ),
      ),
    );
  }
}
