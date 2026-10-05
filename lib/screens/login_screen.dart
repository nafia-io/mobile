import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../config/theme.dart';
import '../providers/auth_flow_provider.dart';
import '../services/auth_flow.dart';
import '../widgets/navigation/header_back_button.dart';
import '../widgets/onboarding/auth_buttons.dart';
import '../widgets/onboarding/auth_form_parts.dart';
import '../widgets/onboarding/email_code_step.dart';
import '../widgets/onboarding/login_hero.dart';
import '../widgets/onboarding/onboarding_backdrop.dart';
import '../widgets/onboarding/onboarding_text_styles.dart';
import '../widgets/top_toast.dart';

export '../providers/auth_flow_provider.dart' show consumePostAuthRedirect;

/// Which form the email step opens on. The tour's "Continue with email" opens it
/// on [register]; the splash and sign-out open on [signIn].
enum AuthMode { signIn, register }

/// One curve for everything that moves with the sheet — the picture's scale and
/// slide, and the scrim's blur and tint — in both directions. They used to differ
/// (ease-out for the picture, ease-in-out for the scrim), so on close the picture
/// had already scaled back while it was still blurred.
const _kExpandCurve = Curves.easeInOutCubic;

/// The login screen: the Nafia mark among the things Nafia is for, and a compact
/// sheet of three ways in — Google (which signs up *or* logs in), Apple (a
/// placeholder), email.
///
/// **Continue with email** grows the sheet upward and darkens the picture behind
/// it, and the buttons give way to the form. Why a swap and not "form below the
/// buttons": with the keyboard up, three buttons plus a form would not fit above
/// it, and once someone has chosen email the other two are noise. A chevron (or the
/// darkened picture, a swipe down, or the system back) returns to the three. Opened
/// from the tour — where email was already chosen — it starts expanded.
///
/// Inside the form, **Create an account** flips it to registration and the primary
/// button's label is replaced in place, from "Sign in".
///
/// Registering is two steps in the same sheet: the email and password (which
/// create the account, unconfirmed), then the six-digit code emailed to that
/// address ([EmailCodeStep]), which opens it. Signing in to a sign-up that was
/// never finished lands on the same code step. It slides in from the right as
/// the form slides out to the left, and back the other way.
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({
    super.key,
    this.initialMode = AuthMode.signIn,
    this.animateHero = true,
  });

  final AuthMode initialMode;

  /// Whether the hero's objects drift. Tests turn it off: a never-ending
  /// animation means the page never settles.
  final bool animateHero;

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  static const _expandDuration = Duration(milliseconds: 340);

  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _emailFocus = FocusNode();
  final _passwordFocus = FocusNode();
  final _sheetKey = GlobalKey();

  bool _obscurePassword = true;
  bool _isLoading = false;
  late bool _emailOpen = widget.initialMode == AuthMode.register;
  late bool _isSignUp = widget.initialMode == AuthMode.register;

  /// Height of the sheet with just the three buttons — what the hero is sized
  /// against, so it never moves as the sheet grows over it. Measured, because it
  /// depends on the font size and the bottom inset; this is a first guess.
  double _collapsedHeight = 322;

  /// On the code step of a sign-up (the form's second step).
  bool _codeStep = false;

  /// Where, and until when, the last code went — kept across a trip back to
  /// the form, so returning with the same details goes straight back to the
  /// boxes (the account already exists; registering again would be a 409).
  String? _codeSentTo;
  String? _codePassword;
  DateTime? _codeExpiresAt;
  DateTime _resendAt = DateTime.fromMillisecondsSinceEpoch(0);
  int _codeLength = 6;

  /// True from the moment the form starts closing until the sheet has finished
  /// shrinking. Measuring in that window reads the sheet *mid-collapse* — still
  /// tall — and would resize the hero to match, so the picture visibly jumped
  /// smaller as the form closed and back up at the next rebuild.
  bool _closing = false;
  Timer? _closingTimer;

  @override
  void dispose() {
    _closingTimer?.cancel();
    _emailController.dispose();
    _passwordController.dispose();
    _emailFocus.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  // The keyboard is never raised for them: opening the form shows the form, and
  // the keyboard comes when they tap a field. Raising it on its own pushed the
  // sheet up over the picture before they had asked to type anything.
  void _openEmail() {
    _closingTimer?.cancel();
    setState(() {
      _closing = false;
      _emailOpen = true;
    });
  }

  void _closeEmail() {
    FocusManager.instance.primaryFocus?.unfocus();
    _closingTimer?.cancel();
    // Once the sheet (and the keyboard under it) has settled, measure it — with
    // the setState, so the measuring build runs even if nothing else rebuilds.
    _closingTimer = Timer(
      _expandDuration + const Duration(milliseconds: 120),
      () {
        if (mounted) setState(() => _closing = false);
      },
    );
    setState(() {
      _closing = true;
      _emailOpen = false;
      _codeStep = false;
    });
  }

  /// Runs one sign-in attempt behind the loading state and acts on how it ended.
  Future<void> _run(Future<AuthOutcome> Function(AuthFlow flow) attempt) async {
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    setState(() => _isLoading = true);
    final outcome = await attempt(ref.read(authFlowProvider));
    if (!mounted) return;
    setState(() => _isLoading = false);
    switch (outcome) {
      case AuthSucceeded(:final newAccount):
        continueAfterAuth(context, ref, newAccount: newAccount);
      // Signed up, or signed in to a sign-up never finished: the code is in
      // the inbox (or can be sent soon), and the account opens once it is in.
      case AuthVerificationRequired(:final code):
        _codeSent(email, password, code);
        _showCodeStep();
      case AuthEmailTaken(:final message):
        showTopToast(context, message: message);
        _turnToSignIn();
      case AuthFailed(:final message):
        showTopToast(context, message: message);
      case AuthCancelled():
        break;
    }
  }

  void _submit() {
    final email = _emailController.text.trim();
    // Back from the code step and on again with the same details: the
    // account already exists, so go back to its boxes rather than be told so.
    if (email == _codeSentTo && _passwordController.text == _codePassword) {
      _showCodeStep();
      return;
    }
    _run(
      (flow) => _isSignUp
          ? flow.register(email, _passwordController.text)
          : flow.login(email, _passwordController.text),
    );
  }

  /// "This email already exists": on to Sign in, keeping what was typed — an
  /// unfinished sign-up is most likely theirs, and signing in with the same
  /// password picks it up again with a fresh code.
  void _turnToSignIn() => setState(() => _isSignUp = false);

  /// Remembers the code's clocks, and the address and password the account
  /// was opened with — what the code step's resend and verify send, even if
  /// the fields are edited on the way back.
  void _codeSent(String email, String password, CodeSent sent) {
    final now = DateTime.now();
    setState(() {
      _codeSentTo = email;
      _codePassword = password;
      _codeExpiresAt = now.add(sent.expiresIn);
      _resendAt = now.add(sent.resendIn);
      _codeLength = sent.codeLength;
    });
  }

  void _showCodeStep() => setState(() => _codeStep = true);

  /// Back to the email and password, both kept.
  void _leaveCodeStep() => setState(() => _codeStep = false);

  /// The account opens with the code. On success the boxes light up for a
  /// moment before the screen moves on.
  Future<AuthOutcome> _verifyCode(String code) async {
    final outcome = await ref
        .read(authFlowProvider)
        .verifyEmail(_codeSentTo!, _codePassword!, code);
    if (!mounted) return outcome;
    if (outcome case AuthSucceeded(:final newAccount)) {
      unawaited(
        Future<void>.delayed(const Duration(milliseconds: 700), () {
          if (mounted) continueAfterAuth(context, ref, newAccount: newAccount);
        }),
      );
    }
    return outcome;
  }

  Future<CodeRequestOutcome> _resendCode() async {
    final email = _codeSentTo!;
    final password = _codePassword!;
    final outcome = await ref
        .read(authFlowProvider)
        .resendCode(email, password);
    if (mounted && outcome is CodeSent) _codeSent(email, password, outcome);
    return outcome;
  }

  /// The email carries over — it's the same person changing which door they
  /// use. The password doesn't: a sign-up password and a sign-in attempt are
  /// different things.
  void _toggleMode() => setState(() {
    _isSignUp = !_isSignUp;
    _passwordController.clear();
  });

  /// Reads the collapsed sheet's real height once laid out.
  void _measureCollapsed() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final box = _sheetKey.currentContext?.findRenderObject() as RenderBox?;
      if (!mounted || _emailOpen || _closing || box == null || !box.hasSize) {
        return;
      }
      if ((box.size.height - _collapsedHeight).abs() > 1) {
        setState(() => _collapsedHeight = box.size.height);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pushed = context.canPop();
    final keyboardUp = media.viewInsets.bottom > 0;
    if (!_emailOpen && !_closing) _measureCollapsed();

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: NafiaColors.brandDeep,
        // The keyboard is handled by hand below so the hero — which fills the
        // screen — is never squashed by it; only the sheet rides up.
        resizeToAvoidBottomInset: false,
        // Neither iOS's swipe from the left edge nor Android's back may carry
        // someone off to the tour (or whatever is beneath this screen): a
        // `doNotPop` route also turns the iOS swipe gesture off. What back *does*
        // do is close the form, if it is open. Leaving is deliberate — the
        // picture's Back button, which pops directly. On the root screen (nothing
        // beneath) back is left alone, so Android can still leave the app.
        body: PopScope(
          canPop: !_emailOpen && !pushed,
          onPopInvokedWithResult: (didPop, _) {
            if (didPop) return;
            // One step at a time: the code step goes back to the form, the
            // form back to the three buttons.
            if (_codeStep) {
              _leaveCodeStep();
            } else if (_emailOpen) {
              _closeEmail();
            }
          },
          child: OnboardingBackdrop(
            scene: true,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final fullHeight = constraints.maxHeight;
                final heroHeight = math.max(
                  0.0,
                  fullHeight - _collapsedHeight - media.padding.top,
                );
                final canPop = pushed;
                return Stack(
                  children: [
                    Positioned(
                      top: media.padding.top,
                      left: 0,
                      right: 0,
                      height: heroHeight,
                      // As the sheet rises the picture recedes a little, so the
                      // change reads as one movement rather than a panel
                      // appearing over a static page.
                      child: AnimatedOpacity(
                        // With the keyboard up the sheet covers most of the
                        // picture, and half of an orbit peeking out above it
                        // reads as a mistake; a small mark stands in (below).
                        opacity: _emailOpen && keyboardUp ? 0 : 1,
                        duration: const Duration(milliseconds: 220),
                        child: AnimatedScale(
                          scale: _emailOpen ? 0.94 : 1,
                          duration: _expandDuration,
                          curve: _kExpandCurve,
                          child: AnimatedSlide(
                            offset: Offset(0, _emailOpen ? -0.03 : 0),
                            duration: _expandDuration,
                            curve: _kExpandCurve,
                            child: LoginHero(
                              height: heroHeight,
                              drift: widget.animateHero,
                            ),
                          ),
                        ),
                      ),
                    ),
                    // The picture darkens behind the rising sheet. Tapping it
                    // is the natural way to dismiss.
                    Positioned.fill(
                      child: IgnorePointer(
                        ignoring: !_emailOpen,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: _closeEmail,
                          child: _Scrim(
                            open: _emailOpen,
                            duration: _expandDuration,
                          ),
                        ),
                      ),
                    ),
                    // A way back (reached from the tour) or a way to the tour —
                    // out of the way once the sheet is up, where the chevron
                    // inside it is the way back. Both sit top-left: the
                    // backdrop's crescent and its halo are top-right, and a
                    // link there was lost against them.
                    Positioned(
                      top: media.padding.top + 4,
                      left: 20,
                      right: 20,
                      child: AnimatedOpacity(
                        opacity: _emailOpen ? 0 : 1,
                        duration: const Duration(milliseconds: 200),
                        child: IgnorePointer(
                          ignoring: _emailOpen,
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: canPop
                                ? HeaderBackButton(onTap: () => context.pop())
                                : const _TourButton(),
                          ),
                        ),
                      ),
                    ),
                    Positioned.fill(
                      child: Column(
                        children: [
                          SizedBox(height: media.padding.top),
                          // What is left above the sheet. Normally the picture
                          // shows through it; with the keyboard up, a small white
                          // mark sits centred here instead — if there is room.
                          Expanded(
                            child: IgnorePointer(
                              child: LayoutBuilder(
                                builder: (context, c) {
                                  final markHeight = math.min(
                                    40.0,
                                    c.maxHeight - 24,
                                  );
                                  final show =
                                      _emailOpen &&
                                      keyboardUp &&
                                      markHeight >= 22;
                                  return AnimatedOpacity(
                                    opacity: show ? 1 : 0,
                                    duration: const Duration(milliseconds: 220),
                                    child: Center(
                                      child: show
                                          ? LoginMark(height: markHeight)
                                          : const SizedBox.shrink(),
                                    ),
                                  );
                                },
                              ),
                            ),
                          ),
                          // Follows the keyboard frame for frame, so the sheet
                          // rises with it rather than after it.
                          Padding(
                            padding: EdgeInsets.only(
                              bottom: media.viewInsets.bottom,
                            ),
                            child: _buildSheet(
                              context,
                              maxHeight:
                                  fullHeight -
                                  media.viewInsets.bottom -
                                  media.padding.top -
                                  12,
                              bottomInset: keyboardUp
                                  ? 0
                                  : media.padding.bottom,
                              color: isDark ? context.nc.surface : _kSheetCream,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSheet(
    BuildContext context, {
    required double maxHeight,
    required double bottomInset,
    required Color color,
  }) {
    return GestureDetector(
      // Swiping the open sheet down closes it.
      onVerticalDragEnd: (d) {
        if (_emailOpen && (d.primaryVelocity ?? 0) > 280) _closeEmail();
      },
      child: Container(
        key: _sheetKey,
        width: double.infinity,
        constraints: BoxConstraints(maxHeight: maxHeight),
        decoration: BoxDecoration(
          color: color,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF0A1128).withValues(alpha: 0.25),
              blurRadius: 30,
              offset: const Offset(0, -6),
            ),
          ],
        ),
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(24, 10, 24, 16 + bottomInset),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // A grab handle only once the sheet is open (and so can be swiped
              // down); its space is always kept, so the closed sheet's height —
              // which the hero is sized against — doesn't depend on it.
              Center(
                child: AnimatedOpacity(
                  opacity: _emailOpen ? 1 : 0,
                  duration: _expandDuration,
                  child: Container(
                    width: 40,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 14),
                    decoration: BoxDecoration(
                      color: context.nc.border,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
              ),
              // Growing as it cross-fades: the sheet rises (it is anchored to the
              // bottom of the screen) while one set of controls gives way to the
              // other.
              AnimatedCrossFade(
                duration: _expandDuration,
                sizeCurve: Curves.easeOutCubic,
                firstCurve: Curves.easeOut,
                secondCurve: Curves.easeIn,
                alignment: Alignment.topCenter,
                crossFadeState: _emailOpen
                    ? CrossFadeState.showSecond
                    : CrossFadeState.showFirst,
                firstChild: _buildOptions(context),
                secondChild: _StepSwitcher(
                  child: _codeStep && _codeExpiresAt != null
                      ? KeyedSubtree(
                          key: const ValueKey(_SheetStep.code),
                          child: EmailCodeStep(
                            email: _codeSentTo ?? _emailController.text.trim(),
                            codeLength: _codeLength,
                            expiresAt: _codeExpiresAt!,
                            resendAt: _resendAt,
                            onSubmit: _verifyCode,
                            onResend: _resendCode,
                            onBack: _leaveCodeStep,
                            blinkCaret:
                                widget.animateHero &&
                                !MediaQuery.disableAnimationsOf(context),
                          ),
                        )
                      : KeyedSubtree(
                          key: const ValueKey(_SheetStep.form),
                          child: _buildEmailForm(context),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// The three ways in.
  Widget _buildOptions(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 10,
          runSpacing: 2,
          children: [
            Text(
              'Welcome back',
              style: OnboardingText.headline(
                fontSize: 24,
              ).copyWith(color: context.nc.textPrimary, height: 1.15),
            ),
            Text(
              'السَّلامُ عَلَيكُم',
              style: OnboardingText.arabic(
                fontSize: 17,
                color: NafiaColors.gold,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          'Sign in to pick up where you left off.',
          style: TextStyle(fontSize: 13.5, color: context.nc.textSecondary),
        ),
        const SizedBox(height: 18),
        // Apple first on iOS, Google first on Android; each is the provider's own
        // button (see auth_buttons.dart).
        ProviderButtons(onGoogle: () => _run((f) => f.google())),
        const SizedBox(height: kAuthButtonGap),
        EmailAuthButton(onPressed: _isLoading ? null : _openEmail),
      ],
    );
  }

  /// The email form, with a way back to the three.
  Widget _buildEmailForm(BuildContext context) {
    return AutofillGroup(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              IconButton(
                tooltip: 'Other ways to sign in',
                onPressed: _isLoading ? null : _closeEmail,
                style: IconButton.styleFrom(
                  minimumSize: const Size(48, 48),
                  backgroundColor: context.nc.muted,
                ),
                icon: Icon(
                  Icons.chevron_left_rounded,
                  size: 26,
                  color: context.nc.textPrimary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                // The greeting changes with the door: salaam to someone coming
                // back, Bismillah to someone beginning.
                child: _Swap(
                  child: Wrap(
                    key: ValueKey(_isSignUp),
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 10,
                    children: [
                      Text(
                        _isSignUp
                            ? 'Create your account'
                            : 'Sign in with email',
                        style: OnboardingText.headline(
                          fontSize: 22,
                        ).copyWith(color: context.nc.textPrimary, height: 1.15),
                      ),
                      Text(
                        _isSignUp ? 'بِسمِ الله' : 'السَّلامُ عَلَيكُم',
                        style: OnboardingText.arabic(
                          fontSize: 16,
                          color: NafiaColors.gold,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          _Field(
            controller: _emailController,
            focusNode: _emailFocus,
            hint: 'Email address',
            icon: Icons.mail_outline_rounded,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.email],
            autocorrect: false,
            onSubmitted: (_) => _passwordFocus.requestFocus(),
          ),
          const SizedBox(height: 10),
          _Field(
            controller: _passwordController,
            focusNode: _passwordFocus,
            hint: _isSignUp ? 'Password (min. 8 characters)' : 'Password',
            icon: Icons.lock_outline_rounded,
            obscureText: _obscurePassword,
            textInputAction: TextInputAction.done,
            autofillHints: [
              _isSignUp ? AutofillHints.newPassword : AutofillHints.password,
            ],
            onSubmitted: (_) {
              if (!_isLoading) _submit();
            },
            suffixIcon: IconButton(
              icon: Icon(
                _obscurePassword
                    ? Icons.visibility_off_outlined
                    : Icons.visibility_outlined,
                size: 20,
                color: context.nc.textMuted,
              ),
              onPressed: () =>
                  setState(() => _obscurePassword = !_obscurePassword),
            ),
          ),
          const SizedBox(height: 14),
          AuthPrimaryButton(
            onPressed: _isLoading ? null : _submit,
            isLoading: _isLoading,
            label: _isSignUp ? 'Create an account' : 'Sign in',
          ),
          const SizedBox(height: 10),
          OutlinedButton(
            onPressed: _isLoading ? null : _toggleMode,
            style: OutlinedButton.styleFrom(
              foregroundColor: NafiaColors.brand,
              backgroundColor: Colors.white,
              side: BorderSide(color: authFieldBorder(context), width: 1.2),
              minimumSize: const Size(double.infinity, 48),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            child: _Swap(
              child: Text(
                _isSignUp ? 'I already have an account' : 'Create an account',
                key: ValueKey(_isSignUp),
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          // Only meaningful when signing in; folds away for registration.
          AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: _isSignUp
                ? const SizedBox(width: double.infinity)
                : Center(
                    child: TextButton(
                      onPressed: () {},
                      style: TextButton.styleFrom(
                        foregroundColor: context.nc.textSecondary,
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
          ),
        ],
      ),
    );
  }
}

/// The picture's way to the tour: a frosted pill with a white border and label,
/// so it reads as a button on the sky rather than as a faint caption.
class _TourButton extends StatelessWidget {
  const _TourButton();

  @override
  Widget build(BuildContext context) {
    return TextButton.icon(
      onPressed: () => context.push('/onboarding'),
      style: TextButton.styleFrom(
        foregroundColor: Colors.white,
        backgroundColor: Colors.white.withValues(alpha: 0.16),
        shape: StadiumBorder(
          side: BorderSide(color: Colors.white.withValues(alpha: 0.55)),
        ),
        minimumSize: const Size(48, 44),
        padding: const EdgeInsets.fromLTRB(14, 0, 18, 0),
      ),
      icon: const Icon(Icons.play_circle_fill_rounded, size: 20),
      label: const Text(
        'Take the tour',
        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
      ),
    );
  }
}

/// The darkening (and softening) of the picture behind the open email sheet.
///
/// The tint and the blur are driven by one value, so closing de-blurs the
/// picture step by step as the tint lifts. Fading a layer that is *already*
/// fully blurred — what an opacity over a [BackdropFilter] does — shows no
/// gradual change at all: the soft picture just dissolves into the sharp one.
class _Scrim extends StatelessWidget {
  const _Scrim({required this.open, required this.duration});

  final bool open;
  final Duration duration;

  static const _maxSigma = 2.5;
  static const _tint = Color(0xFF0A1128);
  static const _maxTintAlpha = 0.66;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(end: open ? 1.0 : 0.0),
      duration: duration,
      curve: _kExpandCurve,
      builder: (context, t, _) {
        // Nothing to draw (and no backdrop pass to pay for) once it has lifted.
        if (t <= 0.001) return const SizedBox.expand();
        return ClipRect(
          child: BackdropFilter(
            filter: ImageFilter.blur(
              sigmaX: _maxSigma * t,
              sigmaY: _maxSigma * t,
            ),
            child: ColoredBox(
              key: const ValueKey('login-scrim'),
              color: _tint.withValues(alpha: _maxTintAlpha * t),
            ),
          ),
        );
      },
    );
  }
}

enum _SheetStep { form, code }

/// Moves between the email form and the code step like pages of one sheet:
/// the code step comes in from the right as the form leaves to the left, and
/// going back reverses it — each step always enters and leaves on its own
/// side, which is all the direction there is. The sheet's height follows.
class _StepSwitcher extends StatelessWidget {
  const _StepSwitcher({required this.child});

  final Widget child;

  static const _duration = Duration(milliseconds: 380);

  @override
  Widget build(BuildContext context) {
    return AnimatedSize(
      duration: _duration,
      curve: Curves.easeInOutCubic,
      alignment: Alignment.topCenter,
      child: AnimatedSwitcher(
        duration: _duration,
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        layoutBuilder: (current, previous) => Stack(
          alignment: Alignment.topCenter,
          children: [...previous, ?current],
        ),
        transitionBuilder: (child, animation) {
          final fromRight = child.key == const ValueKey(_SheetStep.code);
          return FadeTransition(
            opacity: CurvedAnimation(
              parent: animation,
              curve: const Interval(0.25, 1),
            ),
            child: SlideTransition(
              position: Tween<Offset>(
                begin: Offset(fromRight ? 0.18 : -0.18, 0),
                end: Offset.zero,
              ).animate(animation),
              child: child,
            ),
          );
        },
        child: child,
      ),
    );
  }
}

/// Cross-fades [child] with a short rise, keyed by its own `key` — so a label
/// that changes (Sign in → Create an account) is replaced in place, not blinked.
class _Swap extends StatelessWidget {
  const _Swap({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 280),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeIn,
      layoutBuilder: (current, previous) => Stack(
        alignment: Alignment.centerLeft,
        children: [...previous, ?current],
      ),
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 0.35),
            end: Offset.zero,
          ).animate(animation),
          child: child,
        ),
      ),
      child: child,
    );
  }
}

/// Warm cream for the sign-in sheet — a touch lighter than the scaffold, the
/// same tone as the arch interiors on the tour.
const _kSheetCream = Color(0xFFFBF8F2);

// ── Text field ───────────────────────────────────────────────────────────────
class _Field extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode? focusNode;
  final TextInputAction? textInputAction;
  final Iterable<String>? autofillHints;
  final ValueChanged<String>? onSubmitted;
  final String hint;
  final IconData icon;
  final TextInputType keyboardType;
  final bool autocorrect;
  final bool obscureText;
  final Widget? suffixIcon;

  const _Field({
    required this.controller,
    this.focusNode,
    this.textInputAction,
    this.autofillHints,
    this.onSubmitted,
    required this.hint,
    required this.icon,
    this.keyboardType = TextInputType.text,
    this.autocorrect = true,
    this.obscureText = false,
    this.suffixIcon,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final rest = isDark
        ? BorderSide.none
        : BorderSide(color: authFieldBorder(context), width: 1.2);
    return TextField(
      controller: controller,
      focusNode: focusNode,
      textInputAction: textInputAction,
      autofillHints: autofillHints,
      onSubmitted: onSubmitted,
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
        fillColor: isDark ? context.nc.muted : Colors.white,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: rest,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: rest,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: NafiaColors.brand, width: 1.5),
        ),
        contentPadding: const EdgeInsets.symmetric(
          vertical: 15,
          horizontal: 16,
        ),
      ),
    );
  }
}
